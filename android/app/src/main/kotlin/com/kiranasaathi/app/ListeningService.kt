package com.kiranasaathi.app

import android.app.*
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import java.util.concurrent.ArrayBlockingQueue
import kotlin.math.abs

/** A user-started microphone foreground service. Flutter need not remain running. */
class ListeningService : Service() {
    companion object {
        @Volatile var active = false
        @Volatile var lastError = ""
        @Volatile var instance: ListeningService? = null
    }
    data class Chunk(val id: String, val bytes: ByteArray)
    private var recorder: AudioRecord? = null
    private var capture: Thread? = null
    private var upload: Thread? = null
    private var wake: PowerManager.WakeLock? = null
    private val queue = ArrayBlockingQueue<Chunk>(8)
    val isProcessing: Boolean get() = capture?.isAlive == true || upload?.isAlive == true
    private var base = ""
    private var token = ""
    private var language = "en"
    private var epoch = "0"
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "STOP") {
            Thread { stopAndDrain() }.start()
            return START_NOT_STICKY
        }
        if (active || intent == null) return START_NOT_STICKY
        base = intent.getStringExtra("base") ?: return START_NOT_STICKY
        token = intent.getStringExtra("token") ?: return START_NOT_STICKY
        language = intent.getStringExtra("language") ?: "en"
        epoch = intent.getStringExtra("epoch") ?: "0"
        instance = this
        lastError = ""
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel("shop-listening", "Shop listening", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val stop = PendingIntent.getService(this, 1, Intent(this, ListeningService::class.java).setAction("STOP"), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "shop-listening") else Notification.Builder(this))
            .setContentTitle("Kirana Saathi is listening")
            .setContentText("Shop conversations are being analyzed. Tap Stop for private moments.")
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(open).setOngoing(true)
            .addAction(Notification.Action.Builder(null, "Stop listening", stop).build()).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(21, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE) else startForeground(21, notification)
        try {
            val size = AudioRecord.getMinBufferSize(16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT).coerceAtLeast(6400)
            recorder = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, 16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, size * 2)
            check(recorder?.state == AudioRecord.STATE_INITIALIZED) { "Microphone could not be initialized" }
            recorder!!.startRecording()
            active = true
            wake = (getSystemService(POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "kirana:shop-listening").apply { acquire(8 * 60 * 60 * 1000L) }
            capture = Thread { captureAudio() }.also { it.start() }
            upload = Thread { uploadAudio() }.also { it.start() }
        } catch (e: Exception) {
            lastError = "Could not start the microphone. Check microphone permission and try again."
            active = false
            stopSelf()
        }
        return START_NOT_STICKY
    }
    private fun captureAudio() {
        val buffer = ByteArray(3200)
        val pcm = ByteArrayOutputStream()
        var peak = 0
        try {
            while (active) {
                val count = recorder?.read(buffer, 0, buffer.size) ?: -1
                if (count < 0) { if (active) lastError = "Microphone was interrupted. Restart listening."; break }
                if (count == 0) continue
                pcm.write(buffer, 0, count)
                for (i in 0 until count - 1 step 2) {
                    val sample = ((buffer[i + 1].toInt() shl 8) or (buffer[i].toInt() and 255)).toShort().toInt()
                    peak = maxOf(peak, abs(sample))
                }
                if (pcm.size() >= 640000) {
                    enqueue(pcm.toByteArray(), peak)
                    pcm.reset(); peak = 0
                }
            }
            if (pcm.size() > 6400) enqueue(pcm.toByteArray(), peak)
        } catch (e: Exception) {
            lastError = "Recording was interrupted. Please restart listening."
        } finally { active = false }
    }
    private fun enqueue(pcm: ByteArray, peak: Int) {
        if (peak < 300) return // Skip near-silence; do not send an empty shop to speech recognition.
        if (!queue.offer(Chunk(UUID.randomUUID().toString(), wav(pcm)))) {
            lastError = "Connection too slow: recording stopped to avoid losing more conversations. Some recent audio could not be uploaded."
            active = false
        }
    }
    private fun uploadAudio() {
        while (active || capture?.isAlive == true || queue.isNotEmpty()) {
            val chunk = queue.poll(1, java.util.concurrent.TimeUnit.SECONDS) ?: continue
            var success = false
            for (attempt in 0..2) {
                try {
                    val connection = URL("${base.trimEnd('/')}/api/audio").openConnection() as HttpURLConnection
                    connection.connectTimeout = 15000; connection.readTimeout = 150000
                    connection.requestMethod = "POST"; connection.doOutput = true
                    connection.setRequestProperty("Content-Type", "audio/wav")
                    connection.setRequestProperty("X-Shop-Token", token)
                    connection.setRequestProperty("X-Language", language)
                    connection.setRequestProperty("X-Shop-Epoch", epoch)
                    connection.setRequestProperty("X-Recording-Kind", "shop")
                    connection.setRequestProperty("X-Request-Id", chunk.id)
                    try {
                        connection.outputStream.use { it.write(chunk.bytes) }
                        if (connection.responseCode in 200..299) { connection.inputStream.close(); success = true; lastError = ""; break }
                        val message = connection.errorStream?.bufferedReader()?.use { it.readText() }
                        lastError = try { JSONObject(message ?: "{}").optString("error", "Transcription failed") } catch (_: Exception) { "Transcription failed. Check your server." }
                        if (connection.responseCode in 400..499 || connection.responseCode == 503) break
                    } finally { connection.disconnect() }
                } catch (_: Exception) { lastError = "Cannot reach the shop server. Retrying recent audio…" }
                Thread.sleep((attempt + 1) * 1000L)
            }
            if (!success) {
                lastError += " Listening stopped; this audio was not saved as a conversation. Restart after fixing the connection."
                active = false
                try { recorder?.stop() } catch (_: Exception) {}
                queue.clear()
                break
            }
        }
        active = false
        stopSelf()
    }
    @Synchronized fun stopAndDrain() {
        active = false
        try { recorder?.stop() } catch (_: Exception) {}
        capture?.join(3000)
        upload?.join(90000)
        stopSelf()
    }
    override fun onDestroy() {
        active = false
        try { recorder?.stop() } catch (_: Exception) {}
        // The capture loop is allowed to finish before releasing the microphone.
        if (Thread.currentThread() != capture) capture?.join(1500)
        recorder?.release(); recorder = null
        if (wake?.isHeld == true) wake?.release()
        if (instance === this) instance = null
        super.onDestroy()
    }
    private fun wav(pcm: ByteArray): ByteArray {
        val b = ByteBuffer.allocate(44 + pcm.size).order(ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()); b.putInt(36 + pcm.size); b.put("WAVEfmt ".toByteArray())
        b.putInt(16); b.putShort(1); b.putShort(1); b.putInt(16000); b.putInt(32000)
        b.putShort(2); b.putShort(16); b.put("data".toByteArray()); b.putInt(pcm.size); b.put(pcm)
        return b.array()
    }
}

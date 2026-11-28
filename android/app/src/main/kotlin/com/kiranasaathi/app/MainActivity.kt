package com.kiranasaathi.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ApplicationInfo
import android.media.AudioAttributes
import android.os.Build
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        tts = TextToSpeech(this, this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "kirana/listening").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    if (!ListeningService.active && ListeningService.instance?.isProcessing == true) {
                        result.error("processing", "The previous session is finishing its uploads. Please wait before starting another.", null)
                    } else if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        result.error("permission", "Please allow microphone access.", null)
                    } else {
                        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 81)
                        }
                        val intent = Intent(this, ListeningService::class.java)
                        for (key in listOf("base", "token", "language", "epoch")) intent.putExtra(key, call.argument<String>(key))
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                        result.success(true)
                    }
                }
                "stop" -> {
                    Thread {
                        ListeningService.instance?.stopAndDrain()
                        runOnUiThread { result.success(true) }
                    }.start()
                }
                "status" -> result.success(mapOf("active" to ListeningService.active, "error" to ListeningService.lastError))
                "launchOptions" -> result.success(
                    if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0)
                        mapOf("server" to intent.getStringExtra("server"), "demo" to intent.getBooleanExtra("demo", false))
                    else emptyMap<String, Any>()
                )
                "isSpeaking" -> result.success(tts?.isSpeaking == true)
                "stopSpeaking" -> { tts?.stop(); result.success(true) }
                "speak" -> {
                    if (!ttsReady) result.error("tts", "Speech playback is not ready on this device.", null)
                    else {
                        val language = Locale.forLanguageTag(call.argument<String>("language") ?: "en")
                        val available = tts?.isLanguageAvailable(language) ?: TextToSpeech.LANG_NOT_SUPPORTED
                        if (available < TextToSpeech.LANG_AVAILABLE) {
                            result.error("tts_language", "Install a text-to-speech voice for this language in your phone settings.", null)
                        } else {
                            tts?.stop()
                            tts?.language = language
                            tts?.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                            val text = call.argument<String>("text") ?: ""
                            var failed = false
                            for ((index, chunk) in text.chunked(3000).withIndex()) {
                                val status = tts?.speak(chunk, if(index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, "shop-playback-$index")
                                if(status == TextToSpeech.ERROR) failed = true
                            }
                            if(failed) result.error("tts_playback", "Speech playback failed. Check the phone's text-to-speech engine.", null)
                            else result.success(true)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onInit(status: Int) { ttsReady = status == TextToSpeech.SUCCESS }
    override fun onDestroy() { tts?.stop(); tts?.shutdown(); super.onDestroy() }
}

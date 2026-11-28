import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'speech_output.dart';

class ShopVoice {
  static const channel = MethodChannel('kirana/listening');
  final AudioRecorder recorder = AudioRecorder();
  StreamSubscription<Uint8List>? subscription;
  Timer? timer;
  final List<int> pcm = [];
  bool active = false;
  bool failed = false;
  int queued = 0;
  String lastError = '';
  Future<void> pending = Future.value();
  bool get native => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  Future<void> start(
    ShopApi api,
    String language,
    String kind,
    void Function(Map<String, dynamic>) onResult,
    void Function(String) onError,
  ) async {
    if (!await recorder.hasPermission()) {
      throw Exception(
        'Microphone permission is needed. Allow it in your device settings.',
      );
    }
    if (native && kind == 'shop') {
      await channel.invokeMethod('start', {
        'base': api.base,
        'token': api.token,
        'language': language,
        'epoch': api.epoch.toString(),
      });
      active = true;
      return;
    }
    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ),
    );
    active = true;
    failed = false;
    lastError = '';
    pcm.clear();
    Future<void> flush() async {
      if (failed || pcm.length < 3200) {
        return;
      }
      if (queued >= 3) {
        await halt(
          'Connection too slow. Listening stopped; some audio could not be uploaded.',
          onError,
        );
        return;
      }
      queued++;
      final bytes = Uint8List.fromList(pcm);
      pcm.clear();
      // Serial uploads avoid reordering conversations; failed chunks stay visible as errors.
      pending = pending.then((_) async {
        try {
          if (failed) {
            return;
          }
          onResult(
            await api.audio(wav(bytes), language, kind, const Uuid().v4()),
          );
        } catch (e) {
          await halt(e.toString().replaceFirst('Exception: ', ''), onError);
        } finally {
          queued--;
        }
      });
      await pending;
    }

    subscription = stream.listen(
      (data) {
        pcm.addAll(data);
      },
      onError: (Object e) {
        halt(e.toString(), onError);
      },
    );
    if (kind == 'shop') {
      timer = Timer.periodic(const Duration(seconds: 20), (_) {
        flush();
      });
    }
    if (kind == 'setup') {
      timer = Timer(const Duration(seconds: 50), () {
        stop();
      });
    }
    _flush = flush;
  }

  Future<void> halt(String message, void Function(String) onError) async {
    failed = true;
    active = false;
    lastError = message;
    timer?.cancel();
    pcm.clear();
    await recorder.cancel();
    await subscription?.cancel();
    subscription = null;
    onError(message);
  }

  Future<void> Function()? _flush;
  Future<void> stop() async {
    if (native && subscription == null) {
      active = false;
      await channel.invokeMethod('stop');
      return;
    }
    if (!active) {
      return;
    }
    active = false;
    timer?.cancel();
    if (native && subscription == null) {
      await channel.invokeMethod('stop');
      return;
    }
    await recorder.stop();
    await subscription?.cancel();
    subscription = null;
    await _flush?.call();
    _flush = null;
  }

  Future<Map<String, dynamic>> status() async {
    if (!native) {
      return {'active': active, 'error': lastError};
    }
    return Map<String, dynamic>.from(
      await channel.invokeMethod('status') as Map,
    );
  }

  bool get playbackSupported => native || kIsWeb;
  Future<Map<String, dynamic>> launchOptions() async => native
      ? Map<String, dynamic>.from(
          await channel.invokeMethod('launchOptions') as Map,
        )
      : {};
  Future<bool> isSpeaking() async => native
      ? (await channel.invokeMethod<bool>('isSpeaking') ?? false)
      : kIsWeb && webSpeaking;
  Future<void> stopSpeaking() async {
    if (native) {
      await channel.invokeMethod('stopSpeaking');
    } else if (kIsWeb) {
      stopWebSpeech();
    }
  }

  Future<void> speak(String text, String language) async {
    if (native) {
      await channel.invokeMethod('speak', {'text': text, 'language': language});
    } else if (kIsWeb) {
      await speakWeb(text, language);
    } else {
      throw Exception('Speech playback is unavailable on this device.');
    }
  }

  void dispose() {
    timer?.cancel();
    subscription?.cancel();
    stopSpeaking();
    recorder.dispose();
  }

  static Uint8List wav(Uint8List pcm) {
    final out = ByteData(44 + pcm.length);
    void text(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        out.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    out.setUint32(4, 36 + pcm.length, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little);
    out.setUint16(22, 1, Endian.little);
    out.setUint32(24, 16000, Endian.little);
    out.setUint32(28, 32000, Endian.little);
    out.setUint16(32, 2, Endian.little);
    out.setUint16(34, 16, Endian.little);
    text(36, 'data');
    out.setUint32(40, pcm.length, Endian.little);
    out.buffer.asUint8List().setRange(44, 44 + pcm.length, pcm);
    return out.buffer.asUint8List();
  }
}

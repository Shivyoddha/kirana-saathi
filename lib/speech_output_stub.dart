Future<void> speakWeb(String text, String language) async {
  throw UnsupportedError('Speech playback is unavailable on this platform.');
}

void stopWebSpeech() {}
bool get webSpeaking => false;

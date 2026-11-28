import 'package:web/web.dart' as web;

Future<void> speakWeb(String text, String language) async {
  final synthesis = web.window.speechSynthesis;
  synthesis.cancel();
  final utterance = web.SpeechSynthesisUtterance(text)..lang = language;
  synthesis.speak(utterance);
}

void stopWebSpeech() => web.window.speechSynthesis.cancel();
bool get webSpeaking =>
    web.window.speechSynthesis.speaking || web.window.speechSynthesis.pending;

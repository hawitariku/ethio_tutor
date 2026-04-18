import 'dart:html' as html;

/// Web implementation of Browser TTS
class BrowserTTSImpl {
  html.SpeechSynthesis? _synth;
  bool _isInitialized = false;

  BrowserTTSImpl() {
    _initialize();
  }

  void _initialize() {
    try {
      _synth = html.window.speechSynthesis;
      _isInitialized = _synth != null;
    } catch (e) {
      print('Browser TTS not available: $e');
      _isInitialized = false;
    }
  }

  bool get isAvailable => _isInitialized && _synth != null;

  Future<void> speak(String text, {String? languageCode}) async {
    if (!isAvailable) return;

    try {
      _synth!.cancel();
      final utterance = html.SpeechSynthesisUtterance(text);
      
      if (languageCode != null) {
        utterance.lang = languageCode;
      }

      utterance.rate = 0.9;
      utterance.pitch = 1.0;
      utterance.volume = 1.0;

      _synth!.speak(utterance);
    } catch (e) {
      print('Error speaking: $e');
    }
  }

  void stop() {
    if (isAvailable) {
      _synth!.cancel();
    }
  }

  bool isLanguageSupported(String languageCode) {
    if (!isAvailable) return false;
    final voices = _synth!.getVoices();
    return voices.any((voice) => voice.lang.startsWith(languageCode));
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;

// Conditional import: use web implementation on web, stub on mobile
import 'browser_tts_service_stub.dart'
    if (dart.library.html) 'browser_tts_service_web.dart';

/// Browser-based Text-to-Speech service using Web Speech API
/// This is a free alternative that works in web browsers without any API key
/// On mobile platforms, this service is not available
class BrowserTTSService {
  static final BrowserTTSService _instance = BrowserTTSService._internal();
  factory BrowserTTSService() => _instance;
  BrowserTTSService._internal() {
    _impl = BrowserTTSImpl();
  }

  late final BrowserTTSImpl _impl;

  /// Check if TTS is available on this platform
  bool isAvailable() {
    return kIsWeb && _impl.isAvailable;
  }

  /// Speak the given text using browser's speech synthesis
  Future<void> speak(String text, {String? languageCode, double rate = 1.0}) async {
    if (!isAvailable()) {
      print('Browser TTS not available on this platform');
      return;
    }

    try {
      // Map language codes to proper locale codes
      String? locale;
      if (languageCode == 'am') {
        locale = 'am-ET'; // Amharic (Ethiopia)
      } else if (languageCode == 'om') {
        locale = 'om-ET'; // Oromo (Ethiopia)
      } else if (languageCode != null) {
        locale = languageCode;
      }

      await _impl.speak(text, languageCode: locale);
    } catch (e) {
      print('Error speaking: $e');
    }
  }

  /// Stop any ongoing speech
  void stop() {
    _impl.stop();
  }

  /// Check if a specific language is supported
  bool isLanguageSupported(String languageCode) {
    if (!isAvailable()) return false;
    return _impl.isLanguageSupported(languageCode);
  }
}

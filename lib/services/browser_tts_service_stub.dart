import '../utils/app_logger.dart';

/// Stub implementation for non-web platforms (Android/iOS)
/// Browser TTS is not available on mobile platforms
class BrowserTTSImpl {
  BrowserTTSImpl();

  bool get isAvailable => false;

  Future<void> speak(String text, {String? languageCode}) async {
    AppLogger.debug('Browser TTS not available on mobile platforms');
  }

  void stop() {
    // No-op on mobile
  }
}

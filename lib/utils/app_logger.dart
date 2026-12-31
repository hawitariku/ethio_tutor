import 'package:flutter/foundation.dart';

/// Application logger.
///
/// Every method is a no-op in release builds, so diagnostic output never
/// reaches production logs; details are emitted only in debug builds. Using
/// this instead of `print` keeps `lib/` free of `avoid_print` violations.
class AppLogger {
  const AppLogger._();

  /// Informational diagnostics.
  static void debug(String message) {
    if (kDebugMode) {
      debugPrint(message);
    }
  }

  /// Recoverable problems worth surfacing during development.
  static void warn(String message) {
    if (kDebugMode) {
      debugPrint('WARN: $message');
    }
  }

  /// Errors, optionally with the caught [error] and its [stackTrace].
  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    if (!kDebugMode) return;
    debugPrint(error == null ? 'ERROR: $message' : 'ERROR: $message ($error)');
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }
}

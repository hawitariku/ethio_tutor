import 'dart:async';
import 'dart:io';

/// Map a caught error to a user-facing message.
///
/// Network and timeout failures are called out explicitly so AI actions show a
/// friendly "you're offline" note instead of a raw exception string. Unlike
/// local study features (vocabulary, flashcards, progress), AI actions require
/// connectivity; this keeps those failures understandable and non-blocking.
String friendlyErrorMessage(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is HttpException) {
    return "You're offline or the connection timed out. "
        'Check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}

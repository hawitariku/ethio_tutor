import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ethio_tutor/utils/error_messages.dart';

void main() {
  test('a socket failure maps to an offline message', () {
    expect(
      friendlyErrorMessage(const SocketException('no route to host')),
      contains('offline'),
    );
  });

  test('a timeout maps to the same offline message', () {
    expect(
      friendlyErrorMessage(TimeoutException('too slow')),
      contains('offline'),
    );
  });

  test('an unexpected error falls back to a generic message', () {
    final message = friendlyErrorMessage(StateError('boom'));
    expect(message, isNot(contains('boom')));
    expect(message, contains('try again'));
  });
}

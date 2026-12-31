import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ethio_tutor/services/addis_client.dart';

/// Builds an [AddisClient] wired to a [MockClient] so the whole request surface
/// (URI building, headers, JSON body, multipart, timeouts) is exercised without
/// touching the network.
AddisClient _buildClient(
  MockClient mock, {
  String base = 'https://api.example.com/v1',
  String key = 'test-key',
  Duration timeout = AddisClient.defaultTimeout,
}) =>
    AddisClient(
      baseUrlResolver: () async => base,
      apiKeyProvider: () async => key,
      client: mock,
      timeout: timeout,
    );

void main() {
  group('AddisClient.resolveUri', () {
    test('joins the base URL and path without a double slash', () async {
      final addis = _buildClient(
        MockClient((_) async => http.Response('', 200)),
        base: 'https://api.example.com/v1///',
      );

      expect(
        (await addis.resolveUri('chat_generate')).toString(),
        'https://api.example.com/v1/chat_generate',
      );
    });

    test('a base URL without a trailing slash is joined correctly', () async {
      final addis = _buildClient(
        MockClient((_) async => http.Response('', 200)),
        base: 'https://api.example.com/v1',
      );

      expect(
        (await addis.resolveUri('transcribe')).toString(),
        'https://api.example.com/v1/transcribe',
      );
    });
  });

  group('AddisClient.postJson', () {
    test('sends JSON with the Content-Type and X-API-Key headers', () async {
      late http.Request captured;
      final addis = _buildClient(
        MockClient((request) async {
          captured = request;
          return http.Response('{"ok":true}', 200);
        }),
        key: 'k-123',
      );

      final response = await addis.postJson('chat_generate', {'prompt': 'hi'});

      expect(response.statusCode, 200);
      expect(captured.method, 'POST');
      expect(
        captured.url.toString(),
        'https://api.example.com/v1/chat_generate',
      );
      expect(captured.headers['Content-Type'], contains('application/json'));
      expect(captured.headers['X-API-Key'], 'k-123');
      expect(captured.body, '{"prompt":"hi"}');
    });

    test('a hung request is bounded by the timeout', () async {
      final addis = _buildClient(
        MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('late', 200);
        }),
        timeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        addis.postJson('chat_generate', const {}),
        throwsA(isA<TimeoutException>()),
      );
    });
  });

  group('AddisClient multipart', () {
    test('prepares a request with the API-key header set', () async {
      final addis = _buildClient(
        MockClient((_) async => http.Response('', 200)),
        key: 'mp-key',
      );

      final request = await addis.multipartRequest('transcribe');

      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://api.example.com/v1/transcribe',
      );
      expect(request.headers['X-API-Key'], 'mp-key');
    });

    test('sendMultipart returns the decoded response', () async {
      late http.Request captured;
      final addis = _buildClient(MockClient((request) async {
        captured = request;
        return http.Response('{"text":"hi"}', 200);
      }));

      final request = await addis.multipartRequest('transcribe');
      request.fields['language'] = 'am';

      final response = await addis.sendMultipart(request);

      expect(response.statusCode, 200);
      expect(response.body, contains('hi'));
      expect(captured.headers['X-API-Key'], 'test-key');
    });

    test('sendMultipart honours an explicit timeout', () async {
      final addis = _buildClient(
        MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('late', 200);
        }),
      );

      final request = await addis.multipartRequest('transcribe');

      await expectLater(
        addis.sendMultipart(request, timeout: const Duration(milliseconds: 10)),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}

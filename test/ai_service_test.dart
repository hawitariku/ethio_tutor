import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ethio_tutor/ai_service.dart';

void main() {
  test('AIService.getAIResponse parses response.response', () async {
    final mockClient = MockClient((request) async {
      if (request.url.path.endsWith('/chat_generate')) {
        return http.Response('{"response": "Hello from AI"}', 200);
      }
      return http.Response('Not Found', 404);
    });

    final ai = AIService(
        apiKey: 'test',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync());
    final resp = await ai.getAIResponse('Hi', 'am');
    expect(resp, 'Hello from AI');
  });

  test('AIService.getAIResponse returns raw body on non-json', () async {
    final mockClient = MockClient((request) async {
      return http.Response('plain text response', 200);
    });

    final ai = AIService(
        apiKey: 'test',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync());
    final resp = await ai.getAIResponse('Hi', 'am');
    expect(resp, 'plain text response');
  });

  test('AIService.getAIResponse throws on 500 with body included', () async {
    final mockClient = MockClient((request) async {
      return http.Response('server error details', 500);
    });

    final ai = AIService(
        apiKey: 'test',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync());
    expect(
        () => ai.getAIResponse('Hi', 'am'),
        throwsA(predicate((e) =>
            e.toString().contains('500') &&
            e.toString().contains('server error details'))));
  });

  group('AIService base URL & key precedence', () {
    test('runtime providers win and trailing slashes are stripped', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response('{"response": "ok"}', 200);
      });

      final ai = AIService(
        apiKey: 'env-key',
        baseUrl: 'https://env.example.com/api/',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync(),
        apiKeyProvider: () async => '  user-key  ',
        baseUrlProvider: () async => 'https://user.example.com/api///',
      );

      await ai.getAIResponse('Hi', 'am');

      expect(captured.url.toString(),
          'https://user.example.com/api/chat_generate');
      expect(captured.headers['X-API-Key'], 'user-key');
    });

    test('empty/whitespace providers fall back to env values', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response('{"response": "ok"}', 200);
      });

      final ai = AIService(
        apiKey: 'env-key',
        baseUrl: 'https://env.example.com/api/',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync(),
        apiKeyProvider: () async => '   ',
        baseUrlProvider: () async => '',
      );

      await ai.getAIResponse('Hi', 'am');

      expect(
          captured.url.toString(), 'https://env.example.com/api/chat_generate');
      expect(captured.headers['X-API-Key'], 'env-key');
    });
  });

  group('AIService.textToSpeech extension detection', () {
    Future<String> savedPathFor(String contentType) async {
      final mockClient = MockClient((request) async {
        return http.Response.bytes([0, 1, 2, 3], 200,
            headers: {'content-type': contentType});
      });
      final ai = AIService(
        apiKey: 'test',
        client: mockClient,
        tempDirGetter: () async => Directory.systemTemp.createTempSync(),
      );
      final file = await ai.textToSpeech('hello', 'am');
      return file.path;
    }

    test('audio/wav is saved as .wav', () async {
      expect(await savedPathFor('audio/wav'), endsWith('.wav'));
    });

    test('audio/ogg is saved as .ogg', () async {
      expect(await savedPathFor('audio/ogg'), endsWith('.ogg'));
    });

    test('unknown content type defaults to .mp3', () async {
      expect(await savedPathFor('audio/mpeg'), endsWith('.mp3'));
    });
  });

  group('AIService error handling & fallbacks', () {
    AIService serviceWith(MockClient client) => AIService(
          apiKey: 'test',
          client: client,
          tempDirGetter: () async => Directory.systemTemp.createTempSync(),
        );

    test('speechToText throws when the audio file is missing', () async {
      final ai = serviceWith(MockClient((_) async => http.Response('{}', 200)));

      expect(
        () => ai.speechToText('/no/such/file.m4a', 'am'),
        throwsA(
            predicate((e) => e.toString().contains('Audio file not found'))),
      );
    });

    test('textToSpeech throws on a non-200 response', () async {
      final ai =
          serviceWith(MockClient((_) async => http.Response('nope', 500)));

      expect(
        () => ai.textToSpeech('hi', 'am'),
        throwsA(predicate((e) => e.toString().contains('500'))),
      );
    });

    test('getAIResponse falls back when the response field is null', () async {
      final ai = serviceWith(
          MockClient((_) async => http.Response('{"response": null}', 200)));

      expect(await ai.getAIResponse('hi', 'am'), 'Sorry, no response received');
    });

    test('getAIResponse stringifies a map that has no response key', () async {
      final ai = serviceWith(
          MockClient((_) async => http.Response('{"foo": "bar"}', 200)));

      expect(await ai.getAIResponse('hi', 'am'), contains('foo'));
    });

    test('a base URL with only its host still produces a valid request path',
        () async {
      late http.Request captured;
      final ai = AIService(
        apiKey: 'env-key',
        baseUrl: 'https://env.example.com',
        client: MockClient((request) async {
          captured = request;
          return http.Response('{"response": "ok"}', 200);
        }),
        tempDirGetter: () async => Directory.systemTemp.createTempSync(),
      );

      await ai.getAIResponse('hi', 'am');

      expect(captured.url.toString(), 'https://env.example.com/chat_generate');
    });
  });
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/models/daily_challenge.dart';
import 'package:ethio_tutor/models/vocabulary_word.dart';
import 'package:ethio_tutor/services/browser_tts_service.dart';
import 'package:ethio_tutor/services/challenge_service.dart';
import 'package:ethio_tutor/services/api_key_service.dart';
import 'package:ethio_tutor/services/progress_service.dart';
import 'package:ethio_tutor/services/vocabulary_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('ApiKeyService', () {
    test('default base URL is returned when nothing is stored', () async {
      expect(await ApiKeyService.getBaseUrl(), ApiKeyService.defaultBaseUrl);
    });

    test('hasApiKey is false when nothing is stored', () async {
      expect(await ApiKeyService.hasApiKey(), isFalse);
    });

    test('saveApiKey trims whitespace and persists the value', () async {
      await ApiKeyService.saveApiKey('  abcdefghijklmnopqrstuvwxyz  ');

      expect(await ApiKeyService.getApiKey(), 'abcdefghijklmnopqrstuvwxyz');
      expect(await ApiKeyService.hasApiKey(), isTrue);
    });

    test('saveApiKey stores a base URL override when one is provided',
        () async {
      await ApiKeyService.saveApiKey('k' * 25,
          baseUrl: 'https://x.example.com/api');

      expect(await ApiKeyService.getBaseUrl(), 'https://x.example.com/api');
    });

    test('an empty base URL does not overwrite an existing override', () async {
      await ApiKeyService.saveApiKey('k' * 25,
          baseUrl: 'https://x.example.com');
      await ApiKeyService.saveApiKey('k' * 25, baseUrl: '');

      expect(await ApiKeyService.getBaseUrl(), 'https://x.example.com');
    });

    test('a whitespace-only base URL is treated as "not provided"', () async {
      await ApiKeyService.saveApiKey('k' * 25,
          baseUrl: 'https://x.example.com');

      await ApiKeyService.saveApiKey('k' * 25, baseUrl: '   ');

      expect(await ApiKeyService.getBaseUrl(), 'https://x.example.com');
    });

    test('removeApiKey clears both the key and the base URL', () async {
      await ApiKeyService.saveApiKey('k' * 25,
          baseUrl: 'https://x.example.com');

      await ApiKeyService.removeApiKey();

      expect(await ApiKeyService.hasApiKey(), isFalse);
      expect(await ApiKeyService.getBaseUrl(), ApiKeyService.defaultBaseUrl);
    });

    test('migrates a legacy plaintext key into secure storage', () async {
      SharedPreferences.setMockInitialValues(
          {ApiKeyService.apiKeyKey: 'legacy-key-000000000000'});
      FlutterSecureStorage.setMockInitialValues({});

      expect(await ApiKeyService.getApiKey(), 'legacy-key-000000000000');

      // The plaintext copy is removed and the value now lives in secure storage.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ApiKeyService.apiKeyKey), isNull);
      expect(
        await const FlutterSecureStorage().read(key: ApiKeyService.apiKeyKey),
        'legacy-key-000000000000',
      );
    });

    test('saveApiKey never leaves the key in plaintext preferences', () async {
      await ApiKeyService.saveApiKey('k' * 25);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().any((k) => k == ApiKeyService.apiKeyKey), isFalse);
    });

    test('validateApiKey rejects an empty key before any network call',
        () async {
      final result = await ApiKeyService.validateApiKey('   ');

      expect(result.isValid, isFalse);
      expect(result.message, contains('enter an API key'));
    });

    test('validateApiKey rejects a too-short key before any network call',
        () async {
      final result = await ApiKeyService.validateApiKey('short');

      expect(result.isValid, isFalse);
      expect(result.message.toLowerCase(), contains('too short'));
    });

    group('validateApiKey network branches', () {
      const key = 'abcdefghijklmnopqrstuvwxyz';

      test('a 200 response marks the key valid', () async {
        final client = MockClient((request) async {
          expect(request.url.path, endsWith('/chat_generate'));
          expect(request.headers['X-API-Key'], key);
          return http.Response('{"response": "ok"}', 200);
        });

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isTrue);
        expect(result.message, contains('valid'));
      });

      test('a 401 response reports an invalid key', () async {
        final client =
            MockClient((_) async => http.Response('unauthorized', 401));

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isFalse);
        expect(result.message.toLowerCase(), contains('invalid api key'));
      });

      test('a 429 response reports a rate limit', () async {
        final client = MockClient((_) async => http.Response('slow down', 429));

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isFalse);
        expect(result.message.toLowerCase(), contains('rate limit'));
      });

      test('a slow response times out with a friendly message', () async {
        final client = MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
        });

        final result = await ApiKeyService.validateApiKey(
          key,
          client: client,
          timeout: const Duration(milliseconds: 10),
        );

        expect(result.isValid, isFalse);
        expect(result.message.toLowerCase(), contains('timeout'));
      });

      test('an unexpected status reports a generic API error', () async {
        final client = MockClient((_) async => http.Response('boom', 500));

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isFalse);
        expect(result.message, contains('500'));
      });

      test('a transport failure reports a connectivity problem', () async {
        final client = MockClient(
            (_) async => throw http.ClientException('no route to host'));

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isFalse);
        expect(result.message.toLowerCase(), contains('internet'));
      });

      test('an unexpected error reports a generic connection error', () async {
        final client = MockClient((_) async => throw StateError('boom'));

        final result = await ApiKeyService.validateApiKey(key, client: client);

        expect(result.isValid, isFalse);
        expect(result.message.toLowerCase(), contains('connection error'));
      });
    });

    group('validateBaseUrl (S7)', () {
      test('a valid https URL is accepted', () {
        expect(
            ApiKeyService.validateBaseUrl('https://api.example.com/v1'), isNull);
      });

      test('an empty value means "no override" and is accepted', () {
        expect(ApiKeyService.validateBaseUrl('   '), isNull);
      });

      test('a malformed URL is rejected', () {
        expect(ApiKeyService.validateBaseUrl('not a url'),
            'Enter a valid http(s) URL');
      });

      test('a non-http(s) scheme is rejected', () {
        expect(ApiKeyService.validateBaseUrl('ftp://api.example.com'),
            'Enter a valid http(s) URL');
      });

      test('plain http is rejected in release builds', () {
        expect(
          ApiKeyService.validateBaseUrl('http://api.example.com',
              allowInsecure: false),
          'Only https:// URLs are allowed',
        );
      });

      test('plain http is allowed only when insecure overrides are enabled', () {
        expect(
          ApiKeyService.validateBaseUrl('http://localhost:8080',
              allowInsecure: true),
          isNull,
        );
      });
    });
  });

  group('BrowserTTSService', () {
    test('is unavailable on the native target and degrades safely', () async {
      final tts = BrowserTTSService();

      expect(tts.isAvailable(), isFalse);

      // The no-op paths must not throw on a platform without the Web Speech API.
      await tts.speak('ሰላም', languageCode: 'am');
      tts.stop();
    });
  });

  group('ChallengeService', () {
    test('getDailyChallenge creates a challenge dated today at zero progress',
        () async {
      final c = await ChallengeService().getDailyChallenge();
      final now = DateTime.now();

      expect(c.date.year, now.year);
      expect(c.date.month, now.month);
      expect(c.date.day, now.day);
      expect(c.currentValue, 0);
      expect(c.isCompleted, isFalse);
      expect(c.targetValue, greaterThan(0));
    });

    test('the same challenge is returned again on the same day', () async {
      final service = ChallengeService();

      final first = await service.getDailyChallenge();
      final second = await service.getDailyChallenge();

      expect(second.id, first.id);
    });

    test('updateProgress advances and completes the matching challenge',
        () async {
      final service = ChallengeService();
      final c = await service.getDailyChallenge();

      await service.updateProgress(c.type, c.targetValue);

      final updated = await service.getDailyChallenge();
      expect(updated.currentValue, c.targetValue);
      expect(updated.isCompleted, isTrue);
    });

    test('currentValue is clamped at the target', () async {
      final service = ChallengeService();
      final c = await service.getDailyChallenge();

      await service.updateProgress(c.type, c.targetValue + 100);

      expect((await service.getDailyChallenge()).currentValue, c.targetValue);
    });

    test('a completed challenge ignores further progress', () async {
      final service = ChallengeService();
      final c = await service.getDailyChallenge();
      await service.updateProgress(c.type, c.targetValue);

      await service.updateProgress(c.type, 5);

      expect((await service.getDailyChallenge()).currentValue, c.targetValue);
    });

    test('updateProgress ignores a non-matching challenge type', () async {
      final service = ChallengeService();
      final c = await service.getDailyChallenge();
      final other = ChallengeType.values.firstWhere((t) => t != c.type);

      await service.updateProgress(other, 100);

      expect((await service.getDailyChallenge()).currentValue, 0);
    });

    test('completing a challenge awards its reward points exactly once',
        () async {
      final progressService = ProgressService();
      final service = ChallengeService(progressService: progressService);
      final now = DateTime.now();

      await service.saveChallenge(DailyChallenge(
        id: 'ledger_test',
        title: 'Ledger',
        description: 'Award the ledger reward',
        type: ChallengeType.vocabulary,
        targetValue: 2,
        rewardPoints: 50,
        date: DateTime(now.year, now.month, now.day),
      ));

      // Partial progress does not award yet.
      await service.updateProgress(ChallengeType.vocabulary, 1);
      expect((await progressService.getProgress()).totalPoints, 0);

      // The click that completes it awards the full reward.
      await service.updateProgress(ChallengeType.vocabulary, 1);
      expect((await progressService.getProgress()).totalPoints, 50);

      // A fresh service instance reads the ledger back from storage.
      expect((await ProgressService().getProgress()).totalPoints, 50);

      // A completed challenge never awards again.
      await service.updateProgress(ChallengeType.vocabulary, 5);
      expect((await progressService.getProgress()).totalPoints, 50);
    });

    test('a challenge service without a ledger records but never awards',
        () async {
      final service = ChallengeService();
      final c = await service.getDailyChallenge();

      await service.updateProgress(c.type, c.targetValue);

      expect((await service.getDailyChallenge()).isCompleted, isTrue);
      expect((await ProgressService().getProgress()).totalPoints, 0);
    });
  });

  group('VocabularyService', () {
    test('loads vocabulary for the requested language', () async {
      final words = await VocabularyService().loadVocabulary('am');

      expect(words, isNotEmpty);
      expect(words.every((w) => w.languageCode == 'am'), isTrue);
    });

    test('an unknown language yields an empty list', () async {
      expect(await VocabularyService().loadVocabulary('zz'), isEmpty);
    });

    test(
        'search matches word, translation and pronunciation, case-insensitively',
        () async {
      final service = VocabularyService();
      final all = await service.loadVocabulary('am');
      final first = all.first;

      expect(await service.searchWords('am', first.translation.toUpperCase()),
          isNotEmpty);
      expect(await service.searchWords('am', first.word), isNotEmpty);
      expect(await service.searchWords('am', 'zzz_no_such_word'), isEmpty);
    });

    test('an empty query returns every word', () async {
      final service = VocabularyService();
      final all = await service.loadVocabulary('am');

      final found = await service.searchWords('am', '');

      expect(found.length, all.length);
    });

    test('getWordsByCategory returns only the requested category', () async {
      final service = VocabularyService();
      final all = await service.loadVocabulary('am');
      final category = all.first.category;

      final filtered = await service.getWordsByCategory('am', category);

      expect(filtered, isNotEmpty);
      expect(filtered.every((w) => w.category == category), isTrue);
    });

    test('brand-new words all need review and none are mastered yet', () async {
      final service = VocabularyService();
      final all = await service.loadVocabulary('am');

      expect((await service.getWordsForReview('am')).length, all.length);
      expect(await service.getMasteredWordsCount('am'), 0);
    });

    test('submitReview updates state and persists it for a known word',
        () async {
      final service = VocabularyService();
      final all = await service.loadVocabulary('am');
      final word = all.first;

      await service.submitReview(word, ReviewQuality.good);

      expect(word.reviewCount, 1);
      // A fresh service instance must read the persisted state back.
      final reloaded = (await VocabularyService().loadVocabulary('am'))
          .firstWhere((w) => w.id == word.id);
      expect(reloaded.reviewCount, 1);
      expect(reloaded.masteryLevel, word.masteryLevel);
    });

    test('submitReview throws for a word not in the list', () async {
      final service = VocabularyService();
      await service.loadVocabulary('am');
      final stray = VocabularyWord(
        id: 'not_in_list',
        word: 'x',
        translation: 'y',
        languageCode: 'am',
        category: VocabularyCategory.general,
      );

      await expectLater(
        service.submitReview(stray, ReviewQuality.good),
        throwsArgumentError,
      );
      expect(stray.reviewCount, 0);
      expect(
          (await service.loadVocabulary('am'))
              .any((w) => w.id == 'not_in_list'),
          isFalse);
    });

    test('per-language progress does not clobber the other language', () async {
      final service = VocabularyService();
      final am = await service.loadVocabulary('am');
      await service.submitReview(am.first, ReviewQuality.perfect);

      final om = await service.loadVocabulary('om');
      await service.submitReview(om.first, ReviewQuality.good);

      final reloadedAm = (await VocabularyService().loadVocabulary('am'))
          .firstWhere((w) => w.id == am.first.id);
      final reloadedOm = (await VocabularyService().loadVocabulary('om'))
          .firstWhere((w) => w.id == om.first.id);

      expect(reloadedAm.reviewCount, 1);
      expect(reloadedOm.reviewCount, 1);
      expect(reloadedAm.languageCode, 'am');
      expect(reloadedOm.languageCode, 'om');
    });

    test('saveProgress ignores an empty list and does not throw', () async {
      final service = VocabularyService();

      await service.saveProgress([]);

      expect(await service.loadVocabulary('zz'), isEmpty);
    });

    test('migrates legacy single-key progress into per-language storage',
        () async {
      final legacy = [
        VocabularyWord(
          id: 'am_hello',
          word: 'ሰላም',
          translation: 'Hello',
          languageCode: 'am',
          category: VocabularyCategory.greetings,
          masteryLevel: 3,
        ).toJson(),
        VocabularyWord(
          id: 'om_hello',
          word: 'Akkam',
          translation: 'Hello',
          languageCode: 'om',
          category: VocabularyCategory.greetings,
          masteryLevel: 2,
        ).toJson(),
      ];
      SharedPreferences.setMockInitialValues(
          {'vocabulary_data': jsonEncode(legacy)});

      final words = await VocabularyService().loadVocabulary('am');

      // The Amharic entry survived the migration with its mastery intact.
      expect(words.firstWhere((w) => w.id == 'am_hello').masteryLevel, 3);
      // The migrated data is written back under the per-language key.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('vocabulary_data_am'), isNotNull);
    });

    test('malformed legacy data is ignored rather than throwing', () async {
      SharedPreferences.setMockInitialValues(
          {'vocabulary_data': 'not-valid-json'});

      final words = await VocabularyService().loadVocabulary('am');

      expect(words, isNotEmpty);
    });
  });
}

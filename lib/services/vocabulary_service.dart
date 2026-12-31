import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/vocabulary_word.dart';
import 'key_value_store.dart';

/// Service for managing vocabulary and flashcard practice
class VocabularyService {
  /// Legacy single-key store used before progress was split per language.
  static const String _legacyVocabularyKey = 'vocabulary_data';

  /// Per-language persistence key: progress for one language must never
  /// overwrite another language's progress.
  static String _storageKey(String languageCode) =>
      'vocabulary_data_$languageCode';

  /// Persistence seam; defaulted to SharedPreferences for production callers
  /// and injectable for hermetic tests.
  final KeyValueStore _store;

  VocabularyService({KeyValueStore? store})
      : _store = store ?? const SharedPreferencesStore();

  /// Per-language cache so switching language neither returns an empty list
  /// nor merges two languages together.
  final Map<String, List<VocabularyWord>> _cache = {};

  /// Load vocabulary from assets and user progress
  Future<List<VocabularyWord>> loadVocabulary(String languageCode) async {
    final cached = _cache[languageCode];
    if (cached != null) {
      return cached;
    }

    // Load base vocabulary from assets
    final baseWords = await _loadBaseVocabulary(languageCode);

    // Load user progress for these words (for this language only)
    final userProgress = await _loadUserProgress(languageCode);

    // Merge base vocabulary with user progress
    final mergedWords = <VocabularyWord>[];
    for (final baseWord in baseWords) {
      mergedWords.add(userProgress[baseWord.id] ?? baseWord);
    }

    _cache[languageCode] = mergedWords;
    return mergedWords;
  }

  /// Load base vocabulary from assets
  Future<List<VocabularyWord>> _loadBaseVocabulary(String languageCode) async {
    try {
      final jsonString = await rootBundle
          .loadString('assets/vocabulary/${languageCode}_basic.json');
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => VocabularyWord.fromJson(json)).toList();
    } catch (e) {
      // If asset file doesn't exist, return hardcoded basic words
      return _getHardcodedVocabulary(languageCode);
    }
  }

  /// Hardcoded vocabulary as fallback
  List<VocabularyWord> _getHardcodedVocabulary(String languageCode) {
    if (languageCode == 'am') {
      return [
        VocabularyWord(
          id: 'am_hello',
          word: 'ሰላም',
          translation: 'Hello',
          pronunciation: 'selam',
          languageCode: 'am',
          category: VocabularyCategory.greetings,
        ),
        VocabularyWord(
          id: 'am_thank_you',
          word: 'አመሰግናለሁ',
          translation: 'Thank you',
          pronunciation: 'ameseginalehu',
          languageCode: 'am',
          category: VocabularyCategory.greetings,
        ),
        VocabularyWord(
          id: 'am_yes',
          word: 'አዎ',
          translation: 'Yes',
          pronunciation: 'awo',
          languageCode: 'am',
          category: VocabularyCategory.general,
        ),
        VocabularyWord(
          id: 'am_no',
          word: 'አይ',
          translation: 'No',
          pronunciation: 'ay',
          languageCode: 'am',
          category: VocabularyCategory.general,
        ),
        VocabularyWord(
          id: 'am_water',
          word: 'ውሃ',
          translation: 'Water',
          pronunciation: 'wuha',
          languageCode: 'am',
          category: VocabularyCategory.food,
        ),
      ];
    } else if (languageCode == 'om') {
      return [
        VocabularyWord(
          id: 'om_hello',
          word: 'Akkam',
          translation: 'Hello',
          pronunciation: 'akkam',
          languageCode: 'om',
          category: VocabularyCategory.greetings,
        ),
        VocabularyWord(
          id: 'om_thank_you',
          word: 'Galatoomi',
          translation: 'Thank you',
          pronunciation: 'galatoomi',
          languageCode: 'om',
          category: VocabularyCategory.greetings,
        ),
        VocabularyWord(
          id: 'om_yes',
          word: 'Eeyyee',
          translation: 'Yes',
          pronunciation: 'eeyyee',
          languageCode: 'om',
          category: VocabularyCategory.general,
        ),
        VocabularyWord(
          id: 'om_no',
          word: 'Lakki',
          translation: 'No',
          pronunciation: 'lakki',
          languageCode: 'om',
          category: VocabularyCategory.general,
        ),
        VocabularyWord(
          id: 'om_water',
          word: 'Bishaan',
          translation: 'Water',
          pronunciation: 'bishaan',
          languageCode: 'om',
          category: VocabularyCategory.food,
        ),
      ];
    }
    return [];
  }

  /// Load user's vocabulary progress from local storage for [languageCode]
  Future<Map<String, VocabularyWord>> _loadUserProgress(
      String languageCode) async {
    var jsonString = await _store.getString(_storageKey(languageCode));

    // One-time migration from the legacy single-key store, keeping only the
    // entries that belong to this language.
    if (jsonString == null) {
      final legacy = await _store.getString(_legacyVocabularyKey);
      if (legacy != null) {
        try {
          final List<dynamic> jsonList = jsonDecode(legacy);
          final all =
              jsonList.map((json) => VocabularyWord.fromJson(json)).toList();
          final forLanguage =
              all.where((w) => w.languageCode == languageCode).toList();
          jsonString = jsonEncode(forLanguage.map((w) => w.toJson()).toList());
          await _store.setString(_storageKey(languageCode), jsonString);
        } catch (_) {
          // Ignore malformed legacy data.
        }
      }
    }

    if (jsonString != null) {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      final words =
          jsonList.map((json) => VocabularyWord.fromJson(json)).toList();
      return {for (var word in words) word.id: word};
    }

    return {};
  }

  /// Save vocabulary progress for a single language.
  ///
  /// The language is derived from the words themselves, so writing one
  /// language's progress never clobbers another language's stored progress.
  Future<void> saveProgress(List<VocabularyWord> words) async {
    if (words.isEmpty) return;
    final languageCode = words.first.languageCode;
    final jsonList = words.map((w) => w.toJson()).toList();
    await _store.setString(_storageKey(languageCode), jsonEncode(jsonList));
    _cache[languageCode] = words;
  }

  /// Get words that need review
  Future<List<VocabularyWord>> getWordsForReview(String languageCode,
      {int limit = 20}) async {
    final allWords = await loadVocabulary(languageCode);
    final wordsNeedingReview = allWords.where((w) => w.needsReview()).toList();

    // Sort by next review date (earliest first)
    wordsNeedingReview.sort((a, b) {
      if (a.nextReviewDate == null && b.nextReviewDate == null) return 0;
      if (a.nextReviewDate == null) return -1;
      if (b.nextReviewDate == null) return 1;
      return a.nextReviewDate!.compareTo(b.nextReviewDate!);
    });

    return wordsNeedingReview.take(limit).toList();
  }

  /// Submit a review for a word
  ///
  /// Throws [ArgumentError] if [word] is not part of the stored vocabulary for
  /// its language, rather than silently dropping the review.
  Future<void> submitReview(VocabularyWord word, ReviewQuality quality) async {
    final allWords = await loadVocabulary(word.languageCode);
    final index = allWords.indexWhere((w) => w.id == word.id);

    if (index == -1) {
      throw ArgumentError.value(
        word.id,
        'word',
        'Not found in vocabulary for "${word.languageCode}"',
      );
    }

    word.updateReview(quality);
    allWords[index] = word;
    await saveProgress(allWords);
  }

  /// Get words by category
  Future<List<VocabularyWord>> getWordsByCategory(
    String languageCode,
    VocabularyCategory category,
  ) async {
    final allWords = await loadVocabulary(languageCode);
    return allWords.where((w) => w.category == category).toList();
  }

  /// Get mastered words count
  Future<int> getMasteredWordsCount(String languageCode) async {
    final allWords = await loadVocabulary(languageCode);
    return allWords.where((w) => w.masteryLevel >= 4).length;
  }

  /// Search words
  Future<List<VocabularyWord>> searchWords(
      String languageCode, String query) async {
    final allWords = await loadVocabulary(languageCode);
    final lowerQuery = query.toLowerCase();

    return allWords
        .where((w) =>
            w.word.toLowerCase().contains(lowerQuery) ||
            w.translation.toLowerCase().contains(lowerQuery) ||
            (w.pronunciation?.toLowerCase().contains(lowerQuery) ?? false))
        .toList();
  }
}

import 'srs_scheduler.dart';

/// Vocabulary word for flashcard practice
class VocabularyWord {
  final String id;
  final String word; // In target language (Amharic/Oromo)
  final String translation; // English translation
  final String? pronunciation; // Pronunciation guide
  final String? exampleSentence; // Example usage
  final String languageCode; // 'am' or 'om'
  final VocabularyCategory category;

  // Spaced repetition data
  int masteryLevel; // 0-5, higher = better mastered
  DateTime? nextReviewDate;
  int reviewCount;
  double easeFactor; // For spaced repetition algorithm

  VocabularyWord({
    required this.id,
    required this.word,
    required this.translation,
    this.pronunciation,
    this.exampleSentence,
    required this.languageCode,
    required this.category,
    this.masteryLevel = 0,
    this.nextReviewDate,
    this.reviewCount = 0,
    this.easeFactor = 2.5,
  });

  /// Update review data after practice.
  ///
  /// The learning algorithm lives in [SrsScheduler]; this method only applies
  /// its pure result and stamps the next due date.
  void updateReview(ReviewQuality quality) {
    reviewCount++;

    final schedule = SrsScheduler.schedule(
      quality: quality,
      masteryLevel: masteryLevel,
      easeFactor: easeFactor,
    );

    masteryLevel = schedule.masteryLevel;
    easeFactor = schedule.easeFactor;
    nextReviewDate = DateTime.now().add(schedule.interval);
  }

  /// Check if word needs review
  bool needsReview() {
    if (nextReviewDate == null) return true;
    return DateTime.now().isAfter(nextReviewDate!);
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'word': word,
      'translation': translation,
      'pronunciation': pronunciation,
      'exampleSentence': exampleSentence,
      'languageCode': languageCode,
      'category': category.name,
      'masteryLevel': masteryLevel,
      'nextReviewDate': nextReviewDate?.toIso8601String(),
      'reviewCount': reviewCount,
      'easeFactor': easeFactor,
    };
  }

  /// Create from JSON
  factory VocabularyWord.fromJson(Map<String, dynamic> json) {
    return VocabularyWord(
      id: json['id'],
      word: json['word'],
      translation: json['translation'],
      pronunciation: json['pronunciation'],
      exampleSentence: json['exampleSentence'],
      languageCode: json['languageCode'],
      category: VocabularyCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => VocabularyCategory.general,
      ),
      masteryLevel: json['masteryLevel'] ?? 0,
      nextReviewDate: json['nextReviewDate'] != null
          ? DateTime.parse(json['nextReviewDate'])
          : null,
      reviewCount: json['reviewCount'] ?? 0,
      easeFactor: (json['easeFactor'] ?? 2.5).toDouble(),
    );
  }
}

enum VocabularyCategory {
  greetings,
  numbers,
  food,
  family,
  travel,
  shopping,
  general,
}

enum ReviewQuality {
  again, // Didn't know it
  hard, // Knew it with difficulty
  okay, // Knew it (okay)
  good, // Knew it (good)
  perfect, // Knew it perfectly
}

import 'dart:convert';

enum ChallengeType { vocabulary, flashcards, practice, conversation }

class DailyChallenge {
  final String id;
  final String title;
  final String description;
  final ChallengeType type;
  final int targetValue;
  final int currentValue;
  final int rewardPoints;
  final bool isCompleted;
  final DateTime date;

  DailyChallenge({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.targetValue,
    this.currentValue = 0,
    required this.rewardPoints,
    this.isCompleted = false,
    required this.date,
  });

  DailyChallenge copyWith({
    int? currentValue,
    bool? isCompleted,
  }) {
    return DailyChallenge(
      id: id,
      title: title,
      description: description,
      type: type,
      targetValue: targetValue,
      currentValue: currentValue ?? this.currentValue,
      rewardPoints: rewardPoints,
      isCompleted: isCompleted ?? this.isCompleted,
      date: date,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'type': type.name,
      'targetValue': targetValue,
      'currentValue': currentValue,
      'rewardPoints': rewardPoints,
      'isCompleted': isCompleted,
      'date': date.toIso8601String(),
    };
  }

  factory DailyChallenge.fromJson(Map<String, dynamic> json) {
    return DailyChallenge(
      id: json['id'],
      title: json['title'],
      description: json['description'],
      type: _challengeTypeFrom(json['type']),
      targetValue: json['targetValue'],
      currentValue: json['currentValue'] ?? 0,
      rewardPoints: json['rewardPoints'],
      isCompleted: json['isCompleted'] ?? false,
      date: DateTime.parse(json['date']),
    );
  }

  /// Decode a challenge type from its name (current format) or its index
  /// (legacy format), tolerating unknown or out-of-range values.
  static ChallengeType _challengeTypeFrom(dynamic value) {
    if (value is String) {
      return ChallengeType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => ChallengeType.vocabulary,
      );
    }
    if (value is int && value >= 0 && value < ChallengeType.values.length) {
      return ChallengeType.values[value];
    }
    return ChallengeType.vocabulary;
  }

  String toJsonString() => jsonEncode(toJson());

  factory DailyChallenge.fromJsonString(String source) =>
      DailyChallenge.fromJson(jsonDecode(source));

  double get progress =>
      targetValue <= 0 ? 0 : (currentValue / targetValue).clamp(0, 1);
}

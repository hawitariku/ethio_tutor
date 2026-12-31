import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/models/daily_challenge.dart';
import 'package:ethio_tutor/providers/app_providers.dart';
import 'package:ethio_tutor/services/app_services.dart';
import 'package:ethio_tutor/widgets/daily_challenge_widget.dart';

/// A challenge dated "today" so [ChallengeService.getDailyChallenge] reuses it
/// instead of rolling a random template, making the test deterministic.
String _todayChallengeJson({int currentValue = 0}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return jsonEncode({
    'id': 'vocab_5',
    'title': 'Word Hunter',
    'description': 'Review 5 new vocabulary words',
    'type': 'vocabulary',
    'targetValue': 5,
    'currentValue': currentValue,
    'rewardPoints': 50,
    'isCompleted': false,
    'date': today.toIso8601String(),
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('progress recorded in the app repaints the bar without a restart',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'daily_challenge': _todayChallengeJson(),
    });
    final services = AppServices();
    final container = ProviderContainer(
      overrides: [appServicesProvider.overrideWithValue(services)],
    );
    addTearDown(container.dispose);
    addTearDown(services.challenge.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: DailyChallengeWidget()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 / 5'), findsOneWidget);

    // Progress made elsewhere (e.g. a flashcard review on another tab).
    await services.challenge.updateProgress(ChallengeType.vocabulary, 1);
    await tester.pumpAndSettle();

    // UX-2: the bar reflects it immediately, with no app restart.
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('0 / 5'), findsNothing);
  });
}

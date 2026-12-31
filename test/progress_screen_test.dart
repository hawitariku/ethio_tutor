import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethio_tutor/models/achievement.dart';
import 'package:ethio_tutor/screens/progress_screen.dart';
import 'package:ethio_tutor/services/key_value_store.dart';
import 'package:ethio_tutor/services/progress_service.dart';
import 'package:ethio_tutor/widgets/achievement_badge.dart';

/// In-memory [KeyValueStore] so the dashboard can be driven hermetically.
class _FakeStore implements KeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }
}

/// Wraps [child] in a reduce-motion [MediaQuery] so the progress ring and the
/// achievement shimmer stay still, letting `pumpAndSettle` terminate.
Widget _app(Widget child) => MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child,
        ),
      ),
    );

void main() {
  testWidgets('shows a spinner, then the loaded dashboard', (tester) async {
    final service = ProgressService(store: _FakeStore());

    await tester.pumpWidget(
      _app(ProgressScreen(progressService: service)),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump();

    expect(find.text('Your Progress'), findsOneWidget);
    expect(find.text('Lessons'), findsOneWidget);
    expect(find.text('Total Points'), findsOneWidget);
    expect(find.text('Streak History'), findsOneWidget);
    expect(find.text('0 of ${Achievements.all.length} unlocked'), findsOneWidget);
  });

  testWidgets('renders seeded stats, language rows and achievements',
      (tester) async {
    final service = ProgressService(store: _FakeStore());
    await service.completeLesson('am');
    await service.addPracticeTime(7);
    await service.updateAccuracy(80);

    await tester.pumpWidget(_app(ProgressScreen(progressService: service)));
    await tester.pump();

    expect(find.text('Language Progress'), findsOneWidget);
    expect(find.text('Amharic'), findsOneWidget);
    expect(find.text('1 lessons'), findsOneWidget);
    expect(find.text('7 min'), findsOneWidget);
    expect(find.text('Unlocked'), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    expect(find.text('1 of ${Achievements.all.length} unlocked'), findsOneWidget);
  });

  testWidgets('an achievement badge opens a details dialog', (tester) async {
    final service = ProgressService(store: _FakeStore());
    await service.completeLesson('am');

    await tester.pumpWidget(_app(ProgressScreen(progressService: service)));
    await tester.pump();

    expect(find.byType(AchievementBadge), findsNWidgets(8));

    final firstBadge = find.byType(AchievementBadge).first;
    await tester.ensureVisible(firstBadge);
    await tester.pump();
    await tester.tap(firstBadge);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('the refresh trigger reloads the dashboard', (tester) async {
    final service = ProgressService(store: _FakeStore());
    final trigger = ValueNotifier<int>(0);

    await tester.pumpWidget(
      _app(
        ProgressScreen(progressService: service, refreshTrigger: trigger),
      ),
    );
    await tester.pump();

    expect(find.text('0 of ${Achievements.all.length} unlocked'), findsOneWidget);

    // Progress made elsewhere, then signalled via the trigger.
    await service.completeLesson('am');
    trigger.value++;
    await tester.pump();
    await tester.pump();

    expect(find.text('1 of ${Achievements.all.length} unlocked'), findsOneWidget);
  });
}

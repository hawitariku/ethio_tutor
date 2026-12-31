import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

import 'package:ethio_tutor/ai_service.dart';
import 'package:ethio_tutor/lesson_screen.dart';
import 'package:ethio_tutor/models/achievement.dart';
import 'package:ethio_tutor/services/app_services.dart';
import 'package:ethio_tutor/theme/app_colors.dart';
import 'package:ethio_tutor/widgets/achievement_badge.dart';
import 'package:ethio_tutor/widgets/animated_mic_button.dart';
import 'package:ethio_tutor/widgets/progress_ring.dart';

/// The semantic tokens used as chip foregrounds / solid fills.
const _semanticTokens = [AppColors.success, AppColors.warning, AppColors.error];

/// Wraps [child] in an app whose subtree reports `disableAnimations: true`
/// (the OS "reduce motion" setting), preserving the real surface size.
Widget _reduceMotionApp(Widget child) => MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

/// WCAG relative luminance of a single 0..1 colour channel.
double _linearChannel(double channel) => channel <= 0.03928
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

/// WCAG relative luminance of [color].
double _luminance(Color color) =>
    0.2126 * _linearChannel(color.r) +
    0.7152 * _linearChannel(color.g) +
    0.0722 * _linearChannel(color.b);

/// WCAG contrast ratio between two opaque colours (1.0–21.0).
double _contrastRatio(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the mic button is labelled and tooltipped, not icon-only',
      (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnimatedMicButton(
          onLongPressStart: () {},
          onLongPressEnd: () {},
        ),
      ),
    ));

    expect(find.bySemanticsLabel('Record'), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);

    handle.dispose();
  });

  testWidgets('the AI feedback button is labelled "Check My Phrase"',
      (tester) async {
    final services = AppServices();

    await tester.pumpWidget(MaterialApp(
      home: LessonScreen(
        languageCode: 'am',
        languageName: 'Amharic',
        aiService: AIService(apiKey: 'test'),
        progressService: services.progress,
        challengeService: services.challenge,
      ),
    ));
    await tester.pump();

    // UX-5: the button runs grammar correction, not pronunciation scoring.
    expect(find.text('Check My Phrase'), findsOneWidget);
    expect(find.text('Check My Pronunciation'), findsNothing);
  });

  group('WCAG AA contrast (A2/UX-4)', () {
    test('mastery-chip labels clear 4.5:1 on the light chip surface', () {
      for (final token in _semanticTokens) {
        final ratio = _contrastRatio(token, AppColors.chipSurfaceLight);
        expect(ratio, greaterThanOrEqualTo(4.5),
            reason: 'chip label $token on chip surface = '
                '${ratio.toStringAsFixed(2)}:1');
      }
    });

    test('a white label on the solid tokens clears 4.5:1', () {
      for (final token in _semanticTokens) {
        final ratio = _contrastRatio(token, Colors.white);
        expect(ratio, greaterThanOrEqualTo(4.5),
            reason: 'white label on $token = ${ratio.toStringAsFixed(2)}:1');
      }
    });
  });

  group('reduce-motion degradation (A5)', () {
    testWidgets('the mic pulse is frozen when animations are disabled',
        (tester) async {
      await tester.pumpWidget(_reduceMotionApp(AnimatedMicButton(
        isRecording: true,
        onLongPressStart: () {},
        onLongPressEnd: () {},
      )));

      // Still clearly in the recording state...
      expect(find.byIcon(Icons.mic), findsOneWidget);
      // ...but a repeating controller would make this time out, so settling
      // proves the pulse was frozen rather than left running.
      await tester.pumpAndSettle();
    });

    testWidgets(
        'the achievement shimmer is skipped when animations are disabled',
        (tester) async {
      await tester.pumpWidget(_reduceMotionApp(
        const AchievementBadge(
          achievement: Achievements.firstLesson,
          isUnlocked: true,
        ),
      ));

      expect(find.byType(Shimmer), findsNothing);
    });

    testWidgets('the achievement shimmer plays when animations are allowed',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: AchievementBadge(
            achievement: Achievements.firstLesson,
            isUnlocked: true,
          ),
        ),
      ));
      await tester.pump();

      expect(find.byType(Shimmer), findsOneWidget);
    });

    testWidgets('the progress ring jumps to its value without animating',
        (tester) async {
      await tester
          .pumpWidget(_reduceMotionApp(const ProgressRing(progress: 0.5)));

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ethio_tutor/ai_service.dart';
import 'package:ethio_tutor/models/vocabulary_word.dart';
import 'package:ethio_tutor/screens/flashcard_screen.dart';
import 'package:ethio_tutor/services/app_services.dart';
import 'package:ethio_tutor/services/vocabulary_service.dart';

/// Counts submissions without touching storage, so the test stays hermetic.
///
/// [submitReview] blocks on [gate] so the test controls exactly when the first
/// review finishes — otherwise a fast save could complete between the two taps
/// (the microtask queue drains between awaited taps) and let a second review
/// slip through.
class _CountingVocabularyService extends VocabularyService {
  int submitCount = 0;
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> submitReview(VocabularyWord word, ReviewQuality quality) async {
    submitCount++;
    await gate.future;
  }
}

VocabularyWord _word(String id) => VocabularyWord(
      id: id,
      word: id,
      translation: id.toUpperCase(),
      languageCode: 'am',
      category: VocabularyCategory.general,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a rapid double-tap on an answer submits exactly one review',
      (tester) async {
    final vocabulary = _CountingVocabularyService();
    final services = AppServices(vocabularyService: vocabulary);
    final words = [_word('a'), _word('b'), _word('c')];

    await tester.pumpWidget(MaterialApp(
      home: FlashcardScreen(
        words: words,
        ai: AIService(apiKey: 'test'),
        services: services,
      ),
    ));

    // Reveal the answer buttons.
    await tester.tap(find.byType(Card));
    await tester.pump();

    final good = find.widgetWithText(ElevatedButton, 'Good');
    expect(good, findsOneWidget);

    // Two taps dispatched before the first review finishes saving. The first
    // submission is blocked on the gate, so it is provably still in flight when
    // the second tap lands.
    await tester.tap(good);
    await tester.tap(good);
    await tester.pump();

    expect(vocabulary.submitCount, 1);

    // Let the in-flight review finish; the guard must not have queued a second.
    vocabulary.gate.complete();
    await tester.pumpAndSettle();

    expect(vocabulary.submitCount, 1);
  });

  testWidgets('every review control exposes a text label to screen readers',
      (tester) async {
    final handle = tester.ensureSemantics();
    final services =
        AppServices(vocabularyService: _CountingVocabularyService());

    await tester.pumpWidget(MaterialApp(
      home: FlashcardScreen(
        words: [_word('a'), _word('b'), _word('c')],
        ai: AIService(apiKey: 'test'),
        services: services,
      ),
    ));

    await tester.tap(find.byType(Card));
    await tester.pump();

    // The emoji is excluded from semantics, so each button announces its label.
    for (final label in ['Again', 'Hard', 'Good', 'Perfect']) {
      expect(find.bySemanticsLabel(label), findsOneWidget,
          reason: 'the "$label" button should be individually labelled');
    }

    handle.dispose();
  });

  testWidgets('Skip advances to the next card without submitting a review',
      (tester) async {
    final vocabulary = _CountingVocabularyService();
    final services = AppServices(vocabularyService: vocabulary);

    await tester.pumpWidget(MaterialApp(
      home: FlashcardScreen(
        words: [_word('a'), _word('b'), _word('c')],
        ai: AIService(apiKey: 'test'),
        services: services,
      ),
    ));

    expect(find.text('Flashcards (1/3)'), findsOneWidget);

    await tester.tap(find.byType(Card)); // reveal the answer controls
    await tester.pump();

    await tester.tap(find.widgetWithText(TextButton, 'Skip'));
    await tester.pump();

    expect(find.text('Flashcards (2/3)'), findsOneWidget);
    expect(vocabulary.submitCount, 0);
  });

  testWidgets('the flashcard faces do not clip at 200% system text scale (A4)',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    final services =
        AppServices(vocabularyService: _CountingVocabularyService());

    await tester.pumpWidget(MaterialApp(
      home: FlashcardScreen(
        // A deliberately long word stresses the scale-down treatment.
        words: [_word('antidisestablishmentarianism'), _word('b')],
        ai: AIService(apiKey: 'test'),
        services: services,
      ),
    ));
    await tester.pump();

    // The word face renders without a RenderFlex overflow at double scale.
    expect(tester.takeException(), isNull);

    // The revealed translation face is equally safe.
    await tester.tap(find.byType(Card));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

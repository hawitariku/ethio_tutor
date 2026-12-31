import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ethio_tutor/ai_service.dart';
import 'package:ethio_tutor/lesson_screen.dart';
import 'package:ethio_tutor/providers/app_providers.dart';
import 'package:ethio_tutor/screens/home_screen.dart';
import 'package:ethio_tutor/services/app_services.dart';
import 'package:ethio_tutor/services/key_value_store.dart';

/// In-memory [KeyValueStore] so the whole service graph stays hermetic.
class _MemoryStore implements KeyValueStore {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The mic recorder talks to a native method channel that does not exist in a
  // widget test; answer `dispose` (called from the tab's teardown) with null so
  // it does not surface as a MissingPluginException.
  const recordChannel = MethodChannel('com.llfbandit.record/messages');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recordChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recordChannel, null);
  });

  Future<void> pumpHome(WidgetTester tester, {AppServices? services}) async {
    final appServices = services ?? AppServices(store: _MemoryStore());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appServicesProvider.overrideWithValue(appServices)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              // Reduced motion keeps the progress ring and achievement shimmer
              // from ticking forever.
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: HomeScreen(
                ai: AIService(apiKey: ''),
                themeNotifier: ValueNotifier<ThemeMode>(ThemeMode.system),
                services: appServices,
              ),
            ),
          ),
        ),
      ),
    );
    // Let each tab's async load settle without waiting on the loading spinner.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder navItem(String label) => find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text(label),
      );

  /// An `IndexedStack` only exposes the selected tab to finders, so a tab's
  /// content is a reliable proxy for which tab is visible.
  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(navItem(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('renders the practice tab with the bottom navigation',
      (tester) async {
    await pumpHome(tester);

    expect(find.text('Ethio Tutor'), findsOneWidget);
    expect(find.text('Structured Lessons'), findsOneWidget);
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .value,
      'am',
    );
    for (final label in ['Practice', 'Vocabulary', 'Progress', 'Settings']) {
      expect(navItem(label), findsOneWidget);
    }
  });

  testWidgets('the bottom navigation swaps the visible tab', (tester) async {
    await pumpHome(tester);

    // Practice is selected first.
    expect(find.text('Structured Lessons'), findsOneWidget);

    await openTab(tester, 'Vocabulary');
    expect(find.text('Search words...'), findsOneWidget);
    expect(find.text('Structured Lessons'), findsNothing);

    await openTab(tester, 'Progress');
    expect(find.text('Your Progress'), findsOneWidget);
    expect(find.text('Search words...'), findsNothing);

    await openTab(tester, 'Settings');
    expect(find.text('Voice Feedback'), findsOneWidget);
    expect(find.text('Your Progress'), findsNothing);
  });

  testWidgets('the language selector drives the shared state (ST-1)',
      (tester) async {
    await pumpHome(tester);

    // The Vocabulary tab starts on Amharic.
    await openTab(tester, 'Vocabulary');
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Amharic'))
          .selected,
      isTrue,
    );

    // Change the language from the Practice tab's dropdown.
    await openTab(tester, 'Practice');
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Oromo (Afaan Oromo)').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .value,
      'om',
    );

    // The still-mounted Vocabulary tab reflects the same selection (ST-1).
    await openTab(tester, 'Vocabulary');
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Oromo'))
          .selected,
      isTrue,
    );
  });

  testWidgets('the Structured Lessons button opens the lesson screen',
      (tester) async {
    await pumpHome(tester);

    await tester.tap(find.text('Structured Lessons'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(LessonScreen), findsOneWidget);
  });
}

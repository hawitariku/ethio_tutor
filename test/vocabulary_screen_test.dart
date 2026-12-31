import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/ai_service.dart';
import 'package:ethio_tutor/providers/app_providers.dart';
import 'package:ethio_tutor/screens/vocabulary_screen.dart';
import 'package:ethio_tutor/services/app_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Drop the bundle's cross-test string cache, whose futures are bound to the
    // previous test's fake-async zone and would never complete here.
    rootBundle.clear();
  });

  /// Mount the screen with a container the test can read providers from.
  Future<ProviderContainer> pumpScreen(WidgetTester tester) async {
    final services = AppServices();
    final container = ProviderContainer(
      overrides: [appServicesProvider.overrideWithValue(services)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: VocabularyScreen(
            ai: AIService(apiKey: 'test'),
            services: services,
          ),
        ),
      ),
    );
    return container;
  }

  testWidgets('typing filters the loaded list without flashing a spinner',
      (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();

    final fullCount = tester.widgetList(find.byType(ListTile)).length;
    expect(fullCount, greaterThan(0));

    // A keystroke must not start a reload, so no spinner appears.
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Once the debounce elapses the list narrows against the in-memory copy.
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        tester.widgetList(find.byType(ListTile)).length, lessThan(fullCount));
  });

  testWidgets('the language chips drive the shared language provider (ST-1)',
      (tester) async {
    final container = await pumpScreen(tester);
    await tester.pumpAndSettle();

    expect(container.read(selectedLanguageProvider), 'am');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Oromo'));
    await tester.pumpAndSettle();

    // The chip updated the one provider both tabs share.
    expect(container.read(selectedLanguageProvider), 'om');
    final oromo = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Oromo'),
    );
    expect(oromo.selected, isTrue);
  });
}

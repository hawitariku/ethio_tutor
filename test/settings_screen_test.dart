import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ethio_tutor/settings_screen.dart';
import 'package:ethio_tutor/screens/api_key_setup_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    ValueNotifier<ThemeMode>? notifier,
  }) async {
    // Use a tall surface so every settings card is laid out on-screen; the
    // default 800x600 viewport lazily omits the lower cards from the ListView.
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(themeNotifier: notifier)),
    );
    // Let the async settings load settle.
    await tester.pump();
  }

  testWidgets('renders every settings section', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Voice Feedback'), findsOneWidget);
    expect(find.text('Speech Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('AI Integration'), findsOneWidget);
    expect(find.text('Learning Options'), findsOneWidget);
  });

  testWidgets('toggling voice response persists the choice', (tester) async {
    await pumpSettings(tester);

    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    await tester.pump();

    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse);
    expect((await SharedPreferences.getInstance()).getBool('voiceFeedback'),
        isFalse);
  });

  testWidgets('moving the speed slider persists the value', (tester) async {
    await pumpSettings(tester);

    await tester.drag(find.byType(Slider), const Offset(200, 0));
    await tester.pump();
    await tester.pump();

    expect(
      (await SharedPreferences.getInstance()).getDouble('speechSpeed'),
      isNotNull,
    );
  });

  testWidgets('changing the theme persists it and updates the notifier',
      (tester) async {
    final notifier = ValueNotifier<ThemeMode>(ThemeMode.system);
    await pumpSettings(tester, notifier: notifier);

    await tester.tap(find.byType(DropdownButton<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DARK').last);
    await tester.pumpAndSettle();

    expect(notifier.value, ThemeMode.dark);
    expect((await SharedPreferences.getInstance()).getInt('themeMode'),
        ThemeMode.dark.index);
  });

  testWidgets('stored settings seed the controls on load', (tester) async {
    SharedPreferences.setMockInitialValues({
      'voiceFeedback': false,
      'themeMode': ThemeMode.light.index,
    });
    final notifier = ValueNotifier<ThemeMode>(ThemeMode.system);

    await pumpSettings(tester, notifier: notifier);

    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse);
    expect(notifier.value, ThemeMode.light);
  });

  testWidgets('a corrupt stored theme index falls back to system',
      (tester) async {
    SharedPreferences.setMockInitialValues({'themeMode': 99});

    await pumpSettings(tester);

    expect(
      tester
          .widget<DropdownButton<ThemeMode>>(find.byType(DropdownButton<ThemeMode>))
          .value,
      ThemeMode.system,
    );
  });

  testWidgets('the API key row opens the setup screen', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Addis AI API Key'));
    await tester.pumpAndSettle();

    expect(find.byType(ApiKeySetupScreen), findsOneWidget);
  });
}

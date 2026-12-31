import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ethio_tutor/ai_service.dart';
import 'package:ethio_tutor/screens/api_key_setup_screen.dart';
import 'package:ethio_tutor/screens/splash_screen.dart';
import 'package:ethio_tutor/services/app_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'the splash honours a minimum display time and readiness gate '
      'instead of a fixed 3 s wait (U4)', (tester) async {
    const floor = Duration(milliseconds: 300);

    await tester.pumpWidget(MaterialApp(
      home: SplashScreen(
        // An empty env key means the readiness gate asks the user to set one up.
        ai: AIService(apiKey: ''),
        themeNotifier: ValueNotifier<ThemeMode>(ThemeMode.system),
        services: AppServices(),
        minDisplayTime: floor,
      ),
    ));

    // Let the readiness check resolve, but stay inside the minimum display
    // floor: the splash must still be showing and nothing pushed yet.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(ApiKeySetupScreen), findsNothing);

    // Past the floor both futures are complete, so navigation happens — well
    // before the old fixed 3 s would have elapsed.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 400)); // route transition
    expect(find.byType(ApiKeySetupScreen), findsOneWidget);
  });
}

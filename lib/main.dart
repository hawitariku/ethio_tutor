import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_service.dart';
import 'providers/app_providers.dart';
import 'services/api_key_service.dart';
import 'services/app_services.dart';
import 'utils/temp_file_cleanup.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

/// Compile-time configuration injected with `--dart-define` at build time.
///
/// Secrets are never bundled in the app assets (see docs/SETUP_GUIDE.md):
///   flutter run --dart-define=ADDIS_AI_API_KEY=xxx --dart-define=BASE_URL=...
const String _envApiKey = String.fromEnvironment('ADDIS_AI_API_KEY');
const String _envBaseUrl = String.fromEnvironment(
  'BASE_URL',
  defaultValue: 'https://api.addisassistant.com/api/v1',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clean old temp files at startup to reduce disk usage. Failure is non-fatal.
  try {
    final temp = await getTemporaryDirectory();
    await cleanOldTempFiles(temp);
  } catch (_) {}

  // Initialize the AI service from the compile-time values above. Both the API
  // key and the Base URL can be overridden at runtime by the values the user
  // saves in the API key setup screen.
  final ai = AIService(
    apiKey: _envApiKey,
    baseUrl: _envBaseUrl,
    apiKeyProvider: ApiKeyService.getApiKey,
    baseUrlProvider: ApiKeyService.getBaseUrl,
  );

  // Build the local service graph once, so every screen shares the same
  // vocabulary/progress/challenge instances for the whole session.
  final services = AppServices();

  runApp(
    ProviderScope(
      // Publish the session service graph to every provider that needs it
      // (ST-1), without changing how existing screens receive their services.
      overrides: [appServicesProvider.overrideWithValue(services)],
      child: EthioTutorApp(ai: ai, services: services),
    ),
  );
}

class EthioTutorApp extends StatefulWidget {
  final AIService ai;
  final AppServices services;

  const EthioTutorApp({super.key, required this.ai, required this.services});

  @override
  State<EthioTutorApp> createState() => _EthioTutorAppState();
}

class _EthioTutorAppState extends State<EthioTutorApp> {
  final ValueNotifier<ThemeMode> _themeNotifier =
      ValueNotifier(ThemeMode.system);

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final storedIndex = prefs.getInt('themeMode') ?? ThemeMode.system.index;
    // Clamp the stored index so corrupt data can never throw a RangeError.
    final themeIndex =
        (storedIndex >= 0 && storedIndex < ThemeMode.values.length)
            ? storedIndex
            : ThemeMode.system.index;
    _themeNotifier.value = ThemeMode.values[themeIndex];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          title: 'Ethio Tutor',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme(),
          darkTheme: AppTheme.darkTheme(),
          themeMode: themeMode,
          home: SplashScreen(
            ai: widget.ai,
            themeNotifier: _themeNotifier,
            services: widget.services,
          ),
        );
      },
    );
  }
}

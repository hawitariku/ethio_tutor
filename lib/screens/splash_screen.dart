import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_fonts.dart';
import 'home_screen.dart';
import 'api_key_setup_screen.dart';
import '../ai_service.dart';
import '../services/api_key_service.dart';
import '../services/app_services.dart';

class SplashScreen extends StatefulWidget {
  final AIService ai;
  final ValueNotifier<ThemeMode> themeNotifier;
  final AppServices services;

  /// Minimum time the splash stays visible. A short floor keeps the brand
  /// moment from flashing past while the app navigates the instant it is ready
  /// (U4) — replacing the old fixed 3 s wait.
  final Duration minDisplayTime;

  const SplashScreen({
    super.key,
    required this.ai,
    required this.themeNotifier,
    required this.services,
    this.minDisplayTime = const Duration(milliseconds: 900),
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();

    _navigateNext();
  }

  Future<void> _navigateNext() async {
    // Run the readiness check and the minimum-display timer concurrently, then
    // continue as soon as *both* finish (U4). A ready app no longer waits out a
    // fixed 3 s, while a slow readiness check is never cut short.
    final ready = _needsApiKeySetup();
    await Future.wait<void>([
      ready.then((_) {}),
      Future<void>.delayed(widget.minDisplayTime),
    ]);
    if (!mounted) return;

    if (await ready) {
      if (!mounted) return;
      // Show onboarding (non-blocking for offline features — the user can skip).
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const ApiKeySetupScreen(isOnboarding: true),
        ),
      );
      if (!mounted) return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => HomeScreen(
          ai: widget.ai,
          themeNotifier: widget.themeNotifier,
          services: widget.services,
        ),
      ),
    );
  }

  /// Show the API key onboarding only when the user has neither stored a key
  /// nor a usable key bundled in the environment.
  Future<bool> _needsApiKeySetup() async {
    if (await ApiKeyService.hasApiKey()) return false;
    final envKey = widget.ai.apiKey.trim();
    if (envKey.isEmpty || envKey == 'your_api_key_here') return true;
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: FadeTransition(
          opacity: _animation,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.translate,
                  size: 60,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Ethio Tutor',
                style: AppFonts.poppinsStyle(
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Learn Amharic & Oromo',
                style: AppFonts.poppinsStyle(
                  TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 16,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 48),
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

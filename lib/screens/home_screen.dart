import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import '../ai_service.dart';
import '../providers/app_providers.dart';
import '../theme/app_fonts.dart';
import '../settings_screen.dart';
import '../lesson_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/animated_mic_button.dart';
import '../services/app_services.dart';
import '../models/achievement.dart';
import '../theme/app_colors.dart';
import 'vocabulary_screen.dart';
import 'progress_screen.dart';
import '../widgets/daily_challenge_widget.dart';
import '../services/challenge_service.dart';
import '../models/daily_challenge.dart';
import '../utils/error_messages.dart';
import '../utils/app_logger.dart';

/// Main home screen with bottom navigation
class HomeScreen extends StatefulWidget {
  final AIService ai;
  final ValueNotifier<ThemeMode> themeNotifier;
  final AppServices services;

  const HomeScreen({
    super.key,
    required this.ai,
    required this.themeNotifier,
    required this.services,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  late final List<Widget> _screens;
  final ValueNotifier<int> _progressRefresh = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _screens = [
      PracticeTab(ai: widget.ai, services: widget.services),
      VocabularyScreen(ai: widget.ai, services: widget.services),
      ProgressScreen(
        progressService: widget.services.progress,
        refreshTrigger: _progressRefresh,
      ),
      SettingsScreen(themeNotifier: widget.themeNotifier),
    ];
  }

  @override
  void dispose() {
    _progressRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
          if (index == 2) {
            // Reload the Progress tab each time it is opened.
            _progressRefresh.value++;
          }
        },
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.mic),
            label: 'Practice',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.book),
            label: 'Vocabulary',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.trending_up),
            label: 'Progress',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

/// Practice tab (original chat screen functionality)
class PracticeTab extends ConsumerStatefulWidget {
  final AIService ai;
  final AppServices services;

  const PracticeTab({
    super.key,
    required this.ai,
    required this.services,
  });

  @override
  ConsumerState<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends ConsumerState<PracticeTab> {
  final AudioRecorder recorder = AudioRecorder();
  final AudioPlayer player = AudioPlayer();
  late final ChallengeService _challengeService = widget.services.challenge;

  String chatLog =
      "Welcome! Press and hold the mic to speak in Amharic or Oromo. The AI tutor will respond with corrections and feedback.";
  double _speechSpeed = 1.0;
  bool _voiceFeedbackEnabled = true;
  bool _isRecording = false;
  DateTime? _sessionStartTime;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _speechSpeed = prefs.getDouble('speechSpeed') ?? 1.0;
      _voiceFeedbackEnabled = prefs.getBool('voiceFeedback') ?? true;
    });
  }

  void _startListening() async {
    try {
      var status = await Permission.microphone.status;
      if (!status.isGranted) {
        status = await Permission.microphone.request();
      }

      if (!mounted) return;

      if (status.isGranted) {
        final dir = await getTemporaryDirectory();
        final path =
            '${dir.path}/user_input_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await recorder.start(const RecordConfig(), path: path);
        if (!mounted) return;
        setState(() {
          _isRecording = true;
          chatLog = 'Recording...';
          _sessionStartTime = DateTime.now();
        });
      } else {
        setState(() {
          chatLog = 'Microphone permission not granted.';
        });
        _showPermissionDialog();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        chatLog = "Error starting recording: $e";
      });
    }
  }

  void _showPermissionDialog() async {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Microphone permission required'),
        content: const Text(
            'This app needs access to the microphone to record your voice. Please enable the permission in app settings.'),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  void _stopListening() async {
    // Snapshot the shared language so the whole turn uses one language even if
    // the selector changes mid-request.
    final currentLang = ref.read(selectedLanguageProvider);
    try {
      final path = await recorder.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
      });

      if (path == null || path.isEmpty) {
        setState(() => chatLog = "No audio recorded. Please try again.");
        return;
      }

      setState(() => chatLog = "Processing your speech...");

      String transcribedText;
      try {
        transcribedText = await widget.ai.speechToText(path, currentLang);
      } catch (e) {
        if (!mounted) return;
        setState(() => chatLog = "Error transcribing audio. Please try again.");
        return;
      }

      if (!mounted) return;
      setState(() =>
          chatLog = "You said: $transcribedText\n\nGetting AI response...");

      String responseText = "";
      int retries = 0;
      while (retries < 3) {
        try {
          responseText = await widget.ai.getAIResponse(
              "I'm learning ${currentLang == 'am' ? 'Amharic' : 'Oromo'}. I said: '$transcribedText'. "
              "Please correct my pronunciation or grammar if needed, and provide helpful feedback.",
              currentLang);
          break;
        } catch (e) {
          retries++;
          if (retries >= 3) {
            if (!mounted) return;
            setState(() => chatLog =
                "Unable to get AI response after multiple attempts. Please check your connection.");
            return;
          }
          await Future.delayed(Duration(seconds: retries));
        }
      }

      if (!mounted) return;
      setState(() => chatLog = "AI: $responseText");

      // Update challenge progress
      await _challengeService.updateProgress(ChallengeType.conversation, 1);

      // Track practice session
      if (_sessionStartTime != null) {
        final duration = DateTime.now().difference(_sessionStartTime!);
        await widget.services.progress
            .addPracticeTime(duration.inMinutes > 0 ? duration.inMinutes : 1);
        final unlocked =
            await widget.services.progress.completeLesson(currentLang);
        if (!mounted) return;
        _showUnlockedAchievements(unlocked);
      }

      // Play AI Voice response
      if (_voiceFeedbackEnabled) {
        try {
          var audioFile =
              await widget.ai.textToSpeech(responseText, currentLang);
          await player.setFilePath(audioFile.path);
          await player.setSpeed(_speechSpeed);
          await player.play();
        } catch (e) {
          AppLogger.error('Audio playback error', e);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        chatLog = friendlyErrorMessage(e);
      });
    }
  }

  void _showUnlockedAchievements(List<Achievement> achievements) {
    if (achievements.isEmpty) return;
    final titles = achievements.map((a) => a.title).join(', ');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('🏆 Achievement unlocked: $titles'),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentLang = ref.watch(selectedLanguageProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text("Ethio Tutor", style: AppFonts.ethiopicStyle()),
      ),
      body: Column(
        children: [
          const DailyChallengeWidget(),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // Language selector
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButton<String>(
                    value: currentLang,
                    underline: const SizedBox(),
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(
                        value: "am",
                        child: Text("Amharic (አማርኛ)",
                            style: AppFonts.ethiopicStyle()),
                      ),
                      DropdownMenuItem(
                        value: "om",
                        child: Text("Oromo (Afaan Oromo)",
                            style: AppFonts.ethiopicStyle()),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        ref.read(selectedLanguageProvider.notifier).select(val);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Lessons button
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => LessonScreen(
                          languageCode: currentLang,
                          languageName:
                              currentLang == "am" ? "Amharic" : "Oromo",
                          aiService: widget.ai,
                          progressService: widget.services.progress,
                          challengeService: widget.services.challenge,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.school),
                  label: const Text("Structured Lessons"),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
            ),
          ),

          // Chat log display
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Center(
                child: SingleChildScrollView(
                  child: Text(
                    chatLog,
                    style:
                        AppFonts.ethiopicStyle(const TextStyle(fontSize: 18)),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),

          // Animated mic button
          Padding(
            padding: const EdgeInsets.only(bottom: 50.0),
            child: AnimatedMicButton(
              onLongPressStart: _startListening,
              onLongPressEnd: _stopListening,
              isRecording: _isRecording,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    recorder.dispose();
    player.dispose();
    super.dispose();
  }
}

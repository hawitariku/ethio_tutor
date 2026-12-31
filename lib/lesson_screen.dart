import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/challenge_service.dart';
import 'models/daily_challenge.dart';
import 'services/browser_tts_service.dart';
import 'services/progress_service.dart';
import 'models/achievement.dart';
import 'utils/error_messages.dart';

class LessonScreen extends StatefulWidget {
  final String languageCode;
  final String languageName;
  final AIService aiService;
  final ProgressService progressService;
  final ChallengeService challengeService;

  const LessonScreen({
    super.key,
    required this.languageCode,
    required this.languageName,
    required this.aiService,
    required this.progressService,
    required this.challengeService,
  });

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  final AudioPlayer _player = AudioPlayer();
  final BrowserTTSService _tts = BrowserTTSService();
  bool _isLoading = false;
  String _lessonContent = '';
  String _userResponse = '';
  double _speechSpeed = 1.0;
  bool _voiceFeedbackEnabled = true;
  DateTime? _sessionStartTime;
  late final ChallengeService _challengeService = widget.challengeService;

  final List<Map<String, String>> _basicPhrases = [
    {'amharic': 'ሰላም', 'oromo': 'Akkam', 'translation': 'Hello'},
    {'amharic': 'አመሰግናለሁ', 'oromo': 'Galatoomi', 'translation': 'Thank you'},
    {
      'amharic': 'እንደምን አለህ?',
      'oromo': 'Akkam jirta?',
      'translation': 'How are you?'
    },
    {
      'amharic': 'ምንም አይደለም',
      'oromo': 'Homaa miti',
      'translation': 'You\'re welcome'
    },
    {
      'amharic': 'እንኳን ደህና መጡ',
      'oromo': 'Baga nagaan dhuftan',
      'translation': 'Welcome'
    },
  ];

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

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _playTextToSpeech(String text) async {
    if (!_voiceFeedbackEnabled) return;

    try {
      // Prefer the browser's built-in synthesizer on web (works without API key).
      if (_tts.isAvailable()) {
        await _tts.speak(
          text,
          languageCode: widget.languageCode,
          rate: _speechSpeed,
        );
        return;
      }

      // Fallback for mobile/desktop: use the Addis AI text-to-speech API.
      final audioFile =
          await widget.aiService.textToSpeech(text, widget.languageCode);
      await _player.setFilePath(audioFile.path);
      await _player.setSpeed(_speechSpeed);
      await _player.play();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _getPracticePrompt() async {
    setState(() {
      _isLoading = true;
      _lessonContent = '';
    });

    // Mark the start of a practice session the first time a prompt is fetched.
    _sessionStartTime ??= DateTime.now();

    try {
      final prompt =
          "Give me a simple ${widget.languageName} phrase to practice, "
          "along with its English translation. Respond in this format: "
          "Phrase: [phrase], Translation: [english translation], "
          "Pronunciation: [pronunciation guide]";

      final response =
          await widget.aiService.getAIResponse(prompt, widget.languageCode);
      if (!mounted) return;
      setState(() {
        _lessonContent = response;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyErrorMessage(e))),
      );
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
    return Scaffold(
      appBar: AppBar(
        title: Text('Learn ${widget.languageName}',
            style: const TextStyle(fontFamily: 'NotoSansEthiopic')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Basic Phrases',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    ..._basicPhrases.map((phrase) {
                      final textToShow = widget.languageCode == 'am'
                          ? phrase['amharic']!
                          : phrase['oromo']!;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    textToShow,
                                    style: const TextStyle(
                                      fontFamily: 'NotoSansEthiopic',
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    phrase['translation']!,
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.volume_up),
                              tooltip: 'Listen to "$textToShow"',
                              onPressed: () => _playTextToSpeech(textToShow),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Practice Session',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    if (_isLoading)
                      const Center(child: CircularProgressIndicator())
                    else ...[
                      if (_lessonContent.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16.0),
                          child: Text(_lessonContent),
                        )
                      else
                        const Text(
                            'Click the button below to start practicing.'),
                      ElevatedButton(
                        onPressed: _getPracticePrompt,
                        child: const Text('Get Practice Phrase'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        decoration: InputDecoration(
                          labelText: 'Your response in ${widget.languageName}',
                          border: OutlineInputBorder(),
                        ),
                        maxLines: 3,
                        onChanged: (value) {
                          setState(() {
                            _userResponse = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _userResponse.isEmpty
                            ? null
                            : () async {
                                setState(() {
                                  _isLoading = true;
                                });

                                try {
                                  final response =
                                      await widget.aiService.getAIResponse(
                                    "Correct my phrase: $_userResponse",
                                    widget.languageCode,
                                  );

                                  // Update challenge progress
                                  await _challengeService.updateProgress(
                                      ChallengeType.practice, 1);
                                  await _challengeService.updateProgress(
                                      ChallengeType.conversation, 1);

                                  // Record the practice session so lessons, streak and
                                  // practice time are tracked for the lesson screen too.
                                  final durationMinutes =
                                      _sessionStartTime == null
                                          ? 1
                                          : DateTime.now()
                                              .difference(_sessionStartTime!)
                                              .inMinutes;
                                  await widget.progressService.addPracticeTime(
                                      durationMinutes > 0
                                          ? durationMinutes
                                          : 1);
                                  final unlocked = await widget.progressService
                                      .completeLesson(widget.languageCode);
                                  _sessionStartTime = DateTime.now();

                                  if (!mounted) return;
                                  setState(() {
                                    _lessonContent = response;
                                    _isLoading = false;
                                  });
                                  _showUnlockedAchievements(unlocked);
                                } catch (e) {
                                  if (!mounted) return;
                                  setState(() {
                                    _isLoading = false;
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(friendlyErrorMessage(e))),
                                  );
                                }
                              },
                        child: const Text('Check My Phrase'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

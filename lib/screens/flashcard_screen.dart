import 'package:flutter/material.dart';
import 'package:confetti/confetti.dart';
import 'package:just_audio/just_audio.dart';
import '../ai_service.dart';
import '../services/app_services.dart';
import '../models/achievement.dart';
import '../models/vocabulary_word.dart';
import '../theme/app_colors.dart';
import '../services/challenge_service.dart';
import '../models/daily_challenge.dart';
import '../services/browser_tts_service.dart';

/// Flashcard practice screen with swipe gestures
class FlashcardScreen extends StatefulWidget {
  final List<VocabularyWord> words;
  final AIService ai;
  final AppServices services;

  const FlashcardScreen({
    super.key,
    required this.words,
    required this.ai,
    required this.services,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  int _currentIndex = 0;
  bool _showTranslation = false;
  late ConfettiController _confettiController;
  int _correctCount = 0;

  /// Guards against a rapid double-tap submitting the same card twice.
  bool _isSubmitting = false;
  late final ChallengeService _challengeService = widget.services.challenge;
  final BrowserTTSService _tts = BrowserTTSService();
  final AudioPlayer _player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _confettiController =
        ConfettiController(duration: const Duration(seconds: 2));
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _player.dispose();
    super.dispose();
  }

  void _nextCard(ReviewQuality quality) async {
    // Ignore repeat taps while the previous review is still being saved.
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      // Submit review
      await widget.services.vocabulary
          .submitReview(widget.words[_currentIndex], quality);

      // Update challenge progress
      await _challengeService.updateProgress(ChallengeType.flashcards, 1);
      await _challengeService.updateProgress(ChallengeType.vocabulary, 1);

      if (quality == ReviewQuality.good || quality == ReviewQuality.perfect) {
        _correctCount++;
      }

      if (_currentIndex < widget.words.length - 1) {
        if (!mounted) return;
        setState(() {
          _currentIndex++;
          _showTranslation = false;
        });
      } else {
        // Session complete — persist accuracy so progress/achievements update.
        final accuracy =
            (_correctCount / widget.words.length * 100).round().toDouble();
        final unlocked =
            await widget.services.progress.updateAccuracy(accuracy);
        if (!mounted) return;
        _showUnlockedAchievements(unlocked);
        // Skip the confetti burst when the OS asks for reduced motion (A5).
        if (!MediaQuery.of(context).disableAnimations) {
          _confettiController.play();
        }
        _showCompletionDialog();
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Advance to the next card without grading the current one. A skip leaves
  /// the word's SRS state untouched (it will resurface as due), and is a no-op
  /// on the final card where there is nothing to skip past.
  void _skipCard() {
    if (_isSubmitting || _currentIndex >= widget.words.length - 1) return;
    setState(() {
      _currentIndex++;
      _showTranslation = false;
    });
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

  /// Speak a word using the browser synthesizer on web, falling back to the
  /// Addis AI TTS API on platforms without the Web Speech API (mobile).
  Future<void> _speakWord(VocabularyWord word) async {
    if (_tts.isAvailable()) {
      await _tts.speak(word.word, languageCode: word.languageCode);
      return;
    }
    try {
      final audioFile =
          await widget.ai.textToSpeech(word.word, word.languageCode);
      await _player.setFilePath(audioFile.path);
      await _player.play();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Audio unavailable: $e'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _showCompletionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final accuracy = (_correctCount / widget.words.length * 100).round();
        return AlertDialog(
          title: const Text('🎉 Session Complete!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'You reviewed ${widget.words.length} words',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              CircularProgressIndicator(
                value: accuracy / 100,
                strokeWidth: 8,
                backgroundColor: Colors.grey[300],
                valueColor: const AlwaysStoppedAnimation(AppColors.success),
              ),
              const SizedBox(height: 16),
              Text(
                '$accuracy% Accuracy',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                Navigator.pop(context); // Return to vocabulary screen
              },
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.words[_currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Flashcards (${_currentIndex + 1}/${widget.words.length})',
          style: const TextStyle(fontFamily: 'NotoSansEthiopic'),
        ),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Progress indicator
              LinearProgressIndicator(
                value: (_currentIndex + 1) / widget.words.length,
                backgroundColor: Colors.grey[300],
                valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                minHeight: 6,
              ),

              const SizedBox(height: 32),

              // Flashcard
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _showTranslation = !_showTranslation);
                    },
                    child: Card(
                      margin: const EdgeInsets.all(24),
                      elevation: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: _showTranslation
                                  ? Column(
                                      key: const ValueKey('translation'),
                                      children: [
                                        // scaleDown keeps the word legible instead
                                        // of clipping once the system text scale is
                                        // raised (A4, verified at 200 %).
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            word.translation,
                                            style: const TextStyle(
                                              fontSize: 32,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                        if (word.pronunciation != null) ...[
                                          const SizedBox(height: 16),
                                          Text(
                                            word.pronunciation!,
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontStyle: FontStyle.italic,
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                        if (word.exampleSentence != null) ...[
                                          const SizedBox(height: 24),
                                          Text(
                                            word.exampleSentence!,
                                            style: TextStyle(
                                              fontFamily: 'NotoSansEthiopic',
                                              fontSize: 16,
                                              color: Colors.grey[700],
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ],
                                    )
                                  : FittedBox(
                                      key: const ValueKey('word'),
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        word.word,
                                        style: const TextStyle(
                                          fontFamily: 'NotoSansEthiopic',
                                          fontSize: 48,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 24),

                            // TTS Button
                            IconButton(
                              icon: const Icon(Icons.volume_up, size: 32),
                              color: AppColors.primary,
                              tooltip: 'Hear this word',
                              onPressed: () => _speakWord(word),
                            ),

                            const SizedBox(height: 16),
                            Text(
                              _showTranslation
                                  ? 'Tap to see word'
                                  : 'Tap to see translation',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Answer buttons
              if (_showTranslation)
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      const Text(
                        'How well did you know this word?',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildAnswerButton(
                            '❌',
                            'Again',
                            AppColors.error,
                            _isSubmitting
                                ? null
                                : () => _nextCard(ReviewQuality.again),
                          ),
                          _buildAnswerButton(
                            '😐',
                            'Hard',
                            Colors.orange,
                            _isSubmitting
                                ? null
                                : () => _nextCard(ReviewQuality.hard),
                          ),
                          _buildAnswerButton(
                            '✅',
                            'Good',
                            AppColors.success,
                            _isSubmitting
                                ? null
                                : () => _nextCard(ReviewQuality.good),
                          ),
                          _buildAnswerButton(
                            '⭐',
                            'Perfect',
                            AppColors.accent,
                            _isSubmitting
                                ? null
                                : () => _nextCard(ReviewQuality.perfect),
                          ),
                        ],
                      ),
                      // Skipping is only meaningful while cards remain.
                      if (_currentIndex < widget.words.length - 1) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _isSubmitting ? null : _skipCard,
                          icon: const Icon(Icons.skip_next),
                          label: const Text('Skip'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),

          // Confetti overlay
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirectionality: BlastDirectionality.explosive,
              particleDrag: 0.05,
              emissionFrequency: 0.05,
              numberOfParticles: 50,
              gravity: 0.1,
              colors: const [
                AppColors.ethiopianGreen,
                AppColors.ethiopianYellow,
                AppColors.ethiopianRed,
                AppColors.accent,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerButton(
      String emoji, String label, Color color, VoidCallback? onPressed) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Column(
            children: [
              // The emoji is decorative; the text label below is the
              // accessible name, so screen readers announce "Again", etc.
              ExcludeSemantics(
                child: Text(emoji, style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

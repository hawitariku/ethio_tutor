import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../ai_service.dart';
import '../providers/app_providers.dart';
import '../services/app_services.dart';
import '../services/vocabulary_service.dart';
import '../models/vocabulary_word.dart';
import '../theme/app_colors.dart';
import '../theme/app_fonts.dart';
import 'flashcard_screen.dart';

/// Vocabulary browser screen
class VocabularyScreen extends ConsumerStatefulWidget {
  final AIService ai;
  final AppServices services;

  const VocabularyScreen({
    super.key,
    required this.ai,
    required this.services,
  });

  @override
  ConsumerState<VocabularyScreen> createState() => _VocabularyScreenState();
}

class _VocabularyScreenState extends ConsumerState<VocabularyScreen> {
  /// Keystrokes inside this window are coalesced into one filter pass.
  static const Duration _searchDebounce = Duration(milliseconds: 250);

  late final VocabularyService _vocabularyService = widget.services.vocabulary;
  VocabularyCategory? _selectedCategory;

  /// Full vocabulary for the selected language. Typing filters this in memory,
  /// so no asset read or parse happens per keystroke.
  List<VocabularyWord> _allWords = [];

  /// The filtered view rendered in the list.
  List<VocabularyWord> _words = [];
  bool _isLoading = true;
  String _searchQuery = '';
  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();
    _loadVocabulary();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadVocabulary() async {
    setState(() => _isLoading = true);

    final words = await _vocabularyService
        .loadVocabulary(ref.read(selectedLanguageProvider));
    if (!mounted) return;
    setState(() {
      _allWords = words;
      _words = _filteredWords();
      _isLoading = false;
    });
  }

  /// Filter the in-memory list, preserving the previous precedence: an active
  /// query searches the whole language, otherwise the category filter applies.
  List<VocabularyWord> _filteredWords() {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      return _allWords
          .where((w) =>
              w.word.toLowerCase().contains(query) ||
              w.translation.toLowerCase().contains(query) ||
              (w.pronunciation?.toLowerCase().contains(query) ?? false))
          .toList();
    }
    final category = _selectedCategory;
    if (category != null) {
      return _allWords.where((w) => w.category == category).toList();
    }
    return _allWords;
  }

  /// Debounce typing, then re-filter locally without showing a spinner.
  void _onSearchChanged(String value) {
    _searchQuery = value;
    _searchTimer?.cancel();
    _searchTimer = Timer(_searchDebounce, () {
      if (!mounted) return;
      setState(() => _words = _filteredWords());
    });
  }

  @override
  Widget build(BuildContext context) {
    // Reload whenever the shared language changes — including changes made from
    // the Practice tab, since both tabs stay alive in the IndexedStack (ST-1).
    ref.listen<String>(selectedLanguageProvider, (previous, next) {
      if (previous != next) _loadVocabulary();
    });
    final selectedLanguage = ref.watch(selectedLanguageProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text('Vocabulary', style: AppFonts.ethiopicStyle()),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: 'Filter by category',
            onPressed: _showFilterDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search words...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: _onSearchChanged,
            ),
          ),

          // Language selector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Amharic'),
                    selected: selectedLanguage == 'am',
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(selectedLanguageProvider.notifier)
                            .select('am');
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Oromo'),
                    selected: selectedLanguage == 'om',
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(selectedLanguageProvider.notifier)
                            .select('om');
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Word list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _words.isEmpty
                    ? const Center(child: Text('No words found'))
                    : ListView.builder(
                        itemCount: _words.length,
                        padding: const EdgeInsets.all(16),
                        itemBuilder: (context, index) {
                          final word = _words[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              title: Text(
                                word.word,
                                style: AppFonts.ethiopicStyle(
                                  const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(word.translation),
                                  if (word.pronunciation != null)
                                    Text(
                                      word.pronunciation!,
                                      style: TextStyle(
                                        fontStyle: FontStyle.italic,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                ],
                              ),
                              trailing:
                                  _buildMasteryIndicator(word.masteryLevel),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startFlashcardPractice,
        icon: const Icon(Icons.play_arrow),
        label: const Text('Practice'),
      ),
    );
  }

  Widget _buildMasteryIndicator(int level) {
    // Dark text on a light chip (A2/UX-4): the semantic colour is used as the
    // label, not the fill, so every level clears WCAG AA (≥4.5:1) instead of the
    // old white-on-warning (1.1:1) / white-on-success (2.8:1) combinations.
    final color = _getMasteryColor(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.chipSurfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(
        _getMasteryLabel(level),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Color _getMasteryColor(int level) {
    if (level >= 4) return AppColors.success;
    if (level >= 2) return AppColors.warning;
    return AppColors.error;
  }

  String _getMasteryLabel(int level) {
    if (level >= 4) return 'Mastered';
    if (level >= 2) return 'Learning';
    return 'New';
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Filter by Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('All'),
                leading: Radio<VocabularyCategory?>(
                  value: null,
                  groupValue: _selectedCategory,
                  onChanged: (value) {
                    setState(() => _selectedCategory = value);
                    Navigator.pop(context);
                    _loadVocabulary();
                  },
                ),
              ),
              ...VocabularyCategory.values.map((category) {
                return ListTile(
                  title: Text(category.name.toUpperCase()),
                  leading: Radio<VocabularyCategory?>(
                    value: category,
                    groupValue: _selectedCategory,
                    onChanged: (value) {
                      setState(() => _selectedCategory = value);
                      Navigator.pop(context);
                      _loadVocabulary();
                    },
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startFlashcardPractice() async {
    final wordsToReview = await _vocabularyService
        .getWordsForReview(ref.read(selectedLanguageProvider));

    if (wordsToReview.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No words to review right now!')),
      );
      return;
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FlashcardScreen(
          words: wordsToReview,
          ai: widget.ai,
          services: widget.services,
        ),
      ),
    );
  }
}

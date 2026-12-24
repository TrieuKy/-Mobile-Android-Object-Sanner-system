import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';
import '../learn/speaking_practice_screen.dart';
import '../quiz/quiz_screen.dart';

/// FR12: Expanded vocabulary mini-games hub (Listening, Matching, Sentence Fill, Speaking).
class GamesHubScreen extends ConsumerWidget {
  final TopicModel topic;
  final List<VocabularyItem> vocabularies;

  const GamesHubScreen({
    super.key,
    required this.topic,
    required this.vocabularies,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text('Trò chơi: ${topic.nameEn}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _GameCard(
            icon: Icons.headphones_rounded,
            color: AppTheme.primary,
            title: 'Nghe đoán từ',
            subtitle:
                'Nghe phát âm tiếng Anh (TTS) và chọn nghĩa tiếng Việt đúng, chấm điểm server.',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QuizScreen(
                    topicId: topic.id,
                    topicTitle: 'Nghe đoán từ • ${topic.nameEn}',
                    questionType: 'listening_choice',
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _GameCard(
            icon: Icons.extension_rounded,
            color: AppTheme.secondary,
            title: 'Nối hình & chữ',
            subtitle:
                'Ghép nhanh cặp biểu tượng + từ tiếng Anh với nghĩa tiếng Việt tương ứng.',
            onTap: vocabularies.length < 2
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MatchingGameScreen(
                          topic: topic,
                          vocabularies: vocabularies,
                        ),
                      ),
                    );
                  },
          ),
          const SizedBox(height: 12),
          _GameCard(
            icon: Icons.edit_note_rounded,
            color: AppTheme.accent,
            title: 'Hoàn thành câu',
            subtitle:
                'Điền từ vựng lớp 6 còn thiếu vào câu ví dụ hoàn chỉnh, kèm giải thích chi tiết.',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QuizScreen(
                    topicId: topic.id,
                    topicTitle: 'Hoàn thành câu • ${topic.nameEn}',
                    questionType: 'sentence_fill',
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _GameCard(
            icon: Icons.mic_rounded,
            color: const Color(0xFF7C3AED),
            title: 'Luyện nói tiếng Anh (FR10)',
            subtitle:
                'Nghe từ mẫu và đọc to vào micro để nhận dạng đối chiếu từng từ trong chủ đề.',
            onTap: vocabularies.isEmpty
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SpeakingPracticeScreen(
                          vocabulary: vocabularies.first,
                          playlist: vocabularies.take(6).toList(),
                        ),
                      ),
                    );
                  },
          ),
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _GameCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive Matching Game (FR12): match English word + visual symbol to Vietnamese meaning.
class MatchingGameScreen extends ConsumerStatefulWidget {
  final TopicModel topic;
  final List<VocabularyItem> vocabularies;

  const MatchingGameScreen({
    super.key,
    required this.topic,
    required this.vocabularies,
  });

  @override
  ConsumerState<MatchingGameScreen> createState() => _MatchingGameScreenState();
}

class _MatchingGameScreenState extends ConsumerState<MatchingGameScreen> {
  late List<VocabularyItem> _roundWords;
  late List<VocabularyItem> _shuffledMeanings;
  final Set<int> _matchedIds = {};

  int? _selectedWordId;
  int? _selectedMeaningId;
  int _attempts = 0;
  int _mistakes = 0;
  String? _feedback;
  bool _isFeedbackPositive = true;

  @override
  void initState() {
    super.initState();
    _startNewRound();
  }

  void _startNewRound() {
    final pool = List<VocabularyItem>.from(widget.vocabularies);
    pool.shuffle(Random());
    _roundWords = pool.take(min(5, pool.length)).toList();
    _shuffledMeanings = List<VocabularyItem>.from(_roundWords)
      ..shuffle(Random());
    _matchedIds.clear();
    _selectedWordId = null;
    _selectedMeaningId = null;
    _attempts = 0;
    _mistakes = 0;
    _feedback = null;
  }

  Future<void> _checkPair() async {
    if (_selectedWordId == null || _selectedMeaningId == null) return;
    _attempts++;
    final wordId = _selectedWordId!;
    final meaningId = _selectedMeaningId!;

    if (wordId == meaningId) {
      final matched = _roundWords.firstWhere((w) => w.id == wordId);
      setState(() {
        _matchedIds.add(wordId);
        _selectedWordId = null;
        _selectedMeaningId = null;
        _isFeedbackPositive = true;
        _feedback =
            'Chính xác! ${matched.visualEmoji} ${matched.word} = ${matched.meaningVi}';
      });
      // Sync positive review result silently
      try {
        await ref.read(repositoryProvider).submitReview(
          vocabularyId: wordId,
          isCorrect: true,
        );
        ref.invalidate(progressProvider);
      } catch (_) {}
    } else {
      _mistakes++;
      setState(() {
        _selectedWordId = null;
        _selectedMeaningId = null;
        _isFeedbackPositive = false;
        _feedback = 'Chưa khớp rồi! Hãy quan sát biểu tượng và thử lại nhé.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = _matchedIds.length == _roundWords.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Nối hình & chữ • ${widget.topic.nameEn}'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_matchedIds.length}/${_roundWords.length} cặp',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: completed
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.emoji_events_rounded,
                            size: 60,
                            color: AppTheme.accent,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Xuất sắc! Hoàn thành vòng nối từ!',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tổng lượt ghép: $_attempts • Nhầm: $_mistakes lần',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                onPressed: () =>
                                    setState(() => _startNewRound()),
                                child: const Text('Chơi vòng mới'),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Quay lại'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_feedback != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: _isFeedbackPositive
                              ? const Color(0xFFECFDF5)
                              : Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isFeedbackPositive
                                ? AppTheme.success
                                : AppTheme.danger,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isFeedbackPositive
                                  ? Icons.check_circle_rounded
                                  : Icons.cancel_rounded,
                              color: _isFeedbackPositive
                                  ? AppTheme.success
                                  : AppTheme.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _feedback!,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Text(
                      'Chọn 1 thẻ tiếng Anh bên trái rồi chọn nghĩa tiếng Việt tương ứng bên phải:',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: ListView.separated(
                              itemCount: _roundWords.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final v = _roundWords[idx];
                                final isMatched = _matchedIds.contains(v.id);
                                final isSelected = _selectedWordId == v.id;
                                return _MatchTile(
                                  label: '${v.visualEmoji} ${v.word}',
                                  sublabel: v.ipa,
                                  isMatched: isMatched,
                                  isSelected: isSelected,
                                  onTap: isMatched
                                      ? null
                                      : () {
                                          setState(
                                            () => _selectedWordId = v.id,
                                          );
                                          _checkPair();
                                        },
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ListView.separated(
                              itemCount: _shuffledMeanings.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final v = _shuffledMeanings[idx];
                                final isMatched = _matchedIds.contains(v.id);
                                final isSelected = _selectedMeaningId == v.id;
                                return _MatchTile(
                                  label: v.meaningVi,
                                  isMatched: isMatched,
                                  isSelected: isSelected,
                                  onTap: isMatched
                                      ? null
                                      : () {
                                          setState(
                                            () => _selectedMeaningId = v.id,
                                          );
                                          _checkPair();
                                        },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  final String label;
  final String? sublabel;
  final bool isMatched;
  final bool isSelected;
  final VoidCallback? onTap;

  const _MatchTile({
    required this.label,
    this.sublabel,
    required this.isMatched,
    required this.isSelected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isMatched
        ? const Color(0xFFECFDF5)
        : isSelected
        ? AppTheme.primarySoft
        : Colors.white;
    final border = isMatched
        ? AppTheme.success
        : isSelected
        ? AppTheme.primary
        : const Color(0xFFCBD5E1);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: isSelected ? 2 : 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: isMatched ? AppTheme.success : AppTheme.textPrimary,
              ),
            ),
            if (sublabel != null) ...[
              const SizedBox(height: 2),
              Text(
                sublabel!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

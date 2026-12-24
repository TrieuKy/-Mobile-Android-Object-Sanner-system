import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';

class QuizScreen extends ConsumerStatefulWidget {
  final int topicId;
  final String topicTitle;
  final int? vocabularyId;
  final String? questionType;

  const QuizScreen({
    super.key,
    required this.topicId,
    required this.topicTitle,
    this.vocabularyId,
    this.questionType,
  });

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  QuizStartModel? _quiz;
  QuizSubmitResult? _result;
  final Map<int, String> _selectedAnswers = {};
  int _currentIndex = 0;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadQuiz();
  }

  Future<void> _loadQuiz() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _selectedAnswers.clear();
      _currentIndex = 0;
    });
    try {
      final quiz = await ref.read(repositoryProvider).startQuiz(
        topicId: widget.topicId,
        limit: widget.vocabularyId != null ? 2 : 8,
        vocabularyId: widget.vocabularyId,
        questionType: widget.questionType,
      );
      if (!mounted) return;
      setState(() {
        _quiz = quiz;
        _loading = false;
      });
      if (quiz.questions.isNotEmpty &&
          quiz.questions.first.audioText != null) {
        _speakQuestionAudio(quiz.questions.first.audioText!);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _speakQuestionAudio(String text, {double? rate}) async {
    final settings = ref.read(authProvider).user?.settings;
    await ref.read(ttsServiceProvider).speak(
      text,
      voice: settings?.voice ?? 'en-US',
      rate: rate ?? (settings?.speechRate ?? 0.9),
    );
  }

  Future<void> _submitQuiz() async {
    final quiz = _quiz;
    if (quiz == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      final res = await ref.read(repositoryProvider).submitQuiz(
        attemptId: quiz.attemptId,
        topicId: quiz.topicId,
        selectedAnswers: _selectedAnswers,
      );
      ref.invalidate(progressProvider);
      ref.invalidate(reviewQueueProvider);
      ref.invalidate(topicsProvider);
      ref.invalidate(rewardsProvider);
      if (!mounted) return;
      setState(() {
        _result = res;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Trắc nghiệm: ${widget.topicTitle}')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 48,
                        color: AppTheme.danger,
                      ),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _loadQuiz,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            : _result != null
            ? _buildResultSummary(_result!)
            : _buildQuestionBody(_quiz!),
      ),
    );
  }

  Widget _buildQuestionBody(QuizStartModel quiz) {
    final q = quiz.questions[_currentIndex];
    final chosen = _selectedAnswers[q.id];
    final isLast = _currentIndex == quiz.questions.length - 1;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Câu ${_currentIndex + 1} / ${quiz.questions.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const Spacer(),
              Text(
                'Đã chọn: ${_selectedAnswers.length}/${quiz.questions.length}',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (_currentIndex + 1) / quiz.questions.length,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 20),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    q.prompt,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                  if (q.audioText != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _speakQuestionAudio(q.audioText!),
                          icon: const Icon(Icons.volume_up_rounded),
                          label: const Text('Nghe từ'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _speakQuestionAudio(q.audioText!, rate: 0.65),
                          icon: const Icon(Icons.slow_motion_video_rounded),
                          label: const Text('Nghe chậm'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: ListView.separated(
              itemCount: q.options.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final option = q.options[idx];
                final isSelected = chosen == option;
                return InkWell(
                  onTap: () => setState(() => _selectedAnswers[q.id] = option),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primarySoft : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primary
                            : const Color(0xFFCBD5E1),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: isSelected
                              ? AppTheme.primary
                              : Colors.grey.shade400,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            option,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              if (_currentIndex > 0) ...[
                OutlinedButton(
                  onPressed: () => setState(() => _currentIndex--),
                  child: const Text('Câu trước'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: chosen == null || _submitting
                      ? null
                      : isLast
                      ? _submitQuiz
                      : () {
                          setState(() => _currentIndex++);
                          final nextQ = quiz.questions[_currentIndex];
                          if (nextQ.audioText != null) {
                            _speakQuestionAudio(nextQ.audioText!);
                          }
                        },
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(isLast ? 'Nộp bài & Chấm điểm' : 'Câu tiếp theo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultSummary(QuizSubmitResult res) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          color: AppTheme.primarySoft,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  size: 54,
                  color: AppTheme.accent,
                ),
                const SizedBox(height: 8),
                Text(
                  '+${res.score} điểm',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Đúng ${res.firstTryCorrect}/${res.totalQuestions} câu'
                  '${res.accuracyPercent != null ? " (${res.accuracyPercent!.toStringAsFixed(1)}%)" : ""}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Mỗi câu đúng lần đầu +10 điểm. Từ làm sai đã được đưa vào danh sách Ôn tập.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Chi tiết giải thích',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ...res.feedback.map(
          (fb) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        fb.isCorrect
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        color: fb.isCorrect
                            ? AppTheme.success
                            : AppTheme.danger,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        fb.isCorrect
                            ? 'Chính xác (+${fb.pointsAwarded}đ)'
                            : 'Chưa đúng (0đ)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: fb.isCorrect
                              ? AppTheme.success
                              : AppTheme.danger,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Bạn chọn: ${fb.selectedAnswer}'),
                  if (!fb.isCorrect)
                    Text(
                      'Đáp án đúng: ${fb.correctAnswer}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.success,
                      ),
                    ),
                  if (fb.explanation.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      fb.explanation,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _loadQuiz,
                child: const Text('Làm lại bộ mới'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Hoàn tất'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  int _index = 0;
  bool _revealed = false;
  bool _submitting = false;

  Future<void> _speak(String text) async {
    final settings = ref.read(authProvider).user?.settings;
    await ref.read(ttsServiceProvider).speak(
      text,
      voice: settings?.voice ?? 'en-US',
      rate: settings?.speechRate ?? 0.9,
    );
  }

  Future<void> _grade(ReviewQueueItem item, bool isCorrect) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(repositoryProvider).submitReview(
        vocabularyId: item.vocabulary.id,
        isCorrect: isCorrect,
      );
      ref.invalidate(progressProvider);
      ref.invalidate(reviewQueueProvider);
      ref.invalidate(topicsProvider);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _revealed = false;
        _index = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final queueAsync = ref.watch(reviewQueueProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ôn tập thông minh'),
        actions: [
          IconButton(
            onPressed: () => ref.invalidate(reviewQueueProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: queueAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(err.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(reviewQueueProvider),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
        data: (queue) {
          if (queue.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 64,
                      color: AppTheme.success,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Chưa có từ nào cần ôn tập!',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Hãy quét vật thể bằng Camera hoặc học Flashcard ở Trang chủ để thêm từ vào lịch ôn tập thông minh nhé.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () {
                        ref.read(mainTabIndexProvider.notifier).state = 1;
                      },
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Đi quét vật thể ngay'),
                    ),
                  ],
                ),
              ),
            );
          }

          final safeIdx = _index.clamp(0, queue.length - 1);
          final item = queue[safeIdx];
          final vocab = item.vocabulary;

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Còn ${queue.length} từ trong hàng đợi ôn tập (ưu tiên từ sai & đến hạn)',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Chip(
                            label: Text(
                              'Đã đúng ${item.correctCount}/${item.attemptCount} lần • ${vocab.topicNameEn}',
                            ),
                            backgroundColor: AppTheme.primarySoft,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            vocab.word,
                            style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            vocab.ipa,
                            style: const TextStyle(
                              fontSize: 18,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          IconButton.filledTonal(
                            onPressed: () => _speak(vocab.word),
                            icon: const Icon(Icons.volume_up_rounded),
                            iconSize: 28,
                          ),
                          const SizedBox(height: 24),
                          if (!_revealed)
                            FilledButton.tonal(
                              onPressed: () => setState(() => _revealed = true),
                              child: const Text('Hiện nghĩa & câu ví dụ'),
                            )
                          else ...[
                            Text(
                              vocab.meaningVi,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              vocab.exampleEn,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              vocab.exampleVi,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppTheme.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_revealed)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _grade(item, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.danger,
                            side: const BorderSide(color: AppTheme.danger),
                          ),
                          icon: const Icon(Icons.replay),
                          label: const Text('Chưa nhớ (Ôn lại)'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _grade(item, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.success,
                          ),
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Đã nhớ rõ'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

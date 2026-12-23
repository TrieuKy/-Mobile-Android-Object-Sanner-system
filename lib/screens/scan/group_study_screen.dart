import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../models/detection_result.dart';
import '../../providers/app_providers.dart';
import '../learn/flashcard_screen.dart';
import '../learn/speaking_practice_screen.dart';

/// SCAN-07: Group vocabulary study & review created from a multi-object camera frame.
/// Deduplicates repeated labels in the same frame per V3.0 Section I.
class GroupStudyScreen extends ConsumerStatefulWidget {
  final List<DetectionResult> detections;
  final String modelId;
  final bool logScanOnOpen;

  const GroupStudyScreen({
    super.key,
    required this.detections,
    required this.modelId,
    this.logScanOnOpen = true,
  });

  @override
  ConsumerState<GroupStudyScreen> createState() => _GroupStudyScreenState();
}

class _GroupStudyScreenState extends ConsumerState<GroupStudyScreen> {
  late final List<VocabularyItem> _uniqueVocabs;
  late final Map<int, int> _occurrenceCounts;
  bool _savingAll = false;
  bool _savedAll = false;

  @override
  void initState() {
    super.initState();
    final seen = <int, VocabularyItem>{};
    final counts = <int, int>{};
    for (final det in widget.detections) {
      final vocab = det.vocabulary;
      if (vocab == null) continue;
      seen.putIfAbsent(vocab.id, () => vocab);
      counts[vocab.id] = (counts[vocab.id] ?? 0) + 1;
    }
    _uniqueVocabs = seen.values.toList();
    _occurrenceCounts = counts;
    if (widget.logScanOnOpen) {
      _logGroupScan();
    }
  }

  Future<void> _logGroupScan() async {
    final supported = widget.detections
        .where((d) => d.supported && d.vocabulary != null)
        .toList();
    if (supported.isEmpty) return;
    try {
      await ref.read(repositoryProvider).recordScan(
        modelId: widget.modelId,
        scanMode: 'SCAN-07',
        selectedDetections: supported,
      );
      ref.invalidate(progressProvider);
      ref.invalidate(scanHistoryProvider);
      ref.invalidate(rewardsProvider);
    } catch (_) {
      // Queue offline if disconnected (NFR04)
      await ref.read(tokenStorageProvider).enqueuePendingScans(
        supported
            .map(
              (d) => PendingOfflineScan(
                modelId: widget.modelId,
                scanMode: 'SCAN-07',
                vocabularyId: d.vocabulary?.id,
                rawLabel: d.label,
                confidence: d.confidence,
                createdAt: DateTime.now(),
              ),
            )
            .toList(),
      );
      ref.invalidate(pendingOfflineScansCountProvider);
    }
  }

  Future<void> _speak(String text) async {
    final settings = ref.read(authProvider).user?.settings;
    await ref.read(ttsServiceProvider).speak(
      text,
      voice: settings?.voice ?? 'en-US',
      rate: settings?.speechRate ?? 0.9,
    );
  }

  Future<void> _markAllLearned() async {
    if (_savingAll || _uniqueVocabs.isEmpty) return;
    setState(() => _savingAll = true);
    final repo = ref.read(repositoryProvider);
    try {
      for (final v in _uniqueVocabs) {
        await repo.markWordProgress(vocabularyId: v.id, status: 'learned');
      }
      ref.invalidate(progressProvider);
      ref.invalidate(topicsProvider);
      ref.invalidate(reviewQueueProvider);
      ref.invalidate(rewardsProvider);
      if (!mounted) return;
      setState(() {
        _savingAll = false;
        _savedAll = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu toàn bộ ${_uniqueVocabs.length} từ vào danh sách học & ôn tập!',
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingAll = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final syntheticTopic = TopicModel(
      id: 0,
      slug: 'scan-group',
      nameEn: 'Scanned Group (${_uniqueVocabs.length})',
      nameVi: 'Bộ từ vừa quét',
      description: 'Ôn tập nhóm các vật thể vừa quét cùng khung hình.',
      iconName: 'camera',
      sortOrder: 0,
      vocabularyCount: _uniqueVocabs.length,
      scannableCount: _uniqueVocabs.length,
      learnedCount: _uniqueVocabs.where((v) => v.isLearned).length,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Bộ từ vừa quét (${_uniqueVocabs.length} từ)'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Học nhóm đa vật thể (SCAN-07)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Hệ thống đã tự động gộp các vật thể trùng nhãn trong khung hình thành ${_uniqueVocabs.length} từ vựng riêng biệt để bạn ôn tập nhanh.',
                    style: const TextStyle(fontSize: 13.5, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _uniqueVocabs.isEmpty
                              ? null
                              : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => FlashcardScreen(
                                        topic: syntheticTopic,
                                        vocabularies: _uniqueVocabs,
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.style_rounded),
                          label: const Text('Học Flashcard nhóm'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _savingAll ? null : _markAllLearned,
                          icon: Icon(
                            _savedAll
                                ? Icons.check_circle
                                : Icons.bookmark_add_outlined,
                          ),
                          label: Text(_savedAll ? 'Đã lưu hết' : 'Lưu cả nhóm'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            ..._uniqueVocabs.map((v) {
              final count = _occurrenceCounts[v.id] ?? 1;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          v.visualEmoji,
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  v.word,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primary,
                                  ),
                                ),
                                Text(
                                  v.ipa,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                if (count > 1)
                                  Chip(
                                    label: Text('×$count trong ảnh'),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            Text(
                              v.meaningVi,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              v.exampleEn,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _speak(v.word),
                        icon: const Icon(Icons.volume_up_rounded),
                        color: AppTheme.primary,
                        tooltip: 'Nghe phát âm',
                      ),
                      IconButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  SpeakingPracticeScreen(vocabulary: v),
                            ),
                          );
                        },
                        icon: const Icon(Icons.mic_none_rounded),
                        color: AppTheme.secondary,
                        tooltip: 'Luyện nói (FR10)',
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

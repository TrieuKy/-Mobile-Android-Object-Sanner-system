import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../models/app_models.dart';
import '../models/detection_result.dart';
import '../providers/app_providers.dart';
import '../screens/learn/speaking_practice_screen.dart';
import '../screens/quiz/quiz_screen.dart';

class VocabularyBottomSheet extends ConsumerStatefulWidget {
  final DetectionResult detection;
  final String scanMode;
  final VoidCallback? onProgressUpdated;
  final bool logScanOnOpen;

  const VocabularyBottomSheet({
    super.key,
    required this.detection,
    required this.scanMode,
    this.onProgressUpdated,
    this.logScanOnOpen = true,
  });

  @override
  ConsumerState<VocabularyBottomSheet> createState() =>
      _VocabularyBottomSheetState();
}

class _VocabularyBottomSheetState extends ConsumerState<VocabularyBottomSheet> {
  bool _isSaving = false;
  bool _isSpeaking = false;
  late bool _isLearned;
  String? _ttsError;

  @override
  void initState() {
    super.initState();
    _isLearned = widget.detection.vocabulary?.isLearned ?? false;
    if (widget.logScanOnOpen) {
      _logScanIfPossible();
    }
  }

  Future<void> _logScanIfPossible() async {
    try {
      await ref.read(repositoryProvider).recordScan(
        modelId: widget.detection.modelId,
        scanMode: widget.scanMode,
        selectedDetections: [widget.detection],
      );
      ref.invalidate(progressProvider);
      ref.invalidate(scanHistoryProvider);
      ref.invalidate(rewardsProvider);
    } catch (_) {
      // Non-blocking telemetry save
    }
  }

  Future<void> _speak(String text) async {
    setState(() {
      _isSpeaking = true;
      _ttsError = null;
    });
    final settings = ref.read(authProvider).user?.settings;
    final outcome = await ref.read(ttsServiceProvider).speak(
      text,
      voice: settings?.voice ?? 'en-US',
      rate: settings?.speechRate ?? 0.9,
    );
    if (!mounted) return;
    setState(() {
      _isSpeaking = false;
      if (!outcome.success) {
        _ttsError = outcome.message;
      }
    });
  }

  Future<void> _markLearned() async {
    final vocab = widget.detection.vocabulary;
    if (vocab == null) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(repositoryProvider)
          .markWordProgress(vocabularyId: vocab.id, status: 'learned');
      ref.invalidate(progressProvider);
      ref.invalidate(topicsProvider);
      ref.invalidate(reviewQueueProvider);
      ref.invalidate(rewardsProvider);
      widget.onProgressUpdated?.call();
      if (!mounted) return;
      setState(() {
        _isLearned = true;
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã lưu "${vocab.word}" vào danh sách đã học & ôn tập!'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final det = widget.detection;
    final vocab = det.vocabulary;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (vocab == null)
                _buildUnsupportedBody(det)
              else
                _buildVocabularyBody(det, vocab),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnsupportedBody(DetectionResult det) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.info_outline,
                color: AppTheme.warning,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    det.label,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Độ tin cậy AI: ${det.confidenceText}',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.orange.shade200),
          ),
          child: Text(
            det.statusMessage ??
                'Vật thể "${det.label}" hiện chưa có bài học trong chương trình tiếng Anh lớp 6. '
                    'Hãy thử quét đồ dùng học tập, đồ vật trong nhà hoặc đồ ăn nhé!',
            style: const TextStyle(height: 1.45),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('Quay lại quét vật thể khác'),
        ),
      ],
    );
  }

  Widget _buildVocabularyBody(DetectionResult det, VocabularyItem vocab) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!det.inSelectedTopic && det.statusMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              children: [
                const Icon(Icons.filter_alt_outlined, color: AppTheme.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    det.statusMessage!,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        vocab.visualEmoji,
                        style: const TextStyle(fontSize: 28),
                      ),
                      Text(
                        vocab.word,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      Chip(
                        label: Text(vocab.partOfSpeech),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AppTheme.primarySoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    vocab.ipa,
                    style: const TextStyle(
                      fontSize: 17,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filled(
              onPressed: _isSpeaking ? null : () => _speak(vocab.word),
              icon: Icon(
                _isSpeaking ? Icons.graphic_eq : Icons.volume_up_rounded,
              ),
              tooltip: 'Nghe phát âm từ',
              iconSize: 28,
              style: IconButton.styleFrom(
                minimumSize: const Size(52, 52),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),
        Text(
          vocab.meaningVi,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.folder_outlined, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 6),
            Text(
              'Chủ đề: ${vocab.topicNameEn} (${vocab.topicNameVi})',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const Spacer(),
            Text(
              'AI ${det.confidenceText}',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),

        if (_ttsError != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _ttsError!,
              style: const TextStyle(color: AppTheme.danger, fontSize: 12.5),
            ),
          ),
        ],

        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Câu ví dụ lớp 6',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vocab.exampleEn,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vocab.exampleVi,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _isSpeaking ? null : () => _speak(vocab.exampleEn),
                icon: const Icon(Icons.record_voice_over_outlined),
                tooltip: 'Nghe câu ví dụ',
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _markLearned,
                style: FilledButton.styleFrom(
                  backgroundColor: _isLearned
                      ? AppTheme.success
                      : AppTheme.primary,
                ),
                icon: Icon(
                  _isLearned ? Icons.check_circle : Icons.bookmark_add_outlined,
                ),
                label: Text(_isLearned ? 'Đã học từ này' : 'Lưu & Đánh dấu'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => QuizScreen(
                        topicId: vocab.topicId,
                        topicTitle: 'Luyện nhanh: ${vocab.word}',
                        vocabularyId: vocab.id,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('Luyện nhanh'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SpeakingPracticeScreen(vocabulary: vocab),
                    ),
                  );
                },
                icon: const Icon(Icons.mic_none_rounded),
                label: const Text('Luyện nói (STT)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Quét tiếp'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

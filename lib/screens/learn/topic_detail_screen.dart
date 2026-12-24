import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';
import '../games/games_hub_screen.dart';
import '../quiz/quiz_screen.dart';
import 'flashcard_screen.dart';
import 'speaking_practice_screen.dart';

enum _VocabFilter { all, scannable, learned, unlearned }

class TopicDetailScreen extends ConsumerStatefulWidget {
  final TopicModel topic;

  const TopicDetailScreen({super.key, required this.topic});

  @override
  ConsumerState<TopicDetailScreen> createState() => _TopicDetailScreenState();
}

class _TopicDetailScreenState extends ConsumerState<TopicDetailScreen> {
  List<VocabularyItem> _vocabularies = [];
  bool _loading = true;
  bool _fromCache = false;
  String? _error;
  _VocabFilter _filter = _VocabFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(repositoryProvider)
          .getTopicLessons(widget.topic.id);
      if (!mounted) return;
      setState(() {
        _vocabularies = res.vocabularies;
        _fromCache = res.fromCache;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<VocabularyItem> get _filteredList {
    switch (_filter) {
      case _VocabFilter.all:
        return _vocabularies;
      case _VocabFilter.scannable:
        return _vocabularies.where((v) => v.isScannable).toList();
      case _VocabFilter.learned:
        return _vocabularies.where((v) => v.isLearned).toList();
      case _VocabFilter.unlearned:
        return _vocabularies.where((v) => !v.isLearned).toList();
    }
  }

  Future<void> _speak(String text) async {
    final settings = ref.read(authProvider).user?.settings;
    final res = await ref.read(ttsServiceProvider).speak(
      text,
      voice: settings?.voice ?? 'en-US',
      rate: settings?.speechRate ?? 0.9,
    );
    if (!res.success && mounted && res.message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message!), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _toggleLearned(VocabularyItem vocab) async {
    final nextStatus = vocab.isLearned ? 'learning' : 'learned';
    try {
      await ref
          .read(repositoryProvider)
          .markWordProgress(vocabularyId: vocab.id, status: nextStatus);
      ref.invalidate(topicsProvider);
      ref.invalidate(progressProvider);
      ref.invalidate(reviewQueueProvider);
      if (!mounted) return;
      setState(() {
        _vocabularies = _vocabularies
            .map(
              (v) => v.id == vocab.id
                  ? v.copyWith(progressStatus: nextStatus)
                  : v,
            )
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredList;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.topic.nameEn,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              widget.topic.nameVi,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_fromCache)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.offline_bolt, color: AppTheme.warning),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Đang xem học liệu đã lưu cục bộ (chế độ ngoại tuyến).',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),

                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _vocabularies.isEmpty
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => FlashcardScreen(
                                        topic: widget.topic,
                                        vocabularies: _vocabularies,
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                          icon: const Icon(Icons.style_rounded),
                          label: const Text('Học Flashcard'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _vocabularies.isEmpty
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => QuizScreen(
                                        topicId: widget.topic.id,
                                        topicTitle: widget.topic.nameEn,
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                          icon: const Icon(Icons.quiz_rounded),
                          label: const Text('Làm Trắc nghiệm'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _vocabularies.isEmpty
                        ? null
                        : () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => GamesHubScreen(
                                  topic: widget.topic,
                                  vocabularies: _vocabularies,
                                ),
                              ),
                            );
                            _load();
                          },
                    icon: const Icon(Icons.sports_esports_rounded),
                    label: const Text(
                      'Trò chơi & Luyện nói (Nghe • Nối từ • Điền câu • STT)',
                    ),
                  ),
                  const SizedBox(height: 14),

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildChip('Tất cả (${_vocabularies.length})', _VocabFilter.all),
                        const SizedBox(width: 6),
                        _buildChip('Quét Camera được', _VocabFilter.scannable),
                        const SizedBox(width: 6),
                        _buildChip('Đã học', _VocabFilter.learned),
                        const SizedBox(width: 6),
                        _buildChip('Chưa học', _VocabFilter.unlearned),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Không có từ vựng nào phù hợp bộ lọc.')),
                    )
                  else
                    ...items.map((vocab) => _buildWordCard(vocab)),
                ],
              ),
            ),
    );
  }

  Widget _buildChip(String label, _VocabFilter f) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == f,
      onSelected: (_) => setState(() => _filter = f),
    );
  }

  Widget _buildWordCard(VocabularyItem vocab) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            vocab.visualEmoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                          Text(
                            vocab.word,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          Text(
                            vocab.ipa,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (vocab.isScannable)
                            const Tooltip(
                              message: 'Có thể quét bằng camera YOLO',
                              child: Icon(
                                Icons.camera_alt_rounded,
                                size: 17,
                                color: AppTheme.secondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '(${vocab.partOfSpeech}) ${vocab.meaningVi}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _speak(vocab.word),
                  icon: const Icon(Icons.volume_up_rounded),
                  color: AppTheme.primary,
                  tooltip: 'Nghe phát âm',
                ),
                IconButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SpeakingPracticeScreen(
                          vocabulary: vocab,
                          playlist: _vocabularies,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.mic_none_rounded),
                  color: AppTheme.secondary,
                  tooltip: 'Luyện nói (FR10)',
                ),
                IconButton(
                  onPressed: () => _toggleLearned(vocab),
                  icon: Icon(
                    vocab.isLearned
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: vocab.isLearned
                        ? AppTheme.success
                        : Colors.grey.shade400,
                  ),
                  tooltip: vocab.isLearned
                      ? 'Đã học'
                      : 'Đánh dấu đã học',
                ),
              ],
            ),
            const Divider(height: 16),
            InkWell(
              onTap: () => _speak(vocab.exampleEn),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vocab.exampleEn,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      vocab.exampleVi,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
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

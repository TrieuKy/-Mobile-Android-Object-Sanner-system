import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';

class FlashcardScreen extends ConsumerStatefulWidget {
  final TopicModel topic;
  final List<VocabularyItem> vocabularies;

  const FlashcardScreen({
    super.key,
    required this.topic,
    required this.vocabularies,
  });

  @override
  ConsumerState<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends ConsumerState<FlashcardScreen> {
  int _index = 0;
  bool _showBack = false;
  late List<VocabularyItem> _cards;

  @override
  void initState() {
    super.initState();
    _cards = List<VocabularyItem>.from(widget.vocabularies);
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

  Future<void> _markCurrentLearned() async {
    final vocab = _cards[_index];
    try {
      await ref
          .read(repositoryProvider)
          .markWordProgress(vocabularyId: vocab.id, status: 'learned');
      ref.invalidate(topicsProvider);
      ref.invalidate(progressProvider);
      ref.invalidate(reviewQueueProvider);
      if (!mounted) return;
      setState(() {
        _cards[_index] = vocab.copyWith(progressStatus: 'learned');
      });
      if (_index < _cards.length - 1) {
        _goTo(_index + 1);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tuyệt vời! Bạn đã hoàn thành bộ Flashcard này!'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  void _goTo(int nextIndex) {
    setState(() {
      _index = nextIndex.clamp(0, _cards.length - 1);
      _showBack = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = _cards[_index];

    return Scaffold(
      appBar: AppBar(
        title: Text('Flashcard: ${widget.topic.nameEn}'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_index + 1} / ${_cards.length}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(
                value: (_index + 1) / _cards.length,
                borderRadius: BorderRadius.circular(8),
                minHeight: 8,
              ),
              const SizedBox(height: 20),

              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _showBack = !_showBack),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Card(
                      key: ValueKey('$_index-$_showBack'),
                      elevation: 2,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(28),
                        child: _showBack
                            ? _buildBackSide(card)
                            : _buildFrontSide(card),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Trước'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _markCurrentLearned,
                      style: FilledButton.styleFrom(
                        backgroundColor: card.isLearned
                            ? AppTheme.success
                            : AppTheme.primary,
                      ),
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(
                        card.isLearned ? 'Đã thuộc • Tiếp' : 'Đánh dấu đã học',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _index < _cards.length - 1
                        ? () => _goTo(_index + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Sau'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrontSide(VocabularyItem card) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (card.isScannable)
          Chip(
            avatar: const Icon(Icons.camera_alt_outlined, size: 16),
            label: const Text('Quét được bằng Camera YOLO'),
            backgroundColor: AppTheme.primarySoft,
          ),
        const SizedBox(height: 16),
        Text(
          card.visualEmoji,
          style: const TextStyle(fontSize: 56),
        ),
        const SizedBox(height: 12),
        Text(
          card.word,
          style: const TextStyle(
            fontSize: 38,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          '${card.ipa}  •  ${card.partOfSpeech}',
          style: const TextStyle(
            fontSize: 18,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.tonalIcon(
          onPressed: () => _speak(card.word),
          icon: const Icon(Icons.volume_up_rounded),
          label: const Text('Nghe phát âm'),
        ),
        const Spacer(),
        const Text(
          'Chạm vào thẻ để xem nghĩa tiếng Việt & câu ví dụ',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildBackSide(VocabularyItem card) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          card.word,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          card.meaningVi,
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.background,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Text(
                card.exampleEn,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                card.exampleVi,
                style: const TextStyle(
                  fontSize: 14.5,
                  color: AppTheme.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => _speak(card.exampleEn),
                icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                label: const Text('Nghe câu ví dụ'),
              ),
            ],
          ),
        ),
        const Spacer(),
        const Text(
          'Chạm lại để quay về mặt trước',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
        ),
      ],
    );
  }
}

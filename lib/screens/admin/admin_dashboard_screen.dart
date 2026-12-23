import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';

/// FR16: Teacher / Admin Dashboard for learning analytics, vocabulary CRUD,
/// and YOLO detection label verification.
class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openCreateVocabDialog(List<TopicModel> topics) async {
    if (topics.isEmpty) return;
    int selectedTopicId = topics.first.id;
    final wordCtrl = TextEditingController();
    final ipaCtrl = TextEditingController();
    final posCtrl = TextEditingController(text: 'noun');
    final meaningCtrl = TextEditingController();
    final exEnCtrl = TextEditingController();
    final exViCtrl = TextEditingController();
    final labelCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Thêm từ vựng lớp 6'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: selectedTopicId,
                    decoration: const InputDecoration(labelText: 'Chủ đề'),
                    items: topics
                        .map(
                          (t) => DropdownMenuItem(
                            value: t.id,
                            child: Text('${t.nameEn} (${t.nameVi})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedTopicId = v);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: wordCtrl,
                    decoration: const InputDecoration(labelText: 'Từ tiếng Anh'),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Nhập từ tiếng Anh' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: ipaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Phiên âm IPA (VD: /ˈkreɪ.ɒn/)',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Nhập phiên âm IPA' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: meaningCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nghĩa tiếng Việt',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Nhập nghĩa tiếng Việt' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: exEnCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Câu ví dụ tiếng Anh',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Nhập câu ví dụ' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: exViCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dịch nghĩa câu ví dụ',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Nhập bản dịch câu ví dụ' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: labelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nhãn YOLO ánh xạ (tùy chọn, VD: bottle)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final labels = labelCtrl.text
                    .split(',')
                    .map((s) => s.trim().toLowerCase())
                    .where((s) => s.isNotEmpty)
                    .toList();
                try {
                  await ref.read(repositoryProvider).adminCreateVocabulary(
                    topicId: selectedTopicId,
                    word: wordCtrl.text.trim(),
                    ipa: ipaCtrl.text.trim(),
                    partOfSpeech: posCtrl.text.trim(),
                    meaningVi: meaningCtrl.text.trim(),
                    exampleEn: exEnCtrl.text.trim(),
                    exampleVi: exViCtrl.text.trim(),
                    modelLabels: labels,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(e.toString()),
                        backgroundColor: AppTheme.danger,
                      ),
                    );
                  }
                }
              },
              child: const Text('Lưu từ vựng'),
            ),
          ],
        ),
      ),
    );

    if (created == true) {
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminLabelsProvider);
      ref.invalidate(topicsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã thêm từ vựng mới vào học liệu lớp 6!'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final topicsAsync = ref.watch(topicsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản trị Giáo viên (FR16)'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.analytics_outlined), text: 'Thống kê'),
            Tab(icon: Icon(Icons.menu_book_outlined), text: 'Học liệu'),
            Tab(icon: Icon(Icons.label_important_outline), text: 'Nhãn YOLO'),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              ref.invalidate(adminStatsProvider);
              ref.invalidate(adminLabelsProvider);
              ref.invalidate(topicsProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: topicsAsync.maybeWhen(
        data: (d) => FloatingActionButton.extended(
          onPressed: () => _openCreateVocabDialog(d.topics),
          icon: const Icon(Icons.add),
          label: const Text('Thêm từ'),
        ),
        orElse: () => null,
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _AdminStatsTab(),
          _AdminVocabTab(),
          _AdminLabelsTab(),
        ],
      ),
    );
  }
}

class _AdminStatsTab extends ConsumerWidget {
  const _AdminStatsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(adminStatsProvider);

    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Lỗi tải thống kê quản trị: $err'),
        ),
      ),
      data: (stats) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.8,
            children: [
              _MiniMetric('Học sinh', '${stats.totalStudents}', Icons.group),
              _MiniMetric(
                'Từ vựng lớp 6',
                '${stats.totalVocabularies}',
                Icons.menu_book,
              ),
              _MiniMetric(
                'Lượt quét AI',
                '${stats.totalScans}',
                Icons.camera_alt,
              ),
              _MiniMetric(
                'Nhãn YOLO đã duyệt',
                '${stats.verifiedLabelMappings}',
                Icons.verified_outlined,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Phân bổ theo chủ đề',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...stats.topicStats.map(
            (t) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${t.nameEn} (${t.nameVi})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${t.vocabularyCount} từ vựng trong chủ đề'),
                trailing: Chip(label: Text('${t.learnedEntries} lượt học')),
              ),
            ),
          ),
          if (stats.hardestWords.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Từ vựng học sinh hay trả lời sai',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ...stats.hardestWords.map(
              (w) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(
                    '${w.word} — ${w.meaningVi}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: Text(
                    'Sai ${w.missCount}/${w.attemptCount}',
                    style: const TextStyle(
                      color: AppTheme.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 70),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MiniMetric(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppTheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminVocabTab extends ConsumerStatefulWidget {
  const _AdminVocabTab();

  @override
  ConsumerState<_AdminVocabTab> createState() => _AdminVocabTabState();
}

class _AdminVocabTabState extends ConsumerState<_AdminVocabTab> {
  String _query = '';
  List<VocabularyItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await ref.read(repositoryProvider).searchVocabulary(_query);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteWord(VocabularyItem vocab) async {
    try {
      await ref.read(repositoryProvider).adminDeleteVocabulary(vocab.id);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(topicsProvider);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Tìm từ tiếng Anh hoặc nghĩa tiếng Việt...',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) {
              _query = v;
              _load();
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                  itemCount: _items.length,
                  itemBuilder: (_, idx) {
                    final v = _items[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Text(
                          v.visualEmoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                        title: Text(
                          '${v.word} ${v.ipa}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('${v.meaningVi} • ${v.topicNameEn}'),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppTheme.danger,
                          ),
                          tooltip: 'Xóa từ vựng',
                          onPressed: () => _deleteWord(v),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _AdminLabelsTab extends ConsumerWidget {
  const _AdminLabelsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labelsAsync = ref.watch(adminLabelsProvider);

    return labelsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Lỗi tải nhãn YOLO: $err')),
      data: (labels) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
        itemCount: labels.length,
        itemBuilder: (context, idx) {
          final item = labels[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: SwitchListTile(
              title: Text(
                '${item.modelLabel}  →  ${item.word ?? "Chưa ánh xạ"}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                item.meaningVi != null
                    ? '${item.meaningVi} (${item.verifiedByTeacher ? "Đã duyệt" : "Đang ẩn"})'
                    : 'Chưa gắn bài học lớp 6',
              ),
              value: item.verifiedByTeacher,
              onChanged: (nextVal) async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref
                      .read(repositoryProvider)
                      .updateAdminDetectionLabel(
                        labelId: item.id,
                        verifiedByTeacher: nextVal,
                      );
                  ref.invalidate(adminLabelsProvider);
                  ref.invalidate(adminStatsProvider);
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(e.toString()),
                      backgroundColor: AppTheme.danger,
                    ),
                  );
                }
              },
            ),
          );
        },
      ),
    );
  }
}

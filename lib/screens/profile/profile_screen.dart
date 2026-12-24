import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';
import '../admin/admin_dashboard_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String _serverUrl = '';

  @override
  void initState() {
    super.initState();
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    final url = await ref.read(tokenStorageProvider).getBaseUrl();
    if (mounted) setState(() => _serverUrl = url);
  }

  Future<void> _editServerUrl() async {
    final ctrl = TextEditingController(text: _serverUrl);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cập nhật địa chỉ Backend API'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Server URL',
            hintText: 'http://10.0.2.2:8000',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              await ref.read(tokenStorageProvider).setBaseUrl(ctrl.text);
              await _loadUrl();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tài khoản & toàn bộ dữ liệu?'),
        content: const Text(
          'Hành động này sẽ xóa vĩnh viễn tài khoản, tiến độ học từ vựng, điểm trắc nghiệm và lịch sử quét trên máy chủ. Không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await ref.read(authProvider.notifier).deleteAccount();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _updateVoice(String voice) async {
    final user = ref.read(authProvider).user;
    if (user == null) return;
    try {
      await ref
          .read(authProvider.notifier)
          .updateSettings(user.settings.copyWith(voice: voice));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _updateSpeechRate(double rate) async {
    final user = ref.read(authProvider).user;
    if (user == null) return;
    try {
      await ref
          .read(authProvider.notifier)
          .updateSettings(user.settings.copyWith(speechRate: rate));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final progressAsync = ref.watch(progressProvider);
    final rewardsAsync = ref.watch(rewardsProvider);
    final historyAsync = ref.watch(scanHistoryProvider);
    final pendingSyncAsync = ref.watch(pendingOfflineScansCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tiến độ & Cài đặt'),
        actions: [
          IconButton(
            onPressed: () {
              ref.invalidate(progressProvider);
              ref.invalidate(rewardsProvider);
              ref.invalidate(scanHistoryProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(progressProvider);
          ref.invalidate(rewardsProvider);
          ref.invalidate(scanHistoryProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // User Header Card
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: CircleAvatar(
                  radius: 26,
                  backgroundColor: AppTheme.primarySoft,
                  child: Text(
                    (user?.username.isNotEmpty ?? false)
                        ? user!.username[0].toUpperCase()
                        : 'S',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                title: Text(
                  user?.username ?? 'Học sinh lớp 6',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                subtitle: const Text('Tài khoản English Vision 6'),
                trailing: OutlinedButton(
                  onPressed: () => ref.read(authProvider.notifier).logout(),
                  child: const Text('Đăng xuất'),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // FR16: Teacher / Admin Dashboard entry (visible when logged in as admin)
            if (user?.role == 'admin') ...[
              Card(
                color: const Color(0xFFEEF2FF),
                child: ListTile(
                  leading: const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: AppTheme.primary,
                    size: 30,
                  ),
                  title: const Text(
                    'Bảng điều khiển Giáo viên / Quản trị (FR16)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: const Text(
                    'Xem thống kê học sinh, quản lý từ vựng & kiểm duyệt ánh xạ nhãn YOLO.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminDashboardScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Progress Stats
            progressAsync.when(
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (err, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Không tải được tiến độ: $err'),
                ),
              ),
              data: (prog) => _buildStatsSection(prog),
            ),

            const SizedBox(height: 16),
            const Text(
              'Huy hiệu đạt được',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            rewardsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rewards) => _buildRewardsGrid(rewards),
            ),

            const SizedBox(height: 16),
            const Text(
              'Lịch sử quét gần đây',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            historyAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => const SizedBox.shrink(),
              data: (history) => history.isEmpty
                  ? const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Chưa có lịch sử quét vật thể. Hãy thử tab Quét!',
                          style: TextStyle(color: AppTheme.textSecondary),
                        ),
                      ),
                    )
                  : Card(
                      child: Column(
                        children: history.take(6).map((item) {
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.center_focus_weak_rounded,
                              color: AppTheme.primary,
                            ),
                            title: Text(
                              item.word ?? item.rawLabel,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              item.meaningVi ?? 'Chưa có bài học lớp 6',
                            ),
                            trailing: Text(
                              '${(item.confidence * 100).round()}% • ${item.scanMode}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
            ),

            const SizedBox(height: 16),
            const Text(
              'Cài đặt học tập & Quyền riêng tư',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.record_voice_over_outlined),
                    title: const Text('Giọng phát âm tiếng Anh'),
                    trailing: DropdownButton<String>(
                      value: (user?.settings.voice == 'en-GB')
                          ? 'en-GB'
                          : 'en-US',
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: 'en-US',
                          child: Text('Anh - Mỹ (en-US)'),
                        ),
                        DropdownMenuItem(
                          value: 'en-GB',
                          child: Text('Anh - Anh (en-GB)'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) _updateVoice(v);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.speed_outlined),
                        const SizedBox(width: 14),
                        const Text('Tốc độ đọc'),
                        Expanded(
                          child: Slider(
                            value: (user?.settings.speechRate ?? 0.9)
                                .clamp(0.6, 1.3),
                            min: 0.6,
                            max: 1.3,
                            divisions: 7,
                            label:
                                '${(user?.settings.speechRate ?? 0.9).toStringAsFixed(1)}x',
                            onChanged: _updateSpeechRate,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Địa chỉ Backend API'),
                    subtitle: Text(_serverUrl),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: _editServerUrl,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cloud_download_outlined),
                    title: const Text('Gói ngoại tuyến & Đồng bộ (SCAN-08)'),
                    subtitle: Text(
                      pendingSyncAsync.maybeWhen(
                        data: (count) => count > 0
                            ? 'Có $count lượt quét ngoại tuyến chờ đồng bộ lên máy chủ.'
                            : 'Tải sẵn toàn bộ từ vựng & bảng nhãn YOLO để quét không cần mạng.',
                        orElse: () => 'Tải sẵn gói học liệu ngoại tuyến.',
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final repo = ref.read(repositoryProvider);
                        final synced = await repo.syncPendingOfflineScans();
                        final bundle = await repo.fetchAndCacheOfflineBundle();
                        ref.invalidate(pendingOfflineScansCountProvider);
                        ref.invalidate(scanHistoryProvider);
                        ref.invalidate(progressProvider);
                        if (!mounted) return;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              bundle != null
                                  ? 'Đã cập nhật gói ngoại tuyến (${bundle.vocabularies.length} từ, ${bundle.labelMappings.length} nhãn YOLO)${synced > 0 ? " và đồng bộ $synced lượt quét" : ""}!'
                                  : 'Không kết nối được máy chủ để cập nhật gói ngoại tuyến.',
                            ),
                            backgroundColor: bundle != null
                                ? AppTheme.success
                                : AppTheme.warning,
                          ),
                        );
                      },
                      child: const Text('Đồng bộ'),
                    ),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(
                      Icons.verified_user_outlined,
                      color: AppTheme.success,
                    ),
                    title: Text('Quyền riêng tư học sinh'),
                    subtitle: Text(
                      'Ứng dụng không lưu ảnh camera hoặc âm thanh thô của bạn lên máy chủ theo mặc định.',
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_forever_outlined,
                      color: AppTheme.danger,
                    ),
                    title: const Text(
                      'Xóa tài khoản & toàn bộ dữ liệu',
                      style: TextStyle(
                        color: AppTheme.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: _confirmDeleteAccount,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsSection(ProgressSummary prog) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.85,
      children: [
        _StatTile(
          label: 'Từ đã học',
          value: '${prog.learnedCount}/${prog.totalVocabularies}',
          icon: Icons.menu_book_rounded,
          color: AppTheme.primary,
        ),
        _StatTile(
          label: 'Điểm trắc nghiệm',
          value: '${prog.totalQuizPoints} đ',
          icon: Icons.stars_rounded,
          color: AppTheme.accent,
        ),
        _StatTile(
          label: 'Lượt quét AI',
          value: '${prog.totalScans}',
          icon: Icons.camera_alt_rounded,
          color: AppTheme.secondary,
        ),
        _StatTile(
          label: 'Tỷ lệ đúng Quiz',
          value: prog.accuracyPercent != null
              ? '${prog.accuracyPercent!.toStringAsFixed(0)}%'
              : 'Chưa có',
          icon: Icons.track_changes_rounded,
          color: AppTheme.success,
        ),
      ],
    );
  }

  Widget _buildRewardsGrid(List<RewardModel> rewards) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: rewards.map((r) {
        return Chip(
          avatar: Icon(
            r.earned ? Icons.emoji_events_rounded : Icons.lock_outline,
            size: 18,
            color: r.earned ? AppTheme.accent : Colors.grey,
          ),
          label: Text(
            r.nameVi,
            style: TextStyle(
              fontWeight: r.earned ? FontWeight.w700 : FontWeight.w400,
              color: r.earned ? AppTheme.textPrimary : Colors.grey.shade600,
            ),
          ),
          backgroundColor: r.earned ? const Color(0xFFFEF3C7) : Colors.white,
        );
      }).toList(),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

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
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

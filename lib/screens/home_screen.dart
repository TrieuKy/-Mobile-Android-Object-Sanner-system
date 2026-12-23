import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../models/app_models.dart';
import '../providers/app_providers.dart';
import 'learn/topic_detail_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  IconData _iconForTopic(String iconName) {
    switch (iconName) {
      case 'school':
        return Icons.school_rounded;
      case 'home':
        return Icons.home_rounded;
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'pets':
        return Icons.pets_rounded;
      case 'park':
        return Icons.park_rounded;
      case 'wb_sunny':
        return Icons.wb_sunny_rounded;
      default:
        return Icons.book_rounded;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final topicsAsync = ref.watch(topicsProvider);
    final progressAsync = ref.watch(progressProvider);
    final missionsAsync = ref.watch(missionsProvider);
    final recAsync = ref.watch(recommendationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'English Vision 6',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Text(
              'Xin chào, ${user?.username ?? "bạn nhỏ"}!',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              ref.invalidate(topicsProvider);
              ref.invalidate(progressProvider);
              ref.invalidate(missionsProvider);
              ref.invalidate(recommendationsProvider);
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Làm mới',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(topicsProvider);
          ref.invalidate(progressProvider);
          ref.invalidate(missionsProvider);
          ref.invalidate(recommendationsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Hero Camera + YOLO Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1D4ED8), Color(0xFF0D9488)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.center_focus_strong_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Học tiếng Anh qua Camera AI',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Đưa camera vào đồ vật quanh em — AI YOLO nhận diện nhiều vật thể cùng lúc, chạm vào từng khung để xem nghĩa, nghe phát âm và làm bài tập!',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppTheme.primary,
                          ),
                          onPressed: () {
                            ref.read(mainTabIndexProvider.notifier).state = 1;
                          },
                          icon: const Icon(Icons.camera_alt_rounded),
                          label: const Text('Bắt đầu quét ngay'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: () {
                          ref.read(mainTabIndexProvider.notifier).state = 2;
                        },
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Ôn tập'),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // FR17: Personalized Daily Recommendations
            recAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rec) => Card(
                color: const Color(0xFFF0FDF4),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: AppTheme.secondary,
                            size: 20,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Gợi ý học hôm nay (Cá nhân hóa)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        rec.reasonVi,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.textSecondary,
                          height: 1.35,
                        ),
                      ),
                      if (rec.scannableSuggestions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: rec.scannableSuggestions.map((v) {
                            return ActionChip(
                              avatar: Text(v.visualEmoji),
                              label: Text('Quét: ${v.word}'),
                              onPressed: () {
                                ref.read(mainTabIndexProvider.notifier).state =
                                    1;
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      if (rec.suggestedTopic != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TopicDetailScreen(
                                    topic: rec.suggestedTopic!,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: Text(
                              'Học chủ đề ${rec.suggestedTopic!.nameEn}',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Daily Goal Progress Card
            progressAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (prog) {
                final ratio = prog.dailyGoal == 0
                    ? 0.0
                    : (prog.todayLearnedCount / prog.dailyGoal).clamp(0.0, 1.0);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              color: AppTheme.accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Mục tiêu hôm nay: ${prog.todayLearnedCount}/${prog.dailyGoal} từ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            if (prog.dueReviewCount > 0)
                              Text(
                                '${prog.dueReviewCount} từ cần ôn',
                                style: const TextStyle(
                                  color: AppTheme.warning,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 16),

            // SCAN-05 Camera Missions Carousel
            missionsAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (missions) {
                if (missions.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nhiệm vụ săn đồ vật (Camera)',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: missions.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final m = missions[idx];
                          return SizedBox(
                            width: 210,
                            child: Card(
                              color: m.completed
                                  ? const Color(0xFFECFDF5)
                                  : Colors.white,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  ref
                                          .read(activeMissionProvider.notifier)
                                          .state =
                                      m;
                                  ref
                                          .read(mainTabIndexProvider.notifier)
                                          .state =
                                      1;
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            m.completed
                                                ? Icons.check_circle_rounded
                                                : Icons.radar_rounded,
                                            color: m.completed
                                                ? AppTheme.success
                                                : AppTheme.primary,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              m.titleEn,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        m.titleVi,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppTheme.textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        m.completed
                                            ? 'Đã hoàn thành'
                                            : '+${m.rewardPoints} điểm • Nhấn để quét',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: m.completed
                                              ? AppTheme.success
                                              : AppTheme.secondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),

            // 6 Grade 6 Topics Grid
            const Text(
              'Chủ đề tiếng Anh lớp 6',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            topicsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text('Không tải được danh sách chủ đề: $err'),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () => ref.invalidate(topicsProvider),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (data) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.fromCache)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Đang hiển thị dữ liệu đã lưu ngoại tuyến.',
                        style: TextStyle(
                          color: Colors.amber.shade900,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: data.topics.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.08,
                        ),
                    itemBuilder: (context, idx) {
                      final TopicModel topic = data.topics[idx];
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TopicDetailScreen(topic: topic),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primarySoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    _iconForTopic(topic.iconName),
                                    color: AppTheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  topic.nameEn,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  topic.nameVi,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Text(
                                      '${topic.learnedCount}/${topic.vocabularyCount} từ',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '📷 ${topic.scannableCount}',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: topic.progressRatio,
                                  minHeight: 5,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

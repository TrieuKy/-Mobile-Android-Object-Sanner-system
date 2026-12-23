import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import 'home_screen.dart';
import 'profile/profile_screen.dart';
import 'review/review_screen.dart';
import 'scan/scan_screen.dart';

class MainShellScreen extends ConsumerWidget {
  final bool autoInitializeCamera;

  const MainShellScreen({super.key, this.autoInitializeCamera = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabIndex = ref.watch(mainTabIndexProvider);

    Widget body;
    switch (tabIndex) {
      case 0:
        body = const HomeScreen();
      case 1:
        // Mount ScanScreen only while active so Android camera is released immediately when leaving tab (FR02 / Section 5).
        body = ScanScreen(autoInitialize: autoInitializeCamera);
      case 2:
        body = const ReviewScreen();
      case 3:
      default:
        body = const ProfileScreen();
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabIndex,
        onDestinationSelected: (idx) {
          ref.read(mainTabIndexProvider.notifier).state = idx;
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.center_focus_strong_outlined),
            selectedIcon: Icon(Icons.center_focus_strong_rounded),
            label: 'Quét AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.replay_circle_filled_outlined),
            selectedIcon: Icon(Icons.replay_circle_filled_rounded),
            label: 'Ôn tập',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Tiến độ',
          ),
        ],
      ),
    );
  }
}

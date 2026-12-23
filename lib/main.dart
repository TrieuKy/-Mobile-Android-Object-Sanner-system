import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'providers/app_providers.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/main_shell_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: EnglishVisionApp()));
}

class EnglishVisionApp extends ConsumerWidget {
  final bool autoInitializeCamera;

  const EnglishVisionApp({super.key, this.autoInitializeCamera = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);

    Widget home;
    switch (auth.status) {
      case AuthStatus.loading:
        home = const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 14),
                Text('Đang khởi động English Vision 6...'),
              ],
            ),
          ),
        );
      case AuthStatus.unauthenticated:
        home = const AuthScreen();
      case AuthStatus.authenticated:
        home = MainShellScreen(autoInitializeCamera: autoInitializeCamera);
    }

    return MaterialApp(
      title: 'English Vision 6',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      home: home,
    );
  }
}

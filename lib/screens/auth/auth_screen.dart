import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegister = false;
  bool _obscurePassword = true;
  String _currentServerUrl = '';

  @override
  void initState() {
    super.initState();
    _loadServerUrl();
  }

  Future<void> _loadServerUrl() async {
    final url = await ref.read(tokenStorageProvider).getBaseUrl();
    if (mounted) {
      setState(() => _currentServerUrl = url);
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final notifier = ref.read(authProvider.notifier);
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (_isRegister) {
      await notifier.register(username, password);
    } else {
      await notifier.login(username, password);
    }
  }

  Future<void> _openServerConfigDialog() async {
    final controller = TextEditingController(text: _currentServerUrl);
    bool testing = false;
    String? testResult;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Địa chỉ Backend API'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Android Emulator dùng http://10.0.2.2:8000.\n'
                'Điện thoại thật dùng IP LAN máy tính (VD: http://192.168.1.10:8000).',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://10.0.2.2:8000',
                ),
                keyboardType: TextInputType.url,
              ),
              if (testResult != null) ...[
                const SizedBox(height: 10),
                Text(
                  testResult!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: testResult!.startsWith('Kết nối thành công')
                        ? AppTheme.success
                        : AppTheme.danger,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDialogState(() {
                        testing = true;
                        testResult = null;
                      });
                      await ref
                          .read(tokenStorageProvider)
                          .setBaseUrl(controller.text);
                      final ok = await ref.read(apiClientProvider).checkHealth();
                      setDialogState(() {
                        testing = false;
                        testResult = ok
                            ? 'Kết nối thành công tới Backend!'
                            : 'Không kết nối được. Hãy kiểm tra Backend đã chạy chưa.';
                      });
                    },
              child: Text(testing ? 'Đang kiểm tra...' : 'Kiểm tra'),
            ),
            FilledButton(
              onPressed: () async {
                await ref
                    .read(tokenStorageProvider)
                    .setBaseUrl(controller.text);
                await _loadServerUrl();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.primarySoft,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Icon(
                      Icons.center_focus_strong_rounded,
                      size: 48,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'English Vision 6',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Quét vật thể quanh em bằng camera AI YOLO để học từ vựng tiếng Anh lớp 6!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Đăng nhập'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Đăng ký mới'),
                                ),
                              ],
                              selected: {_isRegister},
                              onSelectionChanged: (v) {
                                setState(() => _isRegister = v.first);
                              },
                            ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _usernameController,
                              decoration: const InputDecoration(
                                labelText: 'Tên đăng nhập (không cần tên thật)',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              textInputAction: TextInputAction.next,
                              validator: (val) {
                                final s = (val ?? '').trim();
                                if (s.length < 3) {
                                  return 'Tên đăng nhập ít nhất 3 ký tự.';
                                }
                                if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(s)) {
                                  return 'Chỉ dùng chữ cái, số và ký tự _ . -';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              decoration: InputDecoration(
                                labelText: 'Mật khẩu',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (val) {
                                if ((val ?? '').length < 6) {
                                  return 'Mật khẩu ít nhất 6 ký tự.';
                                }
                                return null;
                              },
                            ),

                            if (auth.errorMessage != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  auth.errorMessage!,
                                  style: const TextStyle(
                                    color: AppTheme.danger,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: auth.isBusy ? null : _submit,
                              child: auth.isBusy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(_isRegister ? 'Tạo tài khoản' : 'Đăng nhập'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: _openServerConfigDialog,
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: Text(
                      'Cấu hình Server API (${_currentServerUrl.isEmpty ? "..." : _currentServerUrl})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'An toàn cho học sinh: không yêu cầu tên thật, vị trí hay ảnh khuôn mặt.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

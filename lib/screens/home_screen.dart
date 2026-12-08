import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import 'detection_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      appBar: AppBar(
        title: const Text(AppConstants.appName),
        centerTitle: true,
        backgroundColor: AppConstants.backgroundColor,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.defaultPadding),
          child: Column(
            children: [
              const SizedBox(height: 32),

              // Biểu tượng ứng dụng.
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: AppConstants.surfaceColor,
                  borderRadius: BorderRadius.circular(32),
                ),
                child: const Icon(
                  Icons.document_scanner_outlined,
                  size: 72,
                  color: AppConstants.accentColor,
                ),
              ),

              const SizedBox(height: 32),

              // Tiêu đề.
              const Text(
                AppConstants.appTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppConstants.textPrimary,
                ),
              ),

              const SizedBox(height: 12),

              // Mô tả ứng dụng.
              const Text(
                AppConstants.appDescription,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: AppConstants.textSecondary,
                ),
              ),

              const SizedBox(height: 32),

              // Các nhóm vật thể được hỗ trợ.
              const Row(
                children: [
                  Expanded(
                    child: _CategoryCard(
                      icon: Icons.person_outline,
                      title: 'Con người',
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: _CategoryCard(icon: Icons.pets, title: 'Động vật'),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: _CategoryCard(
                      icon: Icons.inventory_2_outlined,
                      title: 'Đồ vật',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 40),

              // Nút mở màn hình nhận diện.
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DetectionScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text(
                    'Bắt đầu quét',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppConstants.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        AppConstants.borderRadius,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: AppConstants.textSecondary,
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'AI xử lý trực tiếp trên thiết bị',
                      style: TextStyle(
                        color: AppConstants.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Widget hiển thị từng nhóm vật thể.
class _CategoryCard extends StatelessWidget {
  final IconData icon;
  final String title;

  const _CategoryCard({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 18),
      decoration: BoxDecoration(
        color: AppConstants.surfaceColor,
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: AppConstants.accentColor),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppConstants.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/api_client.dart';
import '../core/storage/token_storage.dart';
import '../models/app_models.dart';
import '../repositories/english_vision_repository.dart';
import '../services/tts_service.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(storage: ref.watch(tokenStorageProvider)),
);

final repositoryProvider = Provider<EnglishVisionRepository>(
  (ref) => EnglishVisionRepository(
    apiClient: ref.watch(apiClientProvider),
    storage: ref.watch(tokenStorageProvider),
  ),
);

final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = TtsService(
    repository: ref.watch(repositoryProvider),
    apiClient: ref.watch(apiClientProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

enum AuthStatus { loading, unauthenticated, authenticated }

class AuthState {
  final AuthStatus status;
  final UserProfile? user;
  final String? errorMessage;
  final bool isBusy;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.errorMessage,
    this.isBusy = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    UserProfile? user,
    String? errorMessage,
    bool clearError = false,
    bool? isBusy,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final EnglishVisionRepository repository;
  final TokenStorage storage;

  AuthNotifier({required this.repository, required this.storage})
    : super(const AuthState());

  Future<void> restoreSession() async {
    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    final token = await storage.getAccessToken();
    if (token == null || token.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    try {
      final user = await repository.getMe();
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      await storage.clearTokens();
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<bool> login(String username, String password) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final session = await repository.login(
        username: username,
        password: password,
      );
      state = AuthState(
        status: AuthStatus.authenticated,
        user: session.user,
        isBusy: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isBusy: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> register(String username, String password) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final session = await repository.register(
        username: username,
        password: password,
      );
      state = AuthState(
        status: AuthStatus.authenticated,
        user: session.user,
        isBusy: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isBusy: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<void> updateSettings(UserSettingsModel updated) async {
    final saved = await repository.updateSettings(updated);
    if (state.user != null) {
      state = state.copyWith(user: state.user!.copyWith(settings: saved));
    }
  }

  Future<void> logout() async {
    await repository.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> deleteAccount() async {
    await repository.deleteMyAccount();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final notifier = AuthNotifier(
    repository: ref.watch(repositoryProvider),
    storage: ref.watch(tokenStorageProvider),
  );
  notifier.restoreSession();
  return notifier;
});

final topicsProvider =
    FutureProvider<({List<TopicModel> topics, bool fromCache})>((ref) async {
      // Refresh whenever auth user changes
      ref.watch(authProvider.select((s) => s.user?.id));
      return ref.watch(repositoryProvider).getTopics();
    });

final progressProvider = FutureProvider<ProgressSummary>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getProgress();
});

final reviewQueueProvider = FutureProvider<List<ReviewQueueItem>>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getReviewQueue();
});

final missionsProvider = FutureProvider<List<MissionModel>>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getMissions();
});

final rewardsProvider = FutureProvider<List<RewardModel>>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getRewards();
});

final scanHistoryProvider = FutureProvider<List<ScanHistoryItem>>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getScanHistory();
});

final recommendationsProvider = FutureProvider<RecommendationModel>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getRecommendations();
});

final adminStatsProvider = FutureProvider<AdminStatsModel>((ref) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getAdminStats();
});

final adminLabelsProvider = FutureProvider<List<AdminDetectionLabelModel>>((
  ref,
) async {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(repositoryProvider).getAdminDetectionLabels();
});

final pendingOfflineScansCountProvider = FutureProvider<int>((ref) async {
  final list = await ref.watch(tokenStorageProvider).getPendingScans();
  return list.length;
});

/// Currently selected main tab index (0: Home, 1: Scan, 2: Review, 3: Progress)
final mainTabIndexProvider = StateProvider<int>((ref) => 0);

/// Active mission selected for SCAN-05 camera hunt
final activeMissionProvider = StateProvider<MissionModel?>((ref) => null);

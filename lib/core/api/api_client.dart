import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

class ApiException implements Exception {
  final int? statusCode;
  final String code;
  final String message;

  const ApiException({
    this.statusCode,
    required this.code,
    required this.message,
  });

  bool get isNetworkError => code == 'NETWORK_ERROR' || code == 'TIMEOUT';

  @override
  String toString() => message;
}

class ApiClient {
  final TokenStorage storage;
  final Dio dio;
  Future<bool>? _refreshFuture;

  ApiClient({required this.storage, Dio? customDio})
    : dio =
          customDio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 15),
            ),
          ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final baseUrl = await storage.getBaseUrl();
          options.baseUrl = '$baseUrl/api/v1';

          final skipAuth = options.extra['skipAuth'] == true;
          if (!skipAuth) {
            final token = await storage.getAccessToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final statusCode = error.response?.statusCode;
          final alreadyRetried = error.requestOptions.extra['retried'] == true;
          final skipAuth = error.requestOptions.extra['skipAuth'] == true;

          if (statusCode == 401 && !alreadyRetried && !skipAuth) {
            final refreshed = await _tryRefreshToken();
            if (refreshed) {
              final token = await storage.getAccessToken();
              final retryOpts = error.requestOptions;
              retryOpts.extra['retried'] = true;
              if (token != null) {
                retryOpts.headers['Authorization'] = 'Bearer $token';
              }
              try {
                final response = await dio.fetch<dynamic>(retryOpts);
                return handler.resolve(response);
              } catch (_) {}
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  Future<bool> _tryRefreshToken() async {
    if (_refreshFuture != null) {
      return _refreshFuture!;
    }
    _refreshFuture = _performRefresh();
    try {
      return await _refreshFuture!;
    } finally {
      _refreshFuture = null;
    }
  }

  Future<bool> _performRefresh() async {
    final refreshToken = await storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }
    try {
      final baseUrl = await storage.getBaseUrl();
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: '$baseUrl/api/v1',
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final resp = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = resp.data;
      if (data == null) return false;
      final newAccess = data['access_token'] as String?;
      final newRefresh = data['refresh_token'] as String?;
      if (newAccess == null || newRefresh == null) return false;
      await storage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );
      return true;
    } catch (_) {
      await storage.clearTokens();
      return false;
    }
  }

  Future<String> resolveMediaUrl(String relativeOrAbsolute) async {
    if (relativeOrAbsolute.startsWith('http://') ||
        relativeOrAbsolute.startsWith('https://')) {
      return relativeOrAbsolute;
    }
    final base = await storage.getBaseUrl();
    final path = relativeOrAbsolute.startsWith('/')
        ? relativeOrAbsolute
        : '/$relativeOrAbsolute';
    return '$base$path';
  }

  Future<bool> checkHealth() async {
    try {
      final baseUrl = await storage.getBaseUrl();
      final checkDio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      final res = await checkDio.get<Map<String, dynamic>>('$baseUrl/health');
      return res.statusCode == 200 && res.data?['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  ApiException mapError(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return const ApiException(
          code: 'TIMEOUT',
          message: 'Kết nối máy chủ quá thời gian. Vui lòng kiểm tra mạng và thử lại.',
        );
      }
      if (error.type == DioExceptionType.connectionError) {
        return const ApiException(
          code: 'NETWORK_ERROR',
          message: 'Không kết nối được tới máy chủ Backend. Hãy kiểm tra địa chỉ Server URL và Wi-Fi.',
        );
      }
      final statusCode = error.response?.statusCode;
      final data = error.response?.data;
      if (data is Map<String, dynamic>) {
        final err = data['error'];
        if (err is Map<String, dynamic>) {
          return ApiException(
            statusCode: statusCode,
            code: (err['code'] as String?) ?? 'API_ERROR',
            message:
                (err['message'] as String?) ?? 'Có lỗi xảy ra từ máy chủ.',
          );
        }
        if (data['detail'] is String) {
          return ApiException(
            statusCode: statusCode,
            code: 'API_ERROR',
            message: data['detail'] as String,
          );
        }
      }
      return ApiException(
        statusCode: statusCode,
        code: 'HTTP_${statusCode ?? "UNKNOWN"}',
        message: 'Yêu cầu thất bại (mã lỗi ${statusCode ?? "không xác định"}).',
      );
    }
    return ApiException(code: 'UNKNOWN', message: error.toString());
  }
}

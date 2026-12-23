import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_models.dart';

class TokenStorage {
  static const _kAccessToken = 'ev6_access_token';
  static const _kRefreshToken = 'ev6_refresh_token';
  static const _kBaseUrl = 'ev6_api_base_url';
  static const _kCachedTopics = 'ev6_cached_topics';
  static const _kCachedVocabPrefix = 'ev6_cached_vocab_';
  static const _kOfflineBundle = 'ev6_offline_bundle';
  static const _kPendingOfflineScans = 'ev6_pending_offline_scans';

  final FlutterSecureStorage _secureStorage;

  TokenStorage({FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static String get defaultBaseUrl {
    if (kIsWeb) return 'http://127.0.0.1:8000';
    try {
      if (Platform.isAndroid) {
        return 'http://10.0.2.2:8000';
      }
    } catch (_) {}
    return 'http://127.0.0.1:8000';
  }

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kBaseUrl);
    if (saved == null || saved.trim().isEmpty) {
      return defaultBaseUrl;
    }
    return saved.trim().replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    await prefs.setString(_kBaseUrl, normalized);
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    try {
      await _secureStorage.write(key: _kAccessToken, value: accessToken);
      await _secureStorage.write(key: _kRefreshToken, value: refreshToken);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAccessToken, accessToken);
      await prefs.setString(_kRefreshToken, refreshToken);
    }
  }

  Future<String?> getAccessToken() async {
    try {
      final val = await _secureStorage.read(key: _kAccessToken);
      if (val != null) return val;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kAccessToken);
  }

  Future<String?> getRefreshToken() async {
    try {
      final val = await _secureStorage.read(key: _kRefreshToken);
      if (val != null) return val;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kRefreshToken);
  }

  Future<void> clearTokens() async {
    try {
      await _secureStorage.delete(key: _kAccessToken);
      await _secureStorage.delete(key: _kRefreshToken);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessToken);
    await prefs.remove(_kRefreshToken);
  }

  // --- Offline Curriculum Cache (NFR04) ---
  Future<void> cacheTopics(List<TopicModel> topics) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(topics.map((t) => t.toJson()).toList());
    await prefs.setString(_kCachedTopics, encoded);
  }

  Future<List<TopicModel>> getCachedTopics() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCachedTopics);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => TopicModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> cacheTopicVocabularies(
    int topicId,
    List<VocabularyItem> vocabs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(vocabs.map((v) => v.toJson()).toList());
    await prefs.setString('$_kCachedVocabPrefix$topicId', encoded);
  }

  Future<List<VocabularyItem>> getCachedTopicVocabularies(int topicId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_kCachedVocabPrefix$topicId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveOfflineBundle(OfflineBundleModel bundle) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOfflineBundle, jsonEncode(bundle.toJson()));
  }

  Future<OfflineBundleModel?> getOfflineBundle() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kOfflineBundle);
    if (raw == null || raw.isEmpty) return null;
    try {
      return OfflineBundleModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<PendingOfflineScan>> getPendingScans() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kPendingOfflineScans);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => PendingOfflineScan.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> enqueuePendingScans(List<PendingOfflineScan> newItems) async {
    if (newItems.isEmpty) return;
    final current = await getPendingScans();
    current.addAll(newItems);
    // Bound queue to 200 items to keep local storage lean
    final bounded = current.length > 200
        ? current.sublist(current.length - 200)
        : current;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPendingOfflineScans,
      jsonEncode(bounded.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearPendingScans() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPendingOfflineScans);
  }

  Future<void> clearCurriculumCache() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(
      (k) =>
          k == _kCachedTopics ||
          k == _kOfflineBundle ||
          k == _kPendingOfflineScans ||
          k.startsWith(_kCachedVocabPrefix),
    );
    for (final key in keys.toList()) {
      await prefs.remove(key);
    }
  }
}

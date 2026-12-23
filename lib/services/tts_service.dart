import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../core/api/api_client.dart';
import '../repositories/english_vision_repository.dart';

class TtsSpeakOutcome {
  final bool success;
  final String? message;

  const TtsSpeakOutcome({required this.success, this.message});
}

/// Plays backend-synthesized MP3 audio when available, with seamless fallback
/// to on-device FlutterTts (FR06 / TC04).
class TtsService {
  final EnglishVisionRepository repository;
  final ApiClient apiClient;
  final FlutterTts _flutterTts = FlutterTts();
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _deviceTtsInitialized = false;

  TtsService({
    required this.repository,
    required this.apiClient,
  });

  Future<void> _initDeviceTts({
    required String voice,
    required double rate,
  }) async {
    if (!_deviceTtsInitialized) {
      await _flutterTts.awaitSpeakCompletion(false);
      _deviceTtsInitialized = true;
    }
    final lang = voice.startsWith('en-GB') ? 'en-GB' : 'en-US';
    await _flutterTts.setLanguage(lang);
    // FlutterTts speechRate scale is ~0.0..1.0 (0.5 is normal)
    await _flutterTts.setSpeechRate((rate * 0.52).clamp(0.25, 0.8));
    await _flutterTts.setPitch(1.0);
  }

  Future<TtsSpeakOutcome> speak(
    String text, {
    String voice = 'en-US',
    double rate = 0.9,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const TtsSpeakOutcome(success: false, message: 'Không có nội dung để đọc.');
    }

    await stop();

    // 1. Try backend TTS audio first
    try {
      final res = await repository.requestTts(
        text: trimmed,
        voice: voice,
        rate: rate,
      );
      if (!res.fallbackDeviceTts &&
          res.audioUrl != null &&
          res.audioUrl!.isNotEmpty) {
        final fullUrl = await apiClient.resolveMediaUrl(res.audioUrl!);
        await _audioPlayer.play(UrlSource(fullUrl));
        return const TtsSpeakOutcome(success: true);
      }
    } catch (_) {
      // Gracefully fall back to on-device TTS below
    }

    // 2. Fallback to device TTS
    try {
      await _initDeviceTts(voice: voice, rate: rate);
      final result = await _flutterTts.speak(trimmed);
      if (result == 1 || result == true) {
        return const TtsSpeakOutcome(success: true);
      }
    } catch (_) {}

    return const TtsSpeakOutcome(
      success: false,
      message:
          'Thiết bị chưa có gói giọng đọc tiếng Anh (TTS) và không kết nối được âm thanh máy chủ.',
    );
  }

  Future<void> stop() async {
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    try {
      await _flutterTts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _audioPlayer.dispose();
  }
}

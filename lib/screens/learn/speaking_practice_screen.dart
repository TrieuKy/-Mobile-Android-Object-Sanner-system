import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/app_providers.dart';

/// FR10 / TC07: Speaking Practice with Speech-to-Text (STT).
/// Strictly follows Section 4 business rule: verifies recognized transcript against
/// target word ONLY — never fabricates phonetic percentage scores.
class SpeakingPracticeScreen extends ConsumerStatefulWidget {
  final VocabularyItem vocabulary;
  final List<VocabularyItem>? playlist;
  final bool autoInitSpeech;

  const SpeakingPracticeScreen({
    super.key,
    required this.vocabulary,
    this.playlist,
    this.autoInitSpeech = true,
  });

  @override
  ConsumerState<SpeakingPracticeScreen> createState() =>
      _SpeakingPracticeScreenState();
}

class _SpeakingPracticeScreenState
    extends ConsumerState<SpeakingPracticeScreen> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  late final List<VocabularyItem> _words;
  int _index = 0;

  bool _speechAvailable = false;
  bool _isListening = false;
  bool _isVerifying = false;
  bool _micDenied = false;

  String _liveTranscript = '';
  String? _statusNote;
  SttVerifyResult? _result;

  VocabularyItem get _currentWord => _words[_index];

  @override
  void initState() {
    super.initState();
    _words = (widget.playlist != null && widget.playlist!.isNotEmpty)
        ? List<VocabularyItem>.from(widget.playlist!)
        : [widget.vocabulary];
    final foundIdx = _words.indexWhere((w) => w.id == widget.vocabulary.id);
    if (foundIdx >= 0) _index = foundIdx;
  }

  @override
  void dispose() {
    if (_isListening) {
      _speech.stop();
    }
    super.dispose();
  }

  Future<void> _speakSample({double? overrideRate}) async {
    final settings = ref.read(authProvider).user?.settings;
    final outcome = await ref.read(ttsServiceProvider).speak(
      _currentWord.word,
      voice: settings?.voice ?? 'en-US',
      rate: overrideRate ?? (settings?.speechRate ?? 0.9),
    );
    if (!outcome.success && mounted && outcome.message != null) {
      setState(() => _statusNote = outcome.message);
    }
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      if (_liveTranscript.trim().isNotEmpty) {
        await _verifyTranscript(_liveTranscript);
      } else {
        setState(() {
          _statusNote =
              'Chưa nhận dạng được giọng nói (có thể do môi trường ồn hoặc nói quá nhỏ). Hãy thử lại hoặc bỏ qua.';
        });
      }
      return;
    }

    setState(() {
      _statusNote = null;
      _result = null;
      _liveTranscript = '';
      _micDenied = false;
    });

    // FR10 / TC07: Request microphone permission gracefully
    try {
      final perm = await Permission.microphone.request();
      if (!perm.isGranted) {
        if (!mounted) return;
        setState(() {
          _micDenied = true;
          _statusNote =
              'Ứng dụng chưa có quyền Micro. Bạn có thể cấp quyền trong Cài đặt hoặc bỏ qua phần luyện nói để tiếp tục học từ.';
        });
        return;
      }
    } catch (_) {
      // Desktop / test environment where permission_handler is unavailable
    }

    try {
      if (!_speechAvailable) {
        _speechAvailable = await _speech.initialize(
          onError: (err) {
            if (!mounted) return;
            setState(() {
              _isListening = false;
              _statusNote =
                  'Không nghe rõ giọng nói (${err.errorMsg}). Hãy thử lại ở nơi yên tĩnh hơn hoặc bấm Bỏ qua.';
            });
          },
          onStatus: (status) {
            if (status == 'done' || status == 'notListening') {
              if (mounted && _isListening) {
                setState(() => _isListening = false);
                if (_liveTranscript.trim().isNotEmpty && _result == null) {
                  _verifyTranscript(_liveTranscript);
                }
              }
            }
          },
        );
      }

      if (!_speechAvailable) {
        if (!mounted) return;
        setState(() {
          _statusNote =
              'Thiết bị hiện chưa hỗ trợ dịch vụ nhận dạng giọng nói (Google Speech Services). Bạn có thể nghe từ mẫu và bấm Bỏ qua.';
        });
        return;
      }

      final settings = ref.read(authProvider).user?.settings;
      final localeId =
          (settings?.voice == 'en-GB') ? 'en_GB' : 'en_US';

      setState(() => _isListening = true);
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: localeId,
          listenFor: const Duration(seconds: 6),
          pauseFor: const Duration(seconds: 2),
        ),
        onResult: (res) {
          if (!mounted) return;
          setState(() => _liveTranscript = res.recognizedWords);
          if (res.finalResult) {
            setState(() => _isListening = false);
            _verifyTranscript(res.recognizedWords);
          }
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _statusNote =
            'Không thể khởi động nhận dạng giọng nói. Hãy thử lại hoặc bấm Bỏ qua.';
      });
    }
  }

  Future<void> _verifyTranscript(String transcript) async {
    if (_isVerifying) return;
    setState(() => _isVerifying = true);
    try {
      final res = await ref.read(repositoryProvider).verifySpokenWord(
        targetWord: _currentWord.word,
        recognizedText: transcript,
        vocabularyId: _currentWord.id,
      );
      if (res.matched) {
        ref.invalidate(progressProvider);
      }
      if (!mounted) return;
      setState(() {
        _result = res;
        _isVerifying = false;
      });
    } catch (_) {
      // Offline local transcript comparison fallback (still no fake % score)
      final normTarget = _currentWord.word
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
          .trim();
      final normRec = transcript
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
          .trim();
      final matched =
          normRec.isNotEmpty &&
          (normRec == normTarget ||
              normRec.split(RegExp(r'\s+')).contains(normTarget));
      if (!mounted) return;
      setState(() {
        _result = SttVerifyResult(
          matched: matched,
          targetWord: _currentWord.word,
          recognizedText: transcript,
          normalizedRecognized: normRec,
          feedbackVi: matched
              ? 'Tuyệt vời! Lời nói nhận dạng khớp với từ "${_currentWord.word}".'
              : 'Hệ thống nghe được "$transcript". Hãy nghe lại từ mẫu và thử nói lại nhé!',
        );
        _isVerifying = false;
      });
    }
  }

  void _nextOrSkip() {
    if (_isListening) {
      _speech.stop();
    }
    if (_index < _words.length - 1) {
      setState(() {
        _index++;
        _isListening = false;
        _liveTranscript = '';
        _statusNote = null;
        _result = null;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final word = _currentWord;
    final hasNext = _index < _words.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Luyện nói tiếng Anh (STT)'),
        actions: [
          if (_words.length > 1)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  '${_index + 1}/${_words.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Word Target Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      Text(
                        word.visualEmoji,
                        style: const TextStyle(fontSize: 48),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        word.word,
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${word.ipa}  •  ${word.meaningVi}',
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _speakSample(),
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('Nghe từ mẫu'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _speakSample(overrideRate: 0.65),
                            icon: const Icon(Icons.slow_motion_video_rounded),
                            label: const Text('Nghe chậm'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // Big Microphone Button (>= 48dp accessible target)
              Center(
                child: GestureDetector(
                  onTap: _isVerifying ? null : _toggleListening,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isListening ? AppTheme.danger : AppTheme.primary,
                      boxShadow: [
                        BoxShadow(
                          color: (_isListening
                                  ? AppTheme.danger
                                  : AppTheme.primary)
                              .withValues(alpha: 0.32),
                          blurRadius: _isListening ? 24 : 12,
                          spreadRadius: _isListening ? 6 : 1,
                        ),
                      ],
                    ),
                    child: Icon(
                      _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isListening
                    ? 'Đang lắng nghe... Hãy đọc to từ "${word.word}"'
                    : 'Nhấn micro và đọc to từ tiếng Anh ở trên',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),

              if (_liveTranscript.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  color: AppTheme.primarySoft,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        const Text(
                          'Lời nói hệ thống nhận dạng được:',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '"$_liveTranscript"',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              if (_isVerifying) ...[
                const SizedBox(height: 14),
                const Center(child: CircularProgressIndicator()),
              ],

              if (_result != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _result!.matched
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _result!.matched
                          ? AppTheme.success
                          : AppTheme.warning,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _result!.matched
                            ? Icons.check_circle_rounded
                            : Icons.info_outline_rounded,
                        color: _result!.matched
                            ? AppTheme.success
                            : AppTheme.warning,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _result!.feedbackVi,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_statusNote != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_statusNote!, style: const TextStyle(height: 1.4)),
                      if (_micDenied) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () => openAppSettings(),
                          icon: const Icon(Icons.settings_outlined),
                          label: const Text('Mở cài đặt quyền Micro'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),
              const Text(
                'Lưu ý: Nhận dạng giọng nói (STT) chỉ đối chiếu từ nhận dạng được với từ mục tiêu để hỗ trợ luyện đọc, không chấm điểm phần trăm phát âm và không lưu âm thanh của bạn.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),

              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isListening ? null : _toggleListening,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Thử lại'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _nextOrSkip,
                      icon: Icon(
                        hasNext ? Icons.skip_next_rounded : Icons.check_rounded,
                      ),
                      label: Text(hasNext ? 'Bỏ qua / Từ tiếp' : 'Hoàn tất'),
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

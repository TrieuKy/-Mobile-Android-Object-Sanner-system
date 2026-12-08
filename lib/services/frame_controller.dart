class FrameController {
  final Duration minimumInterval;

  final Stopwatch _clock = Stopwatch()..start();

  bool _isProcessing = false;
  bool _isEnabled = true;

  int? _lastFrameTime;

  int _receivedFrames = 0;
  int _processedFrames = 0;
  int _skippedFrames = 0;

  FrameController({this.minimumInterval = const Duration(milliseconds: 300)});

  bool get isProcessing => _isProcessing;

  bool get isEnabled => _isEnabled;

  int get receivedFrames => _receivedFrames;

  int get processedFrames => _processedFrames;

  int get skippedFrames => _skippedFrames;

  // Kiem tra frame co duoc phep xu ly hay khong.
  bool tryStartProcessing() {
    _receivedFrames++;

    if (!_isEnabled || _isProcessing) {
      _skippedFrames++;
      return false;
    }

    final now = _clock.elapsedMicroseconds;
    final lastTime = _lastFrameTime;

    if (lastTime != null && now - lastTime < minimumInterval.inMicroseconds) {
      _skippedFrames++;
      return false;
    }

    _isProcessing = true;
    _lastFrameTime = now;

    return true;
  }

  // Danh dau ket thuc xu ly frame.
  void finishProcessing({bool success = true}) {
    if (!_isProcessing) return;

    _isProcessing = false;

    if (success) {
      _processedFrames++;
    }
  }

  // Tam dung nhan dien.
  void pause() {
    _isEnabled = false;
  }

  // Tiep tuc nhan dien.
  void resume() {
    _isEnabled = true;
    _lastFrameTime = null;
  }

  // Dat lai thong ke khi khong co frame dang xu ly.
  void reset() {
    if (_isProcessing) {
      throw StateError('Cannot reset while processing a frame.');
    }

    _lastFrameTime = null;
    _receivedFrames = 0;
    _processedFrames = 0;
    _skippedFrames = 0;
  }
}

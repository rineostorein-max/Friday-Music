// One occurrence of a track. Only bounded, forward playhead progress while the
// player was ready and playing contributes to this session.
class FridayValidPlay {
  FridayValidPlay(this.song);

  final Map song;
  static const minimumListening = Duration(seconds: 20);

  Duration? _lastPosition;
  Duration? _lastSampleAt;
  Duration _listened = Duration.zero;
  bool qualified = false;

  void interrupt() {
    _lastPosition = null;
    _lastSampleAt = null;
  }

  /// Reports qualification exactly once. [sampleAt] is a monotonic clock.
  bool sample(Duration position, Duration sampleAt, {double speed = 1}) {
    if (qualified) return false;
    final previousPosition = _lastPosition;
    final previousSampleAt = _lastSampleAt;
    _lastPosition = position;
    _lastSampleAt = sampleAt;
    if (previousPosition == null || previousSampleAt == null || speed <= 0) {
      return false;
    }
    final elapsed = sampleAt - previousSampleAt;
    final progress = position - previousPosition;
    if (elapsed <= Duration.zero || progress <= Duration.zero) return false;
    final played = Duration(
      microseconds: (progress.inMicroseconds / speed).round(),
    );
    // Reject jumps (seeks) rather than allowing them to satisfy the threshold.
    if (played > elapsed + const Duration(milliseconds: 250)) return false;
    _listened += played < elapsed ? played : elapsed;
    if (_listened < minimumListening) return false;
    return qualified = true;
  }
}

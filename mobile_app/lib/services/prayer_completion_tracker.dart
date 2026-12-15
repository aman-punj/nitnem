/// Tracks active engagement time and top-to-bottom coverage for a single
/// prayer session so daily streaks only count genuinely completed prayers.
class PrayerCompletionTracker {
  PrayerCompletionTracker({
    required this.prayerId,
    required int totalSegments,
    Duration? audioDuration,
    this.secondsPerLineFallback = 4.0,
    this.requiredDurationRatio = 0.6,
    DateTime Function()? nowProvider,
  })  : _totalSegments = totalSegments,
        _audioDuration = audioDuration,
        _now = nowProvider ?? DateTime.now;

  final String prayerId;
  final double secondsPerLineFallback;
  final double requiredDurationRatio;
  final DateTime Function() _now;

  int _totalSegments;
  Duration? _audioDuration;

  Duration _accumulatedActive = Duration.zero;
  DateTime? _activeStartedAt;

  bool startedAtTop = false;
  bool reachedBottom = false;
  bool audioCompleted = false;
  bool isCompleted = false;

  int get totalSegments => _totalSegments;
  Duration? get audioDuration => _audioDuration;

  void updateSegmentsCount(int count) {
    if (count > 0) {
      _totalSegments = count;
    }
  }

  void updateAudioDuration(Duration duration) {
    if (duration > Duration.zero) {
      _audioDuration = duration;
    }
  }

  /// Reference length of the prayer: audio duration if available, otherwise a
  /// lightweight line-count estimate.
  Duration get referenceDuration {
    if (_audioDuration != null && _audioDuration! > Duration.zero) {
      return _audioDuration!;
    }
    if (_totalSegments > 0) {
      return Duration(
        milliseconds: (_totalSegments * secondsPerLineFallback * 1000).round(),
      );
    }
    return Duration.zero;
  }

  /// Minimum active time required (~60% of [referenceDuration]).
  Duration get requiredActiveDuration {
    final ref = referenceDuration;
    if (ref <= Duration.zero) return Duration.zero;
    return Duration(
      milliseconds: (ref.inMilliseconds * requiredDurationRatio).round(),
    );
  }

  void setActive(bool active) {
    if (isCompleted) {
      _flushActive();
      return;
    }
    if (active) {
      _activeStartedAt ??= _now();
    } else {
      _flushActive();
    }
  }

  void _flushActive() {
    if (_activeStartedAt == null) return;
    final delta = _now().difference(_activeStartedAt!);
    if (!delta.isNegative) {
      _accumulatedActive += delta;
    }
    _activeStartedAt = null;
  }

  Duration get activeElapsed {
    if (_activeStartedAt == null) return _accumulatedActive;
    final delta = _now().difference(_activeStartedAt!);
    return delta.isNegative ? _accumulatedActive : _accumulatedActive + delta;
  }

  Duration get remainingRequiredTime {
    final rem = requiredActiveDuration - activeElapsed;
    return rem.isNegative ? Duration.zero : rem;
  }

  bool get hasEnoughActiveTime {
    final req = requiredActiveDuration;
    if (req <= Duration.zero) return false;
    return activeElapsed >= req;
  }

  /// Segment index at which the user is considered to be approaching the end
  /// (within the last 10 lines for full prayers, scaled for very short texts).
  int get bottomThreshold {
    if (_totalSegments <= 0) return -1;
    final minBound = (_totalSegments * 0.7).floor();
    return (_totalSegments - 10).clamp(minBound, _totalSegments - 1);
  }

  void recordVisibleBounds({
    required int minVisibleSegment,
    required int maxVisibleSegment,
    bool sawTop = false,
    bool sawBottom = false,
  }) {
    if (_totalSegments <= 0) return;
    final topThreshold = _totalSegments <= 3 ? _totalSegments - 1 : 2;
    if (sawTop || (minVisibleSegment >= 0 && minVisibleSegment <= topThreshold)) {
      startedAtTop = true;
    }
    final threshold = bottomThreshold;
    if (sawBottom || (threshold >= 0 && maxVisibleSegment >= threshold)) {
      reachedBottom = true;
    }
  }

  void recordAudioProgress({
    required Duration position,
    required Duration total,
    required bool completed,
    int? currentSegment,
  }) {
    if (total > Duration.zero) {
      updateAudioDuration(total);
    }
    final isNearStart = position <= const Duration(seconds: 15) ||
        (total > Duration.zero &&
            position.inMilliseconds <= total.inMilliseconds * 0.1);
    if (isNearStart) {
      startedAtTop = true;
    }
    final threshold = bottomThreshold;
    if (currentSegment != null && threshold >= 0 && currentSegment >= threshold) {
      reachedBottom = true;
    }
    final isNearEnd = total > Duration.zero &&
        position.inMilliseconds >= (total.inMilliseconds * 0.97).round();
    if (completed || isNearEnd) {
      audioCompleted = true;
      reachedBottom = true;
    }
  }

  /// Returns `true` the first time this session satisfies completion criteria.
  bool checkAndMarkCompleted() {
    if (isCompleted) return false;
    if (referenceDuration <= Duration.zero) return false;
    if (!hasEnoughActiveTime) return false;

    final finished = audioCompleted || (startedAtTop && reachedBottom);
    if (!finished) return false;

    isCompleted = true;
    _flushActive();
    return true;
  }
}

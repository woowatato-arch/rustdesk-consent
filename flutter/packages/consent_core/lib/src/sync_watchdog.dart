import 'dart:async';

/// Fail-closed policy for live sessions: while a session is live, if no sync
/// has succeeded for [maxGap] (counted from the later of the last success
/// and the session start), [onStale] is called on every [checkEvery] tick.
class SyncWatchdog {
  SyncWatchdog({
    required this.onStale,
    DateTime Function()? now,
    this.maxGap = const Duration(seconds: 20),
    this.checkEvery = const Duration(seconds: 5),
  }) : _now = now ?? DateTime.now;

  final void Function() onStale;
  final DateTime Function() _now;
  final Duration maxGap;
  final Duration checkEvery;

  DateTime? _lastOk;
  DateTime? _since;
  Timer? _timer;

  void recordSuccess() => _lastOk = _now();

  /// A session became live. Idempotent while already running.
  void sessionStarted() {
    if (_timer != null) return;
    _since = _now();
    _timer = Timer.periodic(checkEvery, (_) => check());
  }

  void sessionEnded() {
    _timer?.cancel();
    _timer = null;
    _since = null;
  }

  bool get isStale {
    final since = _since;
    if (since == null) return false;
    final last = _lastOk;
    final base = last != null && last.isAfter(since) ? last : since;
    return _now().difference(base) >= maxGap;
  }

  void check() {
    if (isStale) onStale();
  }
}

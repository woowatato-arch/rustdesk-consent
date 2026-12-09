import 'dart:async';

/// A self-rescheduling periodic loop with exactly one live chain.
/// Each [start] begins a new generation; an in-flight tick from an older
/// generation (or after [stop]) never reschedules.
class SyncLoop {
  SyncLoop({required this.tick, required this.interval});

  final Future<void> Function() tick;
  final Duration Function() interval;

  Timer? _timer;
  int _gen = 0;

  bool get running => _timer != null;

  void start() {
    _timer?.cancel();
    final gen = ++_gen;
    _timer = Timer(Duration.zero, () => _run(gen));
  }

  void stop() {
    _gen++;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _run(int gen) async {
    try {
      await tick();
    } catch (_) {
      // tick is responsible for its own errors; keep the chain alive.
    }
    if (gen != _gen) return;
    _timer = Timer(interval(), () => _run(gen));
  }
}

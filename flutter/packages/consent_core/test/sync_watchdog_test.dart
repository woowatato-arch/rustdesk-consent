import 'package:consent_core/consent_core.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

void main() {
  const s = Duration(seconds: 1);

  test('no session -> never fires', () {
    fakeAsync((fa) {
      var fired = 0;
      SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      fa.elapse(s * 120);
      expect(fired, 0);
    });
  });

  test('session with no successful sync for 20s -> fires', () {
    fakeAsync((fa) {
      var fired = 0;
      final w = SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      w.recordSuccess();
      w.sessionStarted();
      fa.elapse(s * 19);
      expect(fired, 0);
      expect(w.isStale, isFalse);
      fa.elapse(s * 1);
      expect(w.isStale, isTrue);
      fa.elapse(s * 5); // next check
      expect(fired, greaterThanOrEqualTo(1));
    });
  });

  test('closes within ~25s of the last good sync at the latest', () {
    fakeAsync((fa) {
      var firedAt = <Duration>[];
      final clock = fa.getClock(DateTime(2026));
      final start = clock.now();
      final w = SyncWatchdog(
          now: clock.now,
          onStale: () => firedAt.add(clock.now().difference(start)));
      w.recordSuccess();
      w.sessionStarted();
      fa.elapse(s * 30);
      expect(firedAt, isNotEmpty);
      expect(firedAt.first, lessThanOrEqualTo(s * 25));
      expect(firedAt.first, greaterThanOrEqualTo(s * 20));
    });
  });

  test('successful syncs keep it quiet', () {
    fakeAsync((fa) {
      var fired = 0;
      final w = SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      w.sessionStarted();
      for (var i = 0; i < 20; i++) {
        fa.elapse(s * 5);
        w.recordSuccess();
      }
      expect(fired, 0);
    });
  });

  test('old last-success at session start gets a fresh 20s grace', () {
    fakeAsync((fa) {
      var fired = 0;
      final w = SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      w.recordSuccess();
      fa.elapse(s * 50); // idle, cached ticket used for the prompt
      w.sessionStarted();
      fa.elapse(s * 15);
      expect(fired, 0);
      fa.elapse(s * 10);
      expect(fired, greaterThanOrEqualTo(1));
    });
  });

  test('never synced and session starts -> fires after 20s', () {
    fakeAsync((fa) {
      var fired = 0;
      final w = SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      w.sessionStarted();
      fa.elapse(s * 25);
      expect(fired, greaterThanOrEqualTo(1));
    });
  });

  test(
      'sessionEnded stops checking; sessionStarted twice keeps the first start',
      () {
    fakeAsync((fa) {
      var fired = 0;
      final w = SyncWatchdog(
          now: fa.getClock(DateTime(2026)).now, onStale: () => fired++);
      w.recordSuccess();
      w.sessionStarted();
      fa.elapse(s * 10);
      w.sessionStarted(); // must not extend the grace
      fa.elapse(s * 15);
      expect(fired, greaterThanOrEqualTo(1));
      w.sessionEnded();
      final before = fired;
      fa.elapse(s * 60);
      expect(fired, before);
      expect(w.isStale, isFalse);
    });
  });
}

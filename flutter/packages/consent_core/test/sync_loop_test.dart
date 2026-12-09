import 'dart:async';

import 'package:consent_core/consent_core.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

void main() {
  test('restart during an in-flight tick leaves a single chain', () {
    fakeAsync((fa) {
      var ticks = 0;
      final gate = <Completer<void>>[];
      final loop = SyncLoop(
        tick: () {
          ticks++;
          final c = Completer<void>();
          gate.add(c);
          return c.future;
        },
        interval: () => const Duration(seconds: 5),
      );
      loop.start();
      fa.flushMicrotasks();
      fa.elapse(Duration.zero);
      expect(ticks, 1);
      loop.start(); // restart while first tick still in flight
      fa.elapse(Duration.zero);
      expect(ticks, 2);
      gate[0].complete();
      gate[1].complete();
      fa.flushMicrotasks();
      ticks = 0;
      fa.elapse(const Duration(seconds: 5));
      expect(ticks, 1, reason: 'exactly one chain must remain');
      loop.stop();
      gate.last.complete();
      fa.elapse(const Duration(seconds: 30));
      fa.flushMicrotasks();
    });
  });

  test('stop during in-flight tick prevents rescheduling', () {
    fakeAsync((fa) {
      var ticks = 0;
      final c = Completer<void>();
      final loop = SyncLoop(
          tick: () {
            ticks++;
            return c.future;
          },
          interval: () => const Duration(seconds: 5));
      loop.start();
      fa.elapse(Duration.zero);
      loop.stop();
      c.complete();
      fa.elapse(const Duration(minutes: 1));
      expect(ticks, 1);
    });
  });

  test('interval is re-evaluated each cycle', () {
    fakeAsync((fa) {
      var ticks = 0;
      var d = const Duration(seconds: 60);
      final loop = SyncLoop(
          tick: () async => ticks++, interval: () => d);
      loop.start();
      fa.elapse(Duration.zero);
      expect(ticks, 1);
      d = const Duration(seconds: 5);
      fa.elapse(const Duration(seconds: 60));
      expect(ticks, 2);
      fa.elapse(const Duration(seconds: 5));
      expect(ticks, 3);
      loop.stop();
    });
  });
}

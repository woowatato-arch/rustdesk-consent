import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

void main() {
  test('keeps newest first and only the last 100', () {
    final log = ActivityLog();
    final t0 = DateTime.utc(2026, 12, 9);
    for (var i = 0; i < 105; i++) {
      log.add('e$i', at: t0.add(Duration(seconds: i)));
    }
    expect(log.entries.length, 100);
    expect(log.entries.first.text, 'e104');
    expect(log.entries.last.text, 'e5');
  });

  test('round-trips through json and ignores garbage', () {
    final log = ActivityLog()..add('연결 허용', at: DateTime.utc(2026, 12, 9, 1));
    final back = ActivityLog.decode(log.encode());
    expect(back.entries.single.text, '연결 허용');
    expect(back.entries.single.at, DateTime.utc(2026, 12, 9, 1));
    expect(ActivityLog.decode('not json').entries, isEmpty);
    expect(ActivityLog.decode(null).entries, isEmpty);
  });

  test('decode keeps at most 100', () {
    final log = ActivityLog();
    for (var i = 0; i < 100; i++) {
      log.add('e$i');
    }
    final raw = log.encode().replaceFirst('[', '[{"t":"2026-01-01T00:00:00.000Z","m":"x"},');
    expect(ActivityLog.decode(raw).entries.length, 100);
  });
}

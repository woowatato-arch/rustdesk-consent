import 'dart:convert';

class ActivityEntry {
  final DateTime at;
  final String text;
  const ActivityEntry(this.at, this.text);
}

/// Local, device-only work log (newest first), capped at [max] entries.
class ActivityLog {
  static const int max = 100;
  final List<ActivityEntry> _entries = [];

  List<ActivityEntry> get entries => List.unmodifiable(_entries);

  void add(String text, {DateTime? at}) {
    _entries.insert(0, ActivityEntry((at ?? DateTime.now()).toUtc(), text));
    if (_entries.length > max) _entries.removeRange(max, _entries.length);
  }

  void clear() => _entries.clear();

  String encode() => jsonEncode(_entries
      .map((e) => {'t': e.at.toIso8601String(), 'm': e.text})
      .toList());

  static ActivityLog decode(String? raw) {
    final log = ActivityLog();
    if (raw == null) return log;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return log;
      for (final e in list) {
        if (log._entries.length >= max) break;
        if (e is! Map) continue;
        final t = DateTime.tryParse('${e['t']}');
        final m = e['m'];
        if (t == null || m is! String) continue;
        log._entries.add(ActivityEntry(t.toUtc(), m));
      }
    } catch (_) {}
    return log;
  }
}

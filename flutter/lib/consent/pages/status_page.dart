import 'package:consent_core/consent_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/consent/consent_service.dart';
import 'package:flutter_hbb/mobile/pages/home_page.dart';

/// Android home while registered: who manages this phone, until when,
/// connection state, local work log, 끊기 and 동의 철회.
class StatusPage extends StatefulWidget {
  const StatusPage({super.key});

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  final svc = ConsentService.I;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    svc.syncNow();
  }

  String _time(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${formatLocalDate(l)} ${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }

  Future<void> _disconnect() async {
    await svc.closeAllConnections();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('연결을 끊었습니다.')));
    }
  }

  Future<void> _revoke() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('동의 철회'),
        content: const Text('정말 철회할까요? 바로 연결이 끊기고 관리자가 더 이상 접근할 수 없습니다.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('철회')),
        ],
      ),
    );
    if (yes != true || _busy) return;
    setState(() => _busy = true);
    try {
      await svc.revoke(); // registered -> false: ConsentHome shows RegisterPage
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('철회하지 못했습니다. 네트워크를 확인하고 다시 시도해 주세요.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('원격 관리(동의)')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ValueListenableBuilder<SyncResponse?>(
              valueListenable: svc.latest,
              builder: (_, r, __) => Card(
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.person),
                    title: const Text('관리자'),
                    subtitle: Text(r == null ? '확인 중…' : r.managerName),
                  ),
                  ListTile(
                    leading: const Icon(Icons.event),
                    title: const Text('동의 만료일'),
                    subtitle: Text(r == null
                        ? '확인 중…'
                        : '${formatLocalDate(r.consentExpiresAt)}까지'),
                  ),
                ]),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: svc.connected,
              builder: (_, on, __) => Card(
                child: ListTile(
                  leading: Icon(on ? Icons.cast_connected : Icons.cast,
                      color: on ? Colors.red : null),
                  title: Text(on ? '관리자가 원격 관리 중입니다' : '연결 없음'),
                  trailing: on
                      ? FilledButton(
                          onPressed: _disconnect, child: const Text('끊기'))
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('원격 지원 화면 열기'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => HomePage())),
            ),
            const SizedBox(height: 16),
            const Text('작업 기록', style: TextStyle(fontWeight: FontWeight.bold)),
            ValueListenableBuilder<List<ActivityEntry>>(
              valueListenable: svc.log,
              builder: (_, entries, __) => entries.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('기록이 없습니다.'))
                  : Column(
                      children: entries
                          .map((e) => ListTile(
                                dense: true,
                                title: Text(e.text),
                                subtitle: Text(_time(e.at)),
                              ))
                          .toList()),
            ),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: _busy ? null : _revoke,
            child: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('동의 철회'),
          ),
        ),
      );
}

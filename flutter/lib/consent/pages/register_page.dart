import 'dart:async';

import 'package:consent_core/consent_core.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/consent/consent_service.dart';
import 'package:flutter_hbb/consent/pages/status_page.dart';
import 'package:uni_links/uni_links.dart';

/// Shows [RegisterPage] until a device secret exists, then [StatusPage]
/// (which links to the normal RustDesk home).
class ConsentHome extends StatelessWidget {
  const ConsentHome({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: ConsentService.I.registered,
        builder: (_, ok, __) {
          if (!ok) {
            // Reset/revoked: drop anything pushed above home (e.g. HomePage).
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                Navigator.of(context).popUntil((r) => r.isFirst);
              }
            });
          }
          return ok ? const StatusPage() : const RegisterPage();
        },
      );
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _code = TextEditingController();
  StreamSubscription? _sub;
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initLinks();
  }

  Future<void> _initLinks() async {
    try {
      _applyLink(await getInitialLink());
      _sub = uriLinkStream.listen((u) => _applyLink(u?.toString()));
    } catch (_) {}
  }

  void _applyLink(String? link) {
    // Pre-fill only: the person must tap 등록 themselves.
    final c = registerLinkPrefill(link, done: _done);
    if (c != null && mounted) setState(() => _code.text = c);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _code.dispose();
    super.dispose();
  }

  String _message(Object e) {
    if (e is ConsentApiException) {
      if (e.status == 404) {
        return '코드를 찾을 수 없습니다. 다시 확인하거나, 동의 링크를 다시 열어 새 코드를 받으세요.';
      }
      if (e.status == 410) {
        return '이미 사용했거나 만료된 코드입니다. 동의 링크를 다시 열어 새 코드를 받으세요.';
      }
    }
    final detail = e.toString();
    return '등록하지 못했습니다. 네트워크를 확인하고 다시 시도해 주세요.\n(${detail.length > 120 ? detail.substring(0, 120) : detail})';
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      await ConsentService.I
          .register(code, info.model, info.version.release);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      _done ? _guide(context) : _registerForm(context);

  Widget _registerForm(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('원격 관리(동의)')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<String?>(
                valueListenable: ConsentService.I.endedReason,
                builder: (_, reason, __) => reason == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(reason,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
              ),
              const Text('동의 화면에 나온 등록 코드를 입력하세요.'),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: '등록 코드',
                  border: const OutlineInputBorder(),
                  errorText: _error,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('등록'),
              ),
            ],
          ),
        ),
      );

  Widget _guide(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('권한 안내')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: const [
            Text('원격 관리를 위해 아래 설정이 필요합니다.'),
            SizedBox(height: 16),
            _Step(1, '화면 녹화 허용', '원격 연결을 수락할 때 화면 공유(화면 녹화) 권한을 허용하세요.'),
            _Step(2, '접근성에서 입력 서비스 켜기',
                '설정 > 접근성에서 이 앱의 입력 서비스를 켜세요.'),
            _Step(3, '제한된 설정 허용 (일부 기기)',
                '접근성을 켤 수 없으면 설정 > 앱 > 이 앱 > ⋮ > "제한된 설정 허용"을 선택한 뒤 다시 시도하세요.'),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => ConsentService.I.onRegistered(),
            child: const Text('확인'),
          ),
        ),
      );
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final String body;
  const _Step(this.n, this.title, this.body);

  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(child: Text('$n')),
        title: Text(title),
        subtitle: Text(body),
      );
}

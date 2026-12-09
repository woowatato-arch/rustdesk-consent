import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

class FakeActions implements DeviceActions {
  final calls = <String>[];
  bool result = true;
  bool throws = false;
  List<InstalledApp> apps = const [];

  Future<bool> _r(String c) async {
    calls.add(c);
    if (throws) throw StateError('boom');
    return result;
  }

  @override
  Future<bool> openPlayStore(String pkg) => _r('store:$pkg');
  @override
  Future<bool> requestUninstall(String pkg) => _r('uninstall:$pkg');
  @override
  Future<bool> openSettings(String key, String? pkg) => _r('settings:$key:$pkg');
  @override
  Future<List<InstalledApp>> listLaunchableApps() async => apps;
}

void main() {
  late FakeActions fake;
  var allowed = true;
  late CommandRunner runner;
  setUp(() {
    fake = FakeActions();
    allowed = true;
    runner = CommandRunner(fake, () => allowed);
  });
  Future<String> run(String kind, String arg) =>
      runner.run(RemoteCommand('c1', kind, arg));

  test('install opens play store', () async {
    expect(await run('install', 'com.kakao.talk'), 'done');
    expect(fake.calls, ['store:com.kakao.talk']);
  });

  test('uninstall requests uninstall', () async {
    expect(await run('uninstall', 'com.kakao.talk'), 'done');
    expect(fake.calls, ['uninstall:com.kakao.talk']);
  });

  test('open_settings plain and with package', () async {
    expect(await run('open_settings', 'wifi'), 'done');
    expect(await run('open_settings', 'app_details:com.a.b'), 'done');
    expect(await run('open_settings', 'notifications:com.a.b'), 'done');
    expect(fake.calls,
        ['settings:wifi:null', 'settings:app_details:com.a.b', 'settings:notifications:com.a.b']);
  });

  test('unknown settings key rejected without call', () async {
    expect(await run('open_settings', 'developer'), 'rejected');
    expect(await run('open_settings', 'toString'), 'rejected');
    expect(fake.calls, isEmpty);
  });

  test('package rules for settings', () async {
    expect(await run('open_settings', 'app_details'), 'rejected');
    expect(await run('open_settings', 'notifications:bad pkg'), 'rejected');
    expect(await run('open_settings', 'wifi:com.a.b'), 'rejected');
    expect(fake.calls, isEmpty);
  });

  test('bad package / unknown kind rejected', () async {
    for (final p in ['', 'kakao', 'com.a b', 'com.a.b\n', '1com.a', 'com..a', 'com.a;rm']) {
      expect(await run('install', p), 'rejected', reason: p);
      expect(await run('uninstall', p), 'rejected', reason: p);
    }
    expect(await run('format', 'com.a.b'), 'rejected');
    expect(fake.calls, isEmpty);
  });

  test('not allowed -> rejected, no call', () async {
    allowed = false;
    expect(await run('install', 'com.kakao.talk'), 'rejected');
    expect(await run('open_settings', 'wifi'), 'rejected');
    expect(fake.calls, isEmpty);
  });

  test('false or throw -> rejected', () async {
    fake.result = false;
    expect(await run('install', 'com.kakao.talk'), 'rejected');
    fake.result = true;
    fake.throws = true;
    expect(await run('uninstall', 'com.kakao.talk'), 'rejected');
  });
}

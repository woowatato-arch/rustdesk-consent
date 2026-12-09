import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';

import 'package:consent_core/consent_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

class FakeStore implements CredentialStore {
  String? secret;
  String? deviceId;
  @override
  Future<String?> readSecret() async => secret;
  @override
  Future<void> writeSecret(String deviceId, String secret) async {
    this.deviceId = deviceId;
    this.secret = secret;
  }

  @override
  Future<void> clear() async {
    secret = null;
    deviceId = null;
  }
}

const base = 'https://x.supabase.co/functions/v1';

ConsentClient make(FakeStore s, Future<http.Response> Function(http.Request) h) =>
    ConsentClient(base, 'anon', MockClient(h), s);

http.Response ok(Object body) => http.Response(jsonEncode(body), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  test('register parses response, stores credentials, no Authorization', () async {
    final s = FakeStore();
    late http.Request seen;
    final c = make(s, (r) async {
      seen = r;
      return ok({'device_id': 'd1', 'device_secret': 'sec'});
    });
    final cred = await c.register('CODE', '123456789', 'Pixel', '14');
    expect(cred.deviceId, 'd1');
    expect(cred.deviceSecret, 'sec');
    expect(s.secret, 'sec');
    expect(seen.url.toString(), '$base/register-device');
    expect(seen.headers['apikey'], 'anon');
    expect(seen.headers.containsKey('authorization'), isFalse);
    expect(jsonDecode(seen.body), {
      'register_code': 'CODE',
      'rustdesk_id': '123456789',
      'model': 'Pixel',
      'android_version': '14',
    });
  });

  test('register maps server error to ConsentApiException', () async {
    final c = make(FakeStore(), (r) async => http.Response('{"error":"used_or_expired"}', 410));
    expect(
        () => c.register('C', '1', 'm', '14'),
        throwsA(isA<ConsentApiException>()
            .having((e) => e.status, 'status', 410)
            .having((e) => e.code, 'code', 'used_or_expired')));
  });

  test('sync sends Device header and parses active response', () async {
    final s = FakeStore()..secret = 'sec';
    late http.Request seen;
    final c = make(s, (r) async {
      seen = r;
      return ok({
        'consent': 'active',
        'ticket': {'id': 't1', 'manager_rustdesk_id': '999', 'expires_at': '2026-12-09T10:00:00+00:00'},
        'commands': [
          {'id': 'c1', 'kind': 'uninstall', 'arg': 'com.x'}
        ],
        'manager_name': '김관리',
        'consent_expires_at': '2027-01-01T00:00:00Z',
      });
    });
    final r = await c.sync(SyncRequest(
        sessionOpen: true,
        ticketUsed: 't0',
        results: [CommandResult('c0', 'done')],
        apps: [AppInfo('com.a', label: 'A', version: '1')]));
    expect(seen.url.toString(), '$base/device-sync');
    expect(seen.headers['authorization'], 'Device sec');
    expect(seen.headers['apikey'], 'anon');
    expect(jsonDecode(seen.body), {
      'session_open': true,
      'ticket_used': 't0',
      'results': [
        {'command_id': 'c0', 'status': 'done'}
      ],
      'apps': [
        {'package': 'com.a', 'label': 'A', 'version': '1'}
      ],
    });
    expect(r.consent, 'active');
    expect(r.managerName, '김관리');
    expect(r.consentExpiresAt, DateTime.utc(2027, 1, 1));
    expect(r.ticket!.id, 't1');
    expect(r.ticket!.managerRustdeskId, '999');
    expect(r.ticket!.expiresAt.isUtc, isTrue);
    expect(r.commands.single.kind, 'uninstall');
    expect(r.commands.single.arg, 'com.x');
  });

  test('sync omits optional fields and parses revoked with null ticket', () async {
    final s = FakeStore()..secret = 'sec';
    late http.Request seen;
    final c = make(s, (r) async {
      seen = r;
      return ok({
        'consent': 'revoked',
        'ticket': null,
        'commands': [],
        'manager_name': '',
        'consent_expires_at': '2027-01-01T00:00:00Z',
      });
    });
    final r = await c.sync(SyncRequest(sessionOpen: false));
    expect(jsonDecode(seen.body), {'session_open': false});
    expect(r.consent, 'revoked');
    expect(r.ticket, isNull);
    expect(r.commands, isEmpty);
  });

  test('sync 401 clears store and throws NotRegistered', () async {
    final s = FakeStore()..secret = 'sec';
    final c = make(s, (r) async => http.Response('{"error":"unauthorized"}', 401));
    await expectLater(c.sync(SyncRequest(sessionOpen: false)), throwsA(isA<NotRegistered>()));
    expect(s.secret, isNull);
  });

  for (final body in [
    '{"message":"Invalid API key"}', // gateway / apikey problem, not our device check
    '{"error":"internal"}',
    'not json',
    '',
  ]) {
    test('sync 401 without error=unauthorized keeps credentials ($body)', () async {
      final s = FakeStore()..secret = 'sec';
      final c = make(s, (r) async => http.Response(body, 401));
      await expectLater(c.sync(SyncRequest(sessionOpen: false)),
          throwsA(isA<ConsentApiException>().having((e) => e.status, 'status', 401)));
      expect(s.secret, 'sec');
    });
  }

  test('revoke 401 unauthorized clears store and throws NotRegistered', () async {
    final s = FakeStore()..secret = 'sec';
    final c = make(s, (r) async => http.Response('{"error":"unauthorized"}', 401));
    await expectLater(c.revoke(), throwsA(isA<NotRegistered>()));
    expect(s.secret, isNull);
  });

  test('sync sends rustdesk_id when given', () async {
    final s = FakeStore()..secret = 'sec';
    late http.Request seen;
    final c = make(s, (r) async {
      seen = r;
      return ok({'consent': 'active', 'manager_name': '', 'consent_expires_at': '2027-01-01T00:00:00Z'});
    });
    await c.sync(const SyncRequest(sessionOpen: false, rustdeskId: '123456789'));
    expect(jsonDecode(seen.body), {'session_open': false, 'rustdesk_id': '123456789'});
  });

  test('consentActive only for "active"', () {
    SyncResponse r(String c) => SyncResponse.fromJson(
        {'consent': c, 'manager_name': '', 'consent_expires_at': '2027-01-01T00:00:00Z'});
    expect(r('active').consentActive, isTrue);
    for (final c in ['revoked', 'expired', 'ACTIVE', '']) {
      expect(r(c).consentActive, isFalse);
    }
  });

  test('sync without stored secret throws NotRegistered without network', () async {
    var called = false;
    final c = make(FakeStore(), (r) async {
      called = true;
      return http.Response('', 500);
    });
    await expectLater(c.sync(SyncRequest(sessionOpen: false)), throwsA(isA<NotRegistered>()));
    expect(called, isFalse);
  });

  test('sync non-401 error throws ConsentApiException and keeps credentials', () async {
    final s = FakeStore()..secret = 'sec';
    final c = make(s, (r) async => http.Response('{"error":"internal"}', 500));
    await expectLater(c.sync(SyncRequest(sessionOpen: false)),
        throwsA(isA<ConsentApiException>().having((e) => e.status, 'status', 500)));
    expect(s.secret, 'sec');
  });

  test('revoke posts with Device header and clears store', () async {
    final s = FakeStore()..secret = 'sec';
    late http.Request seen;
    final c = make(s, (r) async {
      seen = r;
      return ok({'ok': true});
    });
    await c.revoke();
    expect(seen.url.toString(), '$base/revoke-consent');
    expect(seen.headers['authorization'], 'Device sec');
    expect(s.secret, isNull);
  });

  test('sync times out after 10s when the server never answers', () {
    fakeAsync((fa) {
      final s = FakeStore()..secret = 'sec';
      final c = make(s, (r) => Completer<http.Response>().future);
      Object? err;
      c.sync(const SyncRequest(sessionOpen: true)).then((_) {}, onError: (Object e) {
        err = e;
      });
      fa.elapse(const Duration(seconds: 9));
      expect(err, isNull);
      fa.elapse(const Duration(seconds: 1));
      expect(err, isA<TimeoutException>());
      expect(s.secret, 'sec');
    });
  });
}

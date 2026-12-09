import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

abstract class CredentialStore {
  Future<String?> readSecret();
  Future<void> writeSecret(String deviceId, String secret);
  Future<void> clear();
}

class ConsentClient {
  final String baseUrl;
  final String anonKey;
  final http.Client _http;
  final CredentialStore _store;

  /// Per-request limit; a hung request counts as a failed sync.
  final Duration timeout;

  ConsentClient(this.baseUrl, this.anonKey, this._http, this._store,
      {this.timeout = const Duration(seconds: 10)});

  Uri _u(String fn) => Uri.parse('$baseUrl/$fn');

  Future<Map<String, dynamic>> _post(String fn, Map<String, dynamic> body,
      {String? secret}) async {
    final res = await _http.post(
      _u(fn),
      headers: {
        'apikey': anonKey,
        'content-type': 'application/json',
        if (secret != null) 'authorization': 'Device $secret',
      },
      body: jsonEncode(body),
    ).timeout(timeout);
    Map<String, dynamic> parsed = {};
    try {
      final d = jsonDecode(utf8.decode(res.bodyBytes));
      if (d is Map<String, dynamic>) parsed = d;
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) {
      // Only our own device check (body {"error":"unauthorized"}) means the
      // secret is dead. Any other 401 (gateway, apikey, proxy) is an ordinary
      // failed sync and is retried; wiping the secret would unregister the
      // phone for good.
      if (secret != null &&
          res.statusCode == 401 &&
          parsed['error'] == 'unauthorized') {
        await _store.clear();
        throw NotRegistered();
      }
      throw ConsentApiException(
          res.statusCode, (parsed['error'] as String?) ?? 'unknown');
    }
    return parsed;
  }

  Future<DeviceCredentials> register(String code, String rustdeskId,
      String model, String androidVersion) async {
    final j = await _post('register-device', {
      'register_code': code,
      'rustdesk_id': rustdeskId,
      'model': model,
      'android_version': androidVersion,
    });
    final cred =
        DeviceCredentials(j['device_id'] as String, j['device_secret'] as String);
    await _store.writeSecret(cred.deviceId, cred.deviceSecret);
    return cred;
  }

  Future<String> _secret() async {
    final s = await _store.readSecret();
    if (s == null || s.isEmpty) throw NotRegistered();
    return s;
  }

  Future<SyncResponse> sync(SyncRequest req) async =>
      SyncResponse.fromJson(
          await _post('device-sync', req.toJson(), secret: await _secret()));

  Future<void> revoke() async {
    await _post('revoke-consent', {}, secret: await _secret());
    await _store.clear();
  }
}

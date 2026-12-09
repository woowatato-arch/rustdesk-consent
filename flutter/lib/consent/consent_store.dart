import 'package:consent_core/consent_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureCredentialStore implements CredentialStore {
  static const _kSecret = 'consent_device_secret';
  static const _kDeviceId = 'consent_device_id';
  final FlutterSecureStorage _s = const FlutterSecureStorage();

  @override
  Future<String?> readSecret() => _s.read(key: _kSecret);

  @override
  Future<void> writeSecret(String deviceId, String secret) async {
    await _s.write(key: _kDeviceId, value: deviceId);
    await _s.write(key: _kSecret, value: secret);
  }

  @override
  Future<void> clear() async {
    await _s.delete(key: _kSecret);
    await _s.delete(key: _kDeviceId);
  }
}

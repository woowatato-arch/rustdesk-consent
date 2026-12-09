import 'package:consent_core/consent_core.dart';
import 'package:flutter/services.dart';

/// [DeviceActions] over the native `consent/actions` channel
/// (ConsentActions.kt). Each call only opens an Android screen.
class ChannelDeviceActions implements DeviceActions {
  static const MethodChannel _ch = MethodChannel('consent/actions');

  Future<bool> _bool(String m, Map<String, dynamic> args) async =>
      (await _ch.invokeMethod<bool>(m, args)) ?? false;

  @override
  Future<bool> openPlayStore(String pkg) => _bool('openPlayStore', {'package': pkg});

  @override
  Future<bool> requestUninstall(String pkg) =>
      _bool('requestUninstall', {'package': pkg});

  @override
  Future<bool> openSettings(String key, String? pkg) =>
      _bool('openSettings', {'key': key, 'package': pkg});

  @override
  Future<List<InstalledApp>> listLaunchableApps() async {
    final l = await _ch.invokeListMethod<Map>('listLaunchableApps') ?? const [];
    return [
      for (final m in l)
        InstalledApp(m['package'] as String,
            label: m['label'] as String?, version: m['version'] as String?)
    ];
  }
}

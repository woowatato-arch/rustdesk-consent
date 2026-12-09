import 'models.dart';

/// An app the person can launch (reported to the server as inventory).
typedef InstalledApp = AppInfo;

/// Platform side of remote commands. Every method only opens an Android
/// screen; the person confirms there. Returns false when nothing could open.
abstract class DeviceActions {
  Future<bool> openPlayStore(String pkg);
  Future<bool> requestUninstall(String pkg);
  Future<bool> openSettings(String key, String? pkg);
  Future<List<InstalledApp>> listLaunchableApps();
}

// Same rules as the server's validateCommand (_shared/consent.ts).
final RegExp _pkgRe = RegExp(r'^[a-zA-Z]\w*(\.[a-zA-Z]\w*)+$');
const Set<String> _settingsKeys = {
  'wifi',
  'bluetooth',
  'display',
  'sound',
  'notifications',
  'app_details',
  'date',
  'language',
};
const Set<String> _needsPkg = {'notifications', 'app_details'};

/// Runs one command and answers "done" or "rejected". Never runs unless
/// [canRun] (consent active and a session live) and the command re-validates.
class CommandRunner {
  final DeviceActions actions;
  final bool Function() canRun;
  CommandRunner(this.actions, this.canRun);

  Future<String> run(RemoteCommand c) async {
    if (!canRun()) return 'rejected';
    try {
      final ok = await _dispatch(c);
      return ok ? 'done' : 'rejected';
    } catch (_) {
      return 'rejected';
    }
  }

  Future<bool> _dispatch(RemoteCommand c) async {
    switch (c.kind) {
      case 'install':
        if (!_pkgRe.hasMatch(c.arg)) return false;
        return actions.openPlayStore(c.arg);
      case 'uninstall':
        if (!_pkgRe.hasMatch(c.arg)) return false;
        return actions.requestUninstall(c.arg);
      case 'open_settings':
        final i = c.arg.indexOf(':');
        final key = i < 0 ? c.arg : c.arg.substring(0, i);
        final pkg = i < 0 ? null : c.arg.substring(i + 1);
        if (!_settingsKeys.contains(key)) return false;
        if (_needsPkg.contains(key)) {
          if (pkg == null || !_pkgRe.hasMatch(pkg)) return false;
        } else if (pkg != null) {
          return false;
        }
        return actions.openSettings(key, pkg);
      default:
        return false;
    }
  }
}

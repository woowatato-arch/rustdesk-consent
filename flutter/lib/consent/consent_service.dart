import 'dart:async';

import 'package:consent_core/consent_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/consent/consent_store.dart';
import 'package:flutter_hbb/consent/pages/register_page.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:http/http.dart' as http;

const String _kApiBase = String.fromEnvironment('CONSENT_API_BASE');
const String _kAnonKey = String.fromEnvironment('CONSENT_ANON_KEY');

const Duration kSyncActive = Duration(seconds: 5);
const Duration kSyncIdle = Duration(seconds: 60);

/// Owns the [ConsentClient] and the periodic sync. Later tasks listen to
/// [latest] and may set [pendingResults] / [ticketUsed] / [apps].
class ConsentService {
  ConsentService._();
  static final ConsentService I = ConsentService._();

  final CredentialStore _store = SecureCredentialStore();
  late final ConsentClient client =
      ConsentClient(_kApiBase, _kAnonKey, http.Client(), _store);

  /// null until the first successful sync (or after being cleared).
  final ValueNotifier<SyncResponse?> latest = ValueNotifier(null);
  final ValueNotifier<bool> registered = ValueNotifier(false);

  // Hooks for later tasks (command results, ticket consumption, app inventory).
  List<CommandResult>? pendingResults;
  String? ticketUsed;
  List<AppInfo>? apps;

  Timer? _timer;
  bool _syncing = false;

  Future<void> init() async {
    final s = await _store.readSecret();
    registered.value = s != null && s.isNotEmpty;
    await forceOptions();
    if (registered.value) start();
  }

  /// Force approve-mode=click so every incoming connection needs a tap.
  Future<void> forceOptions() async {
    if (bind.mainGetOptionSync(key: kOptionApproveMode) != 'click') {
      await bind.mainSetOption(key: kOptionApproveMode, value: 'click');
    }
  }

  Future<void> onRegistered() async {
    registered.value = true;
    await forceOptions();
    start();
  }

  bool get _remoteActive => gFFI.serverModel.clients
      .any((c) => c.authorized && !c.disconnected);

  void start() {
    _timer?.cancel();
    _timer = Timer(Duration.zero, _tick);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    await syncNow();
    if (_timer == null) return; // stopped meanwhile
    _timer = Timer(_remoteActive ? kSyncActive : kSyncIdle, _tick);
  }

  Future<SyncResponse?> syncNow() async {
    if (_syncing) return latest.value;
    _syncing = true;
    try {
      final r = await client.sync(SyncRequest(
        sessionOpen: _remoteActive,
        ticketUsed: ticketUsed,
        results: pendingResults,
        apps: apps,
      ));
      ticketUsed = null;
      pendingResults = null;
      apps = null;
      latest.value = r;
      await forceOptions();
      return r;
    } on NotRegistered {
      _reset();
    } catch (e) {
      debugPrint('consent sync failed: $e');
    } finally {
      _syncing = false;
    }
    return null;
  }

  /// Managed person withdraws consent from the app.
  Future<void> revoke() async {
    await client.revoke();
    _reset();
  }

  void _reset() {
    stop();
    latest.value = null;
    registered.value = false; // ConsentGate swaps to RegisterPage
  }

  Future<DeviceCredentials> register(String code, String model, String androidVersion) async {
    final id = await bind.mainGetMyId();
    final cred = await client.register(code, id, model, androidVersion);
    return cred;
  }
}

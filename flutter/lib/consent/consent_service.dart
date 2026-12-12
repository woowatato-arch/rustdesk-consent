import 'dart:async';

import 'package:consent_core/consent_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/consent/consent_store.dart';
import 'package:flutter_hbb/consent/device_actions_channel.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:http/http.dart' as http;

const String _kApiBaseEnv = String.fromEnvironment('CONSENT_API_BASE');
const String _kAnonKeyEnv = String.fromEnvironment('CONSENT_ANON_KEY');

// The project address and publishable key are public values, so they are built
// in. Build secrets pasted by hand can carry hidden characters or typos, which
// make every request fail before it leaves the phone. A build value is used only
// for a different, well-formed project (e.g. a test project).
const String _kDefaultApiBase =
    'https://egjfgurfdpxonaabflvu.supabase.co/functions/v1';
const String _kDefaultKey = 'sb_publishable_Un2-pUq7dqVhOrLd5bEd3A_fLc8XgzM';

String _clean(String v) => v.replaceAll(RegExp(r'[^\x21-\x7E]'), '');

String get _kApiBase {
  final b = _clean(_kApiBaseEnv).replaceAll(RegExp(r'/+$'), '');
  return RegExp(r'^https://[a-z0-9]{20}\.supabase\.co/functions/v1$').hasMatch(b)
      ? b
      : _kDefaultApiBase;
}

String get _kAnonKey =>
    _kApiBase == _kDefaultApiBase ? _kDefaultKey : _clean(_kAnonKeyEnv);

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

  /// Why the app was unregistered by a sync (shown on the register screen).
  final ValueNotifier<String?> endedReason = ValueNotifier(null);

  /// true while at least one authorized, live remote connection exists.
  final ValueNotifier<bool> connected = ValueNotifier(false);

  /// Local work log (newest first, last 100). Device-only.
  final ValueNotifier<List<ActivityEntry>> log = ValueNotifier(const []);
  final ActivityLogStore _logStore = ActivityLogStore();
  ActivityLog _log = ActivityLog();

  // Hooks for later tasks (command results, ticket consumption, app inventory).
  List<CommandResult>? pendingResults;
  String? ticketUsed;
  List<AppInfo>? apps;

  late final SyncLoop _loop = SyncLoop(
    tick: () => syncNow(),
    interval: () => _remoteActive ? kSyncActive : kSyncIdle,
  );
  Future<SyncResponse?>? _inflight;

  /// Runs remote commands only while consent is active and a session is live.
  late final CommandRunner _runner = CommandRunner(
      ChannelDeviceActions(),
      () =>
          registered.value &&
          latest.value?.consent == 'active' &&
          _remoteActive);

  /// Prompt tickets, gate-accepted connections, used (single-use) tickets.
  final ConsentLedger _ledger = ConsentLedger();

  /// Fail closed: a live session with no successful sync for 20 s is cut.
  late final SyncWatchdog _watchdog = SyncWatchdog(onStale: _onSyncLost);
  final Set<int> _liveIds = {};
  bool _watching = false;
  String? _lastNotice;

  Future<void> init() async {
    _log = await _logStore.load();
    log.value = _log.entries;
    final s = await _store.readSecret();
    registered.value = s != null && s.isNotEmpty;
    await forceOptions();
    latest.addListener(_updateNotice);
    registered.addListener(_updateNotice);
    if (!_watching) {
      _watching = true;
      gFFI.serverModel.addListener(_onServerChanged);
    }
    _updateNotice();
    if (registered.value) start();
  }

  /// Force approve-mode=click so every incoming connection needs a tap.
  Future<void> forceOptions() async {
    if (bind.mainGetOptionSync(key: kOptionApproveMode) != 'click') {
      await bind.mainSetOption(key: kOptionApproveMode, value: 'click');
    }
  }

  Future<void> onRegistered() async {
    endedReason.value = null;
    registered.value = true;
    await forceOptions();
    // _reset() stops the sharing service; bring it (and its always-on
    // notification) back for the newly registered consent.
    if (isAndroid && !gFFI.serverModel.isStart) {
      try {
        await gFFI.serverModel.startService();
      } catch (e) {
        debugPrint('consent start service failed: $e');
      }
    }
    start();
  }

  bool get _remoteActive => gFFI.serverModel.clients
      .any((c) => c.authorized && !c.disconnected);

  void start() => _loop.start();

  void stop() => _loop.stop();

  /// Syncs now. If a sync is already running, waits for it and then runs a
  /// fresh one, so the caller always sees state fetched after its call.
  Future<SyncResponse?> syncNow({String? ticketUsed}) async {
    if (ticketUsed != null) this.ticketUsed = ticketUsed;
    while (_inflight != null) {
      await _inflight;
    }
    final f = _doSync();
    _inflight = f;
    try {
      return await f;
    } finally {
      if (identical(_inflight, f)) _inflight = null;
    }
  }

  Future<SyncResponse?> _doSync() async {
    final used = ticketUsed, results = pendingResults, inventory = apps;
    ticketUsed = null;
    pendingResults = null;
    apps = null;
    try {
      final r = await client.sync(SyncRequest(
        sessionOpen: _remoteActive,
        ticketUsed: used,
        results: results,
        apps: inventory,
        rustdeskId: await _myRustdeskId(),
      ));
      _watchdog.recordSuccess();
      latest.value = r;
      if (!r.consentActive) {
        // Explicit answer from a successful sync: revoked on the web, ended
        // by the manager, or expired. Cut connections and unregister so the
        // app goes back to the registration screen. (A 5xx or network error
        // never reaches here: it is caught below and retried.)
        await closeAllConnections();
        endedReason.value = r.consent == 'expired'
            ? '동의 기간이 끝나 관리가 종료되었습니다. 다시 관리하려면 새 동의가 필요합니다.'
            : '동의가 철회되어 관리가 종료되었습니다.';
        await _store.clear();
        await _reset();
        return r;
      }
      await _runCommands(r.commands);
      await forceOptions();
      return r;
    } on NotRegistered {
      await _reset();
    } catch (e) {
      // Not delivered: keep for the next attempt.
      ticketUsed ??= used;
      pendingResults ??= results;
      apps ??= inventory;
      debugPrint('consent sync failed: $e');
    }
    return null;
  }

  /// Runs [cmds] one by one; results go out with the next sync.
  Future<void> _runCommands(List<RemoteCommand> cmds) async {
    for (final c in cmds) {
      final status = await _runner.run(c);
      addLog(status == 'done'
          ? '명령 실행: ${c.kind} ${c.arg}'
          : '명령 거절: ${c.kind} ${c.arg}');
      pendingResults = [...?pendingResults, CommandResult(c.id, status)];
    }
  }

  /// A session just became live: report launchable apps once (max 500).
  Future<void> _reportApps() async {
    try {
      final list = await _runner.actions.listLaunchableApps();
      apps = list.take(500).toList();
    } catch (e) {
      debugPrint('consent app list failed: $e');
    }
  }

  /// The ticket that lets [peerId] see the "allow?" prompt right now, or null
  /// (reject silently). Uses the last sync result; used tickets never count.
  Ticket? gateTicket(String peerId) {
    final r = latest.value;
    if (!registered.value || r == null) return null;
    return _ledger.promptTicket(
        consent: r.consent, ticket: r.ticket, peerId: peerId, now: DateTime.now());
  }

  void rememberPromptTicket(int connId, Ticket t) =>
      _ledger.rememberPrompt(connId, t);

  /// Accept tapped for [c]: allowed only via a remembered, still valid ticket.
  AcceptResult accept(Client c) => _ledger.accept(
      connId: c.id,
      consent: registered.value ? (latest.value?.consent ?? '') : '',
      peerId: c.peerId,
      now: DateTime.now());

  /// [c] arrived already authorized: allowed only if accepted through the
  /// gate, or (no tap happened) with a valid unused cached ticket.
  AcceptResult admitAuthorized(Client c) => _ledger.admitAuthorized(
      connId: c.id,
      consent: registered.value ? (latest.value?.consent ?? '') : '',
      ticket: latest.value?.ticket,
      peerId: c.peerId,
      now: DateTime.now());

  void _onSyncLost() {
    if (_liveIds.isEmpty) return;
    addLog('연결 종료(동기화 실패)');
    closeAllConnections();
  }

  /// Close every current RustDesk connection (pending or authorized).
  Future<void> closeAllConnections() async {
    final ids = gFFI.serverModel.clients.map((c) => c.id).toList();
    for (final id in ids) {
      try {
        await bind.cmCloseConnection(connId: id);
      } catch (e) {
        debugPrint('consent close $id failed: $e');
      }
    }
  }

  void addLog(String text) {
    _log.add(text);
    log.value = _log.entries;
    _logStore.save(_log).catchError((_) {});
  }

  /// Managed person withdraws consent from the app. Connections are closed
  /// first; the local state is reset even if the server says NotRegistered.
  Future<void> revoke() async {
    await closeAllConnections();
    try {
      await client.revoke();
    } on NotRegistered {
      // secret already cleared by the client
    }
    await _reset();
  }

  Future<void> _reset() async {
    stop();
    await closeAllConnections();
    _ledger.reset();
    latest.value = null;
    _log.clear();
    log.value = _log.entries;
    await _logStore.clear().catchError((_) {});
    registered.value = false; // ConsentHome swaps to RegisterPage
    // Nothing is managed any more: stop the sharing service, which also
    // removes its always-on notification.
    if (isAndroid && gFFI.serverModel.isStart) {
      try {
        await gFFI.serverModel.stopService();
      } catch (e) {
        debugPrint('consent stop service failed: $e');
      }
    }
  }

  Future<String?> _myRustdeskId() async {
    try {
      final id = await bind.mainGetMyId();
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }

  void _onServerChanged() {
    final live = gFFI.serverModel.clients
        .where((c) => c.authorized && !c.disconnected)
        .map((c) => c.id)
        .toSet();
    final ended = _liveIds.difference(live);
    final wasConnected = _liveIds.isNotEmpty;
    for (var i = 0; i < ended.length; i++) {
      addLog('연결 종료');
    }
    _liveIds
      ..clear()
      ..addAll(live);
    connected.value = live.isNotEmpty;
    _ledger.retainOnly(gFFI.serverModel.clients.map((c) => c.id).toSet());
    if (live.isNotEmpty) {
      _watchdog.sessionStarted();
    } else {
      _watchdog.sessionEnded();
    }
    // Switch to the 5s cadence right away so a revoke cuts within ~5s.
    if (!wasConnected && live.isNotEmpty && registered.value) {
      _reportApps();
      start();
    }
    _updateNotice();
  }

  void _updateNotice() {
    if (!isAndroid) return;
    final r = latest.value;
    String? title, text;
    if (registered.value) {
      if (r == null) {
        title = '원격 관리 앱 사용 중';
        text = '눌러서 상태 보기';
      } else {
        title = consentNoticeTitle(
            connected: connected.value,
            managerName: r.managerName,
            consentExpiresAt: r.consentExpiresAt);
        text = connected.value ? '눌러서 끊기 · 동의 철회' : '눌러서 상태 보기 · 동의 철회';
      }
    }
    final key = '$title|$text|${connected.value}';
    if (key == _lastNotice) return;
    _lastNotice = key;
    // `connected` lets the native side fail closed if this engine dies.
    gFFI
        .invokeMethod('set_consent_notification',
            {'title': title, 'text': text, 'connected': connected.value})
        .catchError((_) => false);
  }

  Future<DeviceCredentials> register(String code, String model, String androidVersion) async {
    final id = await bind.mainGetMyId();
    final cred = await client.register(code, id, model, androidVersion);
    return cred;
  }
}

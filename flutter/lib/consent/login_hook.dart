import 'dart:async';

import 'package:consent_core/consent_core.dart';
import 'package:flutter_hbb/consent/consent_service.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';

/// Consent gate for an incoming connection (called from
/// [ServerModel.addConnection] on Android instead of showing the dialog
/// directly). Only a manager holding a valid, unused ticket gets the existing
/// "allow?" dialog; anyone else is rejected without any dialog.
Future<void> consentLoginHook(ServerModel m, Client client) async {
  final svc = ConsentService.I;
  unawaited(svc.forceOptions()); // re-force approve-mode=click every time
  if (client.authorized) {
    // Arrived already authorized (capture may already run): decide from the
    // cache only and close at once, no sync first.
    final r = svc.admitAuthorized(client);
    if (!r.allowed) {
      svc.addLog('연결 거절(허가 없음) · ID ${client.peerId}');
      await bind.cmCloseConnection(connId: client.id);
    } else if (r.newlyUsed != null) {
      svc.addLog('연결 허용 · ID ${client.peerId}');
      svc.syncNow(ticketUsed: r.newlyUsed!.id);
    }
    return;
  }
  var t = svc.gateTicket(client.peerId);
  if (t == null) {
    // The ticket may have been issued after the last idle sync.
    await svc.syncNow();
    t = svc.gateTicket(client.peerId);
  }
  final live = m.clients.any((c) => c.id == client.id && !c.disconnected);
  if (t == null) {
    svc.addLog('연결 거절(허가 없음) · ID ${client.peerId}');
    if (live && !client.authorized) {
      m.sendLoginResponse(client, false);
    } else {
      await bind.cmCloseConnection(connId: client.id);
    }
    return;
  }
  if (!live) return;
  svc.rememberPromptTicket(client.id, t);
  m.showLoginDialog(client);
}

/// Called by [ServerModel.sendLoginResponse] BEFORE `cmLoginRes(true)`, from
/// any Accept button. false -> the caller takes the refuse path instead.
/// Consumes the ticket (single use) and reports it as `ticket_used`.
Future<bool> consentOnAccepted(Client client) async {
  final svc = ConsentService.I;
  final r = svc.accept(client); // synchronous: a second tap sees the result
  unawaited(svc.forceOptions());
  if (!r.allowed) {
    svc.addLog('연결 거절(허가 없음·만료) · ID ${client.peerId}');
    return false;
  }
  if (r.newlyUsed != null) {
    svc.addLog('연결 허용 · ID ${client.peerId}');
    svc.syncNow(ticketUsed: r.newlyUsed!.id);
  }
  return true;
}

/// Body text of the existing allow dialog: names the manager (spoofed peer
/// ids are possible, so the person is told when to accept).
String consentDialogTip() {
  final name = ConsentService.I.latest.value?.managerName ?? '';
  return name.isEmpty ? 'android_new_connection_tip' : consentPromptTip(name);
}

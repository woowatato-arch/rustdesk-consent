import 'package:flutter_hbb/consent/consent_service.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';

/// Consent gate for an incoming connection (called from
/// [ServerModel.addConnection] on Android instead of showing the dialog
/// directly). Only a manager holding a valid, fresh ticket gets the existing
/// "allow?" dialog; anyone else is rejected without any dialog.
Future<void> consentLoginHook(ServerModel m, Client client) async {
  final svc = ConsentService.I;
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
  if (client.authorized) {
    // Arrived already authorized (no tap): allowed only with a valid ticket.
    svc.addLog('연결 허용 · ID ${client.peerId}');
    svc.syncNow(ticketUsed: t.id);
    return;
  }
  svc.rememberPromptTicket(client.id, t);
  m.showLoginDialog(client);
}

/// The person tapped Accept in the existing dialog: consume the ticket.
/// If the ticket ran out (or consent ended) while the dialog was open, the
/// connection is closed again.
void consentOnAccepted(Client client) {
  final svc = ConsentService.I;
  final t = svc.takePromptTicket(client.id);
  final ok = t != null &&
      svc.latest.value?.consent == 'active' &&
      DateTime.now().isBefore(t.expiresAt);
  if (!ok) {
    svc.addLog('연결 거절(허가 만료) · ID ${client.peerId}');
    bind.cmCloseConnection(connId: client.id);
    return;
  }
  svc.addLog('연결 허용 · ID ${client.peerId}');
  svc.syncNow(ticketUsed: t.id);
}

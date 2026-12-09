import 'models.dart';

enum GateDecision { allowPrompt, rejectSilently }

/// Decides whether an incoming connection may even show the "allow?" prompt.
/// Pure: no I/O, no clock. Everything not explicitly allowed is rejected.
class ConsentGate {
  ConsentGate._();

  static GateDecision decide({
    required String consent,
    Ticket? ticket,
    required String peerId,
    required DateTime now,
  }) {
    if (consent != 'active' || ticket == null) {
      return GateDecision.rejectSilently;
    }
    final want = ticket.managerRustdeskId.trim();
    if (want.isEmpty || want != peerId.trim()) {
      return GateDecision.rejectSilently;
    }
    if (!now.isBefore(ticket.expiresAt)) return GateDecision.rejectSilently;
    return GateDecision.allowPrompt;
  }
}

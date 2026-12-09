import 'consent_gate.dart';
import 'models.dart';

/// Outcome of an accept / authorized-arrival check.
class AcceptResult {
  /// false: the connection must be refused / closed.
  final bool allowed;

  /// Ticket consumed by this call (report it as `ticket_used`), else null.
  final Ticket? newlyUsed;
  const AcceptResult(this.allowed, [this.newlyUsed]);
}

/// Device-side record of which ticket let which connection see the prompt,
/// which connections were accepted through the gate, and which tickets have
/// already been used (single use). Pure, in memory; the caller supplies
/// consent, the cached ticket and the clock.
class ConsentLedger {
  final Set<String> _consumed = {};
  final Map<int, Ticket> _prompts = {};
  final Set<int> _accepted = {};

  bool isConsumed(String ticketId) => _consumed.contains(ticketId);
  bool isAccepted(int connId) => _accepted.contains(connId);

  /// The ticket that lets [peerId] see the "allow?" prompt, or null.
  Ticket? promptTicket({
    required String consent,
    Ticket? ticket,
    required String peerId,
    required DateTime now,
  }) {
    if (ticket == null || _consumed.contains(ticket.id)) return null;
    return ConsentGate.decide(
                consent: consent, ticket: ticket, peerId: peerId, now: now) ==
            GateDecision.allowPrompt
        ? ticket
        : null;
  }

  void rememberPrompt(int connId, Ticket ticket) => _prompts[connId] = ticket;

  /// The person tapped Accept for [connId]. Allowed only if this connection
  /// was prompted through the gate and its ticket is still valid and unused.
  AcceptResult accept({
    required int connId,
    required String consent,
    required String peerId,
    required DateTime now,
  }) {
    if (_accepted.contains(connId) && consent == 'active') {
      return const AcceptResult(true);
    }
    final t = _prompts.remove(connId);
    return _admit(connId, consent, t, peerId, now);
  }

  /// A connection showed up already authorized (no tap through the gate).
  AcceptResult admitAuthorized({
    required int connId,
    required String consent,
    Ticket? ticket,
    required String peerId,
    required DateTime now,
  }) {
    if (_accepted.contains(connId) && consent == 'active') {
      return const AcceptResult(true);
    }
    return _admit(connId, consent, ticket, peerId, now);
  }

  AcceptResult _admit(
      int connId, String consent, Ticket? t, String peerId, DateTime now) {
    final ok =
        promptTicket(consent: consent, ticket: t, peerId: peerId, now: now);
    if (ok == null) return const AcceptResult(false);
    _consumed.add(ok.id);
    _accepted.add(connId);
    return AcceptResult(true, ok);
  }

  /// Forget prompts/accepts of connections that no longer exist.
  void retainOnly(Set<int> connIds) {
    _prompts.removeWhere((k, _) => !connIds.contains(k));
    _accepted.removeWhere((k) => !connIds.contains(k));
  }

  void reset() {
    _prompts.clear();
    _accepted.clear();
  }
}

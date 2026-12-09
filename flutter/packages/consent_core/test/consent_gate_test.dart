import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 9, 10);
  final valid = Ticket('t1', 'MGR123', now.add(const Duration(minutes: 5)));

  GateDecision d({String consent = 'active', Ticket? ticket, String peerId = 'MGR123', DateTime? at}) =>
      ConsentGate.decide(consent: consent, ticket: ticket, peerId: peerId, now: at ?? now);

  test('active + same id + valid ticket -> allowPrompt', () {
    expect(d(ticket: valid), GateDecision.allowPrompt);
  });

  test('different peer id -> rejectSilently', () {
    expect(d(ticket: valid, peerId: 'OTHER9'), GateDecision.rejectSilently);
  });

  test('no ticket -> rejectSilently', () {
    expect(d(ticket: null), GateDecision.rejectSilently);
  });

  test('revoked consent -> rejectSilently', () {
    expect(d(consent: 'revoked', ticket: valid), GateDecision.rejectSilently);
    expect(d(consent: 'expired', ticket: valid), GateDecision.rejectSilently);
  });

  test('expired ticket -> rejectSilently', () {
    final old = Ticket('t0', 'MGR123', now.subtract(const Duration(seconds: 1)));
    expect(d(ticket: old), GateDecision.rejectSilently);
  });

  test('ticket expiring exactly now -> rejectSilently', () {
    final edge = Ticket('t2', 'MGR123', now);
    expect(d(ticket: edge), GateDecision.rejectSilently);
    expect(d(ticket: edge, at: now.subtract(const Duration(microseconds: 1))),
        GateDecision.allowPrompt);
  });

  test('peer id compared after trimming whitespace, otherwise exact', () {
    expect(d(ticket: valid, peerId: '  MGR123 \n'), GateDecision.allowPrompt);
    final padded = Ticket('t3', ' MGR123 ', valid.expiresAt);
    expect(d(ticket: padded), GateDecision.allowPrompt);
    expect(d(ticket: valid, peerId: 'mgr123'), GateDecision.rejectSilently);
    expect(d(ticket: valid, peerId: 'MGR1234'), GateDecision.rejectSilently);
    expect(d(ticket: valid, peerId: ''), GateDecision.rejectSilently);
    expect(d(ticket: Ticket('t4', '', valid.expiresAt), peerId: ''),
        GateDecision.rejectSilently);
  });

  test('local-time now is compared as the same instant', () {
    expect(d(ticket: valid, at: now.toLocal()), GateDecision.allowPrompt);
  });
}

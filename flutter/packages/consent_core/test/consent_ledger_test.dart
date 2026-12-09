import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 9, 10);
  final t1 = Ticket('t1', 'MGR', now.add(const Duration(minutes: 2)));
  late ConsentLedger l;
  setUp(() => l = ConsentLedger());

  Ticket? prompt(
          {String consent = 'active', Ticket? ticket, String peer = 'MGR'}) =>
      l.promptTicket(
          consent: consent, ticket: ticket ?? t1, peerId: peer, now: now);

  AcceptResult accept(int id,
          {String consent = 'active', String peer = 'MGR', DateTime? at}) =>
      l.accept(connId: id, consent: consent, peerId: peer, now: at ?? now);

  group('accept (Accept button path)', () {
    test('without a remembered prompt ticket -> rejected', () {
      final r = accept(1);
      expect(r.allowed, isFalse);
      expect(r.newlyUsed, isNull);
      expect(l.isAccepted(1), isFalse);
    });

    test('with a remembered valid ticket -> allowed, ticket consumed once', () {
      l.rememberPrompt(1, prompt()!);
      final r = accept(1);
      expect(r.allowed, isTrue);
      expect(r.newlyUsed?.id, 't1');
      expect(l.isAccepted(1), isTrue);
      expect(l.isConsumed('t1'), isTrue);
    });

    test('second tap on the same accepted connection -> allowed, not re-used',
        () {
      l.rememberPrompt(1, prompt()!);
      accept(1);
      final r = accept(1);
      expect(r.allowed, isTrue);
      expect(r.newlyUsed, isNull);
    });

    test('consent no longer active at accept time -> rejected', () {
      l.rememberPrompt(1, prompt()!);
      expect(accept(1, consent: 'revoked').allowed, isFalse);
      expect(l.isConsumed('t1'), isFalse);
    });

    test('ticket expired while dialog open -> rejected', () {
      l.rememberPrompt(1, prompt()!);
      expect(accept(1, at: t1.expiresAt).allowed, isFalse);
    });

    test('peer id mismatch at accept -> rejected', () {
      l.rememberPrompt(1, t1);
      expect(accept(1, peer: 'OTHER').allowed, isFalse);
    });
  });

  group('single-use tickets', () {
    test('consumed ticket no longer allows a prompt', () {
      l.rememberPrompt(1, prompt()!);
      accept(1);
      expect(prompt(), isNull);
    });

    test('two prompts on one ticket: only the first accept wins', () {
      l.rememberPrompt(1, prompt()!);
      l.rememberPrompt(2, prompt()!);
      expect(accept(1).allowed, isTrue);
      expect(accept(2).allowed, isFalse);
      expect(l.isAccepted(2), isFalse);
    });

    test('a new ticket id works after the old one was used', () {
      l.rememberPrompt(1, prompt()!);
      accept(1);
      final t2 = Ticket('t2', 'MGR', t1.expiresAt);
      expect(prompt(ticket: t2)?.id, 't2');
    });
  });

  group('already-authorized arrival', () {
    test('connection accepted through the gate -> kept, no new ticket use', () {
      l.rememberPrompt(1, prompt()!);
      accept(1);
      final r = l.admitAuthorized(
          connId: 1, consent: 'active', ticket: t1, peerId: 'MGR', now: now);
      expect(r.allowed, isTrue);
      expect(r.newlyUsed, isNull);
    });

    test('no valid ticket -> rejected', () {
      final r = l.admitAuthorized(
          connId: 5, consent: 'active', ticket: null, peerId: 'MGR', now: now);
      expect(r.allowed, isFalse);
    });

    test('valid unused ticket -> allowed and consumed', () {
      final r = l.admitAuthorized(
          connId: 5, consent: 'active', ticket: t1, peerId: 'MGR', now: now);
      expect(r.allowed, isTrue);
      expect(r.newlyUsed?.id, 't1');
      expect(l.isConsumed('t1'), isTrue);
    });

    test('ticket already used -> rejected', () {
      l.rememberPrompt(1, prompt()!);
      accept(1);
      final r = l.admitAuthorized(
          connId: 6, consent: 'active', ticket: t1, peerId: 'MGR', now: now);
      expect(r.allowed, isFalse);
    });
  });

  test('retainOnly forgets prompts and accepts of gone connections', () {
    l.rememberPrompt(1, prompt()!);
    l.retainOnly({2});
    expect(accept(1).allowed, isFalse);
  });

  test('reset forgets prompts and accepts', () {
    l.rememberPrompt(1, prompt()!);
    l.reset();
    expect(accept(1).allowed, isFalse);
    expect(l.isAccepted(1), isFalse);
  });
}

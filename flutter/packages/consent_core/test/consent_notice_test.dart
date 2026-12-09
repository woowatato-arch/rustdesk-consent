import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

void main() {
  test('connected title names the manager', () {
    expect(
        consentNoticeTitle(
            connected: true,
            managerName: '홍길동',
            consentExpiresAt: DateTime.utc(2027, 1, 1)),
        '관리자 홍길동님이 이 휴대폰을 원격 관리 중입니다');
  });

  test('idle title shows consent expiry as local YYYY-MM-DD', () {
    final exp = DateTime(2027, 3, 5, 23, 59); // local
    expect(
        consentNoticeTitle(
            connected: false, managerName: 'x', consentExpiresAt: exp.toUtc()),
        '원격 관리 앱 사용 중 · 동의 2027-03-05까지');
  });

  test('formatLocalDate pads month and day', () {
    expect(formatLocalDate(DateTime(2027, 1, 9, 12).toUtc()), '2027-01-09');
  });
}

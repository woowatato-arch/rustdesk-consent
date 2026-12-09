/// `YYYY-MM-DD` of [t] in the device's local time zone.
String formatLocalDate(DateTime t) {
  final l = t.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year.toString().padLeft(4, '0')}-${two(l.month)}-${two(l.day)}';
}

/// Title of the always-on service notification.
String consentNoticeTitle({
  required bool connected,
  required String managerName,
  required DateTime consentExpiresAt,
}) =>
    connected
        ? '관리자 $managerName님이 이 휴대폰을 원격 관리 중입니다'
        : '원격 관리 앱 사용 중 · 동의 ${formatLocalDate(consentExpiresAt)}까지';

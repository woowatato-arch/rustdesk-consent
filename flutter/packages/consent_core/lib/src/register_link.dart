/// Returns the registration code carried by a `rustdeskconsent://register`
/// deep link, or null. The result may only PRE-FILL the code field; the
/// person must tap the register button. Ignored once registration is [done].
String? registerLinkPrefill(String? link, {bool done = false}) {
  if (done) return null;
  final u = link == null ? null : Uri.tryParse(link);
  if (u == null || u.scheme != 'rustdeskconsent' || u.host != 'register') {
    return null;
  }
  final c = u.queryParameters['code']?.trim();
  return (c == null || c.isEmpty) ? null : c;
}

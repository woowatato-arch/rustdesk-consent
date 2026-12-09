import 'package:consent_core/consent_core.dart';
import 'package:test/test.dart';

void main() {
  test('valid link yields code to prefill only', () {
    expect(registerLinkPrefill('rustdeskconsent://register?code=ABC123'),
        'ABC123');
  });
  test('links ignored after registration', () {
    expect(registerLinkPrefill('rustdeskconsent://register?code=ABC123', done: true),
        isNull);
  });
  test('wrong scheme/host/empty code ignored', () {
    expect(registerLinkPrefill('https://register?code=X'), isNull);
    expect(registerLinkPrefill('rustdeskconsent://other?code=X'), isNull);
    expect(registerLinkPrefill('rustdeskconsent://register?code='), isNull);
    expect(registerLinkPrefill(null), isNull);
  });
}

import 'package:balsm_api/balsm_api.dart';
import 'package:test/test.dart';

void main() {
  test('redactUrl drops query and fragment and masks opaque segments', () {
    expect(redactUrl('https://api.test:8443/api/v1/t/abc123?t=token#k=key'), 'https://api.test:8443/api/v1/t/:id');
    expect(redactUrl('balsm://auth/link?t=token'), 'balsm://auth/link');
  });

  test('redactUrl handles relative and authority-less input', () {
    expect(redactUrl('/care/abc123?q=x'), '/care/:id');
    expect(redactUrl('?t=token'), kRedacted);
    expect(redactUrl('mailto:someone'), 'mailto:/:id');
  });

  test('redactUrl redacts unparseable input wholesale', () {
    expect(redactUrl('http://[bad'), kRedacted);
  });

  test('redactIfUrlValued rewrites only string values under URL keys', () {
    expect(redactIfUrlValued('url', 'https://api.test/me?x=1'), 'https://api.test/me');
    expect(redactIfUrlValued('url', 7), 7);
    expect(redactIfUrlValued('route', '/a?b=c'), '/a?b=c');
  });
}

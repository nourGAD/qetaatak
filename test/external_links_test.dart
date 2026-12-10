import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/external_links.dart';

void main() {
  test('External links accept only safe HTTPS URLs', () {
    expect(safeExternalUri('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), isNotNull);
    expect(safeExternalUri('https://udemy.com/course/example'), isNotNull);
    for (final value in ['javascript:alert(1)', 'http://example.com', 'https://127.0.0.1', 'https://example.com@evil.example', 'https://localhost', 'https://example.com:1234']) {
      expect(safeExternalUri(value), isNull, reason: value);
    }
  });
}

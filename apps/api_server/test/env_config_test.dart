import 'package:api_server/config/env.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    Env.load();
  });

  test('local MinIO endpoint skips Glacier storage class', () {
    // Uses .env or platform env from test runner; defaults in .env.example are local.
    if (Env.isLocalObjectStorage) {
      expect(Env.effectiveImageStorageClass, isNull);
    } else {
      expect(Env.effectiveImageStorageClass, isNotNull);
    }
  });
}

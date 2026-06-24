import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/core/utils/storage_enforcer.dart';

void main() {
  test('storage enforcer constants are aligned with the plan', () {
    expect(StorageEnforcer.minFreeSpaceGb, 30);
    expect(StorageEnforcer.reserveSpaceGb, 25);
    expect(StorageEnforcer.minFreeSpaceMb, 30 * 1024);
    expect(StorageEnforcer.reserveSpaceMb, 25 * 1024);
  });
}

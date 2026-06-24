import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/user.dart';

void main() {
  group('UserRole RBAC flags', () {
    test('OWNER has full access flags', () {
      const role = UserRole.owner;
      expect(role.canViewAnalytics, isTrue);
      expect(role.canViewBays, isTrue);
      expect(role.canManageUsers, isTrue);
      expect(role.canManageCenters, isTrue);
    });

    test('SUPERVISOR can view bays and analytics but not manage users', () {
      const role = UserRole.supervisor;
      expect(role.canViewAnalytics, isTrue);
      expect(role.canViewBays, isTrue);
      expect(role.canManageUsers, isFalse);
      expect(role.canManageCenters, isFalse);
    });

    test('TECHNICIAN has job-only access flags', () {
      const role = UserRole.technician;
      expect(role.canViewAnalytics, isFalse);
      expect(role.canViewBays, isFalse);
      expect(role.canManageUsers, isFalse);
      expect(role.canManageCenters, isFalse);
    });

    test('fromString maps API role values', () {
      expect(UserRole.fromString('OWNER'), UserRole.owner);
      expect(UserRole.fromString('SUPERVISOR'), UserRole.supervisor);
      expect(UserRole.fromString('TECHNICIAN'), UserRole.technician);
    });
  });
}

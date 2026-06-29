import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/analytics.dart';
import 'package:flutter_app/domain/entities/user.dart';

void main() {
  const settings = AnalyticsSettings(
    supervisorAnalyticsEnabled: true,
    supervisorFinancialAccessEnabled: false,
  );

  const settingsFinancialOn = AnalyticsSettings(
    supervisorAnalyticsEnabled: true,
    supervisorFinancialAccessEnabled: true,
  );

  const settingsAnalyticsOff = AnalyticsSettings(
    supervisorAnalyticsEnabled: false,
    supervisorFinancialAccessEnabled: false,
  );

  group('UserRole RBAC flags', () {
    test('OWNER has full access flags', () {
      const role = UserRole.owner;
      expect(role.canViewAnalytics(settings), isTrue);
      expect(role.canViewOperationsAnalytics(settings), isTrue);
      expect(role.canViewFinancialAnalytics(settings), isTrue);
      expect(role.canViewCustomers, isTrue);
      expect(role.canViewPatronFinancials, isTrue);
      expect(role.canLoadVehiclePhotos, isTrue);
      expect(role.canViewBays, isTrue);
      expect(role.canManageUsers, isTrue);
      expect(role.canManageCenters, isTrue);
    });

    test('SUPERVISOR can view operations but not financial by default', () {
      const role = UserRole.supervisor;
      expect(role.canViewAnalytics(settings), isTrue);
      expect(role.canViewOperationsAnalytics(settings), isTrue);
      expect(role.canViewFinancialAnalytics(settings), isFalse);
      expect(role.canViewFinancialAnalytics(settingsFinancialOn), isTrue);
      expect(role.canViewCustomers, isTrue);
      expect(role.canViewPatronFinancials, isFalse);
      expect(role.canLoadVehiclePhotos, isTrue);
      expect(role.canViewBays, isTrue);
      expect(role.canManageUsers, isFalse);
      expect(role.canManageCenters, isFalse);
    });

    test('SUPERVISOR with analytics disabled sees no analytics', () {
      const role = UserRole.supervisor;
      expect(role.canViewAnalytics(settingsAnalyticsOff), isFalse);
      expect(role.canViewOperationsAnalytics(settingsAnalyticsOff), isFalse);
    });

    test('TECHNICIAN has job-only access flags', () {
      const role = UserRole.technician;
      expect(role.canViewAnalytics(settings), isFalse);
      expect(role.canViewOperationsAnalytics(settings), isFalse);
      expect(role.canViewFinancialAnalytics(settings), isFalse);
      expect(role.canViewCustomers, isFalse);
      expect(role.canViewPatronFinancials, isFalse);
      expect(role.canLoadVehiclePhotos, isFalse);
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

import 'package:postgres/postgres.dart';

import '../db/database.dart';
import 'loyalty_scoring.dart';

class LoyaltyService {
  LoyaltyService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  Future<void> refreshAll({String? enterpriseId}) async {
    if (enterpriseId == null) {
      await _db.execute(Sql('CALL refresh_patron_loyalty(NULL)'));
      return;
    }
    await _db.execute(
      Sql.named('CALL refresh_patron_loyalty(@enterpriseId)'),
      parameters: {'enterpriseId': enterpriseId},
    );
  }

  Future<void> refreshPatron(String patronId) async {
    final patron = await _findPatronEnterprise(patronId);
    if (patron == null) {
      return;
    }
    await _db.execute(
      Sql.named('CALL refresh_patron_loyalty(@enterpriseId)'),
      parameters: {'enterpriseId': patron},
    );
  }

  /// Detailing fast-track: ₹5,000+ single invoice locks Gold floor for 6 months.
  Future<void> onJobCompleted({
    required String enterpriseId,
    required String patronId,
    required String jobId,
    required num amountPaid,
  }) async {
    if (amountPaid < fastTrackThresholdInr) {
      await refreshPatron(patronId);
      return;
    }

    final expiresAt = DateTime.now().toUtc().add(
      const Duration(days: fastTrackMonths * 30),
    );

    await _db.execute(
      Sql.named('''
        INSERT INTO patron_tier_overrides (
          override_id, patron_id, enterprise_id, source_job_id, floor_tier, expires_at
        )
        VALUES (
          gen_random_uuid()::text, @patronId, @enterpriseId, @jobId, @floorTier, @expiresAt
        )
      '''),
      parameters: {
        'patronId': patronId,
        'enterpriseId': enterpriseId,
        'jobId': jobId,
        'floorTier': fastTrackFloorTier,
        'expiresAt': expiresAt,
      },
    );

    await refreshPatron(patronId);
  }

  Future<String?> _findPatronEnterprise(String patronId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT enterprise_id
        FROM patrons
        WHERE patron_id = @patronId
        LIMIT 1
      '''),
      parameters: {'patronId': patronId},
    );
    if (result.isEmpty) {
      return null;
    }
    return result.first.toColumnMap()['enterprise_id'] as String;
  }
}

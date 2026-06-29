import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/bay_state.dart';

import '../fixtures/job_fixtures.dart';

void main() {
  group('resolveBayOccupancy', () {
    test('returns vacant when no job uses the bay', () {
      final occupancy = resolveBayOccupancy('bay-1', [
        testJob(bayId: 'bay-2', status: 'InProgress'),
      ]);
      expect(occupancy.state, BayState.vacant);
      expect(occupancy.job, isNull);
    });

    test('returns active for in-progress job on bay', () {
      final job = testJob(bayId: 'bay-1', status: 'InProgress');
      final occupancy = resolveBayOccupancy('bay-1', [job]);
      expect(occupancy.state, BayState.active);
      expect(occupancy.job?.jobId, job.jobId);
    });

    test('returns reserved for queued job assigned to bay', () {
      final job = testJob(bayId: 'bay-1', status: 'Queued');
      final occupancy = resolveBayOccupancy('bay-1', [job]);
      expect(occupancy.state, BayState.reserved);
      expect(occupancy.job?.jobId, job.jobId);
    });

    test('returns reserved for pending job assigned to bay', () {
      final job = testJob(bayId: 'bay-1', status: 'Pending');
      final occupancy = resolveBayOccupancy('bay-1', [job]);
      expect(occupancy.state, BayState.reserved);
    });
  });
}

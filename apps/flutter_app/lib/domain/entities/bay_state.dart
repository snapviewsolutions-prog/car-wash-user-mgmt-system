import 'job.dart';

enum BayState { vacant, reserved, active }

class BayOccupancy {
  const BayOccupancy({required this.state, this.job});

  final BayState state;
  final Job? job;
}

BayOccupancy resolveBayOccupancy(String bayId, List<Job> jobs) {
  Job? match;
  for (final job in jobs) {
    if (job.bayId == bayId && job.isActive) {
      match = job;
      break;
    }
  }

  if (match == null) {
    return const BayOccupancy(state: BayState.vacant);
  }
  if (match.isInProgress) {
    return BayOccupancy(state: BayState.active, job: match);
  }
  if (match.isWaitingInQueue) {
    return BayOccupancy(state: BayState.reserved, job: match);
  }
  return const BayOccupancy(state: BayState.vacant);
}

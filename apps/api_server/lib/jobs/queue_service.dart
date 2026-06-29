/// Bay-aware queue ordering, expected delivery computation, and dispatch.
library;

import 'package:postgres/postgres.dart';

import '../db/database.dart';
import 'job_types.dart';

/// Minutes per [JobTypes] value used for scheduling estimates.
const Map<String, int> jobTypeServiceMinutes = {
  JobTypes.fullWash: 45,
  JobTypes.bodyWash: 30,
  JobTypes.polishAndWax: 60,
  JobTypes.interiorDeepClean: 90,
};

const int defaultServiceMinutes = 45;
const Duration deadlineWarningWindow = Duration(minutes: 15);

int serviceMinutesForJobType(String? jobType) {
  if (jobType == null || jobType.isEmpty) {
    return defaultServiceMinutes;
  }
  return jobTypeServiceMinutes[jobType] ?? defaultServiceMinutes;
}

bool isQueueWaitingStatus(String status) =>
    status == 'Queued' || status == 'Pending';

bool isActiveQueueStatus(String status) =>
    isQueueWaitingStatus(status) || status == 'InProgress';

/// Parses optional `HH:mm` (24h). Returns null when empty (immediate request).
DateTime? parseDeliveryDeadlineTime(String? hhmm, DateTime nowUtc) {
  if (hhmm == null || hhmm.trim().isEmpty) {
    return null;
  }
  final match = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(hhmm.trim());
  if (match == null) {
    throw FormatException('deliveryDeadlineTime must be HH:mm (24h).');
  }
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  var deadline = DateTime.utc(
    nowUtc.year,
    nowUtc.month,
    nowUtc.day,
    hours,
    minutes,
  );
  if (!deadline.isAfter(nowUtc)) {
    deadline = deadline.add(const Duration(days: 1));
  }
  return deadline;
}

class QueueJobSnapshot {
  QueueJobSnapshot({
    required this.jobId,
    required this.status,
    required this.jobType,
    required this.createdAt,
    this.requestedDeliveryAt,
    this.expectedDeliveryAt,
    this.bayId,
    this.startedAt,
  });

  final String jobId;
  final String status;
  final String? jobType;
  final DateTime createdAt;
  final DateTime? requestedDeliveryAt;
  final DateTime? expectedDeliveryAt;
  final String? bayId;
  final DateTime? startedAt;

  bool get isImmediate => requestedDeliveryAt == null;

  int get serviceMinutes => serviceMinutesForJobType(jobType);

  DateTime estimatedCompletionAt(DateTime nowUtc) {
    if (status == 'InProgress') {
      final start = startedAt ?? nowUtc;
      return start.add(Duration(minutes: serviceMinutes));
    }
    return nowUtc.add(Duration(minutes: serviceMinutes));
  }
}

/// Sort key for live-queue display and dispatch (earlier = higher priority).
List<QueueJobSnapshot> computeDispatchOrder(
  List<QueueJobSnapshot> waitingJobs,
  List<QueueJobSnapshot> inProgressJobs,
  DateTime nowUtc,
) {
  final waiting = waitingJobs
      .where((job) => isQueueWaitingStatus(job.status))
      .toList();
  if (waiting.isEmpty) {
    return const [];
  }

  final bayEndTimes = inProgressJobs
      .map((job) => job.estimatedCompletionAt(nowUtc))
      .toList()
    ..sort();

  final ordered = <QueueJobSnapshot>[];
  final remaining = List<QueueJobSnapshot>.from(waiting);

  while (remaining.isNotEmpty) {
    final immediates = remaining.where((job) => job.isImmediate).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final scheduled = remaining.where((job) => !job.isImmediate).toList()
      ..sort(
        (a, b) => a.requestedDeliveryAt!.compareTo(b.requestedDeliveryAt!),
      );

    QueueJobSnapshot? pick;

    for (final immediate in immediates) {
      if (!_startingWouldViolateScheduled(
        immediate,
        scheduled,
        bayEndTimes,
        nowUtc,
      )) {
        pick = immediate;
        break;
      }
    }

    pick ??= scheduled.isNotEmpty
        ? scheduled.first
        : (immediates.isNotEmpty ? immediates.first : null);

    if (pick == null) {
      break;
    }

    ordered.add(pick);
    remaining.remove(pick);

    final bayFreeAt = bayEndTimes.isEmpty
        ? nowUtc
        : (bayEndTimes.first.isBefore(nowUtc) ? nowUtc : bayEndTimes.first);
    if (bayEndTimes.isNotEmpty) {
      bayEndTimes.removeAt(0);
    }
    final completion = bayFreeAt.add(Duration(minutes: pick.serviceMinutes));
    bayEndTimes.add(completion);
    bayEndTimes.sort();
  }

  return ordered;
}

/// Picks a [createdAt] so a new waiting job sorts immediately after [insertAfterJobId].
DateTime resolveCreatedAtForQueueInsert({
  required DateTime nowUtc,
  required List<QueueJobSnapshot> waitingJobs,
  required List<QueueJobSnapshot> inProgressJobs,
  required String insertAfterJobId,
}) {
  final dispatchOrder = computeDispatchOrder(
    waitingJobs,
    inProgressJobs,
    nowUtc,
  );
  final index = dispatchOrder.indexWhere((job) => job.jobId == insertAfterJobId);
  if (index < 0) {
    throw FormatException(
      'insertAfterJobId must reference a job in the active queue.',
    );
  }

  final afterAt = dispatchOrder[index].createdAt;
  if (index + 1 < dispatchOrder.length) {
    final beforeAt = dispatchOrder[index + 1].createdAt;
    final gapMs = beforeAt.difference(afterAt).inMilliseconds;
    if (gapMs > 1) {
      return afterAt.add(Duration(milliseconds: gapMs ~/ 2));
    }
    return afterAt.add(const Duration(milliseconds: 1));
  }

  final candidate = afterAt.add(const Duration(milliseconds: 1));
  return candidate.isAfter(nowUtc) ? candidate : nowUtc;
}

bool _startingWouldViolateScheduled(
  QueueJobSnapshot immediate,
  List<QueueJobSnapshot> scheduled,
  List<DateTime> bayEndTimes,
  DateTime nowUtc,
) {
  if (scheduled.isEmpty) {
    return false;
  }

  final simulatedEnds = List<DateTime>.from(bayEndTimes)..sort();
  final startAt = simulatedEnds.isEmpty
      ? nowUtc
      : (simulatedEnds.first.isBefore(nowUtc) ? nowUtc : simulatedEnds.first);
  if (simulatedEnds.isNotEmpty) {
    simulatedEnds.removeAt(0);
  }
  final immediateDone = startAt.add(Duration(minutes: immediate.serviceMinutes));
  simulatedEnds.add(immediateDone);
  simulatedEnds.sort();

  for (final job in scheduled) {
    final deadline = job.requestedDeliveryAt!;
    final slotStart = simulatedEnds.isEmpty
        ? nowUtc
        : (simulatedEnds.first.isBefore(nowUtc) ? nowUtc : simulatedEnds.first);
    if (simulatedEnds.isNotEmpty) {
      simulatedEnds.removeAt(0);
    }
    final slotDone = slotStart.add(Duration(minutes: job.serviceMinutes));
    if (slotDone.isAfter(deadline)) {
      return true;
    }
    simulatedEnds.add(slotDone);
    simulatedEnds.sort();
  }

  return false;
}

DateTime computeExpectedDeliveryForImmediate({
  required List<QueueJobSnapshot> waitingJobs,
  required List<QueueJobSnapshot> inProgressJobs,
  required QueueJobSnapshot newJob,
  required DateTime nowUtc,
}) {
  final dispatchOrder = computeDispatchOrder(
    [...waitingJobs, newJob],
    inProgressJobs,
    nowUtc,
  );

  var cursor = nowUtc;
  final bayEnds = inProgressJobs
      .map((job) => job.estimatedCompletionAt(nowUtc))
      .toList()
    ..sort();

  for (final job in dispatchOrder) {
    while (bayEnds.isNotEmpty && !bayEnds.first.isAfter(cursor)) {
      bayEnds.removeAt(0);
    }
    final startAt = bayEnds.isEmpty
        ? cursor
        : (bayEnds.first.isBefore(cursor) ? cursor : bayEnds.first);
    final doneAt = startAt.add(Duration(minutes: job.serviceMinutes));
    if (job.jobId == newJob.jobId) {
      return doneAt;
    }
    if (bayEnds.isNotEmpty) {
      bayEnds.removeAt(0);
    }
    bayEnds.add(doneAt);
    bayEnds.sort();
    cursor = startAt;
  }

  return nowUtc.add(Duration(minutes: newJob.serviceMinutes));
}

bool isDeadlineWarning(DateTime? requestedDeliveryAt, DateTime nowUtc) {
  if (requestedDeliveryAt == null) {
    return false;
  }
  final diff = requestedDeliveryAt.difference(nowUtc);
  return diff.inMilliseconds > 0 && diff <= deadlineWarningWindow;
}

class QueueService {
  QueueService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  Future<List<QueueJobSnapshot>> loadActiveJobs(
    String enterpriseId,
    String centerId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT job_id, status, job_type, created_at,
               requested_delivery_at, expected_delivery_at, bay_id, started_at
        FROM jobs
        WHERE enterprise_id = @enterpriseId
          AND center_id = @centerId
          AND status IN ('Queued', 'Pending', 'InProgress')
        ORDER BY created_at ASC
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerId': centerId,
      },
    );

    return result.map((row) => _snapshotFromRow(row.toColumnMap())).toList();
  }

  Future<List<String>> loadActiveBayIds(
    String enterpriseId,
    String centerId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT bay_id
        FROM bays
        WHERE enterprise_id = @enterpriseId
          AND center_id = @centerId
          AND is_active = TRUE
        ORDER BY label ASC
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerId': centerId,
      },
    );
    return result
        .map((row) => row.toColumnMap()['bay_id'] as String)
        .toList();
  }

  Set<String> occupiedBayIds(List<QueueJobSnapshot> jobs) {
    return jobs
        .where((job) => job.status == 'InProgress' && job.bayId != null)
        .map((job) => job.bayId!)
        .toSet();
  }

  Future<void> recalculateImmediateExpectedDeliveries({
    required String enterpriseId,
    required String centerId,
    required DateTime nowUtc,
  }) async {
    final active = await loadActiveJobs(enterpriseId, centerId);
    final waiting = active.where((job) => isQueueWaitingStatus(job.status));
    final inProgress =
        active.where((job) => job.status == 'InProgress').toList();

    for (final job in waiting.where((job) => job.isImmediate)) {
      final othersWaiting = waiting
          .where((j) => j.jobId != job.jobId)
          .toList();
      final expected = computeExpectedDeliveryForImmediate(
        waitingJobs: othersWaiting,
        inProgressJobs: inProgress,
        newJob: job,
        nowUtc: nowUtc,
      );
      await _db.execute(
        Sql.named('''
          UPDATE jobs
          SET expected_delivery_at = @expected
          WHERE job_id = @jobId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'expected': expected.toUtc(),
          'jobId': job.jobId,
          'enterpriseId': enterpriseId,
        },
      );
    }
  }

  /// Assigns free bays to the highest-priority waiting jobs.
  Future<void> dispatchWaitingJobs({
    required String enterpriseId,
    required String centerId,
    required DateTime nowUtc,
  }) async {
    final active = await loadActiveJobs(enterpriseId, centerId);
    final waiting = active
        .where((job) => isQueueWaitingStatus(job.status))
        .toList();
    final inProgress =
        active.where((job) => job.status == 'InProgress').toList();

    if (waiting.isEmpty) {
      return;
    }

    final allBayIds = await loadActiveBayIds(enterpriseId, centerId);
    var occupied = occupiedBayIds(inProgress);
    var freeBays = allBayIds.where((id) => !occupied.contains(id)).toList();

    final order = computeDispatchOrder(waiting, inProgress, nowUtc);

    for (final job in order) {
      if (freeBays.isEmpty) {
        break;
      }
      final bayId = freeBays.removeAt(0);
      await _db.execute(
        Sql.named('''
          UPDATE jobs
          SET status = 'InProgress',
              bay_id = @bayId,
              started_at = COALESCE(started_at, NOW())
          WHERE job_id = @jobId
            AND enterprise_id = @enterpriseId
            AND status IN ('Queued', 'Pending')
        '''),
        parameters: {
          'bayId': bayId,
          'jobId': job.jobId,
          'enterpriseId': enterpriseId,
        },
      );
      occupied = {...occupied, bayId};
    }
  }

  QueueJobSnapshot _snapshotFromRow(Map<String, dynamic> row) {
    return QueueJobSnapshot(
      jobId: row['job_id'] as String,
      status: row['status'] as String,
      jobType: row['job_type'] as String?,
      createdAt: _asUtc(row['created_at']),
      requestedDeliveryAt: row['requested_delivery_at'] == null
          ? null
          : _asUtc(row['requested_delivery_at']),
      expectedDeliveryAt: row['expected_delivery_at'] == null
          ? null
          : _asUtc(row['expected_delivery_at']),
      bayId: row['bay_id'] as String?,
      startedAt:
          row['started_at'] == null ? null : _asUtc(row['started_at']),
    );
  }

  DateTime _asUtc(dynamic value) {
    if (value is DateTime) {
      return value.toUtc();
    }
    return DateTime.parse(value.toString()).toUtc();
  }
}

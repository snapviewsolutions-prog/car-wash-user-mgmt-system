import 'package:api_server/jobs/queue_service.dart';
import 'package:test/test.dart';

QueueJobSnapshot _job({
  required String id,
  String status = 'Queued',
  String? jobType,
  DateTime? requested,
  DateTime? created,
}) {
  return QueueJobSnapshot(
    jobId: id,
    status: status,
    jobType: jobType ?? 'Body Wash',
    createdAt: created ?? DateTime.utc(2026, 1, 1, 10),
    requestedDeliveryAt: requested,
  );
}

void main() {
  final now = DateTime.utc(2026, 6, 23, 10);

  test('parseDeliveryDeadlineTime returns null for empty input', () {
    expect(parseDeliveryDeadlineTime(null, now), isNull);
    expect(parseDeliveryDeadlineTime('  ', now), isNull);
  });

  test('parseDeliveryDeadlineTime parses HH:mm and rolls to tomorrow if past', () {
    final parsed = parseDeliveryDeadlineTime('09:30', now);
    expect(parsed, DateTime.utc(2026, 6, 24, 9, 30));
  });

  test('immediate jobs are ordered FIFO when no scheduled jobs', () {
    final order = computeDispatchOrder(
      [
        _job(id: 'b', created: DateTime.utc(2026, 1, 1, 11)),
        _job(id: 'a', created: DateTime.utc(2026, 1, 1, 10)),
      ],
      const [],
      now,
    );
    expect(order.map((job) => job.jobId).toList(), ['a', 'b']);
  });

  test('scheduled job with tight deadline is prioritized over later immediate', () {
    final order = computeDispatchOrder(
      [
        _job(id: 'imm', created: DateTime.utc(2026, 1, 1, 9)),
        _job(
          id: 'sched',
          requested: DateTime.utc(2026, 6, 23, 10, 35),
          created: DateTime.utc(2026, 1, 1, 11),
        ),
      ],
      const [],
      now,
    );
    expect(order.first.jobId, 'sched');
  });

  test('computeExpectedDeliveryForImmediate accounts for queue depth', () {
    final inProgress = [
      QueueJobSnapshot(
        jobId: 'active',
        status: 'InProgress',
        jobType: 'Body Wash',
        createdAt: now.subtract(const Duration(minutes: 10)),
        startedAt: now.subtract(const Duration(minutes: 10)),
      ),
    ];
    final waiting = [
      _job(id: 'ahead', created: DateTime.utc(2026, 1, 1, 9)),
    ];
    final newcomer = _job(id: 'new', created: DateTime.utc(2026, 1, 1, 12));

    final expected = computeExpectedDeliveryForImmediate(
      waitingJobs: waiting,
      inProgressJobs: inProgress,
      newJob: newcomer,
      nowUtc: now,
    );

    expect(
      expected.isAfter(now.add(const Duration(minutes: 40))),
      isTrue,
    );
  });

  test('serviceMinutesForJobType falls back to default', () {
    expect(serviceMinutesForJobType('Full Wash'), 45);
    expect(serviceMinutesForJobType('Unknown'), defaultServiceMinutes);
  });

  test('resolveCreatedAtForQueueInsert places job between two waiting jobs', () {
    final first = _job(id: 'a', created: DateTime.utc(2026, 1, 1, 10));
    final third = _job(id: 'c', created: DateTime.utc(2026, 1, 1, 12));
    final inserted = resolveCreatedAtForQueueInsert(
      nowUtc: now,
      waitingJobs: [first, third],
      inProgressJobs: const [],
      insertAfterJobId: 'a',
    );
    expect(inserted.isAfter(first.createdAt), isTrue);
    expect(inserted.isBefore(third.createdAt), isTrue);
  });
}

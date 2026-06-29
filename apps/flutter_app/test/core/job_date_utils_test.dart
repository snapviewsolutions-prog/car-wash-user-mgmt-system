import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/core/theme/app_colors.dart';
import 'package:flutter_app/core/theme/job_status_theme.dart';
import 'package:flutter_app/core/utils/job_date_utils.dart';
import 'package:flutter_app/domain/entities/job.dart';

import '../fixtures/job_fixtures.dart';

void main() {
  group('job_date_utils', () {
    final now = DateTime(2026, 6, 25, 12);

    test('relevantTimestamp prefers completedAt', () {
      final job = testJob(
        completedAt: '2026-06-25T08:00:00Z',
        startedAt: '2026-06-25T07:00:00Z',
        createdAt: '2026-06-25T06:00:00Z',
      );
      expect(relevantTimestamp(job), '2026-06-25T08:00:00Z');
    });

    test('formatJobListTimestamp shows time for today', () {
      final job = testJob(completedAt: '2026-06-25T08:30:00Z');
      final label = formatJobListTimestamp(job, now: now);
      expect(label, isNotEmpty);
      expect(label, isNot('Yesterday'));
    });

    test('formatJobListTimestamp shows Yesterday', () {
      final job = testJob(completedAt: '2026-06-24T10:00:00Z');
      expect(formatJobListTimestamp(job, now: now), 'Yesterday');
    });

    test('groupJobsByDate creates TODAY and YESTERDAY sections', () {
      final jobs = [
        testJob(
          jobId: 'today',
          completedAt: '2026-06-25T09:00:00Z',
          status: 'Completed',
        ),
        testJob(
          jobId: 'yesterday',
          completedAt: '2026-06-24T09:00:00Z',
          status: 'Completed',
        ),
      ];

      final sections = groupJobsByDate(jobs, now: now);
      expect(sections.length, 2);
      expect(sections[0].header, 'TODAY');
      expect(sections[0].jobs.single.jobId, 'today');
      expect(sections[1].header, 'YESTERDAY');
    });

    test('jobMatchesSearch matches plate and model', () {
      final job = testJob(registrationNumber: 'KA01AB1234', model: 'i20');
      expect(jobMatchesSearch(job, 'ka01'), isTrue);
      expect(jobMatchesSearch(job, 'i20'), isTrue);
      expect(jobMatchesSearch(job, 'honda'), isFalse);
    });

    test('jobMatchesFilter respects status groups', () {
      expect(
        jobMatchesFilter(testJob(status: 'InProgress'), JobHistoryFilter.inProgress),
        isTrue,
      );
      expect(
        jobMatchesFilter(testJob(status: 'Completed'), JobHistoryFilter.completed),
        isTrue,
      );
      expect(
        jobMatchesFilter(testJob(status: 'Cancelled'), JobHistoryFilter.cancelled),
        isTrue,
      );
      expect(
        jobMatchesFilter(testJob(status: 'Completed'), JobHistoryFilter.inProgress),
        isFalse,
      );
    });
  });

  group('job_status_theme', () {
    test('colorForStatus maps known statuses', () {
      expect(JobStatusTheme.colorForStatus('Completed'), AppColors.statusCompleted);
      expect(JobStatusTheme.colorForStatus('Cancelled'), AppColors.statusCancelled);
      expect(JobStatusTheme.colorForStatus('InProgress'), AppColors.statusProgress);
      expect(JobStatusTheme.colorForStatus('Queued'), AppColors.statusPending);
    });
  });
}

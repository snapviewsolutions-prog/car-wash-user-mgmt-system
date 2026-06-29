import 'package:intl/intl.dart';

import '../../domain/entities/job.dart';

class JobDateSection {
  const JobDateSection({required this.header, required this.jobs});

  final String header;
  final List<Job> jobs;
}

String? relevantTimestamp(Job job) {
  return job.completedAt ??
      job.cancelledAt ??
      job.startedAt ??
      job.createdAt;
}

DateTime? relevantDateTime(Job job) {
  final raw = relevantTimestamp(job);
  if (raw == null || raw.isEmpty) {
    return null;
  }
  return DateTime.parse(raw).toLocal();
}

int compareJobsNewestFirst(Job a, Job b) {
  final aDate = relevantDateTime(a);
  final bDate = relevantDateTime(b);
  if (aDate == null && bDate == null) {
    return 0;
  }
  if (aDate == null) {
    return 1;
  }
  if (bDate == null) {
    return -1;
  }
  return bDate.compareTo(aDate);
}

String formatJobListTimestamp(Job job, {DateTime? now}) {
  final date = relevantDateTime(job);
  if (date == null) {
    return '';
  }

  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final jobDay = DateTime(date.year, date.month, date.day);
  final difference = today.difference(jobDay).inDays;

  if (difference == 0) {
    return DateFormat.jm().format(date);
  }
  if (difference == 1) {
    return 'Yesterday';
  }
  if (difference < 7) {
    return DateFormat.E().format(date);
  }
  return DateFormat.MMMd().format(date);
}

String dateSectionHeader(DateTime date, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final sectionDay = DateTime(date.year, date.month, date.day);
  final difference = today.difference(sectionDay).inDays;

  if (difference == 0) {
    return 'TODAY';
  }
  if (difference == 1) {
    return 'YESTERDAY';
  }
  return DateFormat.yMMMMd().format(date).toUpperCase();
}

List<JobDateSection> groupJobsByDate(List<Job> jobs, {DateTime? now}) {
  final sorted = [...jobs]..sort(compareJobsNewestFirst);
  final sections = <JobDateSection>[];
  final buckets = <String, List<Job>>{};
  final order = <String>[];

  for (final job in sorted) {
    final date = relevantDateTime(job);
    final header = date == null
        ? 'UNKNOWN'
        : dateSectionHeader(date, now: now);
    if (!buckets.containsKey(header)) {
      buckets[header] = [];
      order.add(header);
    }
    buckets[header]!.add(job);
  }

  for (final header in order) {
    sections.add(JobDateSection(header: header, jobs: buckets[header]!));
  }
  return sections;
}

bool jobMatchesSearch(Job job, String query) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) {
    return true;
  }

  final haystack = [
    job.displayPlate,
    job.registrationNumber,
    job.make,
    job.model,
    job.vehicleType,
    job.jobType,
  ]
      .whereType<String>()
      .join(' ')
      .toLowerCase();

  return haystack.contains(normalized);
}

enum JobHistoryFilter { all, inProgress, completed, cancelled }

bool jobMatchesFilter(Job job, JobHistoryFilter filter) {
  return switch (filter) {
    JobHistoryFilter.all => true,
    JobHistoryFilter.inProgress =>
      job.isInProgress || job.isWaitingInQueue || job.isAwaitingPayment,
    JobHistoryFilter.completed => job.isCompleted,
    JobHistoryFilter.cancelled => job.isCancelled,
  };
}

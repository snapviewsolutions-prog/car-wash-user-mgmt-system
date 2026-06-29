/// Auto-refresh schedule for the daily summary tab (local device time).
class DailySummaryRefreshSchedule {
  DailySummaryRefreshSchedule._();

  /// Live rollups are cheap to read; poll frequently during business hours.
  static const liveRefreshInterval = Duration(minutes: 2);
  static const windowStartHour = 6;
  static const windowEndHour = 23;

  static bool isSelectedDateToday(DateTime selectedUtcDate) {
    final now = DateTime.now();
    return selectedUtcDate.year == now.year &&
        selectedUtcDate.month == now.month &&
        selectedUtcDate.day == now.day;
  }

  /// Inclusive of 6:00 AM through 11:00 PM local time.
  static bool isWithinRefreshWindow([DateTime? at]) {
    final local = at ?? DateTime.now();
    final minutes = local.hour * 60 + local.minute;
    final start = windowStartHour * 60;
    final end = windowEndHour * 60;
    return minutes >= start && minutes <= end;
  }

  static Duration delayUntilWindowOpens([DateTime? at]) {
    final local = at ?? DateTime.now();
    var nextOpen = DateTime(local.year, local.month, local.day, windowStartHour);
    if (!local.isBefore(nextOpen)) {
      nextOpen = nextOpen.add(const Duration(days: 1));
    }
    return nextOpen.difference(local);
  }

  static Duration delayUntilNextRefresh([DateTime? at]) {
    final local = at ?? DateTime.now();
    if (!isWithinRefreshWindow(local)) {
      return delayUntilWindowOpens(local);
    }
    return liveRefreshInterval;
  }
}

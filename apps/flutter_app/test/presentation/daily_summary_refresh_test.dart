import 'package:flutter_app/presentation/screens/analytics/daily_summary_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DailySummaryRefreshSchedule', () {
    test('refresh window is 6 AM through 11 PM local', () {
      expect(
        DailySummaryRefreshSchedule.isWithinRefreshWindow(
          DateTime(2026, 6, 27, 5, 59),
        ),
        isFalse,
      );
      expect(
        DailySummaryRefreshSchedule.isWithinRefreshWindow(
          DateTime(2026, 6, 27, 6, 0),
        ),
        isTrue,
      );
      expect(
        DailySummaryRefreshSchedule.isWithinRefreshWindow(
          DateTime(2026, 6, 27, 23, 0),
        ),
        isTrue,
      );
      expect(
        DailySummaryRefreshSchedule.isWithinRefreshWindow(
          DateTime(2026, 6, 27, 23, 1),
        ),
        isFalse,
      );
    });

    test('uses two-minute live refresh interval during business hours', () {
      expect(
        DailySummaryRefreshSchedule.delayUntilNextRefresh(
          DateTime(2026, 6, 27, 9, 15),
        ),
        DailySummaryRefreshSchedule.liveRefreshInterval,
      );
    });

    test('after 11 PM schedules next refresh for 6 AM', () {
      final atNight = DateTime(2026, 6, 27, 23, 30);
      final delay = DailySummaryRefreshSchedule.delayUntilNextRefresh(atNight);
      final next = atNight.add(delay);
      expect(next.hour, 6);
      expect(next.day, 28);
    });
  });
}

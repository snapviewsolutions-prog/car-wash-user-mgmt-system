import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';

import 'package:flutter_app/data/adapters/rest/dio_client.dart';
import 'package:flutter_app/data/adapters/rest/rest_analytics_adapter.dart';

void main() {
  group('RestAnalyticsAdapter', () {
    late Dio dio;
    late DioAdapter adapter;
    late RestAnalyticsAdapter analytics;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
      adapter = DioAdapter(dio: dio);
      dio.httpClientAdapter = adapter;
      analytics = RestAnalyticsAdapter(DioClient(dio: dio));
    });

    test('getSummary parses analytics payload', () async {
      adapter.onGet(
        '/analytics/summary',
        (server) => server.reply(
          200,
          {
            'period': 'week',
            'periodStart': '2026-06-15T00:00:00Z',
            'periodEnd': '2026-06-22T00:00:00Z',
            'jobsCount': 3,
            'revenue': 900,
          },
        ),
        queryParameters: {'period': 'week', 'centerId': 'demo-center-1'},
      );

      final summary = await analytics.getSummary(
        period: 'week',
        centerId: 'demo-center-1',
      );

      expect(summary.jobsCount, 3);
      expect(summary.revenue, 900);
    });

    test('getBayUtilization parses bay rows with double minute values', () async {
      adapter.onGet(
        '/analytics/bay-utilization',
        (server) => server.reply(
          200,
          {
            'period': 'week',
            'bays': [
              {
                'bayId': 'demo-bay-1',
                'label': 'Bay 1',
                'occupiedMinutes': 120.5,
                'availableMinutes': 10080.0,
                'utilization': 0.25,
              },
            ],
          },
        ),
        queryParameters: {'period': 'week'},
      );

      final utilization = await analytics.getBayUtilization(period: 'week');

      expect(utilization.bays.single.bayId, 'demo-bay-1');
      expect(utilization.bays.single.occupiedMinutes, 120);
      expect(utilization.bays.single.availableMinutes, 10080);
      expect(utilization.bays.single.utilization, 0.25);
    });
  });
}

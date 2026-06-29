import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/center_service_price.dart';
import 'package:flutter_app/domain/entities/job.dart';
import 'package:flutter_app/domain/utils/center_service_price_lookup.dart';

void main() {
  group('center_service_price_lookup', () {
    const prices = [
      CenterServicePrice(
        vehicleType: 'Sedan',
        jobType: 'Full Wash',
        price: 400,
      ),
      CenterServicePrice(
        vehicleType: 'Others',
        jobType: 'Body Wash',
        price: 250,
      ),
    ];

    test('returns configured price for vehicle and job type', () {
      expect(
        lookupCenterServicePrice(
          prices,
          vehicleType: 'Sedan',
          jobType: 'Full Wash',
        ),
        400,
      );
    });

    test('defaults to 0 when price is not configured', () {
      expect(
        lookupCenterServicePrice(
          prices,
          vehicleType: 'SUV',
          jobType: 'Full Wash',
        ),
        0,
      );
    });

    test('maps custom vehicle types to Others', () {
      expect(
        lookupCenterServicePrice(
          prices,
          vehicleType: 'Truck',
          jobType: 'Body Wash',
        ),
        250,
      );
    });

    test('suggested total sums stored job prices with lookup fallback', () {
      final jobs = [
        const Job(
          jobId: 'j1',
          enterpriseId: 'e1',
          centerId: 'c1',
          vehicleId: 'v1',
          status: 'AwaitingPayment',
          vehicleType: 'Sedan',
          jobType: 'Full Wash',
          price: 500,
        ),
        const Job(
          jobId: 'j2',
          enterpriseId: 'e1',
          centerId: 'c1',
          vehicleId: 'v1',
          status: 'AwaitingPayment',
          vehicleType: 'SUV',
          jobType: 'Body Wash',
        ),
      ];

      expect(suggestedTotalForJobPrices(jobs, prices), 500);
    });
  });
}

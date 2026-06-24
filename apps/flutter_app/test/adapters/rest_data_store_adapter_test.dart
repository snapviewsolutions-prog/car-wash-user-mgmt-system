import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';

import 'package:flutter_app/data/adapters/rest/dio_client.dart';
import 'package:flutter_app/data/adapters/rest/rest_data_store_adapter.dart';

void main() {
  group('RestDataStoreAdapter', () {
    late Dio dio;
    late DioAdapter adapter;
    late RestDataStoreAdapter dataStore;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
      adapter = DioAdapter(dio: dio);
      dio.httpClientAdapter = adapter;
      dataStore = RestDataStoreAdapter(DioClient(dio: dio));
    });

    test('getBootstrap returns centers and bays', () async {
      adapter.onGet(
        '/enterprise/demo-enterprise/bootstrap',
        (server) => server.reply(
          200,
          {
            'enterpriseId': 'demo-enterprise',
            'name': 'Demo Car Wash',
            'featureFlags': {'analytics': true, 'jobs': true},
            'centers': [
              {
                'centerId': 'demo-center-1',
                'name': 'Main Center',
                'bays': [
                  {'bayId': 'demo-bay-1', 'label': 'Bay 1', 'isActive': true},
                  {'bayId': 'demo-bay-2', 'label': 'Bay 2', 'isActive': true},
                ],
              },
            ],
          },
        ),
      );

      final bootstrap = await dataStore.getBootstrap('demo-enterprise');

      expect(bootstrap.enterpriseId, 'demo-enterprise');
      expect(bootstrap.centers.single.bays, hasLength(2));
    });

    test('lookupVehicleByRegistration returns vehicle and customer', () async {
      adapter.onGet(
        '/vehicles/lookup',
        (server) => server.reply(
          200,
          {
            'vehicle': {
              'vehicleId': 'demo-lookup-vehicle',
              'enterpriseId': 'demo-enterprise',
              'registrationNumber': 'KA01AB1234',
              'make': 'Honda',
              'model': 'City',
              'color': 'White',
              'ownerName': 'Rajesh Kumar',
              'ownerPhone': '9876543210',
            },
            'customer': {
              'name': 'Rajesh Kumar',
              'phone': '9876543210',
            },
          },
        ),
      );

      final hit = await dataStore.lookupVehicleByRegistration('KA-01-AB-1234');

      expect(hit, isNotNull);
      expect(hit!.vehicle.make, 'Honda');
      expect(hit.customerName, 'Rajesh Kumar');
    });

    test('lookupVehicleByRegistration returns null when not found', () async {
      adapter.onGet(
        '/vehicles/lookup',
        (server) => server.reply(200, null),
      );

      final hit = await dataStore.lookupVehicleByRegistration('UNKNOWN');
      expect(hit, isNull);
    });

    test('getBootstrap surfaces 404 without network', () async {
      adapter.onGet(
        '/enterprise/bad-enterprise/bootstrap',
        (server) => server.reply(404, {'error': 'Enterprise not found.'}),
      );

      try {
        await dataStore.getBootstrap('bad-enterprise');
        fail('Expected ApiException');
      } on ApiException catch (error) {
        expect(error.statusCode, 404);
        expect(error.message, isNotEmpty);
      }
    });
  });
}

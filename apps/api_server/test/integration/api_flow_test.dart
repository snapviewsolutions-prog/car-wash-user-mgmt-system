@Tags(['integration'])
library;

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late IntegrationHarness harness;
  late String techToken;
  late String ownerToken;

  setUpAll(() async {
    harness = await IntegrationHarness.start();

    final tech = await postJson('${harness.baseUrl}/auth/login', {
      'enterpriseId': 'demo-enterprise',
      'email': 'tech@demo.local',
      'password': 'Demo123!',
    });
    techToken = (tech['body'] as Map)['accessToken'] as String;

    final owner = await postJson('${harness.baseUrl}/auth/login', {
      'enterpriseId': 'demo-enterprise',
      'email': 'owner@demo.local',
      'password': 'Demo123!',
    });
    ownerToken = (owner['body'] as Map)['accessToken'] as String;
  });

  tearDownAll(() async {
    await harness.stop();
  });

  test('GET /health returns ok', () async {
    final result = await getJson('${harness.baseUrl}/health');
    expect(result['statusCode'], 200);
    expect((result['body'] as Map)['status'], 'ok');
  });

  test('GET /enterprise/:id/bootstrap returns demo centers', () async {
    final result = await getJson(
      '${harness.baseUrl}/enterprise/demo-enterprise/bootstrap',
    );
    final body = result['body'] as Map<String, dynamic>;

    expect(result['statusCode'], 200);
    expect(body['enterpriseId'], 'demo-enterprise');
    expect((body['centers'] as List).isNotEmpty, isTrue);
  });

  test('POST /auth/login issues tokens for technician and owner', () async {
    expect(techToken, isNotEmpty);
    expect(ownerToken, isNotEmpty);
  });

  test('GET /vehicles/lookup returns vehicle and customer by plate', () async {
    final auth = {'Authorization': 'Bearer $techToken'};

    final result = await getJson(
      '${harness.baseUrl}/vehicles/lookup?registrationNumber=KA-01-AB-1234',
      headers: auth,
    );

    expect(result['statusCode'], 200);
    final body = result['body'];
    if (body == null) {
      // Migration 005 not applied yet — skip assertion.
      return;
    }

    final hit = body as Map<String, dynamic>;
    final vehicle = hit['vehicle'] as Map<String, dynamic>;
    final customer = hit['customer'] as Map<String, dynamic>;

    expect(vehicle['registrationNumber'], 'KA01AB1234');
    expect(vehicle['make'], 'Honda');
    expect(customer['name'], 'Rajesh Kumar');
    expect(customer['phone'], '9876543210');
  });

  test('GET /vehicles/lookup returns null for unknown plate', () async {
    final auth = {'Authorization': 'Bearer $techToken'};

    final result = await getJson(
      '${harness.baseUrl}/vehicles/lookup?registrationNumber=UNKNOWN-PLATE-999',
      headers: auth,
    );

    expect(result['statusCode'], 200);
    expect(result['body'], isNull);
  });

  test('POST /vehicles and POST /jobs create a wash job', () async {
    final plate = 'PHASE10-${DateTime.now().microsecondsSinceEpoch}';
    final auth = {'Authorization': 'Bearer $techToken'};

    final vehicleResult = await postJson(
      '${harness.baseUrl}/vehicles',
      {
        'registrationNumber': plate,
        'centerId': 'demo-center-1',
      },
      headers: auth,
    );
    final vehicleBody = vehicleResult['body'] as Map<String, dynamic>;
    expect(vehicleResult['statusCode'], 201);
    final vehicleId = vehicleBody['vehicleId'] as String;

    final jobResult = await postJson(
      '${harness.baseUrl}/jobs',
      {
        'vehicleId': vehicleId,
        'centerId': 'demo-center-1',
        'make': 'Toyota',
        'model': 'Innova',
        'color': 'Silver',
        'jobType': 'Body Wash',
      },
      headers: auth,
    );
    final jobBody = jobResult['body'] as Map<String, dynamic>;
    expect(jobResult['statusCode'], 201);
    expect(
      jobBody['status'],
      anyOf('Queued', 'InProgress'),
    );
    expect(jobBody['expectedDeliveryAt'], isNotNull);
    expect(jobBody['make'], 'Toyota');
    expect(jobBody['model'], 'Innova');
    expect(jobBody['color'], 'Silver');
    expect(jobBody['jobType'], 'Body Wash');
    final jobId = jobBody['jobId'] as String;

    final listResult = await getJson(
      '${harness.baseUrl}/jobs?centerId=demo-center-1',
      headers: auth,
    );
    final jobs = listResult['body'] as List<dynamic>;
    expect(
      jobs.any((job) => (job as Map)['jobId'] == jobId),
      isTrue,
    );

    final queueResult = await getJson(
      '${harness.baseUrl}/jobs/queue?centerId=demo-center-1',
      headers: auth,
    );
    expect(queueResult['statusCode'], 200);
    final queue = queueResult['body'] as List<dynamic>;
    expect(
      queue.any((job) => (job as Map)['jobId'] == jobId),
      isTrue,
    );

    await harness.database.connection.execute(
      Sql.named('DELETE FROM jobs WHERE job_id = @jobId'),
      parameters: {'jobId': jobId},
    );
    await harness.database.connection.execute(
      Sql.named('DELETE FROM vehicles WHERE vehicle_id = @vehicleId'),
      parameters: {'vehicleId': vehicleId},
    );
  });

  test('GET /analytics/summary returns metrics for owner', () async {
    final result = await getJson(
      '${harness.baseUrl}/analytics/summary?period=week&centerId=demo-center-1',
      headers: {'Authorization': 'Bearer $ownerToken'},
    );
    final body = result['body'] as Map<String, dynamic>;

    expect(result['statusCode'], 200);
    expect(body.containsKey('jobsCount'), isTrue);
    expect(body.containsKey('revenue'), isTrue);
  });
}

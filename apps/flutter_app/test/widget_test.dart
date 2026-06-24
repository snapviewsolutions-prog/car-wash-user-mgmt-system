import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/bootstrap.dart';

void main() {
  test('Bootstrap parses enterprise payload', () {
    final bootstrap = Bootstrap.fromJson({
      'enterpriseId': 'demo-enterprise',
      'name': 'Demo Car Wash',
      'featureFlags': {'analytics': true, 'jobs': true},
      'centers': [
        {
          'centerId': 'demo-center-1',
          'name': 'Main Center',
          'bays': [
            {'bayId': 'demo-bay-1', 'label': 'Bay 1', 'isActive': true},
          ],
        },
      ],
    });

    expect(bootstrap.enterpriseId, 'demo-enterprise');
    expect(bootstrap.centers.single.bays.single.label, 'Bay 1');
  });
}

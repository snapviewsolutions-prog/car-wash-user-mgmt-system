import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';

import 'package:flutter_app/data/adapters/rest/dio_client.dart';
import 'package:flutter_app/data/adapters/rest/rest_auth_adapter.dart';
import 'package:flutter_app/domain/entities/user.dart';

void main() {
  group('RestAuthAdapter', () {
    late Dio dio;
    late DioAdapter adapter;
    late RestAuthAdapter authAdapter;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
      adapter = DioAdapter(dio: dio);
      dio.httpClientAdapter = adapter;
      authAdapter = RestAuthAdapter(DioClient(dio: dio));
    });

    test('login returns tokens and user', () async {
      adapter.onPost(
        '/auth/login',
        (server) => server.reply(
          200,
          {
            'accessToken': 'access-token',
            'refreshToken': 'refresh-token',
            'user': {
              'userId': 'demo-user-tech',
              'enterpriseId': 'demo-enterprise',
              'email': 'tech@demo.local',
              'displayName': 'Demo Technician',
              'role': 'TECHNICIAN',
              'centerId': 'demo-center-1',
              'isActive': true,
            },
          },
        ),
        data: {
          'enterpriseId': 'demo-enterprise',
          'email': 'tech@demo.local',
          'password': 'Demo123!',
        },
      );

      final result = await authAdapter.login(
        enterpriseId: 'demo-enterprise',
        email: 'tech@demo.local',
        password: 'Demo123!',
      );

      expect(result.tokens.accessToken, 'access-token');
      expect(result.user.role, UserRole.technician);
    });

    test('login surfaces API error without network', () async {
      adapter.onPost(
        '/auth/login',
        (server) => server.reply(401, {'error': 'Invalid email or password.'}),
        data: {
          'enterpriseId': 'demo-enterprise',
          'email': 'bad@demo.local',
          'password': 'wrong',
        },
      );

      try {
        await authAdapter.login(
          enterpriseId: 'demo-enterprise',
          email: 'bad@demo.local',
          password: 'wrong',
        );
        fail('Expected ApiException');
      } on ApiException catch (error) {
        expect(error.statusCode, 401);
        expect(error.message, isNotEmpty);
      }
    });

    test('me returns current user', () async {
      authAdapter.setAccessToken('access-token');
      adapter.onGet(
        '/auth/me',
        (server) => server.reply(
          200,
          {
            'userId': 'demo-user-owner',
            'enterpriseId': 'demo-enterprise',
            'email': 'owner@demo.local',
            'displayName': 'Demo Owner',
            'role': 'OWNER',
            'isActive': true,
          },
        ),
        headers: {'Authorization': 'Bearer access-token'},
      );

      final user = await authAdapter.me();
      expect(user.role, UserRole.owner);
    });
  });
}

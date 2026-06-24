import 'package:api_server/http/json_response.dart';
import 'package:test/test.dart';

void main() {
  test('jsonResponse encodes status payload', () async {
    final response = jsonResponse(200, {'status': 'ok'});

    expect(response.statusCode, 200);
    expect(response.headers['content-type'], 'application/json');
    expect(await response.readAsString(), '{"status":"ok"}');
  });
}

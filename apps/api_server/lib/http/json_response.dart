import 'dart:convert';

import 'package:shelf/shelf.dart';

Response jsonResponse(int status, Object? body) {
  return Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );
}

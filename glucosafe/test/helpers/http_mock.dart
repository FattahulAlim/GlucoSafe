import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<T> withMockClient<T>(
  List<http.Request> requests,
  http.Response Function(http.Request request) respond,
  Future<T> Function() body,
) {
  return http.runWithClient(
    body,
    () => MockClient((request) async {
      requests.add(request);
      return respond(request);
    }),
  );
}
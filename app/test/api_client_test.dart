import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wattwise_app/services/api_client.dart';

import 'support/readme_examples.dart';

void main() {
  test('base URL is cleaned up', () {
    expect(ApiClient.normalizeBaseUrl(' http://127.0.0.1:5000/ '), 'http://127.0.0.1:5000');
    expect(ApiClient.normalizeBaseUrl('10.0.2.2:5000'), 'http://10.0.2.2:5000');
  });

  test('builds URLs from the base URL and sends JSON', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      'http://example.test:5000/',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/bill')) {
          return http.Response(jsonEncode(readmeExample('GET /households/<id>/bill')), 200);
        }
        return http.Response(jsonEncode(readmeExample('POST /households/<id>/readings')), 200);
      }),
    );

    final bill = await client.bill(1, month: '2013-11');
    expect(bill.bill.total, 604.26);
    expect(requests.last.url.toString(), 'http://example.test:5000/households/1/bill?month=2013-11');

    await client.bill(1); // no month -> no query string
    expect(requests.last.url.toString(), 'http://example.test:5000/households/1/bill');

    await client.addReading(2, DateTime(2024, 11, 3), 11.2);
    expect(requests.last.method, 'POST');
    expect(requests.last.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(requests.last.body), {'date': '2024-11-03', 'kwh': 11.2});
  });

  test('a 400 shows the API error message', () async {
    final client = ApiClient(
      'http://x',
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode(readmeExample('POST /households/<id>/readings', index: 1)), 400),
      ),
    );
    await expectLater(
      client.addReading(2, DateTime(2024, 11, 4), -3),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'kWh on 2024-11-04 cannot be negative, got -3.0.')
            .having((e) => e.statusCode, 'statusCode', 400),
      ),
    );
  });

  test('a 500 without JSON still gives a readable message', () async {
    final client = ApiClient('http://x', httpClient: MockClient((_) async => http.Response('<html>boom</html>', 500)));
    await expectLater(
      client.health(),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('error 500'))),
    );
  });

  test('a network failure explains what to check', () async {
    final client = ApiClient(
      'http://127.0.0.1:5999',
      httpClient: MockClient((_) async => throw http.ClientException('Connection refused')),
    );
    await expectLater(
      client.health(),
      throwsA(
        isA<ApiException>()
            .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
            .having((e) => e.message, 'message', contains('Could not reach the API at http://127.0.0.1:5999')),
      ),
    );
  });

  test('an empty base URL is reported, not sent', () async {
    var called = false;
    final client = ApiClient(
      '',
      httpClient: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(client.health(), throwsA(isA<ApiException>()));
    expect(called, isFalse);
  });
}

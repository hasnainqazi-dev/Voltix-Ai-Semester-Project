import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'readme_examples.dart';

/// A fake WattWise API that answers with the example responses in api/README.md.
/// Household 1 is the seeded demo household; household 2 has no readings.
/// A reading of 999 kWh is answered with a 400, to test how the app shows API errors.
MockClient fakeApi({List<http.Request>? log}) => MockClient((request) async {
      log?.add(request);
      final path = request.url.path;
      final get = request.method == 'GET';

      http.Response ok(Map<String, dynamic> body, [int status = 200]) => http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json'});
      http.Response error(String message, int status) => ok({'error': message}, status);

      if (get && path == '/health') return ok(readmeExample('GET /health'));
      if (get && path == '/households') return ok(readmeExample('GET /households'));
      if (!get && path == '/households') return ok(readmeExample('POST /households'), 201);

      final match = RegExp(r'^/households/(\d+)(/.*)$').firstMatch(path);
      if (match == null) return error('Not found', 404);
      final id = int.parse(match.group(1)!);
      final rest = match.group(2)!;
      if (id > 2) return error('Household $id was not found.', 404);

      if (!get && rest == '/readings') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['kwh'] == 999) return error('Test error from the API.', 400);
        return ok(readmeExample('POST /households/<id>/readings'));
      }
      if (!get && rest == '/appliances') return ok(readmeExample('POST /households/<id>/appliances'), 201);

      if (id == 2 && get && rest != '/appliances' && rest != '/forecast') {
        return error('Household 2 has no readings yet. Send some with POST /households/2/readings.', 400);
      }
      return switch (rest) {
        '/bill' => ok(readmeExample('GET /households/<id>/bill')),
        '/forecast' => ok(readmeExample('GET /households/<id>/forecast', index: id == 2 ? 1 : 0)),
        '/slab-warning' => ok(readmeExample('GET /households/<id>/slab-warning')),
        '/appliances' => ok(readmeExample('GET /households/<id>/appliances')),
        '/appliances/breakdown' => ok(readmeExample('GET /households/<id>/appliances/breakdown')),
        '/analysis' => ok(readmeExample('GET /households/<id>/analysis')),
        '/insights' => ok(readmeExample('GET /households/<id>/insights')),
        _ => error('Not found', 404),
      };
    });

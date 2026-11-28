// Optional check against a running API with the seeded demo household.
// Skipped unless WATTWISE_API_URL is set, for example (PowerShell):
//   $env:WATTWISE_API_URL = "http://127.0.0.1:5000"; flutter test test/live_api_test.dart
// It only reads data. The one POST sends a negative reading, which the API must reject.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wattwise_app/services/api_client.dart';

void main() {
  final url = Platform.environment['WATTWISE_API_URL'];
  final skip = url == null ? 'Set WATTWISE_API_URL to run against a live API.' : null;

  test('every endpoint parses for the demo household', () async {
    final api = ApiClient(url!);
    expect((await api.health()).isOk, isTrue);

    final demo = (await api.households()).firstWhere((h) => h.name.startsWith('Demo household'));
    expect(demo.readingCount, greaterThanOrEqualTo(7));

    final bill = await api.bill(demo.id);
    final forecast = await api.forecast(demo.id);
    final slab = await api.slabWarning(demo.id);
    final appliances = await api.appliances(demo.id);
    final breakdown = await api.applianceBreakdown(demo.id);
    final analysis = await api.analysis(demo.id);
    final insights = await api.insights(demo.id);

    expect(bill.bill.total, greaterThan(0));
    expect(forecast.projectedTotal, greaterThanOrEqualTo(forecast.unitsSoFar));
    expect(slab.projectedTotal, forecast.projectedTotal);
    expect(appliances, isNotEmpty);
    expect(breakdown.rows.length, appliances.length);
    expect(analysis.months, isNotEmpty);
    expect(insights.tips, isNotEmpty);

    // ignore: avoid_print
    print(
      'Live API ${api.baseUrl}: ${demo.name}, ${bill.month} so far ${bill.unitsSoFar} kWh / Rs ${bill.bill.total}; '
      'forecast ${forecast.projectedTotal} kWh (${forecast.method}); slab ${slab.slab}, '
      'second opinion ${slab.secondOpinion.slab}; cluster ${insights.cluster.name}; '
      'tips ${insights.tips.map((t) => t.id).toList()}',
    );
  }, skip: skip);

  test('a bad reading comes back as a readable 400', () async {
    final api = ApiClient(url!);
    final demo = (await api.households()).firstWhere((h) => h.name.startsWith('Demo household'));
    await expectLater(
      api.addReading(demo.id, DateTime(2013, 11, 16), -1),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.message, 'message', contains('cannot be negative')),
      ),
    );
  }, skip: skip);
}

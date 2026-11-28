// Model parsing tests, using the example responses in api/README.md.

import 'package:flutter_test/flutter_test.dart';
import 'package:wattwise_app/models/models.dart';

import 'support/readme_examples.dart';

void main() {
  test('health', () {
    final health = Health.fromJson(readmeExample('GET /health'));
    expect(health.isOk, isTrue);
    expect(health.slabModel, 'SVM (RBF)');
    expect(health.tariffSlabs, 8);
  });

  test('households, including null dates for a household without readings', () {
    final list = asJsonList(readmeExample('GET /households')['households']).map(Household.fromJson).toList();
    expect(list, hasLength(2));
    expect(list[0].name, 'Demo household (London MAC000108)');
    expect(list[0].readingCount, 60);
    expect(list[0].firstDate, DateTime(2013, 9, 17));
    expect(list[0].hasReadings, isTrue);
    expect(list[1].firstDate, isNull);
    expect(list[1].hasReadings, isFalse);

    final created = Household.fromJson(readmeExample('POST /households'));
    expect(created.id, 2);
    expect(created.readingCount, 0); // POST returns only id and name
  });

  test('reading save result', () {
    final result = ReadingSaveResult.fromJson(readmeExample('POST /households/<id>/readings'));
    expect(result.saved, 2);
    expect(result.totalReadings, 3);
    expect(result.lastDate, DateTime(2024, 11, 3));
  });

  test('month bill with slab breakdown', () {
    final bill = MonthBill.fromJson(readmeExample('GET /households/<id>/bill'));
    expect(bill.month, '2013-11');
    expect(bill.unitsSoFar, 47.346);
    expect(bill.missingDates, isEmpty);
    expect(bill.note, isNull);
    expect(bill.bill.total, 604.26);
    expect(bill.bill.slabs.single.rate, 7.74);
    expect(bill.bill.slabLimit, 100);
    expect(bill.bill.unitsToNextSlab, 52.654);
    expect(bill.bill.nextSlab, 2);
  });

  test('forecast: Linear Regression and the simple-projection fallback', () {
    final model = Forecast.fromJson(readmeExample('GET /households/<id>/forecast'));
    expect(model.method, 'linear_regression');
    expect(model.usedSimpleProjection, isFalse);
    expect(model.projectedTotal, 106.481);
    expect(model.note, isNull);
    // The README cuts the list to 3 items plus "..."; the string is skipped, not a crash.
    expect(model.dailyForecasts, hasLength(3));
    expect(model.dailyForecasts.first.date, DateTime(2013, 11, 16));

    final simple = Forecast.fromJson(readmeExample('GET /households/<id>/forecast', index: 1));
    expect(simple.usedSimpleProjection, isTrue);
    expect(simple.projectedTotal, 287.0);
    expect(simple.note, contains('Only 3 day(s)'));
  });

  test('next 7 days forecast', () {
    final next = NextDaysForecast.fromJson(readmeExample('GET /households/<id>/forecast/next-days'));
    expect(next.days, 7);
    expect(next.method, 'linear_regression');
    expect(next.totalKwh, 25.985);
    expect(next.dailyForecasts.first.date, DateTime(2013, 11, 16));
    expect(next.dailyForecasts, hasLength(3)); // the README shortens the list; "..." is skipped
    expect(NextDaysForecast.fromJson({}).dailyForecasts, isEmpty);
  });

  test('slab warning with a disagreeing second opinion', () {
    final warning = SlabWarning.fromJson(readmeExample('GET /households/<id>/slab-warning'));
    expect(warning.slab, 2);
    expect(warning.unitsToNextSlab, 93.519);
    expect(warning.nextSlab, 3);
    expect(warning.nextSlabRate, 12.15);
    expect(warning.projectedBill, 1157.36);
    expect(warning.inLastSlab, isFalse);
    expect(warning.secondOpinion.slab, 1);
    expect(warning.secondOpinion.agrees, isFalse);
    expect(warning.secondOpinion.note, isNull);
  });

  test('slab warning in the last slab has null next-slab fields', () {
    final json = Map<String, dynamic>.from(readmeExample('GET /households/<id>/slab-warning'))
      ..['slab'] = 8
      ..['units_to_next_slab'] = null
      ..['next_slab'] = null
      ..['next_slab_rate'] = null
      ..remove('second_opinion');
    final warning = SlabWarning.fromJson(json);
    expect(warning.inLastSlab, isTrue);
    expect(warning.unitsToNextSlab, isNull);
    expect(warning.secondOpinion.slab, isNull); // missing object -> safe defaults
  });

  test('appliances and breakdown', () {
    final added = Appliance.fromJson(readmeExample('POST /households/<id>/appliances'));
    expect(added.name, 'Ceiling fan');
    expect(added.unitsPerMonth, 24.0);

    final list = asJsonList(readmeExample('GET /households/<id>/appliances')['appliances']).map(Appliance.fromJson);
    expect(list.first.name, 'Refrigerator');
    expect(list.first.unitsPerMonth, 36.0); // no monthly_units in GET: computed as 150 x 8 x 30 / 1000

    final breakdown = ApplianceBreakdown.fromJson(readmeExample('GET /households/<id>/appliances/breakdown'));
    expect(breakdown.totalUnits, 75.3);
    expect(breakdown.totalBill, 857.4);
    expect(breakdown.rows.first.sharePercent, 47.8);
    expect(breakdown.rows.first.cost, 409.91);
  });

  test('analysis with chart arrays', () {
    final analysis = Analysis.fromJson(readmeExample('GET /households/<id>/analysis'));
    expect(analysis.months.map((m) => m.complete), [false, true, false]);
    expect(analysis.averageMonthlyUnits, 101.184);
    expect(analysis.highestMonth?.month, '2013-10');
    expect(analysis.lowestMonth?.units, 101.184);
    expect(analysis.daily, hasLength(3)); // "..." entries are skipped
    expect(analysis.daily.first.kwh, 3.024);
  });

  test('insights with a cluster, and without one', () {
    final insights = Insights.fromJson(readmeExample('GET /households/<id>/insights'));
    expect(insights.cluster.hasCluster, isTrue);
    expect(insights.cluster.name, 'low');
    expect(insights.unusual.checkedDays, 30);
    expect(insights.unusual.alerts, isEmpty);
    expect(insights.tips.single.id, 'slab_saving');
    expect(insights.tips.single.message, contains('Rs 76'));

    final noCluster = ClusterInfo.fromJson(readmeExample('GET /households/<id>/insights', index: 1));
    expect(noCluster.hasCluster, isFalse);
    expect(noCluster.reason, contains('48 half-hour slots'));
  });

  test('profile result parses as a cluster', () {
    final cluster = ClusterInfo.fromJson(readmeExample('PUT /households/<id>/profile'));
    expect(cluster.cluster, 2);
    expect(cluster.name, 'low');
  });

  test('empty or wrong JSON never throws', () {
    expect(() => MonthBill.fromJson({}), returnsNormally);
    expect(() => Forecast.fromJson({'method': null, 'daily_forecasts': 'oops'}), returnsNormally);
    expect(() => SlabWarning.fromJson({}), returnsNormally);
    expect(() => Analysis.fromJson({'chart': 5}), returnsNormally);
    expect(
      () => Insights.fromJson({
        'tips': [null, 3],
      }),
      returnsNormally,
    );
    expect(Forecast.fromJson({}).dailyForecasts, isEmpty);
    expect(asDouble('7.5'), 7.5);
    expect(asInt(3.6), 4);
  });
}

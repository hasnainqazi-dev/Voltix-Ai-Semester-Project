// Whole-app widget tests against a fake API that serves the api/README.md examples.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wattwise_app/main.dart';

import 'support/fake_api.dart';

Future<void> startApp(
  WidgetTester tester, {
  int? household,
  Size size = const Size(1200, 900),
  List<http.Request>? log,
}) async {
  SharedPreferences.setMockInitialValues({'household_id': ?household});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(WattWiseApp(httpClient: fakeApi(log: log)));
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts on Settings without a household, then selects the demo household', (tester) async {
    await startApp(tester);
    expect(find.text('API base URL'), findsOneWidget);
    expect(find.text('Demo household (London MAC000108)'), findsOneWidget);
    expect(find.textContaining('60 readings'), findsOneWidget);

    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Connected to http://127.0.0.1:5000'), findsOneWidget);

    await tester.tap(find.text('Demo household (London MAC000108)'));
    await tester.pumpAndSettle();
    await openTab(tester, Icons.dashboard_outlined);
    expect(find.text('Slab 2'), findsOneWidget);
  });

  testWidgets('dashboard: units, bills, forecast and slab warning with second opinion', (tester) async {
    await startApp(tester, household: 1);
    expect(find.text('47.3 kWh'), findsOneWidget); // units so far
    expect(find.text('Rs 604.26'), findsOneWidget); // bill so far
    expect(find.text('106.5 kWh'), findsWidgets); // month-end forecast
    expect(find.text('Rs 1,157.36'), findsWidgets); // estimated bill
    expect(find.text('Linear Regression forecast'), findsOneWidget);
    expect(find.text('Slab 2'), findsOneWidget);
    expect(find.text('93.5 kWh'), findsOneWidget); // units to next slab
    expect(find.text('Second opinion (SVM (RBF)): slab 1'), findsOneWidget);
    expect(find.textContaining('The classifier disagrees'), findsOneWidget);
    expect(find.text('Next 7 days'), findsOneWidget);
    expect(find.textContaining('25.985'), findsNothing); // shown rounded
    expect(find.textContaining('About 26.0 kWh in total'), findsOneWidget);
  });

  testWidgets('a household without readings gets an empty state, not an error', (tester) async {
    await startApp(tester, household: 2);
    expect(find.text('No readings yet'), findsOneWidget);
    expect(find.text('Add a reading'), findsOneWidget);
  });

  testWidgets('add reading: local validation and the API error message', (tester) async {
    final log = <http.Request>[];
    await startApp(tester, household: 1, log: log);
    await openTab(tester, Icons.add_chart_outlined);
    expect(find.text('Recent readings'), findsOneWidget);
    expect(find.text('16 Nov 2013'), findsOneWidget); // suggested date: the day after the last reading

    final field = find.byKey(const Key('kwh-field'));
    await tester.enterText(field, '-3');
    await tester.tap(find.text('Save reading'));
    await tester.pumpAndSettle();
    expect(find.text('kWh cannot be negative.'), findsOneWidget);
    expect(log.where((r) => r.method == 'POST'), isEmpty); // nothing sent

    await tester.enterText(field, '999');
    await tester.tap(find.text('Save reading'));
    await tester.pumpAndSettle();
    expect(find.text('Test error from the API.'), findsOneWidget);

    await tester.enterText(field, '8.5');
    await tester.tap(find.text('Save reading'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved 8.5 kWh for 16 Nov 2013'), findsOneWidget);
  });

  testWidgets('appliances list and breakdown pie chart', (tester) async {
    await startApp(tester, household: 1);
    await openTab(tester, Icons.kitchen_outlined);
    expect(find.text('Refrigerator'), findsOneWidget);
    await tester.tap(find.text('Breakdown'));
    await tester.pumpAndSettle();
    expect(find.text('Appliance breakdown'), findsOneWidget);
    expect(find.text('Rs 857.40'), findsOneWidget);
    expect(find.text('Rs 409.91'), findsOneWidget);
  });

  testWidgets('analysis and insights', (tester) async {
    await startApp(tester, household: 1);
    await openTab(tester, Icons.bar_chart_outlined);
    expect(find.text('Highest month'), findsOneWidget);
    expect(find.text('Oct 2013'), findsWidgets);
    expect(find.text('Units per month'), findsOneWidget);

    await openTab(tester, Icons.lightbulb_outline);
    expect(find.text('Low usage'), findsOneWidget);
    expect(find.textContaining('No unusual days in the last 30 days'), findsOneWidget);
    expect(find.textContaining('saves about Rs 76'), findsOneWidget);
  });

  testWidgets('every screen fits on a small phone (no overflow errors)', (tester) async {
    await startApp(tester, household: 1, size: const Size(360, 740));
    for (final icon in [
      Icons.add_chart_outlined,
      Icons.kitchen_outlined,
      Icons.bar_chart_outlined,
      Icons.lightbulb_outline,
      Icons.dashboard_outlined,
    ]) {
      await openTab(tester, icon);
      // Scroll to the bottom so every card is laid out.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
    }

    // On phones, Settings opens as its own page from the top bar.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('API base URL'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // The add-appliance form opens as a bottom sheet on phones.
    await openTab(tester, Icons.kitchen_outlined);
    await tester.tap(find.text('Add appliance').first);
    await tester.pumpAndSettle();
    expect(find.text('Add an appliance'), findsOneWidget);
    await tester.tap(find.text('Ceiling fan'));
    await tester.pumpAndSettle();
    expect(find.text('About 24.0 kWh a month'), findsOneWidget); // 80 W x 10 h x 30 / 1000
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Add an appliance'), findsNothing);
    await tester.tap(find.text('Breakdown'));
    await tester.pumpAndSettle();
    expect(find.text('Appliance breakdown'), findsOneWidget);
  });

  testWidgets('bottom navigation on a phone, navigation rail on a wide screen', (tester) async {
    await startApp(tester, household: 1, size: const Size(400, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.byTooltip('Settings'), findsOneWidget); // in the top bar
    expect(find.byType(NavigationRail), findsNothing);

    await startApp(tester, household: 1, size: const Size(1200, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}

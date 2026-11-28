import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../providers/loadable.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';
import '../widgets/slab_warning_card.dart';
import 'home_shell.dart';

/// Units and bill so far, month-end forecast, estimated bill and the slab warning.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(child: _Dashboard());
}

class _Dashboard extends StatefulWidget {
  const _Dashboard();

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final data = context.read<HouseholdDataProvider>();
      data.loadDashboard();
      data.loadAnalysis(); // daily readings for the "this month" chart
    });
  }

  Future<void> _refresh(HouseholdDataProvider data) =>
      Future.wait([data.loadDashboard(force: true), data.loadAnalysis(force: true)]);

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    final bill = data.bill.data;
    final forecast = data.forecast.data;

    return ScreenBody(
      onRefresh: () => _refresh(data),
      children: [
        _HeroCard(bill: data.bill, forecast: data.forecast, slab: data.slabWarning),
        ResponsiveRow(
          minChildWidth: 160,
          children: [
            StatTile(
              label: bill == null ? 'Units so far' : 'Units so far - ${Format.month(bill.month)}',
              icon: Icons.bolt_rounded,
              value: bill == null ? _placeholder(data.bill) : Format.units(bill.unitsSoFar),
              subtitle: bill == null ? null : '${bill.daysRecorded} of ${bill.daysInMonth} days recorded',
            ),
            StatTile(
              label: 'Bill so far',
              icon: Icons.payments_outlined,
              value: bill == null ? _placeholder(data.bill) : Format.rupees(bill.bill.total),
              subtitle: bill == null ? null : 'Slab ${bill.bill.slab}, incl. fixed charge and tax',
            ),
            StatTile(
              label: 'Month-end forecast',
              icon: Icons.trending_up_rounded,
              value: forecast == null ? _placeholder(data.forecast) : Format.units(forecast.projectedTotal),
              subtitle: forecast == null
                  ? null
                  : '${Format.units(forecast.forecastRemaining)} expected in the last ${forecast.daysRemaining} days',
            ),
            StatTile(
              label: 'Daily average',
              icon: Icons.calendar_today_rounded,
              value: forecast == null || forecast.daysElapsed == 0
                  ? _placeholder(data.forecast)
                  : Format.units(forecast.unitsSoFar / forecast.daysElapsed),
              subtitle: 'so far this month',
            ),
          ],
        ),
        if (bill?.note != null) InfoBanner.warning(text: bill!.note!),
        LayoutBuilder(
          builder: (context, constraints) {
            final chart = _inline(
              data.forecast,
              (forecast) => _MonthChart(forecast: forecast, analysis: data.analysis),
            );
            final slab = _inline(data.slabWarning, (warning) => SlabWarningCard(warning: warning));
            if (constraints.maxWidth < 860) {
              return Column(
                children: [
                  chart,
                  const SizedBox(height: AppSizes.gap),
                  slab,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: chart),
                const SizedBox(width: AppSizes.gap),
                Expanded(flex: 2, child: slab),
              ],
            );
          },
        ),
        _inline(data.nextDays, (next) => _NextDaysCard(forecast: next)),
        if (forecast != null) _ForecastMethod(forecast: forecast),
        if (bill == null && data.bill.error != null) InfoBanner.error(text: data.bill.error!),
      ],
    );
  }

  static String _placeholder(Loadable<Object?> value) => value.error != null ? 'Not available' : '...';

  /// Inline loading/error for one card, so one failing request does not hide the rest.
  Widget _inline<T>(Loadable<T> value, Widget Function(T data) builder) {
    final data = value.data;
    if (data != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (value.error != null) ...[InfoBanner.error(text: value.error!), const SizedBox(height: 8)],
          builder(data),
        ],
      );
    }
    if (value.error != null) return InfoBanner.error(text: value.error!);
    return const Card(
      child: Padding(padding: EdgeInsets.all(18), child: SkeletonLines(lines: 4)),
    );
  }
}

// ---------------------------------------------------------------- hero

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.bill, required this.forecast, required this.slab});

  final Loadable<MonthBill> bill;
  final Loadable<Forecast> forecast;
  final Loadable<SlabWarning> slab;

  @override
  Widget build(BuildContext context) {
    final f = forecast.data;
    final s = slab.data;
    final monthName = f != null ? Format.month(f.month) : (bill.data != null ? Format.month(bill.data!.month) : '');
    final progress = f == null || f.daysInMonth == 0 ? 0.0 : f.daysElapsed / f.daysInMonth;
    const white70 = TextStyle(color: Colors.white70, fontSize: 13.5);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.tealMid, AppColors.teal, AppColors.tealDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: AppColors.teal.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          // A large faint bolt as a background accent.
          Positioned(
            right: -24,
            bottom: -36,
            child: Icon(Icons.bolt_rounded, size: 190, color: Colors.white.withValues(alpha: 0.06)),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      monthName.isEmpty ? 'This month' : monthName,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    if (s != null)
                      StatusPill(
                        label: 'Slab ${s.slab} · Rs ${s.slabRate.toStringAsFixed(2)}/unit',
                        color: AppColors.text,
                        background: AppColors.amber,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text('Estimated bill this month', style: white70),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s != null ? Format.rupees(s.projectedBill) : (slab.error != null ? 'Not available' : '...'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                if (f != null)
                  Text('Forecast: ${Format.number(f.projectedTotal)} kWh by the end of the month', style: white70),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: AppColors.amber,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Text(
                      f == null ? '' : 'Day ${f.daysElapsed} of ${f.daysInMonth} · ${f.daysRemaining} days left',
                      style: white70,
                    ),
                    TextButton.icon(
                      onPressed: () => HomeShell.goTo(context, AppTab.addReading),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.teal,
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add reading'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- this month chart

class _MonthChart extends StatelessWidget {
  const _MonthChart({required this.forecast, required this.analysis});

  final Forecast forecast;
  final Loadable<Analysis> analysis;

  @override
  Widget build(BuildContext context) {
    // Actual readings of the forecast month (from the analysis), then the forecast days.
    final actual = <int, double>{
      for (final day in analysis.data?.daily ?? const <DailyValue>[])
        if (Format.apiMonth(day.date) == forecast.month) day.date.day: day.kwh,
    };
    final predicted = <int, double>{
      for (final day in forecast.dailyForecasts)
        if (Format.apiMonth(day.date) == forecast.month) day.date.day: day.kwh,
    };
    final days = forecast.daysInMonth;

    return SectionCard(
      title: 'This month, day by day',
      subtitle: 'Recorded days and the forecast for the rest of the month',
      icon: Icons.stacked_bar_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceBetween,
                gridData: const FlGridData(drawVerticalLine: false, horizontalInterval: null),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.text,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      '${group.x} ${Format.month(forecast.month, short: true).split(' ').first}\n',
                      const TextStyle(color: Colors.white70, fontSize: 12),
                      children: [
                        TextSpan(
                          text: '${rod.toY.toStringAsFixed(1)} kWh ${actual.containsKey(group.x) ? '' : '(forecast)'}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (value, meta) => value == meta.max
                          ? const SizedBox.shrink()
                          : SideTitleWidget(
                              meta: meta,
                              child: Text(
                                meta.formattedValue,
                                style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                              ),
                            ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (value, meta) {
                        final day = value.toInt();
                        if (day != 1 && day % 5 != 0) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text('$day', style: const TextStyle(fontSize: 11, color: AppColors.subtle)),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var day = 1; day <= days; day++)
                    BarChartGroupData(
                      x: day,
                      barRods: [
                        BarChartRodData(
                          toY: actual[day] ?? predicted[day] ?? 0,
                          width: 6,
                          color: actual.containsKey(day) ? AppColors.teal : AppColors.amber.withValues(alpha: 0.75),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _Legend(color: AppColors.teal, label: 'Recorded'),
              _Legend(color: AppColors.amber, label: 'Forecast'),
            ],
          ),
          if (analysis.error != null && analysis.data == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Recorded days could not be loaded; only the forecast is shown.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    ],
  );
}

// ---------------------------------------------------------------- next 7 days

class _NextDaysCard extends StatelessWidget {
  const _NextDaysCard({required this.forecast});

  final NextDaysForecast forecast;

  @override
  Widget build(BuildContext context) {
    final days = forecast.dailyForecasts;
    final highest = days.fold<double>(0, (max, day) => day.kwh > max ? day.kwh : max);
    return SectionCard(
      title: 'Next ${forecast.days} days',
      subtitle:
          'About ${Format.units(forecast.totalKwh)} in total · '
          '${forecast.method == 'linear_regression' ? 'Linear Regression' : 'average so far'}',
      icon: Icons.date_range_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final day in days)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        day.kwh.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: tabularFigures),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 8 + 56 * (highest <= 0 ? 0 : day.kwh / highest),
                        width: 22,
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(Format.weekday(day.date), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                      Text('${day.date.day}', style: const TextStyle(fontSize: 11, color: AppColors.subtle)),
                    ],
                  ),
                ),
            ],
          ),
          if (forecast.note != null) ...[const SizedBox(height: 12), InfoBanner.warning(text: forecast.note!)],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- forecast method

class _ForecastMethod extends StatelessWidget {
  const _ForecastMethod({required this.forecast});

  final Forecast forecast;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                icon: forecast.usedSimpleProjection ? Icons.functions_rounded : Icons.auto_graph_rounded,
                size: 34,
                color: forecast.usedSimpleProjection ? AppColors.amberDark : AppColors.teal,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('How the forecast was made', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    const SizedBox(height: 2),
                    Text(forecast.methodLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Based on readings up to ${Format.date(forecast.cutoffDate)} '
                      '(day ${forecast.daysElapsed} of ${forecast.daysInMonth}).',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (forecast.note != null) ...[
            const SizedBox(height: 12),
            forecast.usedSimpleProjection ? InfoBanner.warning(text: forecast.note!) : InfoBanner(text: forecast.note!),
          ],
        ],
      ),
    ),
  );
}

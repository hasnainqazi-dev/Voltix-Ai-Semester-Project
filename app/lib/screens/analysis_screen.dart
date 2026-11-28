import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';

/// Monthly totals, daily usage, highest and lowest month, and averages.
class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(child: _AnalysisView());
}

class _AnalysisView extends StatefulWidget {
  const _AnalysisView();

  @override
  State<_AnalysisView> createState() => _AnalysisViewState();
}

class _AnalysisViewState extends State<_AnalysisView> {
  /// How many recent days the daily chart shows (0 = all available).
  int _range = 30;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadAnalysis());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    return LoadableView<Analysis>(
      value: data.analysis,
      onRetry: () => data.loadAnalysis(force: true),
      skeleton: const SkeletonScreen(),
      builder: (context, analysis) {
        final days = _range == 0 || analysis.daily.length <= _range
            ? analysis.daily
            : analysis.daily.sublist(analysis.daily.length - _range);
        return ScreenBody(
          onRefresh: () => data.loadAnalysis(force: true),
          children: [
            ResponsiveRow(
              minChildWidth: 200,
              children: [
                StatTile(
                  label: 'Average per month',
                  value: Format.units(analysis.averageMonthlyUnits),
                  subtitle: 'Based on ${analysis.basedOn}',
                  icon: Icons.functions_rounded,
                ),
                StatTile(
                  label: 'Average per day',
                  value: Format.units(analysis.averageDailyKwh),
                  subtitle: 'All recorded days',
                  icon: Icons.today_rounded,
                ),
                StatTile(
                  label: 'Highest month',
                  value: analysis.highestMonth == null ? '-' : Format.units(analysis.highestMonth!.units),
                  subtitle: analysis.highestMonth == null ? null : Format.month(analysis.highestMonth!.month),
                  icon: Icons.north_east_rounded,
                  accent: true,
                ),
                StatTile(
                  label: 'Lowest month',
                  value: analysis.lowestMonth == null ? '-' : Format.units(analysis.lowestMonth!.units),
                  subtitle: analysis.lowestMonth == null ? null : Format.month(analysis.lowestMonth!.month),
                  icon: Icons.south_east_rounded,
                ),
              ],
            ),
            SectionCard(
              title: 'Units per month',
              subtitle: 'Partial months do not have every day recorded',
              icon: Icons.bar_chart_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 240, child: _MonthlyBars(months: analysis.months)),
                  const SizedBox(height: 12),
                  const Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      _Legend(color: AppColors.teal, label: 'Complete month'),
                      _Legend(color: AppColors.amber, label: 'Partial month (not all days recorded)'),
                    ],
                  ),
                ],
              ),
            ),
            SectionCard(
              title: 'Daily usage',
              subtitle: 'Last ${days.length} days · dashed line = average',
              icon: Icons.show_chart_rounded,
              trailing: analysis.daily.length > 30
                  ? SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(value: 30, label: Text('30d')),
                        if (analysis.daily.length > 60) const ButtonSegment(value: 60, label: Text('60d')),
                        const ButtonSegment(value: 0, label: Text('All')),
                      ],
                      selected: {_range},
                      onSelectionChanged: (value) => setState(() => _range = value.first),
                    )
                  : null,
              child: days.length < 2
                  ? const Text(
                      'At least two days of readings are needed for this chart.',
                      style: TextStyle(color: AppColors.muted),
                    )
                  : SizedBox(height: 240, child: _DailyLine(days: days)),
            ),
          ],
        );
      },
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
      Flexible(
        child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ),
    ],
  );
}

/// Shows every n-th label so they do not overlap.
int _labelStep(int count, int maxLabels) => math.max(1, (count / maxLabels).ceil());

const _noTitles = AxisTitles(sideTitles: SideTitles(showTitles: false));
const _axisStyle = TextStyle(fontSize: 11, color: AppColors.subtle);

AxisTitles _leftTitles() => AxisTitles(
  sideTitles: SideTitles(
    showTitles: true,
    reservedSize: 40,
    getTitlesWidget: (value, meta) {
      // The top label sits at the data maximum (for example 101.2) and would overlap the
      // gridline label below it (100), so it is only shown when it falls on a gridline.
      final onGridline = (value / meta.appliedInterval - (value / meta.appliedInterval).round()).abs() < 1e-6;
      if (value == meta.max && !onGridline) return const SizedBox.shrink();
      return SideTitleWidget(
        meta: meta,
        child: Text(meta.formattedValue, style: _axisStyle),
      );
    },
  ),
);

FlGridData _grid() => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
);

class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars({required this.months});

  final List<MonthTotal> months;

  @override
  Widget build(BuildContext context) {
    final step = _labelStep(months.length, 8);
    return BarChart(
      BarChartData(
        gridData: _grid(),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            getTooltipItem: (group, _, rod, _) {
              final month = months[group.x];
              return BarTooltipItem(
                '${Format.month(month.month)}\n',
                const TextStyle(color: Colors.white70, fontSize: 12),
                children: [
                  TextSpan(
                    text: Format.units(month.units),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  if (!month.complete)
                    TextSpan(
                      text: '\n${month.daysRecorded} of ${month.daysInMonth} days',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                ],
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: _noTitles,
          rightTitles: _noTitles,
          leftTitles: _leftTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= months.length || index % step != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(Format.month(months[index].month, short: true), style: _axisStyle),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: months[i].units,
                  color: months[i].complete ? AppColors.teal : AppColors.amber,
                  width: months.length > 12 ? 12 : 28,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DailyLine extends StatelessWidget {
  const _DailyLine({required this.days});

  final List<DailyValue> days;

  @override
  Widget build(BuildContext context) {
    final step = _labelStep(days.length, 6);
    final average = days.fold<double>(0, (sum, day) => sum + day.kwh) / days.length;
    return LineChart(
      LineChartData(
        minY: 0,
        gridData: _grid(),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(y: average, color: AppColors.amber, strokeWidth: 1.5, dashArray: [6, 4]),
          ],
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${Format.weekday(days[spot.x.toInt()].date)} ${Format.shortDate(days[spot.x.toInt()].date)}\n',
                  const TextStyle(color: Colors.white70, fontSize: 12),
                  children: [
                    TextSpan(
                      text: Format.units(spot.y),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
            ],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: _noTitles,
          rightTitles: _noTitles,
          leftTitles: _leftTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (value != index || index < 0 || index >= days.length || index % step != 0) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(Format.shortDate(days[index].date), style: _axisStyle),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < days.length; i++) FlSpot(i.toDouble(), days[i].kwh)],
            color: AppColors.teal,
            barWidth: 2.4,
            isCurved: true,
            curveSmoothness: 0.2,
            preventCurveOverShooting: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.teal.withValues(alpha: 0.22), AppColors.teal.withValues(alpha: 0.02)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

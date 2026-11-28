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
      loadingLabel: 'Loading analysis...',
      builder: (context, analysis) => ScreenBody(
        onRefresh: () => data.loadAnalysis(force: true),
        children: [
          ResponsiveRow(minChildWidth: 200, children: [
            StatTile(
              label: 'Average per month',
              value: Format.units(analysis.averageMonthlyUnits),
              subtitle: 'Based on ${analysis.basedOn}',
              icon: Icons.functions,
            ),
            StatTile(label: 'Average per day', value: Format.units(analysis.averageDailyKwh), icon: Icons.today),
            StatTile(
              label: 'Highest month',
              value: analysis.highestMonth == null ? '-' : Format.units(analysis.highestMonth!.units),
              subtitle: analysis.highestMonth == null ? null : Format.month(analysis.highestMonth!.month),
              icon: Icons.arrow_upward,
              accent: true,
            ),
            StatTile(
              label: 'Lowest month',
              value: analysis.lowestMonth == null ? '-' : Format.units(analysis.lowestMonth!.units),
              subtitle: analysis.lowestMonth == null ? null : Format.month(analysis.lowestMonth!.month),
              icon: Icons.arrow_downward,
            ),
          ]),
          SectionCard(
            title: 'Units per month',
            icon: Icons.bar_chart,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: 240, child: _MonthlyBars(months: analysis.months)),
              const SizedBox(height: 8),
              const Wrap(spacing: 16, children: [
                _Legend(color: AppColors.teal, label: 'Complete month'),
                _Legend(color: AppColors.amber, label: 'Partial month (not all days recorded)'),
              ]),
            ]),
          ),
          SectionCard(
            title: 'Daily usage (last ${analysis.daily.length} days)',
            icon: Icons.show_chart,
            child: analysis.daily.length < 2
                ? const Text('At least two days of readings are needed for this chart.',
                    style: TextStyle(color: AppColors.muted))
                : SizedBox(height: 240, child: _DailyLine(days: analysis.daily)),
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
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
      ]);
}

/// Shows every n-th label so they do not overlap.
int _labelStep(int count, int maxLabels) => math.max(1, (count / maxLabels).ceil());

const _noTitles = AxisTitles(sideTitles: SideTitles(showTitles: false));

AxisTitles _leftTitles() => AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 44,
        getTitlesWidget: (value, meta) {
          // The top label sits at the data maximum (for example 101.2) and would overlap the
          // gridline label below it (100), so it is only shown when it falls on a gridline.
          final onGridline = (value / meta.appliedInterval - (value / meta.appliedInterval).round()).abs() < 1e-6;
          if (value == meta.max && !onGridline) return const SizedBox.shrink();
          return SideTitleWidget(
            meta: meta,
            child: Text(meta.formattedValue, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          );
        },
      ),
    );

class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars({required this.months});

  final List<MonthTotal> months;

  @override
  Widget build(BuildContext context) {
    final step = _labelStep(months.length, 8);
    return BarChart(BarChartData(
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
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
                child: Text(Format.month(months[index].month, short: true), style: const TextStyle(fontSize: 11)),
              );
            },
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < months.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
              toY: months[i].units,
              color: months[i].complete ? AppColors.teal : AppColors.amber,
              width: months.length > 12 ? 10 : 22,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ]),
      ],
    ));
  }
}

class _DailyLine extends StatelessWidget {
  const _DailyLine({required this.days});

  final List<DailyValue> days;

  @override
  Widget build(BuildContext context) {
    final step = _labelStep(days.length, 6);
    return LineChart(LineChartData(
      minY: 0,
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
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
                child: Text(Format.shortDate(days[index].date), style: const TextStyle(fontSize: 11)),
              );
            },
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [for (var i = 0; i < days.length; i++) FlSpot(i.toDouble(), days[i].kwh)],
          color: AppColors.teal,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: true, color: AppColors.teal.withValues(alpha: 0.12)),
        ),
      ],
    ));
  }
}

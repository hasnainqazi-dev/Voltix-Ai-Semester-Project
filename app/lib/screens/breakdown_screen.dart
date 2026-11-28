import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Pie chart of each appliance's share of the monthly units, with units and cost.
class BreakdownScreen extends StatefulWidget {
  const BreakdownScreen({super.key});

  @override
  State<BreakdownScreen> createState() => _BreakdownScreenState();
}

class _BreakdownScreenState extends State<BreakdownScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadBreakdown());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Appliance breakdown')),
      body: LoadableView<ApplianceBreakdown>(
        value: data.breakdown,
        onRetry: () => data.loadBreakdown(force: true),
        builder: (context, breakdown) => breakdown.rows.isEmpty
            ? const EmptyState(
                icon: Icons.pie_chart_outline,
                title: 'No appliances yet',
                message: 'Add appliances first to see how the units and the bill are shared.',
              )
            : ScreenBody(
                onRefresh: () => data.loadBreakdown(force: true),
                maxWidth: 820,
                children: [
                  ResponsiveRow(children: [
                    StatTile(label: 'Appliance units per month', value: Format.units(breakdown.totalUnits), icon: Icons.bolt),
                    StatTile(
                      label: 'Bill for these units',
                      value: Format.rupees(breakdown.totalBill),
                      subtitle: 'Slab ${breakdown.slab}, ${breakdown.days}-day month',
                      icon: Icons.receipt_long,
                      accent: true,
                    ),
                  ]),
                  SectionCard(
                    title: 'Share of units',
                    icon: Icons.pie_chart_outline,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(height: 240, child: _Pie(rows: breakdown.rows)),
                      const SizedBox(height: 16),
                      for (var i = 0; i < breakdown.rows.length; i++) _LegendRow(row: breakdown.rows[i], color: _color(i)),
                    ]),
                  ),
                  if (breakdown.note != null)
                    Text(breakdown.note!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ),
      ),
    );
  }
}

Color _color(int index) => AppColors.chart[index % AppColors.chart.length];

class _Pie extends StatelessWidget {
  const _Pie({required this.rows});

  final List<BreakdownRow> rows;

  @override
  Widget build(BuildContext context) => PieChart(
        PieChartData(
          sectionsSpace: 2,
          centerSpaceRadius: 50,
          sections: [
            for (var i = 0; i < rows.length; i++)
              PieChartSectionData(
                value: rows[i].sharePercent <= 0 ? 0.01 : rows[i].sharePercent,
                color: _color(i),
                radius: 62,
                // Small slices get no label inside, so the text does not overlap.
                title: rows[i].sharePercent >= 8 ? '${rows[i].sharePercent.toStringAsFixed(0)}%' : '',
                titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
          ],
        ),
      );
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.row, required this.color});

  final BreakdownRow row;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(width: 14, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${Format.compact(row.watts)} W x ${Format.compact(row.hoursPerDay)} h/day',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${Format.units(row.monthlyUnits)} (${Format.percent(row.sharePercent)})'),
            Text(Format.rupees(row.cost), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.teal)),
          ]),
        ]),
      );
}

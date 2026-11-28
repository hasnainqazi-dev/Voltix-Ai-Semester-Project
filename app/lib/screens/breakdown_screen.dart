import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'appliances_screen.dart' show applianceIcon;

/// Donut chart of each appliance's share of the monthly units, with units and cost.
class BreakdownScreen extends StatefulWidget {
  const BreakdownScreen({super.key});

  @override
  State<BreakdownScreen> createState() => _BreakdownScreenState();
}

class _BreakdownScreenState extends State<BreakdownScreen> {
  int? _touched;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadBreakdown());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Appliance breakdown'),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
      ),
      body: LoadableView<ApplianceBreakdown>(
        value: data.breakdown,
        onRetry: () => data.loadBreakdown(force: true),
        skeleton: const SkeletonScreen(),
        builder: (context, breakdown) => breakdown.rows.isEmpty
            ? const EmptyState(
                icon: Icons.donut_large_rounded,
                title: 'No appliances yet',
                message: 'Add appliances first to see how the units and the bill are shared.',
              )
            : ScreenBody(
                onRefresh: () => data.loadBreakdown(force: true),
                children: [
                  ResponsiveRow(
                    children: [
                      StatTile(
                        label: 'Appliance units per month',
                        value: Format.units(breakdown.totalUnits),
                        subtitle: '${breakdown.rows.length} appliances, ${breakdown.days}-day month',
                        icon: Icons.bolt_rounded,
                      ),
                      StatTile(
                        label: 'Bill for these units',
                        value: Format.rupees(breakdown.totalBill),
                        subtitle: 'Slab ${breakdown.slab}, incl. fixed charge and tax',
                        icon: Icons.receipt_long_rounded,
                        accent: true,
                      ),
                    ],
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final chart = _chartCard(breakdown);
                      final list = _listCard(breakdown);
                      if (constraints.maxWidth < 820) {
                        return Column(
                          children: [
                            chart,
                            const SizedBox(height: AppSizes.gap),
                            list,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 4, child: chart),
                          const SizedBox(width: AppSizes.gap),
                          Expanded(flex: 5, child: list),
                        ],
                      );
                    },
                  ),
                  if (breakdown.note != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.subtle),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(breakdown.note!, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                        ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }

  Widget _chartCard(ApplianceBreakdown breakdown) => SectionCard(
    title: 'Share of units',
    icon: Icons.donut_large_rounded,
    child: SizedBox(
      height: 260,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 72,
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  final index = response?.touchedSection?.touchedSectionIndex;
                  if (!event.isInterestedForInteractions || index == null || index < 0) {
                    if (_touched != null) setState(() => _touched = null);
                    return;
                  }
                  if (index != _touched) setState(() => _touched = index);
                },
              ),
              sections: [
                for (var i = 0; i < breakdown.rows.length; i++)
                  PieChartSectionData(
                    value: breakdown.rows[i].sharePercent <= 0 ? 0.01 : breakdown.rows[i].sharePercent,
                    color: _color(i),
                    radius: _touched == i ? 46 : 38,
                    showTitle: false,
                  ),
              ],
            ),
          ),
          // The total (or the touched slice) in the middle of the donut.
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _touched == null ? 'Total' : breakdown.rows[_touched!].name,
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              Text(
                _touched == null
                    ? Format.number(breakdown.totalUnits)
                    : Format.percent(breakdown.rows[_touched!].sharePercent),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, fontFeatures: tabularFigures),
              ),
              Text(
                _touched == null ? 'kWh / month' : Format.units(breakdown.rows[_touched!].monthlyUnits),
                style: const TextStyle(color: AppColors.subtle, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _listCard(ApplianceBreakdown breakdown) => SectionCard(
    title: 'By appliance',
    subtitle: 'Largest first',
    icon: Icons.format_list_numbered_rounded,
    child: Column(
      children: [
        for (var i = 0; i < breakdown.rows.length; i++) ...[
          if (i > 0) const Divider(height: 20),
          _Row(row: breakdown.rows[i], color: _color(i)),
        ],
      ],
    ),
  );
}

Color _color(int index) => AppColors.chart[index % AppColors.chart.length];

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.color});

  final BreakdownRow row;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          IconBadge(icon: applianceIcon(row.name), size: 34, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${Format.compact(row.watts)} W x ${Format.compact(row.hoursPerDay)} h/day',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Format.rupees(row.cost),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  fontFeatures: tabularFigures,
                ),
              ),
              Text(
                '${Format.units(row.monthlyUnits)} (${Format.percent(row.sharePercent)})',
                style: const TextStyle(color: AppColors.muted, fontSize: 12, fontFeatures: tabularFigures),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: (row.sharePercent / 100).clamp(0.0, 1.0),
          minHeight: 5,
          color: color,
          backgroundColor: AppColors.background,
        ),
      ),
    ],
  );
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';

/// Household group, unusual-day alerts and saving tips.
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(child: _InsightsView());
}

class _InsightsView extends StatefulWidget {
  const _InsightsView();

  @override
  State<_InsightsView> createState() => _InsightsViewState();
}

class _InsightsViewState extends State<_InsightsView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadInsights());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    return LoadableView<Insights>(
      value: data.insights,
      onRetry: () => data.loadInsights(force: true),
      skeleton: const SkeletonScreen(),
      builder: (context, insights) => ScreenBody(
        onRefresh: () => data.loadInsights(force: true),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final group = _ClusterCard(cluster: insights.cluster);
              final unusual = _UnusualCard(unusual: insights.unusual);
              if (constraints.maxWidth < 820) {
                return Column(
                  children: [
                    group,
                    const SizedBox(height: AppSizes.gap),
                    unusual,
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: group),
                    const SizedBox(width: AppSizes.gap),
                    Expanded(child: unusual),
                  ],
                ),
              );
            },
          ),
          SectionLabel(
            'Saving tips',
            trailing: Text('${insights.tips.length}', style: const TextStyle(color: AppColors.subtle)),
          ),
          if (insights.tips.isEmpty)
            const Text('No tips right now.', style: TextStyle(color: AppColors.muted))
          else
            for (final tip in insights.tips) _TipCard(tip: tip),
          for (final note in insights.notes) InfoBanner(text: note),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- household group

/// Plain-English description of each K-Means group (names from notebook 05).
const _groupText = {
  'low': 'Your daily pattern is like the low-usage homes in the training data.',
  'medium': 'Your daily pattern is like the medium-usage homes in the training data.',
  'high': 'Your daily pattern is like the high-usage homes in the training data.',
};

const _groups = ['low', 'medium', 'high'];

class _ClusterCard extends StatelessWidget {
  const _ClusterCard({required this.cluster});

  final ClusterInfo cluster;

  @override
  Widget build(BuildContext context) {
    if (!cluster.hasCluster) {
      return SectionCard(
        title: 'Household group',
        icon: Icons.groups_rounded,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('We cannot place your home in a group yet.', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              cluster.reason ?? 'The group needs a half-hourly usage profile, which this household does not have.',
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 10),
            const InfoBanner(text: 'Daily readings are enough for everything else in the app.'),
          ],
        ),
      );
    }
    final name = cluster.name!;
    final high = name == 'high';
    return SectionCard(
      title: 'Household group',
      subtitle: 'Compared with 300 homes by their daily pattern',
      icon: Icons.groups_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusPill(
            label: '${Format.capitalize(name)} usage',
            color: high ? AppColors.amberDark : AppColors.teal,
            icon: high ? Icons.trending_up_rounded : Icons.eco_outlined,
          ),
          const SizedBox(height: 14),
          // Low / medium / high scale with the household's group highlighted.
          Row(
            children: [
              for (var i = 0; i < _groups.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: _groups[i] == name ? (high ? AppColors.amber : AppColors.teal) : AppColors.tealLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        Format.capitalize(_groups[i]),
                        style: TextStyle(
                          fontSize: 12,
                          color: _groups[i] == name ? AppColors.text : AppColors.subtle,
                          fontWeight: _groups[i] == name ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Text(_groupText[name] ?? 'Group: $name', style: const TextStyle(color: AppColors.muted, height: 1.4)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- unusual days

class _UnusualCard extends StatelessWidget {
  const _UnusualCard({required this.unusual});

  final UnusualSummary unusual;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Unusual days',
    subtitle: 'More than ${Format.units(unusual.thresholdKwh)} above the forecast',
    icon: Icons.notifications_active_outlined,
    trailing: unusual.alerts.isEmpty
        ? null
        : StatusPill(label: '${unusual.alerts.length} found', color: AppColors.danger),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unusual.alerts.isEmpty)
          unusual.checkedDays == 0
              ? const InfoBanner(text: 'Not enough readings yet: each day needs the 7 days before it to be checked.')
              : InfoBanner.success(text: 'No unusual days in the last ${unusual.checkedDays} days checked.')
        else
          for (final day in unusual.alerts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.dangerLight, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(Format.date(day.date), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          'Used ${Format.units(day.actualKwh)}, expected about ${Format.units(day.predictedKwh)}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '+${Format.units(day.differenceKwh)}',
                    style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
        if (unusual.skippedDays > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${unusual.skippedDays} day(s) could not be checked (the 7 days before them are not all recorded).',
              style: const TextStyle(color: AppColors.subtle, fontSize: 12),
            ),
          ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- tips

class _TipStyle {
  const _TipStyle(this.title, this.icon, this.color);

  final String title;
  final IconData icon;
  final Color color;
}

const _tipStyles = {
  'slab_saving': _TipStyle('Stay in a cheaper slab', Icons.savings_outlined, AppColors.success),
  'near_next_slab': _TipStyle('Close to the next slab', Icons.warning_amber_rounded, AppColors.amberDark),
  'big_appliance': _TipStyle('Biggest appliance', Icons.electrical_services_rounded, AppColors.teal),
  'unusual_days': _TipStyle('Unusual usage', Icons.notifications_active_outlined, AppColors.danger),
  'high_usage_group': _TipStyle('High-usage home', Icons.trending_up_rounded, AppColors.amberDark),
  'no_issues': _TipStyle('All good', Icons.check_circle_outline_rounded, AppColors.success),
};

class _TipCard extends StatelessWidget {
  const _TipCard({required this.tip});

  final Tip tip;

  @override
  Widget build(BuildContext context) {
    final style = _tipStyles[tip.id] ?? const _TipStyle('Tip', Icons.lightbulb_outline_rounded, AppColors.teal);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon: style.icon, color: style.color, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(style.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(tip.message, style: const TextStyle(color: AppColors.muted, height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

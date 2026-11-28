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
      loadingLabel: 'Checking your usage...',
      builder: (context, insights) => ScreenBody(
        onRefresh: () => data.loadInsights(force: true),
        maxWidth: 760,
        children: [
          _ClusterCard(cluster: insights.cluster),
          _UnusualCard(unusual: insights.unusual),
          SectionCard(
            title: 'Saving tips',
            icon: Icons.tips_and_updates_outlined,
            child: insights.tips.isEmpty
                ? const Text('No tips right now.', style: TextStyle(color: AppColors.muted))
                : Column(children: [for (final tip in insights.tips) _TipTile(tip: tip)]),
          ),
          for (final note in insights.notes) InfoBanner(text: note),
        ],
      ),
    );
  }
}

/// Plain-English description of each K-Means group (names from notebook 05).
const _groupText = {
  'low': 'Your daily pattern is like the low-usage homes in the training data.',
  'medium': 'Your daily pattern is like the medium-usage homes in the training data.',
  'high': 'Your daily pattern is like the high-usage homes in the training data.',
};

class _ClusterCard extends StatelessWidget {
  const _ClusterCard({required this.cluster});

  final ClusterInfo cluster;

  @override
  Widget build(BuildContext context) {
    if (!cluster.hasCluster) {
      return SectionCard(
        title: 'Household group',
        icon: Icons.groups_outlined,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('We cannot place your home in a group yet.', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            cluster.reason ?? 'The group needs a half-hourly usage profile, which this household does not have.',
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 6),
          const Text(
            'Daily readings are enough for everything else in the app.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ]),
      );
    }
    final name = cluster.name!;
    return SectionCard(
      title: 'Household group',
      icon: Icons.groups_outlined,
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: name == 'high' ? AppColors.amberLight : AppColors.tealLight,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('${Format.capitalize(name)} usage',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: name == 'high' ? const Color(0xFF7A5200) : AppColors.teal,
              )),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(_groupText[name] ?? 'Group: $name', style: const TextStyle(color: AppColors.muted, height: 1.35)),
        ),
      ]),
    );
  }
}

class _UnusualCard extends StatelessWidget {
  const _UnusualCard({required this.unusual});

  final UnusualSummary unusual;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Unusual days',
        icon: Icons.notification_important_outlined,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (unusual.alerts.isEmpty)
            Text(
              unusual.checkedDays == 0
                  ? 'Not enough readings yet: each day needs the 7 days before it to be checked.'
                  : 'No unusual days in the last ${unusual.checkedDays} days checked.',
              style: const TextStyle(color: AppColors.muted),
            )
          else
            for (final day in unusual.alerts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
                title: Text(Format.date(day.date)),
                subtitle: Text('Used ${Format.units(day.actualKwh)}, expected about ${Format.units(day.predictedKwh)}'),
                trailing: Text('+${Format.units(day.differenceKwh)}',
                    style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              ),
          const SizedBox(height: 6),
          Text(
            'A day is unusual when it is more than ${Format.units(unusual.thresholdKwh)} above the forecast.'
            '${unusual.skippedDays > 0 ? ' ${unusual.skippedDays} day(s) could not be checked.' : ''}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ]),
      );
}

const _tipIcons = {
  'slab_saving': Icons.savings_outlined,
  'near_next_slab': Icons.warning_amber_rounded,
  'big_appliance': Icons.electrical_services,
  'unusual_days': Icons.notification_important_outlined,
  'high_usage_group': Icons.groups_outlined,
  'no_issues': Icons.check_circle_outline,
};

class _TipTile extends StatelessWidget {
  const _TipTile({required this.tip});

  final Tip tip;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(_tipIcons[tip.id] ?? Icons.lightbulb_outline, color: AppColors.amber),
          const SizedBox(width: 12),
          Expanded(child: Text(tip.message, style: const TextStyle(height: 1.4))),
        ]),
      );
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/settings_provider.dart';
import '../screens/home_shell.dart';
import '../theme.dart';

/// The selected household in the top bar; tap to switch to another one.
/// [compact] shows only the initials (for phones).
class HouseholdSwitcher extends StatelessWidget {
  const HouseholdSwitcher({super.key, this.compact = false});

  final bool compact;

  static const _manage = -1;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final current = settings.selectedHousehold;
    if (settings.households.isEmpty && current == null) return const SizedBox.shrink();

    return PopupMenuButton<int>(
      tooltip: 'Switch household',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (id) => id == _manage ? HomeShell.goTo(context, AppTab.settings) : settings.selectHousehold(id),
      itemBuilder: (_) => [
        for (final household in settings.households)
          PopupMenuItem(
            value: household.id,
            child: Row(
              children: [
                HouseholdAvatar(household: household, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(household.name, overflow: TextOverflow.ellipsis),
                      Text(
                        '${household.readingCount} readings',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (household.id == settings.householdId)
                  const Icon(Icons.check_rounded, color: AppColors.teal, size: 20),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _manage,
          child: Row(
            children: [
              Icon(Icons.tune_rounded, size: 20, color: AppColors.muted),
              SizedBox(width: 10),
              Text('Manage households'),
            ],
          ),
        ),
      ],
      child: compact ? _compact(current) : _full(current),
    );
  }

  Widget _compact(Household? current) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        current == null
            ? const Icon(Icons.home_outlined, color: AppColors.muted)
            : HouseholdAvatar(household: current, size: 32),
        const Icon(Icons.arrow_drop_down_rounded, color: AppColors.muted),
      ],
    ),
  );

  Widget _full(Household? current) => Container(
    constraints: const BoxConstraints(maxWidth: 320),
    padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        current == null
            ? const Icon(Icons.home_outlined, color: AppColors.muted)
            : HouseholdAvatar(household: current, size: 30),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            current?.name ?? 'Choose a household',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppColors.text),
          ),
        ),
        const SizedBox(width: 4),
        const Icon(Icons.expand_more_rounded, color: AppColors.muted, size: 20),
      ],
    ),
  );
}

/// A coloured circle with the household's initials.
class HouseholdAvatar extends StatelessWidget {
  const HouseholdAvatar({super.key, required this.household, this.size = 36});

  final Household household;
  final double size;

  String get _initials {
    final words = household.name
        .replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.chart[household.id.abs() % 4];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
      child: Text(
        _initials,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size * 0.38),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../screens/home_shell.dart';
import 'common.dart';

/// Shows [child] only when a household is selected (and, if [needsReadings],
/// when it has readings). Otherwise it shows a friendly empty state with a button.
class HouseholdGate extends StatelessWidget {
  const HouseholdGate({super.key, required this.child, this.needsReadings = true});

  final Widget child;
  final bool needsReadings;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!settings.ready) return const LoadingView();
    if (settings.householdId == null) {
      return EmptyState(
        icon: Icons.bolt_rounded,
        title: 'Welcome to WattWise',
        message:
            'Connect to the WattWise server and choose a household to see your bill, forecast and '
            'saving tips. The demo household already has 60 days of readings.',
        actionLabel: 'Open Settings',
        onAction: () => HomeShell.goTo(context, AppTab.settings),
      );
    }
    final household = settings.selectedHousehold;
    // If the list could not be loaded (for example the API is down), let the
    // screen try anyway; it will show the API's error.
    if (needsReadings && household != null && !household.hasReadings) {
      return EmptyState(
        icon: Icons.add_chart_rounded,
        title: 'No readings yet',
        message:
            '${household.name} has no meter readings. Add a daily reading to see the bill, '
            'forecast and charts.',
        actionLabel: 'Add a reading',
        onAction: () => HomeShell.goTo(context, AppTab.addReading),
      );
    }
    return child;
  }
}

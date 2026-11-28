import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'add_reading_screen.dart';
import 'analysis_screen.dart';
import 'appliances_screen.dart';
import 'dashboard_screen.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';

enum AppTab { dashboard, addReading, appliances, analysis, insights, settings }

class _Destination {
  const _Destination(this.label, this.title, this.icon, this.selectedIcon);

  final String label;
  final String title;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = {
  AppTab.dashboard: _Destination('Dashboard', 'Dashboard', Icons.dashboard_outlined, Icons.dashboard),
  AppTab.addReading: _Destination('Reading', 'Add reading', Icons.add_chart_outlined, Icons.add_chart),
  AppTab.appliances: _Destination('Appliances', 'Appliances', Icons.kitchen_outlined, Icons.kitchen),
  AppTab.analysis: _Destination('Analysis', 'Analysis', Icons.bar_chart_outlined, Icons.bar_chart),
  AppTab.insights: _Destination('Insights', 'Insights', Icons.lightbulb_outline, Icons.lightbulb),
  AppTab.settings: _Destination('Settings', 'Settings', Icons.settings_outlined, Icons.settings),
};

/// The main layout: bottom navigation on phones, a navigation rail on wide screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Width from which the navigation rail is used instead of the bottom bar.
  static const wideLayoutWidth = 800.0;

  /// Lets a screen switch tabs, for example "Go to Settings" in an empty state.
  static void goTo(BuildContext context, AppTab tab) =>
      context.findAncestorStateOfType<_HomeShellState>()?.select(tab);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  AppTab? _tab;

  void select(AppTab tab) => setState(() => _tab = tab);

  Widget _screen(AppTab tab) => switch (tab) {
        AppTab.dashboard => const DashboardScreen(),
        AppTab.addReading => const AddReadingScreen(),
        AppTab.appliances => const AppliancesScreen(),
        AppTab.analysis => const AnalysisScreen(),
        AppTab.insights => const InsightsScreen(),
        AppTab.settings => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!settings.ready) return const Scaffold(body: LoadingView(label: 'Starting WattWise...'));
    // Chosen once at start: Settings until a household is chosen, otherwise the dashboard.
    final tab = _tab ??= settings.householdId == null ? AppTab.settings : AppTab.dashboard;
    final household = settings.selectedHousehold;
    final destination = _destinations[tab]!;
    final tabs = AppTab.values;

    final appBar = AppBar(
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(destination.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (household != null)
          Text(household.name, style: const TextStyle(fontSize: 12, color: Colors.white70), overflow: TextOverflow.ellipsis),
      ]),
      actions: const [
        Padding(
          padding: EdgeInsets.only(right: 16),
          child: Row(children: [
            Icon(Icons.bolt, color: AppColors.amber),
            Text('WattWise', style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
      ],
    );

    // A KeyedSubtree per tab: each screen is built fresh when opened, so it loads
    // anything that changed while it was closed.
    final body = KeyedSubtree(key: ValueKey(tab), child: _screen(tab));

    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= HomeShell.wideLayoutWidth) {
        return Scaffold(
          appBar: appBar,
          body: Row(children: [
            NavigationRail(
              selectedIndex: tabs.indexOf(tab),
              onDestinationSelected: (index) => select(tabs[index]),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final item in tabs)
                  NavigationRailDestination(
                    icon: Icon(_destinations[item]!.icon),
                    selectedIcon: Icon(_destinations[item]!.selectedIcon),
                    label: Text(_destinations[item]!.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ]),
        );
      }
      return Scaffold(
        appBar: appBar,
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tabs.indexOf(tab),
          onDestinationSelected: (index) => select(tabs[index]),
          labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
          destinations: [
            for (final item in tabs)
              NavigationDestination(
                icon: Icon(_destinations[item]!.icon),
                selectedIcon: Icon(_destinations[item]!.selectedIcon),
                label: _destinations[item]!.label,
              ),
          ],
        ),
      );
    });
  }
}

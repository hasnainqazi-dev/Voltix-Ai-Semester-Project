import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/household_switcher.dart';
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

/// Page titles in the top bar.
const _titleStyle = TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text, letterSpacing: -0.3);

/// The tabs in the phone's bottom bar (Settings is in the top bar there).
const _phoneTabs = [AppTab.dashboard, AppTab.addReading, AppTab.appliances, AppTab.analysis, AppTab.insights];

/// The main layout: a navigation rail with the logo on wide screens; on phones,
/// five bottom tabs with Settings and the household switcher in the top bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Width from which the navigation rail is used instead of the bottom bar.
  static const wideLayoutWidth = 800.0;

  /// Width from which the rail also shows its labels beside the icons.
  static const extendedRailWidth = 1200.0;

  /// Lets a screen switch tabs, for example "Open Settings" in an empty state.
  static void goTo(BuildContext context, AppTab tab) => context.findAncestorStateOfType<_HomeShellState>()?.select(tab);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  AppTab? _tab;
  bool _wide = true;

  void select(AppTab tab) {
    if (tab == AppTab.settings && !_wide) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsPage()));
      return;
    }
    setState(() => _tab = tab);
  }

  Widget _screen(AppTab tab) => switch (tab) {
    AppTab.dashboard => const DashboardScreen(),
    AppTab.addReading => const AddReadingScreen(),
    AppTab.appliances => const AppliancesScreen(),
    AppTab.analysis => const AnalysisScreen(),
    AppTab.insights => const InsightsScreen(),
    AppTab.settings => const SettingsScreen(),
  };

  /// Each screen is built fresh when opened (so it loads what changed), with a short fade.
  Widget _body(AppTab tab) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: KeyedSubtree(key: ValueKey(tab), child: _screen(tab)),
  );

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!settings.ready) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandMark(size: 56),
              SizedBox(height: 20),
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6)),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _wide = constraints.maxWidth >= HomeShell.wideLayoutWidth;
        // Chosen once at start: Settings (on wide screens) until a household is chosen.
        var tab = _tab ??= (settings.householdId == null && _wide) ? AppTab.settings : AppTab.dashboard;
        if (!_wide && tab == AppTab.settings) tab = AppTab.dashboard; // phones open Settings as a page
        return _wide ? _wideLayout(tab, constraints.maxWidth) : _phoneLayout(tab);
      },
    );
  }

  Widget _wideLayout(AppTab tab, double width) {
    final extended = width >= HomeShell.extendedRailWidth;
    final tabs = AppTab.values;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 220,
            selectedIndex: tabs.indexOf(tab),
            onDestinationSelected: (index) => select(tabs[index]),
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 28),
              child: BrandMark(size: 40, showName: extended),
            ),
            destinations: [
              for (final item in tabs)
                NavigationRailDestination(
                  icon: Icon(_destinations[item]!.icon),
                  selectedIcon: Icon(_destinations[item]!.selectedIcon),
                  label: Text(_destinations[item]!.label),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Scaffold(
              appBar: AppBar(
                toolbarHeight: 72,
                titleSpacing: 28,
                title: Text(_destinations[tab]!.title, style: _titleStyle),
                actions: const [HouseholdSwitcher(), SizedBox(width: 20)],
                bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
              ),
              body: _body(tab),
            ),
          ),
        ],
      ),
    );
  }

  Widget _phoneLayout(AppTab tab) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 64,
      titleSpacing: 16,
      title: Row(
        children: [
          const BrandMark(size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Text(_destinations[tab]!.title, overflow: TextOverflow.ellipsis, style: _titleStyle),
          ),
        ],
      ),
      actions: [
        const HouseholdSwitcher(compact: true),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => select(AppTab.settings),
        ),
        const SizedBox(width: 4),
      ],
      bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
    ),
    body: _body(tab),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: NavigationBar(
        selectedIndex: _phoneTabs.indexOf(tab),
        onDestinationSelected: (index) => select(_phoneTabs[index]),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final item in _phoneTabs)
            NavigationDestination(
              icon: Icon(_destinations[item]!.icon),
              selectedIcon: Icon(_destinations[item]!.selectedIcon),
              label: _destinations[item]!.label,
            ),
        ],
      ),
    ),
  );
}

/// Settings as its own page (used on phones).
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Settings'),
      bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
    ),
    body: const SettingsScreen(),
  );
}

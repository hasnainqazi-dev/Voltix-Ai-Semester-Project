import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../providers/loadable.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';
import '../widgets/slab_warning_card.dart';

/// Units and bill so far, month-end forecast, estimated bill and the slab warning.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(child: _Dashboard());
}

class _Dashboard extends StatefulWidget {
  const _Dashboard();

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadDashboard());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    final bill = data.bill.data;
    final slab = data.slabWarning.data;
    final forecast = data.forecast.data;

    return ScreenBody(
      onRefresh: () => data.loadDashboard(force: true),
      children: [
        _inline(data.bill, (bill) => _BillTiles(bill: bill)),
        ResponsiveRow(children: [
          StatTile(
            label: 'Month-end forecast',
            icon: Icons.trending_up,
            value: forecast == null ? _placeholder(data.forecast) : Format.units(forecast.projectedTotal),
            subtitle: forecast == null
                ? null
                : '${Format.units(forecast.forecastRemaining)} expected in the last ${forecast.daysRemaining} days',
          ),
          StatTile(
            label: 'Estimated bill (month end)',
            icon: Icons.receipt_long,
            accent: true,
            value: slab == null ? _placeholder(data.slabWarning) : Format.rupees(slab.projectedBill),
            subtitle: bill == null || slab == null ? null : 'So far: ${Format.rupees(bill.bill.total)}',
          ),
        ]),
        _inline(data.forecast, (forecast) => _ForecastMethod(forecast: forecast)),
        _inline(data.slabWarning, (warning) => SlabWarningCard(warning: warning)),
      ],
    );
  }

  static String _placeholder(Loadable<Object?> value) => value.error != null ? 'Not available' : '...';

  /// Small inline loading/error for one card, so one failing request does not hide the rest.
  Widget _inline<T>(Loadable<T> value, Widget Function(T data) builder) {
    final data = value.data;
    if (data != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (value.error != null) ...[InfoBanner.error(text: value.error!), const SizedBox(height: 8)],
        builder(data),
      ]);
    }
    if (value.error != null) return InfoBanner.error(text: value.error!);
    return const Card(child: Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()));
  }
}

class _BillTiles extends StatelessWidget {
  const _BillTiles({required this.bill});

  final MonthBill bill;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ResponsiveRow(children: [
          StatTile(
            label: 'Units so far - ${Format.month(bill.month)}',
            icon: Icons.bolt,
            value: Format.units(bill.unitsSoFar),
            subtitle: '${bill.daysRecorded} of ${bill.daysInMonth} days recorded'
                '${bill.lastReading == null ? '' : ', last ${Format.shortDate(bill.lastReading)}'}',
          ),
          StatTile(
            label: 'Bill so far',
            icon: Icons.payments_outlined,
            value: Format.rupees(bill.bill.total),
            subtitle: 'Slab ${bill.bill.slab}, incl. fixed charge and tax',
          ),
        ]),
        if (bill.note != null) ...[const SizedBox(height: 8), InfoBanner.warning(text: bill.note!)],
      ]);
}

class _ForecastMethod extends StatelessWidget {
  const _ForecastMethod({required this.forecast});

  final Forecast forecast;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'How the forecast was made',
        icon: Icons.insights,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(forecast.methodLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'Based on readings up to ${Format.date(forecast.cutoffDate)} '
            '(day ${forecast.daysElapsed} of ${forecast.daysInMonth}).',
            style: const TextStyle(color: AppColors.muted),
          ),
          if (forecast.note != null) ...[
            const SizedBox(height: 8),
            forecast.usedSimpleProjection ? InfoBanner.warning(text: forecast.note!) : InfoBanner(text: forecast.note!),
          ],
        ]),
      );
}

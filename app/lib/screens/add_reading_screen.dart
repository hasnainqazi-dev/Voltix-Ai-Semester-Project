import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../providers/settings_provider.dart';
import '../services/api_client.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';

/// Add one daily meter reading and see the most recent readings.
class AddReadingScreen extends StatelessWidget {
  const AddReadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(needsReadings: false, child: _AddReading());
}

/// Checks the kWh text: a number that is not negative. Returns an error message or null.
String? validateKwh(String? text) {
  final value = double.tryParse((text ?? '').trim().replaceAll(',', '.'));
  if (text == null || text.trim().isEmpty) return 'Enter the kWh used on this day.';
  if (value == null || !value.isFinite) return 'Enter a number, for example 9.5.';
  if (value < 0) return 'kWh cannot be negative.';
  return null;
}

class _AddReading extends StatefulWidget {
  const _AddReading();

  @override
  State<_AddReading> createState() => _AddReadingState();
}

class _AddReadingState extends State<_AddReading> {
  final _formKey = GlobalKey<FormState>();
  final _kwh = TextEditingController();
  late DateTime _date;
  bool _saving = false;
  String? _apiError;

  @override
  void initState() {
    super.initState();
    _date = _suggestedDate(context.read<SettingsProvider>().selectedHousehold);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final household = context.read<SettingsProvider>().selectedHousehold;
      if (household == null || household.hasReadings) context.read<HouseholdDataProvider>().loadAnalysis();
    });
  }

  @override
  void dispose() {
    _kwh.dispose();
    super.dispose();
  }

  /// The day after the last reading (if that is not in the future), otherwise today.
  static DateTime _suggestedDate(Household? household) {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = household?.lastDate;
    if (last == null) return today;
    final next = DateUtils.dateOnly(last.add(const Duration(days: 1)));
    return next.isAfter(today) ? today : next;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateUtils.dateOnly(DateTime.now()),
      helpText: 'Day of the reading',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() => _apiError = null);
    if (!_formKey.currentState!.validate()) return;
    final kwh = double.parse(_kwh.text.trim().replaceAll(',', '.'));
    final settings = context.read<SettingsProvider>();
    final data = context.read<HouseholdDataProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final result = await data.addReading(_date, kwh);
      await settings.refreshHouseholds(); // reading count and last date
      messenger.showSnackBar(SnackBar(
        content: Text('Saved ${Format.units(kwh)} for ${Format.date(_date)}. '
            'The household now has ${result.totalReadings} readings.'),
      ));
      setState(() {
        _kwh.clear();
        _date = _suggestedDate(settings.selectedHousehold);
      });
    } on ApiException catch (error) {
      setState(() => _apiError = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    final household = context.watch<SettingsProvider>().selectedHousehold;

    return ScreenBody(
      onRefresh: () => data.loadAnalysis(force: true),
      maxWidth: 640,
      children: [
        SectionCard(
          title: 'New daily reading',
          icon: Icons.edit_calendar_outlined,
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(4),
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Date', suffixIcon: Icon(Icons.calendar_today)),
                  child: Text(Format.date(_date)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('kwh-field'),
                controller: _kwh,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Units used (kWh)', hintText: 'for example 9.5'),
                validator: validateKwh,
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              const Text(
                'Saving a day that already has a reading replaces it.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              if (_apiError != null) ...[const SizedBox(height: 12), InfoBanner.error(text: _apiError!)],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving...' : 'Save reading'),
              ),
            ]),
          ),
        ),
        SectionCard(
          title: 'Recent readings',
          icon: Icons.history,
          child: household != null && !household.hasReadings
              ? const Text('No readings yet.', style: TextStyle(color: AppColors.muted))
              : LoadableView<Analysis>(
                  value: data.analysis,
                  onRetry: () => data.loadAnalysis(force: true),
                  builder: (context, analysis) => _RecentList(readings: analysis.daily.reversed.take(10).toList()),
                ),
        ),
      ],
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({required this.readings});

  final List<DailyValue> readings;

  @override
  Widget build(BuildContext context) {
    if (readings.isEmpty) return const Text('No readings yet.', style: TextStyle(color: AppColors.muted));
    return Column(children: [
      for (final reading in readings)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bolt, color: AppColors.amber),
          title: Text(Format.date(reading.date)),
          trailing: Text(Format.units(reading.kwh), style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
    ]);
  }
}

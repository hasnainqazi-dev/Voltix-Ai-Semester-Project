import 'dart:math' as math;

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

  static DateTime get _today => DateUtils.dateOnly(DateTime.now());

  /// The day after the last reading (if that is not in the future), otherwise today.
  static DateTime _suggestedDate(Household? household) {
    final last = household?.lastDate;
    if (last == null) return _today;
    final next = DateUtils.dateOnly(last.add(const Duration(days: 1)));
    return next.isAfter(_today) ? _today : next;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: _today,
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
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${Format.units(kwh)} for ${Format.date(_date)}. '
            'The household now has ${result.totalReadings} readings.',
          ),
        ),
      );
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
    final form = _formCard(household);
    final recent = _recentCard(data, household);

    return ScreenBody(
      onRefresh: () => data.loadAnalysis(force: true),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 860) {
              return Column(
                children: [
                  form,
                  const SizedBox(height: AppSizes.gap),
                  recent,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: form),
                const SizedBox(width: AppSizes.gap),
                Expanded(flex: 4, child: recent),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _formCard(Household? household) {
    final suggested = _suggestedDate(household);
    final yesterday = _today.subtract(const Duration(days: 1));
    final quickDates = <String, DateTime>{
      'Today': _today,
      'Yesterday': yesterday,
      if (!DateUtils.isSameDay(suggested, _today) && !DateUtils.isSameDay(suggested, yesterday))
        'Next day (${Format.shortDate(suggested)})': suggested,
    };

    return SectionCard(
      title: 'New daily reading',
      subtitle: 'Units used on one day, from your meter',
      icon: Icons.edit_calendar_rounded,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Date', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in quickDates.entries)
                  ChoiceChip(
                    label: Text(entry.key),
                    selected: DateUtils.isSameDay(_date, entry.value),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _date = entry.value),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(AppSizes.radiusSmall),
              child: InputDecorator(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.event_rounded),
                  suffixIcon: Icon(Icons.expand_more_rounded),
                ),
                child: Text(Format.date(_date), style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              key: const Key('kwh-field'),
              controller: _kwh,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: tabularFigures),
              decoration: const InputDecoration(
                labelText: 'Units used (kWh)',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: '0.0',
                suffixText: 'kWh',
                suffixStyle: TextStyle(fontSize: 16, color: AppColors.muted, fontWeight: FontWeight.w600),
                prefixIcon: Icon(Icons.bolt_rounded, color: AppColors.amber),
              ),
              validator: validateKwh,
              onFieldSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 15, color: AppColors.subtle),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Saving a day that already has a reading replaces it.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
            if (_apiError != null) ...[const SizedBox(height: 12), InfoBanner.error(text: _apiError!)],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_saving ? 'Saving...' : 'Save reading'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recentCard(HouseholdDataProvider data, Household? household) => SectionCard(
    title: 'Recent readings',
    subtitle: household == null || !household.hasReadings ? null : '${household.readingCount} readings in total',
    icon: Icons.history_rounded,
    child: household != null && !household.hasReadings
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No readings yet. Your first reading will appear here.',
              style: TextStyle(color: AppColors.muted),
            ),
          )
        : LoadableView<Analysis>(
            value: data.analysis,
            onRetry: () => data.loadAnalysis(force: true),
            builder: (context, analysis) => _RecentList(readings: analysis.daily.reversed.take(10).toList()),
          ),
  );
}

class _RecentList extends StatelessWidget {
  const _RecentList({required this.readings});

  final List<DailyValue> readings;

  @override
  Widget build(BuildContext context) {
    if (readings.isEmpty) return const Text('No readings yet.', style: TextStyle(color: AppColors.muted));
    final highest = readings.map((reading) => reading.kwh).fold<double>(0, math.max);
    return Column(
      children: [
        for (final reading in readings)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 40,
                  child: Text(
                    Format.weekday(reading.date),
                    style: const TextStyle(color: AppColors.subtle, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    '${reading.date.day} ${Format.month(Format.apiMonth(reading.date), short: true)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: highest <= 0 ? 0 : reading.kwh / highest,
                      minHeight: 6,
                      color: AppColors.teal,
                      backgroundColor: AppColors.tealLight,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 72,
                  child: Text(
                    Format.units(reading.kwh),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabularFigures),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

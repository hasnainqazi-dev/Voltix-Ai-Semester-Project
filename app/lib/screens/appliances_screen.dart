import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/household_data_provider.dart';
import '../services/api_client.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_gate.dart';
import 'breakdown_screen.dart';

/// List appliances, add new ones (bottom sheet on phones, dialog on wide screens)
/// and open the breakdown with the pie chart.
class AppliancesScreen extends StatelessWidget {
  const AppliancesScreen({super.key});

  @override
  Widget build(BuildContext context) => const HouseholdGate(needsReadings: false, child: _Appliances());
}

double? _parse(String? text) => double.tryParse((text ?? '').trim().replaceAll(',', '.'));

String? validateApplianceName(String? text) {
  final name = (text ?? '').trim();
  if (name.isEmpty) return 'Enter a name, for example Ceiling fan.';
  if (name.length > 100) return 'Use at most 100 characters.';
  return null;
}

String? validateWatts(String? text) {
  final value = _parse(text);
  if (value == null || !value.isFinite) return 'Enter the power in watts, for example 80.';
  if (value <= 0) return 'Watts must be more than 0.';
  return null;
}

String? validateHours(String? text) {
  final value = _parse(text);
  if (value == null || !value.isFinite) return 'Enter hours per day, for example 6.';
  if (value < 0) return 'Hours cannot be negative.';
  if (value > 24) return 'A day has at most 24 hours.';
  return null;
}

/// An icon that matches the appliance name (falls back to a plug).
IconData applianceIcon(String name) {
  final n = name.toLowerCase();
  const icons = <String, IconData>{
    'fridge': Icons.kitchen_rounded,
    'refrigerator': Icons.kitchen_rounded,
    'freezer': Icons.ac_unit_rounded,
    'air condition': Icons.ac_unit_rounded,
    'ac': Icons.ac_unit_rounded,
    'fan': Icons.wind_power_rounded,
    'light': Icons.lightbulb_outline_rounded,
    'bulb': Icons.lightbulb_outline_rounded,
    'led': Icons.lightbulb_outline_rounded,
    'tv': Icons.tv_rounded,
    'television': Icons.tv_rounded,
    'laptop': Icons.laptop_rounded,
    'computer': Icons.computer_rounded,
    'pc': Icons.computer_rounded,
    'wash': Icons.local_laundry_service_outlined,
    'iron': Icons.iron_outlined,
    'pump': Icons.water_drop_outlined,
    'motor': Icons.water_drop_outlined,
    'heater': Icons.local_fire_department_outlined,
    'geyser': Icons.local_fire_department_outlined,
    'microwave': Icons.microwave_outlined,
    'oven': Icons.microwave_outlined,
    'kettle': Icons.coffee_outlined,
    'phone': Icons.phone_android_rounded,
    'charger': Icons.phone_android_rounded,
  };
  for (final entry in icons.entries) {
    final word = entry.key;
    // Short keys (ac, tv, pc, led) must match a whole word, not part of one.
    final matches = word.length <= 3 ? RegExp('\\b$word\\b').hasMatch(n) : n.contains(word);
    if (matches) return entry.value;
  }
  return Icons.electrical_services_rounded;
}

class _Appliances extends StatefulWidget {
  const _Appliances();

  @override
  State<_Appliances> createState() => _AppliancesState();
}

class _AppliancesState extends State<_Appliances> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadAppliances());
  }

  Future<void> _openAddForm() async {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final Appliance? added;
    if (wide) {
      added = await showDialog<Appliance>(
        context: context,
        builder: (_) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const SingleChildScrollView(padding: EdgeInsets.all(24), child: _ApplianceForm()),
          ),
        ),
      );
    } else {
      added = await showModalBottomSheet<Appliance>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: const SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 0, 20, 24), child: _ApplianceForm()),
        ),
      );
    }
    if (added != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${added.name}: about ${Format.units(added.unitsPerMonth)} a month.')),
      );
    }
  }

  void _openBreakdown() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BreakdownScreen()));

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    final appliances = data.appliances.data;
    final totalUnits = appliances?.fold<double>(0, (sum, appliance) => sum + appliance.unitsPerMonth) ?? 0;

    return ScreenBody(
      onRefresh: () => data.loadAppliances(force: true),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 14,
              spacing: 16,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const IconBadge(icon: Icons.electrical_services_rounded, size: 44),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appliances == null
                                ? 'Your appliances'
                                : '${appliances.length} appliance${appliances.length == 1 ? '' : 's'}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                          ),
                          Text(
                            appliances == null || appliances.isEmpty
                                ? 'See which appliances use the most units'
                                : 'About ${Format.units(totalUnits)} a month in total',
                            style: const TextStyle(color: AppColors.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: (appliances?.isEmpty ?? true) ? null : _openBreakdown,
                      icon: const Icon(Icons.donut_large_rounded, size: 18),
                      label: const Text('Breakdown'),
                    ),
                    FilledButton.icon(
                      onPressed: _openAddForm,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add appliance'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        LoadableView<List<Appliance>>(
          value: data.appliances,
          onRetry: () => data.loadAppliances(force: true),
          skeleton: const Card(
            child: Padding(padding: EdgeInsets.all(18), child: SkeletonLines()),
          ),
          builder: (context, appliances) => appliances.isEmpty
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: EmptyState(
                      icon: Icons.power_outlined,
                      title: 'No appliances yet',
                      message:
                          'Add the appliances you use most, such as fans, lights, an AC or an iron, '
                          'to see how much each one costs.',
                      actionLabel: 'Add appliance',
                      onAction: _openAddForm,
                    ),
                  ),
                )
              : ResponsiveRow(
                  minChildWidth: 300,
                  children: [for (final appliance in appliances) _ApplianceCard(appliance: appliance)],
                ),
        ),
      ],
    );
  }
}

class _ApplianceCard extends StatelessWidget {
  const _ApplianceCard({required this.appliance});

  final Appliance appliance;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconBadge(icon: applianceIcon(appliance.name), size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appliance.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  '${Format.compact(appliance.watts)} W, ${Format.compact(appliance.hoursPerDay)} h per day',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Format.units(appliance.unitsPerMonth),
                style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: tabularFigures),
              ),
              const Text('per month', style: TextStyle(color: AppColors.subtle, fontSize: 12)),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Typical power and daily use of common appliances, to fill the form quickly.
class _Preset {
  const _Preset(this.name, this.watts, this.hours);

  final String name;
  final double watts;
  final double hours;
}

const _presets = [
  _Preset('Ceiling fan', 80, 10),
  _Preset('LED bulb', 12, 6),
  _Preset('Air conditioner', 1500, 6),
  _Preset('Refrigerator', 150, 8),
  _Preset('Television', 100, 4),
  _Preset('Iron', 1000, 0.5),
  _Preset('Washing machine', 500, 0.5),
  _Preset('Water pump', 750, 1),
  _Preset('Laptop', 60, 5),
];

/// The add-appliance form. Closes its sheet/dialog with the saved appliance.
class _ApplianceForm extends StatefulWidget {
  const _ApplianceForm();

  @override
  State<_ApplianceForm> createState() => _ApplianceFormState();
}

class _ApplianceFormState extends State<_ApplianceForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _watts = TextEditingController();
  final _hours = TextEditingController();
  bool _saving = false;
  String? _apiError;

  @override
  void initState() {
    super.initState();
    for (final controller in [_watts, _hours]) {
      controller.addListener(() => setState(() {})); // live monthly-units preview
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _watts.dispose();
    _hours.dispose();
    super.dispose();
  }

  void _usePreset(_Preset preset) {
    _name.text = preset.name;
    _watts.text = Format.compact(preset.watts);
    _hours.text = Format.compact(preset.hours);
  }

  Future<void> _save() async {
    setState(() => _apiError = null);
    if (!_formKey.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final appliance = await context.read<HouseholdDataProvider>().addAppliance(
        _name.text.trim(),
        _parse(_watts.text)!,
        _parse(_hours.text)!,
      );
      navigator.pop(appliance);
    } on ApiException catch (error) {
      setState(() => _apiError = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final watts = _parse(_watts.text);
    final hours = _parse(_hours.text);
    final preview = watts != null && hours != null && watts > 0 && hours >= 0 && hours <= 24
        ? watts * hours * 30 / 1000
        : null;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('Add an appliance', style: Theme.of(context).textTheme.titleLarge)),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('Pick a common appliance or enter your own values.', style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presets)
                ActionChip(
                  avatar: Icon(applianceIcon(preset.name), size: 18, color: AppColors.teal),
                  label: Text(preset.name),
                  onPressed: () => _usePreset(preset),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Typical values: change them to match your appliance.',
            style: TextStyle(color: AppColors.subtle, fontSize: 12),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.label_outline_rounded)),
            validator: validateApplianceName,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _watts,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Power', suffixText: 'W'),
                  validator: validateWatts,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _hours,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Use per day', suffixText: 'h'),
                  validator: validateHours,
                  onFieldSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.tealLight, borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: [
                const Icon(Icons.calculate_outlined, color: AppColors.teal, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    preview == null
                        ? 'Monthly units = watts x hours per day x 30 / 1000'
                        : 'About ${Format.units(preview)} a month',
                    style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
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
                : const Icon(Icons.add_rounded),
            label: Text(_saving ? 'Saving...' : 'Add appliance'),
          ),
        ],
      ),
    );
  }
}

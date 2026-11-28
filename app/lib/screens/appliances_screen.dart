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

/// Add appliances and list them; opens the breakdown with the pie chart.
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

class _Appliances extends StatefulWidget {
  const _Appliances();

  @override
  State<_Appliances> createState() => _AppliancesState();
}

class _AppliancesState extends State<_Appliances> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _watts = TextEditingController();
  final _hours = TextEditingController();
  bool _saving = false;
  String? _apiError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HouseholdDataProvider>().loadAppliances());
  }

  @override
  void dispose() {
    _name.dispose();
    _watts.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _apiError = null);
    if (!_formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final appliance = await context
          .read<HouseholdDataProvider>()
          .addAppliance(_name.text.trim(), _parse(_watts.text)!, _parse(_hours.text)!);
      messenger.showSnackBar(SnackBar(
        content: Text('Added ${appliance.name}: about ${Format.units(appliance.unitsPerMonth)} a month.'),
      ));
      _name.clear();
      _watts.clear();
      _hours.clear();
    } on ApiException catch (error) {
      setState(() => _apiError = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HouseholdDataProvider>();
    return ScreenBody(
      onRefresh: () => data.loadAppliances(force: true),
      maxWidth: 720,
      children: [
        SectionCard(
          title: 'Add an appliance',
          icon: Icons.add_circle_outline,
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: validateApplianceName,
              ),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: _watts,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Power (watts)'),
                    validator: validateWatts,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _hours,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Hours per day'),
                    validator: validateHours,
                    onFieldSubmitted: (_) => _save(),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              const Text('Monthly units = watts x hours per day x 30 / 1000',
                  style: TextStyle(color: AppColors.muted, fontSize: 13)),
              if (_apiError != null) ...[const SizedBox(height: 12), InfoBanner.error(text: _apiError!)],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.add),
                label: Text(_saving ? 'Saving...' : 'Add appliance'),
              ),
            ]),
          ),
        ),
        SectionCard(
          title: 'Your appliances',
          icon: Icons.kitchen_outlined,
          trailing: TextButton.icon(
            onPressed: (data.appliances.data?.isEmpty ?? true)
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BreakdownScreen())),
            icon: const Icon(Icons.pie_chart_outline),
            label: const Text('Breakdown'),
          ),
          child: LoadableView<List<Appliance>>(
            value: data.appliances,
            onRetry: () => data.loadAppliances(force: true),
            builder: (context, appliances) => appliances.isEmpty
                ? const Text('No appliances yet. Add the ones you use most, such as fans, lights or an iron.',
                    style: TextStyle(color: AppColors.muted))
                : Column(children: [
                    for (final appliance in appliances)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.tealLight,
                          child: Icon(Icons.electrical_services, color: AppColors.teal),
                        ),
                        title: Text(appliance.name),
                        subtitle: Text('${Format.compact(appliance.watts)} W, ${Format.compact(appliance.hoursPerDay)} h per day'),
                        trailing: Text('${Format.units(appliance.unitsPerMonth)}\nper month',
                            textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
                      ),
                  ]),
          ),
        ),
      ],
    );
  }
}

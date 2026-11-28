import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/settings_provider.dart';
import '../services/api_client.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/household_switcher.dart' show HouseholdAvatar;

/// API address, connection test, and choosing or creating a household.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _url;
  final _name = TextEditingController();
  bool _creating = false;
  String? _createError;

  /// One-tap addresses for the two most common setups.
  static const _presets = {'This computer': 'http://127.0.0.1:5000', 'Android emulator': 'http://10.0.2.2:5000'};

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _url = TextEditingController(text: settings.baseUrl);
    // Check the connection once when Settings opens, so the status is visible straight away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (settings.health.isIdle) settings.testConnection();
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveUrl(SettingsProvider settings) async {
    FocusScope.of(context).unfocus();
    await settings.setBaseUrl(_url.text);
    _url.text = settings.baseUrl;
    await settings.testConnection();
  }

  Future<void> _create(SettingsProvider settings) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _createError = 'Enter a name for the household.');
      return;
    }
    setState(() {
      _creating = true;
      _createError = null;
    });
    try {
      final household = await settings.createHousehold(name);
      _name.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Created and selected "${household.name}".')));
      }
    } on ApiException catch (error) {
      setState(() => _createError = error.message);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return ScreenBody(
      onRefresh: settings.refreshHouseholds,
      maxWidth: 780,
      children: [
        SectionCard(
          title: 'Server connection',
          subtitle: 'Where the WattWise API is running',
          icon: Icons.dns_rounded,
          trailing: _ConnectionPill(settings: settings),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'API base URL',
                  hintText: SettingsProvider.defaultBaseUrl,
                  prefixIcon: Icon(Icons.link_rounded),
                ),
                onSubmitted: (_) => _saveUrl(settings),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in _presets.entries)
                    ActionChip(
                      avatar: Icon(
                        entry.key == 'This computer' ? Icons.computer_rounded : Icons.phone_android_rounded,
                        size: 18,
                        color: AppColors.teal,
                      ),
                      label: Text(entry.key),
                      onPressed: () {
                        _url.text = entry.value;
                        _saveUrl(settings);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
                child: const Text(
                  'Web or this computer: http://127.0.0.1:5000\n'
                  'Android emulator: http://10.0.2.2:5000 (the emulator\'s name for your computer)\n'
                  'Real phone: http://<your computer\'s Wi-Fi IP>:5000, for example http://192.168.1.20:5000. '
                  'The phone must be on the same Wi-Fi, and start the API with: flask --app api.app run --host 0.0.0.0',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final save = FilledButton.icon(
                    onPressed: () => _saveUrl(settings),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save and test'),
                  );
                  final test = OutlinedButton.icon(
                    onPressed: settings.health.loading ? null : settings.testConnection,
                    icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: const Text('Test connection'),
                  );
                  final reset = TextButton(
                    onPressed: () async {
                      await settings.resetBaseUrl();
                      _url.text = settings.baseUrl;
                      await settings.testConnection();
                    },
                    child: const Text('Use default'),
                  );
                  // Narrow (phones): the main action full width, the others side by side below it.
                  if (constraints.maxWidth < 460) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        save,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: test),
                            const SizedBox(width: 8),
                            reset,
                          ],
                        ),
                      ],
                    );
                  }
                  return Wrap(spacing: 10, runSpacing: 10, children: [save, test, reset]);
                },
              ),
              const SizedBox(height: 12),
              _HealthStatus(settings: settings),
            ],
          ),
        ),
        SectionCard(
          title: 'Household',
          subtitle: 'The home whose readings you see',
          icon: Icons.home_rounded,
          trailing: IconButton(
            tooltip: 'Reload households',
            onPressed: settings.householdsLoading ? null : settings.refreshHouseholds,
            icon: const Icon(Icons.refresh_rounded),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (settings.householdsLoading && settings.households.isEmpty)
                const SkeletonLines(lines: 2)
              else if (settings.householdsError != null && settings.households.isEmpty)
                InfoBanner.error(text: settings.householdsError!)
              else if (settings.households.isEmpty)
                const InfoBanner(
                  text:
                      'No households yet. Create one below, or run "python -m api.seed_demo" on the server '
                      'for a demo household.',
                )
              else
                for (final household in settings.households)
                  _HouseholdTile(
                    household: household,
                    selected: household.id == settings.householdId,
                    onTap: () => settings.selectHousehold(household.id),
                  ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 14),
              const Text('Add a household', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final field = TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: 'For example: My home',
                      errorText: _createError,
                      prefixIcon: const Icon(Icons.add_home_outlined),
                    ),
                    onSubmitted: (_) => _create(settings),
                  );
                  final button = FilledButton(
                    onPressed: _creating ? null : () => _create(settings),
                    child: Text(_creating ? 'Creating...' : 'Create household'),
                  );
                  if (constraints.maxWidth < 460) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [field, const SizedBox(height: 10), button],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 10),
                      button,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const InfoBanner.warning(
          text:
              'Tariff rates are placeholders. Every rupee amount in the app uses '
              'course_project/tariffs/pk_tariff.csv on the server, which still has example rates, not the real '
              'Pakistani tariff. To use real rates, edit that file: the rate_per_unit column of each "slab" row '
              '(slab_start and slab_end are the unit limits), and the rate_per_unit value of the "fixed_charge" and '
              '"tax_percent" rows. Then restart the API.',
        ),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Row(
              children: [
                BrandMark(size: 40),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('WattWise', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      SizedBox(height: 2),
                      Text(
                        'Electricity bill and usage analyzer: Pakistani slab bills, month-end forecast, slab '
                        'warning, appliance costs and saving tips.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HouseholdTile extends StatelessWidget {
  const _HouseholdTile({required this.household, required this.selected, required this.onTap});

  final Household household;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: selected ? AppColors.tealLight : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? AppColors.teal : AppColors.border, width: selected ? 1.4 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              HouseholdAvatar(household: household, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(household.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      household.hasReadings
                          ? '${household.readingCount} readings, ${Format.date(household.firstDate)} to '
                                '${Format.date(household.lastDate)}'
                          : 'No readings yet',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: selected ? AppColors.teal : AppColors.subtle,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ConnectionPill extends StatelessWidget {
  const _ConnectionPill({required this.settings});

  final SettingsProvider settings;

  @override
  Widget build(BuildContext context) {
    final health = settings.health;
    if (health.loading) return const StatusPill(label: 'Checking', color: AppColors.muted, icon: Icons.sync_rounded);
    if (health.error != null) {
      return const StatusPill(label: 'Offline', color: AppColors.danger, icon: Icons.cloud_off_rounded);
    }
    if (health.data?.isOk ?? false) {
      return const StatusPill(label: 'Connected', color: AppColors.success, icon: Icons.check_rounded);
    }
    return const SizedBox.shrink();
  }
}

class _HealthStatus extends StatelessWidget {
  const _HealthStatus({required this.settings});

  final SettingsProvider settings;

  @override
  Widget build(BuildContext context) {
    final health = settings.health;
    if (health.loading) return const LinearProgressIndicator();
    if (health.error != null) return InfoBanner.error(text: health.error!);
    final data = health.data;
    if (data == null) return const SizedBox.shrink();
    if (!data.isOk) {
      return InfoBanner.warning(text: 'The API answered, but reports a problem (database: ${data.database}).');
    }
    return InfoBanner.success(
      text:
          'Connected to ${settings.baseUrl}. Models loaded, slab model ${data.slabModel}, '
          '${data.tariffSlabs} tariff slabs.',
    );
  }
}

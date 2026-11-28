import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../services/api_client.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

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

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: context.read<SettingsProvider>().baseUrl);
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Created and selected "${household.name}".')));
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
      children: [
        SectionCard(
          title: 'API server',
          icon: Icons.dns_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'API base URL', hintText: SettingsProvider.defaultBaseUrl),
              onSubmitted: (_) => _saveUrl(settings),
            ),
            const SizedBox(height: 8),
            const Text(
              'Web or this computer: http://127.0.0.1:5000\n'
              'Android emulator: http://10.0.2.2:5000 (the emulator\'s name for your computer)\n'
              'Real phone: http://<your computer\'s Wi-Fi IP>:5000, for example http://192.168.1.20:5000. '
              'The phone must be on the same Wi-Fi, and start the API with: flask --app api.app run --host 0.0.0.0',
              style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: () => _saveUrl(settings),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save and test'),
              ),
              OutlinedButton.icon(
                onPressed: settings.health.loading ? null : settings.testConnection,
                icon: const Icon(Icons.wifi_tethering),
                label: const Text('Test connection'),
              ),
              TextButton(
                onPressed: () async {
                  await settings.resetBaseUrl();
                  _url.text = settings.baseUrl;
                },
                child: const Text('Use default'),
              ),
            ]),
            const SizedBox(height: 12),
            _HealthStatus(settings: settings),
          ]),
        ),
        SectionCard(
          title: 'Household',
          icon: Icons.home_outlined,
          trailing: IconButton(
            tooltip: 'Reload households',
            onPressed: settings.householdsLoading ? null : settings.refreshHouseholds,
            icon: const Icon(Icons.refresh),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (settings.householdsLoading && settings.households.isEmpty)
              const LoadingView(label: 'Loading households...')
            else if (settings.householdsError != null && settings.households.isEmpty)
              InfoBanner.error(text: settings.householdsError!)
            else if (settings.households.isEmpty)
              const Text('No households yet. Create one below, or run "python -m api.seed_demo" on the server '
                  'for a demo household.', style: TextStyle(color: AppColors.muted))
            else
              for (final household in settings.households)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    household.id == settings.householdId ? Icons.check_circle : Icons.circle_outlined,
                    color: household.id == settings.householdId ? AppColors.teal : AppColors.muted,
                  ),
                  title: Text(household.name),
                  subtitle: Text(household.hasReadings
                      ? '${household.readingCount} readings, ${Format.date(household.firstDate)} to '
                          '${Format.date(household.lastDate)}'
                      : 'No readings yet'),
                  onTap: () => settings.selectHousehold(household.id),
                ),
            const Divider(height: 24),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: 'New household name', errorText: _createError),
              onSubmitted: (_) => _create(settings),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _creating ? null : () => _create(settings),
                icon: const Icon(Icons.add_home_outlined),
                label: Text(_creating ? 'Creating...' : 'Create household'),
              ),
            ),
          ]),
        ),
        const Text(
          'Bills use the tariff file on the server (tariffs/pk_tariff.csv), which still has placeholder rates.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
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
    return InfoBanner(
      icon: Icons.check_circle_outline,
      color: AppColors.success,
      background: const Color(0xFFE3F2E8),
      text: 'Connected to ${settings.baseUrl}. Models loaded, slab model ${data.slabModel}, '
          '${data.tariffSlabs} tariff slabs.',
    );
  }
}

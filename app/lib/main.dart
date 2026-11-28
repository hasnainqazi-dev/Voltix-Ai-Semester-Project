import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'providers/household_data_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/home_shell.dart';
import 'theme.dart';

void main() => runApp(const WattWiseApp());

/// The WattWise app. Tests pass a fake [httpClient]; the app uses a real one.
class WattWiseApp extends StatelessWidget {
  const WattWiseApp({super.key, this.httpClient});

  final http.Client? httpClient;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(httpClient: httpClient)..load()),
          ChangeNotifierProxyProvider<SettingsProvider, HouseholdDataProvider>(
            create: (_) => HouseholdDataProvider(),
            update: (_, settings, data) => (data ?? HouseholdDataProvider())..attach(settings.api, settings.householdId),
          ),
        ],
        child: MaterialApp(
          title: 'WattWise',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const HomeShell(),
        ),
      );
}

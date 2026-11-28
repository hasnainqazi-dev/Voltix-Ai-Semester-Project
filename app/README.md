# WattWise app (Flutter: web and Android)

The WattWise app talks only to the Flask API in `../api/` (see `api/README.md`). It never calculates bills or forecasts itself: every number comes from the API.

## Screens

| Screen | What it shows | API calls |
|---|---|---|
| Settings | API address (saved on the device), connection test, choose or create a household, and the tariff placeholder warning | `/health`, `/households` |
| Dashboard | Units and bill so far this month, month-end forecast, estimated bill, day-by-day chart of the month, next 7 days, slab warning with the classifier as a second opinion, and how the forecast was made | `/bill`, `/forecast`, `/forecast/next-days`, `/slab-warning`, `/analysis` |
| Reading | Add a daily reading (date + kWh, no negatives); recent readings | `POST /readings`, `/analysis` |
| Appliances | Add and list appliances; breakdown with a pie chart of units and cost | `/appliances`, `/appliances/breakdown` |
| Analysis | Monthly bar chart (complete and partial months), daily line chart, average, highest and lowest month | `/analysis` |
| Insights | Household group (or why there is none), unusual days, saving tips | `/insights` |

Phones get five bottom tabs, with Settings and a household switcher in the top bar. Screens 800 px or wider (web) get a navigation rail with the WattWise logo; from 1200 px the rail also shows labels. Adding an appliance opens a bottom sheet on phones and a dialog on wide screens, with presets for common appliances.

## Code structure

```
lib/
  main.dart                  app, providers, theme
  theme.dart                 teal #0f5c63, amber #e3a21a, light background
  models/                    one class per API response, null-safe parsing (json_utils.dart)
  services/api_client.dart   every HTTP call; turns errors into readable ApiException messages
  providers/                 SettingsProvider (API address, household), HouseholdDataProvider (screen data)
  screens/                   the six screens and the appliance breakdown
  widgets/                   shared cards, loading skeletons, empty/error views, slab warning card,
                             household switcher
test/
  models_test.dart           parses the example responses in api/README.md
  api_client_test.dart       URLs, request bodies, 400/500/network errors
  widget_test.dart           whole app against a fake API serving the README examples
  live_api_test.dart         optional: every endpoint against a running API
```

## Run

Start the API first, from the project root (the folder with `api/` and `app/`):

```bash
python -m api.seed_demo            # once: demo household with 60 days of data
flask --app api.app run            # http://127.0.0.1:5000
```

### Web (Chrome)

```bash
cd app
flutter pub get
flutter run -d chrome
```

The default API address `http://127.0.0.1:5000` works as is. In Settings, select "Demo household (London MAC000108)".

### Android emulator

The emulator reaches your computer at `10.0.2.2`.

```bash
flutter emulators                          # list emulators (create one in Android Studio > Device Manager if empty)
flutter emulators --launch <emulator_id>
cd app
flutter run                                # picks the running emulator; or: flutter run -d emulator-5554
```

In the app: Settings > API base URL = `http://10.0.2.2:5000` > Save and test.

### Real Android phone

1. Put the phone and the computer on the same Wi-Fi.
2. Start the API so other devices can reach it (allow Python through Windows Firewall when asked):
   ```bash
   flask --app api.app run --host 0.0.0.0
   ```
3. Find the computer's Wi-Fi IP with `ipconfig` (IPv4 Address, for example `192.168.1.20`).
4. Turn on Developer options and USB debugging on the phone, connect it by USB, then:
   ```bash
   flutter devices                         # the phone should be listed
   cd app
   flutter run -d <device_id>
   ```
   Or build an APK and install it: `flutter build apk --release` (file: `build/app/outputs/flutter-apk/app-release.apk`).
5. In the app: Settings > API base URL = `http://192.168.1.20:5000` (your IP) > Save and test.

The Android manifest allows plain `http://` (`usesCleartextTraffic`) because the Flask development server does not use HTTPS.

## Tests

```bash
cd app
flutter analyze
flutter test
```

To also check the live API (it only reads data; the one POST sends a negative reading that the API must reject):

```bash
# PowerShell
$env:WATTWISE_API_URL = "http://127.0.0.1:5000"; flutter test test/live_api_test.dart
# bash
WATTWISE_API_URL=http://127.0.0.1:5000 flutter test test/live_api_test.dart
```

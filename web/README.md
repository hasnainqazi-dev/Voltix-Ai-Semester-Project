# Voltix web app

A TypeScript web app (React + Vite) over the Voltix API. Bills, forecasts, slabs and model results all come from the API and `course_project/core/`; the web app only adds display arithmetic (running totals, weekday averages, an appliance preview before saving).

| Page | What it shows | API endpoints |
|---|---|---|
| This month | Projected bill, the slab staircase (rate steps with "now", "month end" and "plan" needles), what to keep to per day to stay in a slab, the month's running total against slab limits with the day a limit is crossed, a what-if planner, a calendar of recorded and forecast days, top tips | `bill`, `slab-warning`, `readings?month=`, `forecast/next-days`, `bill/estimate`, `tariff`, `insights` |
| Readings | Calendar per month: select a day to add, change or delete its reading (with undo); missing days flagged; paste or drop many days, checked line by line as you type | `readings`, `readings?month=`, `DELETE readings/<date>` |
| Usage & bills | Monthly columns coloured by slab, average by weekday, last 90 days, and a slab-by-slab statement for any month | `analysis`, `readings`, `bill?month=`, `tariff` |
| Appliances | Common appliances to start from, a live monthly estimate, where the units go, how much of a typical month the list explains, delete with undo | `appliances`, `appliances/breakdown`, `DELETE appliances/<id>`, `analysis` |
| Insights | Saving tips, the K-Means usage group on a scale with your own daily average, a live preview of a pasted 48-slot profile, unusual days as expected-vs-used bars | `insights`, `analysis`, `profile` |

Anywhere in the app: press **N** (or the "Log reading" button) to log a day, and **1–5** to switch pages. The theme follows the system, or can be set to light or dark at the bottom of the sidebar. On phones the sidebar becomes a top bar, a tab bar and a log button.

## Design

"Meter and ledger": warm paper and ink, like a printed utility bill.

- **One colour for the forecast.** Anything forecast (lines, hatched days and columns) is amber; recorded data is ink.
- **One heat scale for slab cost.** Slabs run from sand (cheapest) to vermilion (dearest) on an 8-step scale, used by the staircase, slab chips, slab limit lines, monthly columns and the statement.
- **Type.** Bricolage Grotesque for headings and big figures, IBM Plex Sans for text, IBM Plex Mono for labels and numbers. The fonts are bundled (`@fontsource`), so the app needs no internet.
- **Every chart** has a hover readout and a "View as table" fallback, and nothing depends on colour alone. Motion is turned off with "reduce motion".

## Run

Start the API first, from the project root: `flask --app api.app run` (and `python -m api.seed_demo` once for the demo household). Then:

```bash
cd web
npm install
npm run dev          # http://localhost:5173
```

In development and preview, requests to `/api` are forwarded to `http://127.0.0.1:5000` (see `vite.config.ts`), so no extra setup is needed. To call an API on another address, build with `VITE_API_URL`, for example `VITE_API_URL=http://192.168.1.20:5000 npm run build`.

## Check and build

```bash
npm run typecheck    # strict TypeScript
npm test             # unit tests (vitest): formatting, dates, calendars, slabs, running totals, reading parser, API client
npm run build        # type check + production build into dist/
npm run preview      # serve dist/ on http://localhost:4173
```

## Structure

```
src/
  api.ts                  typed API client (one function per endpoint) and response types
  lib.ts                  formatting, dates, calendars, slab lookup, running totals, reading parser (pure, tested)
  hooks.ts                useAsync, useDebounced, useTheme, useShortcut
  components/ui.tsx       panels, ledger figures, meter odometer, slab chips, notices, dialog, toasts
  components/charts.tsx   slab staircase, month runway, column and line charts (SVG), table view
  components/calendar.tsx month calendar of recorded, forecast and missing days
  components/icons.tsx    line icons and the Voltix mark
  pages/                  one file per page
  styles.css              all styles; light and dark themes from the same tokens
```

No UI or chart library is used: the production JavaScript is about 90 KB gzipped, plus the bundled fonts.

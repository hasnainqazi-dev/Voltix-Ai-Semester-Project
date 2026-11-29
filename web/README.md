# Voltix web app

A TypeScript web app (React + Vite) over the Voltix API. It only displays results and sends readings; every calculation happens in the API and `course_project/core/`.

| Page | What it shows | API endpoints |
|---|---|---|
| Overview | Estimated month-end bill, units and bill so far, projected slab with the classifier's second opinion, next 7 days, top tips | `bill`, `slab-warning`, `forecast/next-days`, `insights` |
| Readings | Add one day or paste many (`date, kWh` per line); latest 14 readings | `readings`, `analysis` |
| Usage & bill | Monthly and daily charts, averages, slab-by-slab bill for any month | `analysis`, `bill?month=` |
| Appliances | Add appliances; monthly units, share and cost of each | `appliances`, `appliances/breakdown` |
| Insights | Saving tips, unusual days, usage group (K-Means) and profile upload | `insights`, `profile` |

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
npm test             # unit tests (vitest): formatting, dates, reading parser, chart ticks, API client
npm run build        # type check + production build into dist/
npm run preview      # serve dist/ on http://localhost:4173
```

## Structure

```
src/
  api.ts               typed API client (one function per endpoint) and response types
  lib.ts               formatting, dates, reading parser, chart ticks (pure, tested)
  hooks.ts             useAsync: loading, error and reload state for one request
  components/ui.tsx    cards, stats, notices, form fields
  components/charts.tsx column and line charts (SVG) with tooltips and a table view
  pages/               one file per page
  styles.css           all styles; light and dark mode from the same tokens
```

No UI or chart library is used: the production bundle is about 80 KB gzipped.

// Pure helpers: formatting, date maths, reading parsing and chart scales (unit-tested in lib.test.ts).

import type { Reading, TariffSlab } from "./api";

// ---------------------------------------------------------------- formatting

const numberFormats = new Map<number, Intl.NumberFormat>();

export function formatNumber(value: number, digits = 1): string {
  let format = numberFormats.get(digits);
  if (!format) {
    format = new Intl.NumberFormat("en-US",{ maximumFractionDigits: digits, minimumFractionDigits: 0 });
    numberFormats.set(digits, format);
  }
  return format.format(value);
}

export const formatKwh = (value: number, digits = 1) => `${formatNumber(value, digits)} kWh`;
export const formatRupees = (value: number) => `Rs ${formatNumber(Math.round(value), 0)}`;
/** "+Rs 76" / "−Rs 76" (true minus sign), for differences. */
export const formatRupeeChange = (value: number) =>
  `${Math.round(value) < 0 ? "−" : "+"}Rs ${formatNumber(Math.abs(Math.round(value)), 0)}`;

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const MONTHS_LONG = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
  "October", "November", "December"];
export const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/** "2013-11" -> "Nov 2013" */
export function formatMonth(month: string): string {
  const [year, number] = month.split("-");
  return `${MONTHS[Number(number) - 1] ?? "?"} ${year}`;
}

/** "2013-11" -> "November 2013" */
export function formatMonthLong(month: string): string {
  const [year, number] = month.split("-");
  return `${MONTHS_LONG[Number(number) - 1] ?? "?"} ${year}`;
}

/** "2013-11-05" -> "5 Nov 2013" (or "Tue 5 Nov" with { weekday: true, year: false }). */
export function formatDate(iso: string, options: { weekday?: boolean; year?: boolean } = {}): string {
  const { weekday = false, year = true } = options;
  const date = parseIsoDate(iso);
  const parts = [`${date.getUTCDate()} ${MONTHS[date.getUTCMonth()]}`];
  if (weekday) parts.unshift(WEEKDAYS[date.getUTCDay()] ?? "");
  if (year) parts.push(String(date.getUTCFullYear()));
  return parts.join(" ");
}

// ---------------------------------------------------------------- dates (UTC, so time zones never shift a day)

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

export function parseIsoDate(iso: string): Date {
  return new Date(`${iso}T00:00:00Z`);
}

export function isValidIsoDate(iso: string): boolean {
  if (!ISO_DATE.test(iso)) return false;
  const date = parseIsoDate(iso);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === iso;
}

export function addDays(iso: string, days: number): string {
  const date = parseIsoDate(iso);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

/** Today's date in the user's own time zone, as YYYY-MM-DD. */
export function todayIso(now = new Date()): string {
  const local = new Date(now.getTime() - now.getTimezoneOffset() * 60_000);
  return local.toISOString().slice(0, 10);
}

/** The day after the last reading, but never in the future. */
export function nextReadingDate(lastDate: string | null, today = todayIso()): string {
  if (!lastDate) return today;
  const next = addDays(lastDate, 1);
  return next > today ? today : next;
}

// ---------------------------------------------------------------- reading input

export interface ParsedReadings {
  readings: Reading[];
  errors: string[];
}

/**
 * Parse pasted readings, one per line: "2024-11-01, 9.5" (comma, tab, semicolon or spaces).
 * Blank lines and a header line are skipped. The API does the final validation.
 */
export function parseReadings(text: string): ParsedReadings {
  const readings: Reading[] = [];
  const errors: string[] = [];
  const seen = new Set<string>();

  text.split(/\r?\n/).forEach((raw, index) => {
    const line = raw.trim();
    if (!line || (index === 0 && /date/i.test(line))) return;
    const [date = "", kwhText = "", ...extra] = line.split(/[,;\t ]+/);
    const kwh = Number(kwhText);
    const where = `Line ${index + 1}`;

    if (extra.length) errors.push(`${where}: expected "date, kWh", got "${line}".`);
    else if (!isValidIsoDate(date)) errors.push(`${where}: "${date}" is not a date like 2024-11-01.`);
    else if (kwhText === "" || !Number.isFinite(kwh)) errors.push(`${where}: "${kwhText}" is not a number.`);
    else if (kwh < 0) errors.push(`${where}: kWh cannot be negative.`);
    else if (seen.has(date)) errors.push(`${where}: ${date} appears twice.`);
    else {
      seen.add(date);
      readings.push({ date, kwh });
    }
  });

  return { readings, errors };
}

// ---------------------------------------------------------------- chart scales

/** Round, evenly spaced axis ticks from 0 to at least `max` (about `count` steps). */
export function niceTicks(max: number, count = 4): number[] {
  if (!(max > 0)) return [0, 1];
  const rough = max / count;
  const power = 10 ** Math.floor(Math.log10(rough));
  const step = ([1, 2, 2.5, 5, 10].find((m) => m * power >= rough) ?? 10) * power;
  const top = Math.ceil(max / step) * step;
  const ticks: number[] = [];
  for (let tick = 0; tick <= top + step / 2; tick += step) ticks.push(Number(tick.toPrecision(12)));
  return ticks;
}

// ---------------------------------------------------------------- months and calendars

export const monthOf = (iso: string) => iso.slice(0, 7);

export function daysInMonth(month: string): number {
  const [year, number] = month.split("-").map(Number);
  return new Date(Date.UTC(year!, number!, 0)).getUTCDate();
}

/** "2013-11" + 2 -> "2014-01" */
export function addMonths(month: string, count: number): string {
  const [year, number] = month.split("-").map(Number);
  const date = new Date(Date.UTC(year!, number! - 1 + count, 1));
  return date.toISOString().slice(0, 7);
}

/** Every month from `first` to `last`, inclusive ("YYYY-MM"). */
export function monthRange(first: string, last: string): string[] {
  const months: string[] = [];
  for (let month = first; month <= last && months.length < 600; month = addMonths(month, 1)) months.push(month);
  return months;
}

/** The days of a month laid out in weeks that start on Monday; null pads the first and last week. */
export function calendarWeeks(month: string): (string | null)[][] {
  const first = parseIsoDate(`${month}-01`);
  const lead = (first.getUTCDay() + 6) % 7;
  const cells: (string | null)[] = Array.from({ length: lead }, () => null);
  for (let day = 1; day <= daysInMonth(month); day += 1) cells.push(`${month}-${String(day).padStart(2, "0")}`);
  while (cells.length % 7) cells.push(null);
  const weeks: (string | null)[][] = [];
  for (let i = 0; i < cells.length; i += 7) weeks.push(cells.slice(i, i + 7));
  return weeks;
}

/** Days of `month` between the household's first and last reading (inclusive) that have no reading. */
export function missingDays(month: string, readings: Reading[], firstDate: string | null, lastDate: string | null): string[] {
  if (!firstDate || !lastDate) return [];
  const have = new Set(readings.map((r) => r.date));
  const missing: string[] = [];
  for (let day = 1; day <= daysInMonth(month); day += 1) {
    const date = `${month}-${String(day).padStart(2, "0")}`;
    if (date >= firstDate && date <= lastDate && !have.has(date)) missing.push(date);
  }
  return missing;
}

// ---------------------------------------------------------------- slabs

/** The slab number that a monthly total of `units` falls in (same rule as core: a slab includes its end). */
export function slabOf(units: number, slabs: TariffSlab[]): number {
  for (const slab of slabs) if (slab.end === null || units <= slab.end) return slab.slab;
  return slabs.length;
}

/** Map slab `slab` of `count` slabs onto the 8-step heat scale used for colour (1 = cheapest, 8 = dearest). */
export function heatLevel(slab: number, count: number): number {
  if (count <= 1) return 1;
  return Math.min(8, Math.max(1, 1 + Math.round(((slab - 1) / (count - 1)) * 7)));
}

// ---------------------------------------------------------------- month runway

export interface RunwayPoint {
  date: string;
  daily: number;
  total: number;
  forecast: boolean;
}

/** Running total of the month: recorded days first, then the forecast days after them. */
export function runway(actual: Reading[], forecast: Reading[]): RunwayPoint[] {
  let total = 0;
  const points: RunwayPoint[] = [];
  for (const r of [...actual].sort((a, b) => a.date.localeCompare(b.date))) {
    total += r.kwh;
    points.push({ date: r.date, daily: r.kwh, total, forecast: false });
  }
  const lastActual = points[points.length - 1]?.date ?? "";
  for (const r of forecast) {
    if (r.date <= lastActual) continue;
    total += r.kwh;
    points.push({ date: r.date, daily: r.kwh, total, forecast: true });
  }
  return points;
}

/** The first point whose running total goes above `limit`, if any. */
export function firstCrossing(points: RunwayPoint[], limit: number): RunwayPoint | undefined {
  return points.find((p) => p.total > limit);
}

// ---------------------------------------------------------------- patterns

/** Average kWh for each weekday, Monday first. */
export function weekdayAverages(readings: Reading[]): { weekday: string; average: number; days: number }[] {
  const sums = Array.from({ length: 7 }, () => ({ total: 0, days: 0 }));
  for (const r of readings) {
    const index = (parseIsoDate(r.date).getUTCDay() + 6) % 7;
    sums[index]!.total += r.kwh;
    sums[index]!.days += 1;
  }
  const names = [...WEEKDAYS.slice(1), WEEKDAYS[0]!];
  return sums.map((s, i) => ({ weekday: names[i]!, average: s.days ? s.total / s.days : 0, days: s.days }));
}

/** Preview of an appliance's monthly units (watts × hours × 30 days); the API gives the saved value. */
export function applianceUnits(watts: number, hoursPerDay: number, days = 30): number {
  return (watts * hoursPerDay * days) / 1000;
}

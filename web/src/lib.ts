// Pure helpers: formatting, date maths, reading parsing and chart scales (unit-tested in lib.test.ts).

import type { Reading } from "./api";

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

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/** "2013-11" -> "Nov 2013" */
export function formatMonth(month: string): string {
  const [year, number] = month.split("-");
  return `${MONTHS[Number(number) - 1] ?? "?"} ${year}`;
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

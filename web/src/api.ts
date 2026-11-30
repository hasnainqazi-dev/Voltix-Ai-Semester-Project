// Typed client for the Voltix Flask API (see api/README.md for every endpoint).

const BASE_URL = (import.meta.env.VITE_API_URL as string | undefined)?.replace(/\/$/, "") || "/api";

export class ApiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
    this.name = "ApiError";
  }
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  let response: Response;
  try {
    response = await fetch(BASE_URL + path, {
      ...init,
      headers: init?.body ? { "Content-Type": "application/json" } : undefined,
    });
  } catch {
    throw new ApiError("Cannot reach the Voltix API. Start it with: flask --app api.app run", 0);
  }
  const body = (await response.json().catch(() => null)) as (T & { error?: string }) | null;
  if (!response.ok) {
    throw new ApiError(body?.error ?? `Request failed (${response.status}).`, response.status);
  }
  return body as T;
}

const get = <T>(path: string) => request<T>(path);
const send = <T>(method: "POST" | "PUT", path: string, data: unknown) =>
  request<T>(path, { method, body: JSON.stringify(data) });
const remove = <T>(path: string) => request<T>(path, { method: "DELETE" });

// ---------------------------------------------------------------- types

export interface Health {
  status: string;
  database: string;
  models_loaded: boolean;
  slab_model: string;
  tariff_slabs: number;
}

export interface TariffSlab {
  slab: number;
  start: number;
  /** null for the last, open slab */
  end: number | null;
  rate: number;
}

export interface Tariff {
  slabs: TariffSlab[];
  fixed_charge: number;
  tax_percent: number;
}

export interface BillEstimate {
  units: number;
  slab: number;
  slabs: BillSlab[];
  energy_charge: number;
  fixed_charge: number;
  tax: number;
  total: number;
  slab_rate: number;
  slab_limit: number | null;
  units_to_next_slab: number | null;
  at_slab_limit: boolean;
  next_slab: number | null;
  next_slab_rate: number | null;
}

export interface Household {
  id: number;
  name: string;
  reading_count: number;
  first_date: string | null;
  last_date: string | null;
}

export interface Reading {
  date: string;
  kwh: number;
}

export interface SaveReadingsResult {
  saved: number;
  first_date: string;
  last_date: string;
  total_readings: number;
}

export interface BillSlab {
  slab: number;
  units: number;
  rate: number;
  amount: number;
}

export interface BillResult {
  month: string;
  days_recorded: number;
  days_in_month: number;
  last_reading: string;
  missing_dates: string[];
  note: string | null;
  units_so_far: number;
  bill: {
    units: number;
    slab: number;
    slabs: BillSlab[];
    energy_charge: number;
    fixed_charge: number;
    tax: number;
    total: number;
  };
}

export type ForecastMethod = "linear_regression" | "simple_projection" | "simple_average";

export interface NextDaysForecast {
  cutoff_date: string;
  days: number;
  method: ForecastMethod;
  note: string | null;
  total_kwh: number;
  daily_forecasts: Reading[];
}

export interface SlabWarning {
  cutoff_date: string;
  days_remaining: number;
  units_so_far: number;
  projected_total: number;
  method: ForecastMethod;
  forecast_note: string | null;
  slab: number;
  slab_rate: number;
  units_to_next_slab: number | null;
  at_slab_limit: boolean;
  next_slab: number | null;
  next_slab_rate: number | null;
  projected_bill: number;
  second_opinion: { slab: number; model: string; agrees: boolean; note: string | null };
}

export interface MonthUsage {
  month: string;
  units: number;
  days_recorded: number;
  days_in_month: number;
  complete: boolean;
}

export interface Analysis {
  months: MonthUsage[];
  based_on: string;
  average_monthly_units: number;
  average_daily_kwh: number;
  highest_month: { month: string; units: number };
  lowest_month: { month: string; units: number };
  chart: { daily: { dates: string[]; kwh: number[] } };
}

export interface Appliance {
  id: number;
  name: string;
  watts: number;
  hours_per_day: number;
}

export interface ApplianceShare {
  name: string;
  watts: number;
  hours_per_day: number;
  monthly_units: number;
  share_percent: number;
  cost: number;
}

export interface Breakdown {
  days: number;
  appliances: ApplianceShare[];
  total_units: number;
  slab: number | null;
  total_bill: number;
  note: string;
}

export interface Cluster {
  cluster: number | null;
  cluster_name: string | null;
  reason: string | null;
}

export interface UnusualDay {
  date: string;
  actual_kwh: number;
  predicted_kwh: number;
  difference_kwh: number;
  threshold_kwh: number;
}

export interface Insights {
  cluster: Cluster;
  unusual_days: { checked_days: number; skipped_days: number; threshold_kwh: number; alerts: UnusualDay[] };
  tips: { id: string; message: string }[];
  notes: string[];
}

// ---------------------------------------------------------------- endpoints

const home = (id: number) => `/households/${id}`;

export const api = {
  health: () => get<Health>("/health"),
  tariff: () => get<Tariff>("/tariff"),
  estimate: (units: number) => get<BillEstimate>(`/bill/estimate?units=${units}`),
  households: () => get<{ households: Household[] }>("/households").then((r) => r.households),
  createHousehold: (name: string) => send<{ id: number; name: string }>("POST", "/households", { name }),
  addReadings: (id: number, readings: Reading[]) => send<SaveReadingsResult>("POST", `${home(id)}/readings`, readings),
  readings: (id: number, month?: string) =>
    get<{ readings: Reading[] }>(`${home(id)}/readings${month ? `?month=${month}` : ""}`).then((r) => r.readings),
  deleteReading: (id: number, date: string) =>
    remove<{ deleted: string; total_readings: number }>(`${home(id)}/readings/${date}`),
  setProfile: (id: number, profile: number[]) => send<Cluster>("PUT", `${home(id)}/profile`, { profile }),
  bill: (id: number, month?: string) => get<BillResult>(`${home(id)}/bill${month ? `?month=${month}` : ""}`),
  nextDays: (id: number, days = 7) => get<NextDaysForecast>(`${home(id)}/forecast/next-days?days=${days}`),
  slabWarning: (id: number) => get<SlabWarning>(`${home(id)}/slab-warning`),
  appliances: (id: number) => get<{ appliances: Appliance[] }>(`${home(id)}/appliances`).then((r) => r.appliances),
  addAppliance: (id: number, appliance: Omit<Appliance, "id">) =>
    send<Appliance & { monthly_units: number }>("POST", `${home(id)}/appliances`, appliance),
  deleteAppliance: (id: number, applianceId: number) =>
    remove<{ deleted: number }>(`${home(id)}/appliances/${applianceId}`),
  breakdown: (id: number) => get<Breakdown>(`${home(id)}/appliances/breakdown`),
  analysis: (id: number) => get<Analysis>(`${home(id)}/analysis`),
  insights: (id: number) => get<Insights>(`${home(id)}/insights`),
};

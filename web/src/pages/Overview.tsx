import { useState } from "react";
import { api, type BillResult, type NextDaysForecast, type SlabWarning, type Tariff } from "../api";
import { MonthCalendar } from "../components/calendar";
import { RunwayChart, SlabLadder, TableView } from "../components/charts";
import { Icon } from "../components/icons";
import { EmptyState, ErrorMessage, Ledger, Loading, Notice, Odometer, PageHeader, Panel, SlabChip, Stat } from "../components/ui";
import { useAsync, useDebounced } from "../hooks";
import {
  formatDate,
  formatKwh,
  formatMonthLong,
  formatNumber,
  formatRupeeChange,
  formatRupees,
  missingDays,
  monthOf,
  runway,
} from "../lib";
import type { PageProps } from "./types";

export const METHOD_LABEL = {
  linear_regression: "Linear Regression forecast",
  simple_projection: "Simple projection (under 7 days of history)",
  simple_average: "Simple average (under 7 days of history)",
} as const;

export function Overview({ household, tariff, version, navigate, openLog }: PageProps) {
  const id = household.id;
  const hasReadings = household.reading_count > 0;
  const month = household.last_date ? monthOf(household.last_date) : "";

  const bill = useAsync(() => (hasReadings ? api.bill(id) : Promise.resolve(null)), [id, version, hasReadings]);
  const slab = useAsync(() => (hasReadings ? api.slabWarning(id) : Promise.resolve(null)), [id, version, hasReadings]);
  const readings = useAsync(() => (hasReadings ? api.readings(id, month) : Promise.resolve([])), [id, version, month]);
  const daysLeft = slab.data?.days_remaining;
  const ahead = useAsync<NextDaysForecast | null>(
    () => (daysLeft ? api.nextDays(id, daysLeft) : Promise.resolve(null)),
    [id, version, daysLeft ?? -1],
  );
  const insights = useAsync(() => (hasReadings ? api.insights(id) : Promise.resolve(null)), [id, version, hasReadings]);
  const [planDaily, setPlanDaily] = useState<number | null>(null);

  if (!hasReadings) {
    return (
      <>
        <PageHeader eyebrow={household.name} title="This month" />
        <EmptyState
          title="No readings yet"
          action={<button type="button" className="button primary" onClick={openLog}><Icon name="plus" size={16} /> Log your first reading</button>}
        >
          Add the units your meter adds each day. With a few days logged, Voltix forecasts the month-end bill and
          the slab it lands in.
        </EmptyState>
      </>
    );
  }

  const s = slab.data;
  const b = bill.data;
  const forecastDays = ahead.data?.daily_forecasts ?? [];
  const plannedTotal = s && planDaily !== null ? s.units_so_far + planDaily * s.days_remaining : undefined;

  return (
    <>
      <PageHeader
        eyebrow={household.name}
        title={month ? formatMonthLong(month) : "This month"}
        subtitle={b ? <>Day {b.days_recorded} of {b.days_in_month} recorded · last reading {formatDate(b.last_reading, { weekday: true, year: false })}</> : " "}
        action={<button type="button" className="button" onClick={() => navigate("readings")}><Icon name="calendar" size={16} /> All readings</button>}
      />

      <section className="hero" aria-label="Month-end estimate">
        {slab.error ? <ErrorMessage error={slab.error} onRetry={slab.reload} /> : !s || !b || !tariff ? <Loading lines={4} block /> : (
          <>
            <MonthSummary slab={s} bill={b} tariff={tariff} />
            <div className="hero-figure">
              <div className="hero-figure-head">
                <span className="label">Where the month lands</span>
                <SlabChip slab={s.slab} count={tariff.slabs.length}>
                  Slab {s.slab} · Rs {formatNumber(s.slab_rate, 2)}/unit
                </SlabChip>
              </div>
              <SlabLadder slabs={tariff.slabs} used={s.units_so_far} projected={s.projected_total} plan={plannedTotal} height={236} />
              <p className="model-check">
                <Icon name="info" size={14} />
                <span>
                  Second opinion from the {s.second_opinion.model} classifier: slab {s.second_opinion.slab}
                  {s.second_opinion.agrees ? ", which agrees." : ". It disagrees; the forecast is shown first because it was more accurate in testing."}
                  {s.second_opinion.note && <> {s.second_opinion.note}</>}
                </span>
              </p>
            </div>
          </>
        )}
      </section>

      <div className="grid overview">
        <Panel label="Running total" title="The month so far, and where it's heading" className="span-7">
          {readings.error ? <ErrorMessage error={readings.error} onRetry={readings.reload} /> :
            !readings.data || !tariff || (daysLeft && !ahead.data && !ahead.error) ? <Loading lines={5} block /> : (
              <>
                <RunwayChart month={month} points={runway(readings.data, forecastDays)} slabs={tariff.slabs} />
                <ul className="key">
                  <li><span className="key-line" aria-hidden="true" />Recorded</li>
                  <li><span className="key-line forecast" aria-hidden="true" />Forecast{ahead.data ? `, ${METHOD_LABEL[ahead.data.method].split(" (")[0]}` : ""}</li>
                  <li><span className="key-line limit" aria-hidden="true" />Slab limit</li>
                </ul>
                {ahead.data?.note && <Notice className="spaced">{ahead.data.note}</Notice>}
                <TableView
                  caption="Running total this month"
                  columns={["Date", "kWh", "Running total", "Source"]}
                  rows={runway(readings.data, forecastDays).map((p) => [
                    formatDate(p.date, { weekday: true, year: false }), formatNumber(p.daily, 2), formatNumber(p.total, 1),
                    p.forecast ? "Forecast" : "Recorded",
                  ])}
                />
              </>
            )}
        </Panel>

        <Panel label="What if" title="Plan the rest of the month" className="span-5 planner-panel">
          {!s || !b || !tariff ? <Loading lines={4} /> : s.days_remaining === 0 ? (
            <p className="muted">The month is fully recorded, so there is nothing left to plan. The bill above is final for these readings.</p>
          ) : (
            <Planner slab={s} bill={b} tariff={tariff} daily={planDaily} onChange={setPlanDaily} />
          )}
        </Panel>

        <Panel label="Calendar" title={formatMonthLong(month)} className="span-5"
          action={<button type="button" className="text-button" onClick={() => navigate("readings")}>Edit days <Icon name="right" size={14} /></button>}>
          {!readings.data ? <Loading lines={4} /> : (
            <MonthCalendar compact month={month} readings={readings.data} forecast={forecastDays}
              missing={missingDays(month, readings.data, household.first_date, household.last_date)} />
          )}
        </Panel>

        <Panel label="Advice" title="Ways to save" className="span-7 fit"
          action={<button type="button" className="text-button" onClick={() => navigate("insights")}>All insights <Icon name="right" size={14} /></button>}>
          {insights.error ? <ErrorMessage error={insights.error} onRetry={insights.reload} /> : !insights.data ? <Loading /> :
            insights.data.tips.length === 0 ? <p className="muted">No tips right now: your usage looks on track.</p> : (
              <ol className="tips">
                {insights.data.tips.slice(0, 3).map((tip) => <li key={tip.id}>{tip.message}</li>)}
              </ol>
            )}
        </Panel>
      </div>
    </>
  );
}

/** The headline: projected bill, what is happening with the slab, and the figures so far. */
function MonthSummary({ slab, bill, tariff }: { slab: SlabWarning; bill: BillResult; tariff: Tariff }) {
  const currentSlab = bill.bill.slab;
  const currentLimit = tariff.slabs[currentSlab - 1]?.end ?? null;
  const movesUp = slab.slab > currentSlab;
  const allowance = movesUp && currentLimit !== null && slab.days_remaining > 0
    ? (currentLimit - slab.units_so_far) / slab.days_remaining
    : null;
  const stay = useAsync(
    () => (movesUp && currentLimit !== null ? api.estimate(currentLimit) : Promise.resolve(null)),
    [movesUp, currentLimit],
  );
  const headroom = slab.units_to_next_slab;
  const tight = headroom !== null && !movesUp && (slab.at_slab_limit || headroom < (slab.projected_total + headroom) * 0.1);

  return (
    <div className="hero-copy">
      <span className="label">Projected bill</span>
      <p className="hero-amount"><span className="currency">Rs</span>{formatNumber(Math.round(slab.projected_bill), 0)}</p>
      <p className="hero-sub">
        for about <strong>{formatKwh(slab.projected_total, 0)}</strong> by month end · {METHOD_LABEL[slab.method]}
      </p>

      {movesUp ? (
        <Notice tone="warning" title={`Heading from slab ${currentSlab} into slab ${slab.slab}`}>
          {allowance !== null && allowance > 0 ? (
            <>Keep to <strong>{formatKwh(allowance, 1)} a day</strong> for the last {slab.days_remaining} days to stay in slab {currentSlab}
              {stay.data && <>, a bill of about {formatRupees(stay.data.total)} ({formatRupeeChange(stay.data.total - slab.projected_bill)})</>}.</>
          ) : <>Slab {currentSlab}'s limit is already used up this month.</>}
        </Notice>
      ) : slab.next_slab === null ? (
        <Notice tone="warning" title="Top slab">At this rate the month ends in the last, most expensive slab.</Notice>
      ) : tight ? (
        <Notice tone="warning" title={`Close to slab ${slab.next_slab}`}>
          Only {formatNumber(headroom!, 0)} units of room before Rs {formatNumber(slab.next_slab_rate ?? 0, 2)} per unit.
        </Notice>
      ) : (
        <Notice tone="good" title="On track">
          {formatNumber(headroom ?? 0, 0)} units of room before slab {slab.next_slab}.
        </Notice>
      )}
      {(slab.forecast_note || bill.note) && <Notice className="spaced">{slab.forecast_note ?? bill.note}</Notice>}

      <Ledger className="hero-ledger">
        <Stat label="Meter so far" value={<Odometer value={bill.units_so_far} whole={3} />} detail={`${bill.days_recorded} of ${bill.days_in_month} days`} />
        <Stat label="Bill so far" value={formatRupees(bill.bill.total)} detail={<SlabChip slab={currentSlab} count={tariff.slabs.length} />} />
        <Stat label="Days left" value={slab.days_remaining} detail={`after ${formatDate(slab.cutoff_date, { year: false })}`} />
      </Ledger>
    </div>
  );
}

/** Drag a daily figure for the remaining days; the API prices the resulting month. */
function Planner({ slab, bill, tariff, daily, onChange }: {
  slab: SlabWarning;
  bill: BillResult;
  tariff: Tariff;
  daily: number | null;
  onChange: (value: number | null) => void;
}) {
  // The forecast's own daily rate for the remaining days, so "Forecast" reproduces the projected bill exactly.
  const forecastDaily = (slab.projected_total - slab.units_so_far) / slab.days_remaining;
  const value = daily ?? forecastDaily;
  const currentSlab = bill.bill.slab;
  const currentLimit = tariff.slabs[currentSlab - 1]?.end ?? null;
  const stayDaily = currentLimit !== null ? Math.floor(((currentLimit - slab.units_so_far) / slab.days_remaining) * 10) / 10 : null;
  const max = Math.max(1, Math.ceil(Math.max(forecastDaily * 2, (stayDaily ?? 0) * 1.5)));
  const total = daily === null ? slab.projected_total : slab.units_so_far + daily * slab.days_remaining;
  const settledTotal = useDebounced(daily === null ? total : Math.round(total * 10) / 10, 180);
  const estimate = useAsync(() => api.estimate(settledTotal), [settledTotal], true);
  const change = forecastDaily ? (value - forecastDaily) / forecastDaily : 0;
  const difference = estimate.data ? estimate.data.total - slab.projected_bill : null;

  const presets: { label: string; value: number | null; title: string }[] = [
    { label: "Forecast", value: null, title: "Reset to the forecast" },
    { label: "−10%", value: Math.round(forecastDaily * 0.9 * 10) / 10, title: "Use 10% less than forecast" },
    { label: "−25%", value: Math.round(forecastDaily * 0.75 * 10) / 10, title: "Use 25% less than forecast" },
  ];
  if (stayDaily !== null && stayDaily > 0 && slab.slab > currentSlab) {
    presets.push({ label: `Stay in slab ${currentSlab}`, value: stayDaily, title: `At most ${stayDaily} kWh a day` });
  }

  return (
    <div className="planner">
      <label className="planner-control">
        <span className="field-label">Daily use for the last {slab.days_remaining} days</span>
        <span className="planner-readout">
          <strong>{formatNumber(value, 1)}</strong> kWh/day
          {Math.abs(change) >= 0.005 && <span className={`delta ${change < 0 ? "down" : "up"}`}>{change < 0 ? "−" : "+"}{formatNumber(Math.abs(change) * 100, 0)}% vs forecast</span>}
        </span>
        <input type="range" min={0} max={max} step={0.1} value={value}
          onChange={(e) => onChange(Number(e.target.value))}
          aria-valuetext={`${formatNumber(value, 1)} kWh a day`} />
        <span className="range-scale"><span>0</span><span>{max} kWh</span></span>
      </label>

      <div className="chips" role="group" aria-label="Quick plans">
        {presets.map((p) => (
          <button key={p.label} type="button" className="chip" title={p.title}
            aria-pressed={p.value === null ? daily === null : daily !== null && Math.abs(daily - p.value) < 0.05}
            onClick={() => onChange(p.value)}>
            {p.label}
          </button>
        ))}
      </div>

      <dl className="planner-result" aria-live="polite">
        <div>
          <dt className="label">Month total</dt>
          <dd>{formatKwh(total, 0)}</dd>
        </div>
        <div>
          <dt className="label">Bill</dt>
          <dd>{estimate.data ? formatRupees(estimate.data.total) : "…"}</dd>
        </div>
        <div>
          <dt className="label">Slab</dt>
          <dd>{estimate.data ? <SlabChip slab={estimate.data.slab} count={tariff.slabs.length} /> : "…"}</dd>
        </div>
      </dl>
      {difference !== null && Math.abs(difference) >= 1 && (
        <p className={`planner-verdict ${difference < 0 ? "good" : "bad"}`}>
          {difference < 0 ? <>Saves about <strong>{formatRupees(-difference)}</strong> against the forecast.</>
            : <>Costs about <strong>{formatRupees(difference)}</strong> more than the forecast.</>}
        </p>
      )}
      {estimate.error && <ErrorMessage error={estimate.error} onRetry={estimate.reload} />}
    </div>
  );
}

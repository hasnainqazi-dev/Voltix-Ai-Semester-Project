import { api, type BillResult, type SlabWarning } from "../api";
import { ColumnChart, TableView } from "../components/charts";
import { Card, EmptyState, ErrorMessage, Loading, Notice, PageHeader, Stat } from "../components/ui";
import { useAsync } from "../hooks";
import { formatDate, formatKwh, formatMonth, formatNumber, formatRupees } from "../lib";
import type { PageProps } from "./types";

const METHOD_LABEL = {
  linear_regression: "Linear Regression forecast",
  simple_projection: "Simple projection (fewer than 7 days of history)",
  simple_average: "Simple average (fewer than 7 days of history)",
} as const;

export function Overview({ household, version, navigate }: PageProps) {
  const id = household.id;
  const hasReadings = household.reading_count > 0;

  const bill = useAsync(() => (hasReadings ? api.bill(id) : Promise.resolve(null)), [id, version, hasReadings]);
  const slab = useAsync(() => (hasReadings ? api.slabWarning(id) : Promise.resolve(null)), [id, version, hasReadings]);
  const week = useAsync(() => (hasReadings ? api.nextDays(id, 7) : Promise.resolve(null)), [id, version, hasReadings]);
  const insights = useAsync(() => (hasReadings ? api.insights(id) : Promise.resolve(null)), [id, version, hasReadings]);

  if (!hasReadings) {
    return (
      <>
        <PageHeader title="Overview" subtitle={household.name} />
        <EmptyState
          title="No readings yet"
          action={<button type="button" className="button primary" onClick={() => navigate("readings")}>Add readings</button>}
        >
          Add your daily meter readings to see this month's bill, the month-end forecast and your slab.
        </EmptyState>
      </>
    );
  }

  return (
    <>
      <PageHeader
        title="Overview"
        subtitle={<>{household.name} · last reading {household.last_date ? formatDate(household.last_date) : "-"}</>}
      />

      <div className="grid overview">
        <Card className="hero-card">
          {slab.error ? <ErrorMessage error={slab.error} onRetry={slab.reload} /> :
            !slab.data || !bill.data ? <Loading /> : <MonthSummary slab={slab.data} bill={bill.data} />}
        </Card>

        <Card title="Slab">
          {slab.error ? <p className="muted">Needs a forecast first.</p> :
            !slab.data || !bill.data ? <Loading /> : <SlabStatus slab={slab.data} bill={bill.data} />}
        </Card>

        <Card title="Next 7 days">
          {week.error ? <ErrorMessage error={week.error} onRetry={week.reload} /> : !week.data ? <Loading /> : (
            <>
              <p className="card-lead">
                <strong>{formatKwh(week.data.total_kwh)}</strong> expected from {formatDate(week.data.daily_forecasts[0]?.date ?? week.data.cutoff_date, { year: false })}
                {" "}· {METHOD_LABEL[week.data.method]}
              </p>
              {week.data.note && <Notice>{week.data.note}</Notice>}
              <ColumnChart
                describe="Forecast kWh for each of the next 7 days"
                format={(v) => formatNumber(v, 1)}
                columns={week.data.daily_forecasts.map((d) => ({
                  key: d.date,
                  label: formatDate(d.date, { weekday: true, year: false }).split(" ")[0]!,
                  title: formatDate(d.date, { weekday: true }),
                  value: d.kwh,
                }))}
              />
              <TableView
                caption="Forecast for the next 7 days"
                columns={["Date", "Forecast"]}
                rows={week.data.daily_forecasts.map((d) => [formatDate(d.date, { weekday: true }), formatKwh(d.kwh, 2)])}
              />
            </>
          )}
        </Card>

        <Card title="Tips" action={<button type="button" className="link-button" onClick={() => navigate("insights")}>All insights</button>}>
          {insights.error ? <ErrorMessage error={insights.error} onRetry={insights.reload} /> : !insights.data ? <Loading /> :
            insights.data.tips.length === 0 ? <p className="muted">No tips right now: your usage looks on track.</p> : (
              <ul className="tips">
                {insights.data.tips.slice(0, 3).map((tip) => <li key={tip.id}>{tip.message}</li>)}
              </ul>
            )}
        </Card>
      </div>
    </>
  );
}

function MonthSummary({ slab, bill }: { slab: SlabWarning; bill: BillResult }) {
  return (
    <>
      <span className="eyebrow">Estimated bill for {formatMonth(bill.month)}</span>
      <p className="hero-value">{formatRupees(slab.projected_bill)}</p>
      <p className="muted">
        {formatKwh(slab.projected_total, 0)} by month end · {METHOD_LABEL[slab.method]}
      </p>
      {(slab.forecast_note || bill.note) && <Notice>{slab.forecast_note ?? bill.note}</Notice>}
      <div className="stats">
        <Stat label="Used so far" value={formatKwh(bill.units_so_far, 1)} detail={`${bill.days_recorded} of ${bill.days_in_month} days`} />
        <Stat label="Bill so far" value={formatRupees(bill.bill.total)} detail={`Slab ${bill.bill.slab}`} />
        <Stat label="Days left" value={slab.days_remaining} detail={`after ${formatDate(slab.cutoff_date, { year: false })}`} />
      </div>
    </>
  );
}

function SlabStatus({ slab, bill }: { slab: SlabWarning; bill: BillResult }) {
  const limit = slab.units_to_next_slab === null ? null : slab.projected_total + slab.units_to_next_slab;
  const scale = Math.max(limit ?? 0, slab.projected_total) || 1;
  const headroom = slab.units_to_next_slab ?? Infinity;
  const tight = limit !== null && (slab.at_slab_limit || headroom < limit * 0.1);
  const movesUp = slab.slab > bill.bill.slab;

  return (
    <>
      <p className="slab-line">
        <span className="slab-badge">Slab {slab.slab}</span>
        <span className="muted">Rs {formatNumber(slab.slab_rate, 2)} per unit at month end</span>
      </p>

      <div className="meter" role="img"
        aria-label={`Used ${formatNumber(slab.units_so_far)} units, projected ${formatNumber(slab.projected_total)}${limit ? `, slab limit ${formatNumber(limit, 0)}` : ""}`}>
        <span className="meter-projected" style={{ width: `${(slab.projected_total / scale) * 100}%` }} />
        <span className="meter-used" style={{ width: `${(slab.units_so_far / scale) * 100}%` }} />
      </div>
      <div className="meter-scale">
        <span>0</span>
        {limit !== null && <span>Limit {formatNumber(limit, 0)} units</span>}
      </div>
      <ul className="legend">
        <li><span className="swatch" aria-hidden="true" />Used {formatNumber(slab.units_so_far, 0)}</li>
        <li><span className="swatch primary-light" aria-hidden="true" />Projected {formatNumber(slab.projected_total, 0)}</li>
      </ul>

      {slab.next_slab === null ? (
        <Notice tone="warning" title="Highest slab">At this rate the month ends in the last, most expensive slab.</Notice>
      ) : movesUp ? (
        <Notice tone="warning" title={`Heading into slab ${slab.slab}`}>
          You are in slab {bill.bill.slab} now; at this rate the month ends in slab {slab.slab}.
        </Notice>
      ) : tight ? (
        <Notice tone="warning" title={`Close to slab ${slab.next_slab}`}>
          Only {formatNumber(headroom, 0)} units left before Rs {formatNumber(slab.next_slab_rate ?? 0, 2)} per unit.
        </Notice>
      ) : (
        <Notice tone="good" title="On track">
          {formatNumber(headroom, 0)} units of room before slab {slab.next_slab}.
        </Notice>
      )}

      <p className="second-opinion">
        Second opinion ({slab.second_opinion.model} classifier): slab {slab.second_opinion.slab}
        {slab.second_opinion.agrees ? ", which agrees." : ". It disagrees; the forecast's slab is shown first because the classifier was less accurate in testing."}
        {slab.second_opinion.note && <> {slab.second_opinion.note}</>}
      </p>
    </>
  );
}

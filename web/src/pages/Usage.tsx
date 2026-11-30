import { useState } from "react";
import { api, type BillResult, type Tariff } from "../api";
import { ColumnChart, LineChart, TableView } from "../components/charts";
import { Icon } from "../components/icons";
import { EmptyState, ErrorMessage, Ledger, Loading, Notice, PageHeader, Panel, SlabChip, Stat } from "../components/ui";
import { useAsync } from "../hooks";
import {
  formatDate,
  formatKwh,
  formatMonth,
  formatMonthLong,
  formatNumber,
  formatRupees,
  heatLevel,
  slabOf,
  weekdayAverages,
} from "../lib";
import type { PageProps } from "./types";

export function Usage({ household, tariff, version, openLog }: PageProps) {
  const hasReadings = household.reading_count > 0;
  const analysis = useAsync(() => (hasReadings ? api.analysis(household.id) : Promise.resolve(null)), [household.id, version, hasReadings]);
  const all = useAsync(() => (hasReadings ? api.readings(household.id) : Promise.resolve([])), [household.id, version, hasReadings]);
  const [chosenMonth, setChosenMonth] = useState<string | null>(null);

  const header = <PageHeader eyebrow={household.name} title="Usage & bills" subtitle={analysis.data ? `Averages use ${analysis.data.based_on}.` : undefined} />;

  if (!hasReadings) {
    return (
      <>
        {header}
        <EmptyState title="Nothing to chart yet" icon="bars"
          action={<button type="button" className="button primary" onClick={openLog}><Icon name="plus" size={16} /> Log a reading</button>}>
          Monthly totals, daily trends and a slab-by-slab bill appear here once you have readings.
        </EmptyState>
      </>
    );
  }
  if (analysis.error) return <>{header}<ErrorMessage error={analysis.error} onRetry={analysis.reload} /></>;
  if (!analysis.data) return <>{header}<Loading lines={6} block /></>;

  const data = analysis.data;
  const months = data.months;
  const month = chosenMonth && months.some((m) => m.month === chosenMonth) ? chosenMonth : months[months.length - 1]!.month;
  const daily = data.chart.daily.dates.map((x, i) => ({ x, y: data.chart.daily.kwh[i] ?? 0 }));
  const slabCount = tariff?.slabs.length ?? 1;
  const weekdays = weekdayAverages(all.data ?? []);
  const measured = weekdays.filter((w) => w.days > 0);
  const highDay = measured.reduce((a, b) => (b.average > a.average ? b : a), measured[0] ?? weekdays[0]!);
  const lowDay = measured.reduce((a, b) => (b.average < a.average ? b : a), measured[0] ?? weekdays[0]!);
  const slabsSeen = tariff ? [...new Set(months.map((m) => slabOf(m.units, tariff.slabs)))].sort((a, b) => a - b) : [];

  return (
    <>
      {header}

      <Ledger className="strip">
        <Stat label="Average month" value={formatKwh(data.average_monthly_units, 0)} />
        <Stat label="Average day" value={formatKwh(data.average_daily_kwh, 1)} />
        {data.highest_month.month === data.lowest_month.month ? (
          <Stat label="Months recorded" value={months.length} detail={`${months.filter((m) => m.complete).length} complete`} />
        ) : (
          <>
            <Stat label="Highest month" value={formatKwh(data.highest_month.units, 0)} detail={formatMonth(data.highest_month.month)} />
            <Stat label="Lowest month" value={formatKwh(data.lowest_month.units, 0)} detail={formatMonth(data.lowest_month.month)} />
          </>
        )}
      </Ledger>

      <div className="grid usage">
        <Panel label="By month" title="Units per month, coloured by slab" className="span-7">
          <ColumnChart
            describe="Units used per month, coloured by the slab each month falls in"
            format={(v) => formatNumber(v, 0)}
            labelEvery={Math.ceil(months.length / 8)}
            reference={{ value: data.average_monthly_units, label: `Average ${formatNumber(data.average_monthly_units, 0)}` }}
            columns={months.map((m) => {
              const slab = tariff ? slabOf(m.units, tariff.slabs) : 1;
              return {
                key: m.month,
                label: formatMonth(m.month).split(" ")[0]!,
                title: `${formatMonth(m.month)}${m.complete ? "" : ` · ${m.days_recorded} of ${m.days_in_month} days`}`,
                detail: tariff ? `Slab ${slab}` : undefined,
                value: m.units,
                heat: tariff ? heatLevel(slab, slabCount) : undefined,
                tone: m.complete ? "actual" : "partial",
              };
            })}
          />
          <ul className="key">
            {slabsSeen.map((slab) => <li key={slab}><SlabChip slab={slab} count={slabCount} /></li>)}
            {months.some((m) => !m.complete) && <li><span className="key-swatch partial" aria-hidden="true" />Not every day recorded</li>}
          </ul>
          <TableView
            caption="Units per month"
            columns={["Month", "Units", "Days recorded", "Slab"]}
            rows={months.map((m) => [formatMonth(m.month), formatNumber(m.units, 1), `${m.days_recorded} of ${m.days_in_month}`,
              tariff ? String(slabOf(m.units, tariff.slabs)) : "-"])}
          />
        </Panel>

        <Panel label="Pattern" title="Average by weekday" className="span-5">
          {all.error ? <ErrorMessage error={all.error} onRetry={all.reload} /> : !all.data ? <Loading lines={4} /> : (
            <>
              <ColumnChart
                height={190}
                describe="Average kWh for each day of the week"
                format={(v) => formatNumber(v, 1)}
                columns={weekdays.map((w) => ({
                  key: w.weekday, label: w.weekday, title: `${w.weekday} · ${w.days} days`, value: w.average,
                  tone: w.weekday === highDay.weekday ? "highlight" : "actual",
                }))}
              />
              {measured.length >= 2 && highDay.average > 0 && (
                <p className="insight-line">
                  <strong>{highDay.weekday}</strong> is your heaviest day at {formatKwh(highDay.average, 1)},{" "}
                  {formatNumber(((highDay.average - lowDay.average) / Math.max(lowDay.average, 0.01)) * 100, 0)}% more
                  than {lowDay.weekday}.
                </p>
              )}
            </>
          )}
        </Panel>

        <Panel label="Trend" title={`Daily use, last ${daily.length} days`} className="span-12">
          <LineChart
            describe="kWh used per day"
            points={daily}
            format={(v) => formatNumber(v, 1)}
            formatX={(x) => formatDate(x, { year: false })}
            reference={{ value: data.average_daily_kwh, label: `Average ${formatNumber(data.average_daily_kwh, 1)}` }}
          />
          <TableView
            caption="Daily use"
            columns={["Date", "kWh"]}
            rows={[...daily].reverse().map((p) => [formatDate(p.x, { weekday: true }), formatNumber(p.y, 2)])}
          />
        </Panel>

        <Panel label="Statement" title="Bill, slab by slab" className="span-12"
          action={
            <label className="select-inline">
              <span className="visually-hidden">Month</span>
              <select value={month} onChange={(e) => setChosenMonth(e.target.value)}>
                {[...months].reverse().map((m) => <option key={m.month} value={m.month}>{formatMonthLong(m.month)}</option>)}
              </select>
              <Icon name="down" size={14} />
            </label>
          }>
          <MonthBill householdId={household.id} month={month} version={version} tariff={tariff} />
        </Panel>
      </div>
    </>
  );
}

function MonthBill({ householdId, month, version, tariff }: { householdId: number; month: string; version: number; tariff: Tariff | undefined }) {
  const bill = useAsync(() => api.bill(householdId, month), [householdId, month, version]);
  if (bill.error) return <ErrorMessage error={bill.error} onRetry={bill.reload} />;
  if (!bill.data) return <Loading lines={5} />;
  return <Statement bill={bill.data} tariff={tariff} />;
}

/** The bill laid out like a printed statement: slabs with their fill, then charges and the total. */
function Statement({ bill, tariff }: { bill: BillResult; tariff: Tariff | undefined }) {
  const b = bill.bill;
  const count = tariff?.slabs.length ?? b.slabs.length;
  const complete = bill.days_recorded >= bill.days_in_month;

  return (
    <div className="statement">
      <div className="statement-summary">
        <span className="label">{formatMonthLong(bill.month)}</span>
        <p className="statement-total">{formatRupees(b.total)}</p>
        <p className="muted">
          {formatKwh(bill.units_so_far, 1)} over {bill.days_recorded} of {bill.days_in_month} days
          {!complete && " · month not complete"}
        </p>
        <SlabChip slab={b.slab} count={count}>Ends in slab {b.slab}</SlabChip>
        {bill.note && <Notice tone="warning" className="spaced">{bill.note}</Notice>}
      </div>

      <div className="statement-lines">
        <table className="statement-table">
          <caption className="visually-hidden">Bill for {formatMonthLong(bill.month)}</caption>
          <thead>
            <tr>
              <th scope="col">Slab</th>
              <th scope="col">Units in slab</th>
              <th scope="col" className="num">Rate</th>
              <th scope="col" className="num">Amount</th>
            </tr>
          </thead>
          <tbody>
            {b.slabs.map((s) => {
              const def = tariff?.slabs[s.slab - 1];
              const size = def && def.end !== null ? def.end - def.start + 1 : null;
              const fill = size ? Math.min(1, s.units / size) : 1;
              return (
                <tr key={s.slab}>
                  <td><SlabChip slab={s.slab} count={count}>{def ? `${def.start}–${def.end ?? "∞"}` : `Slab ${s.slab}`}</SlabChip></td>
                  <td>
                    <span className="fill-cell">
                      <span className="fill-track" data-heat={heatLevel(s.slab, count)}>
                        <span className="fill-bar" style={{ width: `${fill * 100}%` }} />
                      </span>
                      <span className="num">{formatNumber(s.units, 1)}{size ? <span className="muted"> / {size}</span> : null}</span>
                    </span>
                  </td>
                  <td className="num">Rs {formatNumber(s.rate, 2)}</td>
                  <td className="num">{formatRupees(s.amount)}</td>
                </tr>
              );
            })}
          </tbody>
          <tfoot>
            <tr><td colSpan={3}>Energy charge</td><td className="num">{formatRupees(b.energy_charge)}</td></tr>
            <tr><td colSpan={3}>Fixed charge</td><td className="num">{formatRupees(b.fixed_charge)}</td></tr>
            <tr><td colSpan={3}>Tax{tariff ? ` (${formatNumber(tariff.tax_percent, 1)}%)` : ""}</td><td className="num">{formatRupees(b.tax)}</td></tr>
            <tr className="total"><td colSpan={3}>Total</td><td className="num">{formatRupees(b.total)}</td></tr>
          </tfoot>
        </table>
      </div>
    </div>
  );
}

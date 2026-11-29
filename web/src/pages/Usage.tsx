import { useState } from "react";
import { api, type BillResult } from "../api";
import { ColumnChart, LineChart, TableView } from "../components/charts";
import { Card, EmptyState, ErrorMessage, Field, Loading, Notice, PageHeader, Stat } from "../components/ui";
import { useAsync } from "../hooks";
import { formatDate, formatKwh, formatMonth, formatNumber, formatRupees } from "../lib";
import type { PageProps } from "./types";

export function Usage({ household, version, navigate }: PageProps) {
  const hasReadings = household.reading_count > 0;
  const analysis = useAsync(() => (hasReadings ? api.analysis(household.id) : Promise.resolve(null)), [household.id, version, hasReadings]);
  const [chosenMonth, setChosenMonth] = useState<string | null>(null);

  if (!hasReadings) {
    return (
      <>
        <PageHeader title="Usage & bill" />
        <EmptyState title="No readings yet"
          action={<button type="button" className="button primary" onClick={() => navigate("readings")}>Add readings</button>}>
          Your monthly and daily usage will appear here.
        </EmptyState>
      </>
    );
  }
  if (analysis.error) return <><PageHeader title="Usage & bill" /><ErrorMessage error={analysis.error} onRetry={analysis.reload} /></>;
  if (!analysis.data) return <><PageHeader title="Usage & bill" /><Loading /></>;

  const data = analysis.data;
  const months = data.months;
  const month = chosenMonth && months.some((m) => m.month === chosenMonth) ? chosenMonth : months[months.length - 1]!.month;
  const daily = data.chart.daily.dates.map((x, i) => ({ x, y: data.chart.daily.kwh[i] ?? 0 }));

  return (
    <>
      <PageHeader title="Usage & bill" subtitle={`Averages use ${data.based_on}.`} />
      <div className="grid">
        <Card className="span-all">
          <div className="stats four">
            <Stat label="Average month" value={formatKwh(data.average_monthly_units, 0)} />
            <Stat label="Average day" value={formatKwh(data.average_daily_kwh, 1)} />
            <Stat label="Highest month" value={formatKwh(data.highest_month.units, 0)} detail={formatMonth(data.highest_month.month)} />
            <Stat label="Lowest month" value={formatKwh(data.lowest_month.units, 0)} detail={formatMonth(data.lowest_month.month)} />
          </div>
        </Card>

        <Card title="Units per month" className="span-2">
          <ColumnChart
            describe="Units used per month"
            format={(v) => formatNumber(v, 0)}
            labelEvery={Math.ceil(months.length / 8)}
            columns={months.map((m) => ({
              key: m.month,
              label: formatMonth(m.month).split(" ")[0]!,
              title: `${formatMonth(m.month)}${m.complete ? "" : ` (${m.days_recorded} of ${m.days_in_month} days)`}`,
              value: m.units,
              partial: !m.complete,
            }))}
          />
          {months.some((m) => !m.complete) && (
            <ul className="legend">
              <li><span className="swatch" aria-hidden="true" />Complete month</li>
              <li><span className="swatch primary-light" aria-hidden="true" />Not all days recorded</li>
            </ul>
          )}
          <TableView
            caption="Units per month"
            columns={["Month", "Units", "Days recorded"]}
            rows={months.map((m) => [formatMonth(m.month), formatNumber(m.units, 1), `${m.days_recorded} of ${m.days_in_month}`])}
          />
        </Card>

        <Card title={`Daily use, last ${daily.length} days`} className="span-2">
          <LineChart
            describe="kWh used per day"
            points={daily}
            format={(v) => formatNumber(v, 1)}
            formatX={(x) => formatDate(x, { year: false })}
          />
          <TableView
            caption="Daily use"
            columns={["Date", "kWh"]}
            rows={[...daily].reverse().map((p) => [formatDate(p.x, { weekday: true }), formatNumber(p.y, 2)])}
          />
        </Card>

        <Card
          title="Bill"
          className="span-all"
          action={
            <Field label="Month">
              <select value={month} onChange={(e) => setChosenMonth(e.target.value)}>
                {[...months].reverse().map((m) => <option key={m.month} value={m.month}>{formatMonth(m.month)}</option>)}
              </select>
            </Field>
          }
        >
          <MonthBill householdId={household.id} month={month} version={version} />
        </Card>
      </div>
    </>
  );
}

function MonthBill({ householdId, month, version }: { householdId: number; month: string; version: number }) {
  const bill = useAsync(() => api.bill(householdId, month), [householdId, month, version]);
  if (bill.error) return <ErrorMessage error={bill.error} onRetry={bill.reload} />;
  if (!bill.data) return <Loading />;
  return <BillTable bill={bill.data} />;
}

function BillTable({ bill }: { bill: BillResult }) {
  const b = bill.bill;
  return (
    <>
      <p className="card-lead">
        <strong>{formatRupees(b.total)}</strong> for {formatKwh(bill.units_so_far, 1)} over {bill.days_recorded} of {bill.days_in_month} days
        {bill.days_recorded < bill.days_in_month && " (month not complete)"}.
      </p>
      {bill.note && <Notice tone="warning">{bill.note}</Notice>}
      <div className="table-scroll">
        <table className="data-table">
          <thead>
            <tr><th scope="col">Slab</th><th scope="col" className="num">Units</th><th scope="col" className="num">Rate (Rs)</th><th scope="col" className="num">Amount</th></tr>
          </thead>
          <tbody>
            {b.slabs.map((s) => (
              <tr key={s.slab}>
                <td>Slab {s.slab}</td>
                <td className="num">{formatNumber(s.units, 2)}</td>
                <td className="num">{formatNumber(s.rate, 2)}</td>
                <td className="num">{formatRupees(s.amount)}</td>
              </tr>
            ))}
          </tbody>
          <tfoot>
            <tr><td colSpan={3}>Energy charge</td><td className="num">{formatRupees(b.energy_charge)}</td></tr>
            <tr><td colSpan={3}>Fixed charge</td><td className="num">{formatRupees(b.fixed_charge)}</td></tr>
            <tr><td colSpan={3}>Tax</td><td className="num">{formatRupees(b.tax)}</td></tr>
            <tr className="total"><td colSpan={3}>Total</td><td className="num">{formatRupees(b.total)}</td></tr>
          </tfoot>
        </table>
      </div>
    </>
  );
}

import { useState, type FormEvent } from "react";
import { api } from "../api";
import { TableView } from "../components/charts";
import { Card, ErrorMessage, Field, Loading, Notice, PageHeader, Stat } from "../components/ui";
import { useAsync } from "../hooks";
import { formatKwh, formatNumber, formatRupees } from "../lib";
import type { PageProps } from "./types";

export function Appliances({ household, version, onDataChanged }: PageProps) {
  const breakdown = useAsync(() => api.breakdown(household.id), [household.id, version]);
  const data = breakdown.data;
  const largest = Math.max(...(data?.appliances.map((a) => a.monthly_units) ?? [0]), 0) || 1;

  return (
    <>
      <PageHeader title="Appliances" subtitle="Estimate what each appliance adds to a 30-day bill." />
      <div className="grid two">
        <Card title="Add an appliance">
          <ApplianceForm householdId={household.id} onSaved={onDataChanged} />
        </Card>

        <Card title="Monthly estimate">
          {breakdown.error ? <ErrorMessage error={breakdown.error} onRetry={breakdown.reload} /> : !data ? <Loading /> :
            data.appliances.length === 0 ? <p className="muted">No appliances yet. Add the ones you use most.</p> : (
              <>
                <div className="stats">
                  <Stat label="Units" value={formatKwh(data.total_units, 0)} />
                  <Stat label="Bill" value={formatRupees(data.total_bill)} detail={data.slab ? `Slab ${data.slab}` : undefined} />
                </div>
                <ul className="bar-list" aria-label="Monthly units per appliance">
                  {data.appliances.map((a, i) => (
                    <li key={`${i}-${a.name}`}>
                      <div className="bar-list-head">
                        <span>{a.name}</span>
                        <span className="num">{formatRupees(a.cost)}</span>
                      </div>
                      <div className="bar-track">
                        <span className="bar-fill" style={{ width: `${(a.monthly_units / largest) * 100}%` }} />
                      </div>
                      <span className="bar-list-detail">
                        {formatNumber(a.watts, 0)} W × {formatNumber(a.hours_per_day, 1)} h/day · {formatKwh(a.monthly_units, 1)} · {formatNumber(a.share_percent, 1)}%
                      </span>
                    </li>
                  ))}
                </ul>
                <p className="footnote">{data.note}</p>
                <TableView
                  caption="Appliance breakdown"
                  columns={["Appliance", "Watts", "Hours/day", "Units", "Share", "Cost"]}
                  rows={data.appliances.map((a) => [
                    a.name, formatNumber(a.watts, 0), formatNumber(a.hours_per_day, 1),
                    formatNumber(a.monthly_units, 1), `${formatNumber(a.share_percent, 1)}%`, formatRupees(a.cost),
                  ])}
                />
              </>
            )}
        </Card>
      </div>
    </>
  );
}

function ApplianceForm({ householdId, onSaved }: { householdId: number; onSaved: () => void }) {
  const [name, setName] = useState("");
  const [watts, setWatts] = useState("");
  const [hours, setHours] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<{ tone: "good" | "critical"; text: string } | null>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    try {
      const saved = await api.addAppliance(householdId, { name: name.trim(), watts: Number(watts), hours_per_day: Number(hours) });
      setStatus({ tone: "good", text: `Added ${saved.name}: about ${formatKwh(saved.monthly_units, 1)} a month.` });
      setName("");
      setWatts("");
      setHours("");
      onSaved();
    } catch (error) {
      setStatus({ tone: "critical", text: error instanceof Error ? error.message : String(error) });
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="form" onSubmit={submit}>
      <Field label="Name">
        <input required maxLength={100} placeholder="e.g. Ceiling fan" value={name} onChange={(e) => setName(e.target.value)} />
      </Field>
      <div className="form-row">
        <Field label="Power (watts)" hint="On the label or manual">
          <input type="number" required min="1" step="any" inputMode="decimal" placeholder="80" value={watts} onChange={(e) => setWatts(e.target.value)} />
        </Field>
        <Field label="Hours per day">
          <input type="number" required min="0" max="24" step="any" inputMode="decimal" placeholder="10" value={hours} onChange={(e) => setHours(e.target.value)} />
        </Field>
      </div>
      <button type="submit" className="button primary" disabled={busy}>{busy ? "Adding…" : "Add appliance"}</button>
      {status && <Notice tone={status.tone}>{status.text}</Notice>}
    </form>
  );
}

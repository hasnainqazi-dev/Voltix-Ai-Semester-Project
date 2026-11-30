import { useState, type FormEvent } from "react";
import { api, type Appliance, type ApplianceShare } from "../api";
import { TableView } from "../components/charts";
import { Icon } from "../components/icons";
import { ErrorMessage, errorText, Field, Ledger, Loading, Notice, PageHeader, Panel, SlabChip, Stat, useToast } from "../components/ui";
import { useAsync } from "../hooks";
import { applianceUnits, formatKwh, formatNumber, formatRupees } from "../lib";
import type { PageProps } from "./types";

/** Typical values for a Pakistani home, only used to fill the form; people should check their own labels. */
const PRESETS: { name: string; watts: number; hours: number }[] = [
  { name: "Ceiling fan", watts: 80, hours: 12 },
  { name: "LED bulb", watts: 12, hours: 6 },
  { name: "Refrigerator", watts: 150, hours: 10 },
  { name: "Inverter AC (1.5 ton)", watts: 1200, hours: 6 },
  { name: "Water pump", watts: 750, hours: 1 },
  { name: "Iron", watts: 1000, hours: 0.5 },
  { name: "Washing machine", watts: 500, hours: 1 },
  { name: "LED TV", watts: 100, hours: 5 },
  { name: "Laptop", watts: 60, hours: 6 },
];

interface Row extends ApplianceShare {
  id: number | undefined;
}

/** The breakdown has no ids, so match each row to a stored appliance with the same name, watts and hours. */
function withIds(rows: ApplianceShare[], stored: Appliance[]): Row[] {
  const pool = [...stored];
  return rows.map((row) => {
    const index = pool.findIndex((a) => a.name === row.name && a.watts === row.watts && a.hours_per_day === row.hours_per_day);
    const match = index >= 0 ? pool.splice(index, 1)[0] : undefined;
    return { ...row, id: match?.id };
  });
}

export function Appliances({ household, tariff, version, onDataChanged }: PageProps) {
  const toast = useToast();
  const breakdown = useAsync(() => api.breakdown(household.id), [household.id, version]);
  const stored = useAsync(() => api.appliances(household.id), [household.id, version]);
  const analysis = useAsync(
    () => (household.reading_count > 0 ? api.analysis(household.id) : Promise.resolve(null)),
    [household.id, version, household.reading_count > 0],
  );
  const data = breakdown.data;
  const rows = data && stored.data ? withIds(data.appliances, stored.data) : [];
  const largest = Math.max(...rows.map((a) => a.monthly_units), 0) || 1;
  const average = analysis.data?.average_monthly_units;

  async function remove(row: Row) {
    if (row.id === undefined) return;
    try {
      await api.deleteAppliance(household.id, row.id);
      onDataChanged();
      toast({
        tone: "info",
        text: <>Removed {row.name}.</>,
        action: {
          label: "Undo",
          run: () => {
            api.addAppliance(household.id, { name: row.name, watts: row.watts, hours_per_day: row.hours_per_day })
              .then(onDataChanged, () => {});
          },
        },
      });
    } catch (e) {
      toast({ tone: "critical", text: errorText(e) });
    }
  }

  return (
    <>
      <PageHeader eyebrow={household.name} title="Appliances"
        subtitle="Estimate what each appliance adds to a 30-day bill, and which ones are worth changing." />

      <div className="grid appliances">
        <Panel label="Add" title="An appliance" className="span-5">
          <ApplianceForm householdId={household.id} onSaved={onDataChanged} />
        </Panel>

        <Panel label="Breakdown" title="Where the units go" className="span-7">
          {breakdown.error ? <ErrorMessage error={breakdown.error} onRetry={breakdown.reload} /> : !data || !stored.data ? <Loading lines={5} /> :
            rows.length === 0 ? (
              <div className="empty slim">
                <span className="empty-icon"><Icon name="plug" size={22} /></span>
                <h2>No appliances yet</h2>
                <p>Start with the ones that run longest or draw the most: fans, the fridge, an AC or a water pump.</p>
              </div>
            ) : (
              <>
                <Ledger className="compact">
                  <Stat label="Units a month" value={formatKwh(data.total_units, 0)} />
                  <Stat label="Bill on its own" value={formatRupees(data.total_bill)} />
                  <Stat label="Slab" value={data.slab && tariff ? <SlabChip slab={data.slab} count={tariff.slabs.length} /> : data.slab ?? "-"} />
                </Ledger>

                <div className="share-bar" role="img"
                  aria-label={`Share of units: ${rows.map((r) => `${r.name} ${formatNumber(r.share_percent, 0)}%`).join(", ")}`}>
                  {rows.map((r, i) => (
                    <span key={`${r.id ?? i}`} style={{ flexGrow: r.share_percent, opacity: Math.max(0.28, 1 - i * 0.16) }}
                      title={`${r.name}: ${formatNumber(r.share_percent, 1)}%`} />
                  ))}
                </div>

                {average !== undefined && average > 0 && (
                  <p className="insight-line">
                    These appliances explain about <strong>{formatNumber(Math.min(999, (data.total_units / average) * 100), 0)}%</strong> of
                    your average month ({formatKwh(average, 0)}).
                    {data.total_units < average * 0.6 ? " Something large is probably missing from the list." : data.total_units > average * 1.25 ? " The hours may be set too high." : ""}
                  </p>
                )}

                <ol className="appliance-list">
                  {rows.map((a, i) => (
                    <li key={`${a.id ?? i}`}>
                      <span className="rank">{i + 1}</span>
                      <div className="appliance-main">
                        <div className="appliance-top">
                          <strong>{a.name}</strong>
                          <span className="num">{formatRupees(a.cost)}</span>
                        </div>
                        <div className="bar-track"><span className="bar-fill" style={{ width: `${(a.monthly_units / largest) * 100}%` }} /></div>
                        <span className="appliance-detail">
                          {formatNumber(a.watts, 0)} W × {formatNumber(a.hours_per_day, 1)} h a day · {formatKwh(a.monthly_units, 1)} · {formatNumber(a.share_percent, 1)}%
                        </span>
                      </div>
                      {a.id !== undefined && (
                        <button type="button" className="icon-button subtle" onClick={() => remove(a)} aria-label={`Remove ${a.name}`}>
                          <Icon name="trash" size={16} />
                        </button>
                      )}
                    </li>
                  ))}
                </ol>
                <p className="footnote">{data.note}</p>
                <TableView
                  caption="Appliance breakdown"
                  columns={["Appliance", "Watts", "Hours/day", "Units", "Share", "Cost"]}
                  rows={rows.map((a) => [
                    a.name, formatNumber(a.watts, 0), formatNumber(a.hours_per_day, 1),
                    formatNumber(a.monthly_units, 1), `${formatNumber(a.share_percent, 1)}%`, formatRupees(a.cost),
                  ])}
                />
              </>
            )}
        </Panel>
      </div>
    </>
  );
}

function ApplianceForm({ householdId, onSaved }: { householdId: number; onSaved: () => void }) {
  const toast = useToast();
  const [name, setName] = useState("");
  const [watts, setWatts] = useState("");
  const [hours, setHours] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const preview = Number(watts) > 0 && hours !== "" && Number(hours) >= 0 && Number(hours) <= 24
    ? applianceUnits(Number(watts), Number(hours)) : null;

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const saved = await api.addAppliance(householdId, { name: name.trim(), watts: Number(watts), hours_per_day: Number(hours) });
      toast({ tone: "good", text: <>Added {saved.name}: about {formatKwh(saved.monthly_units, 1)} a month.</> });
      setName("");
      setWatts("");
      setHours("");
      onSaved();
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="form" onSubmit={submit}>
      <div className="presets">
        <span className="field-label">Start from a common one</span>
        <div className="chips">
          {PRESETS.map((p) => (
            <button key={p.name} type="button" className="chip" aria-pressed={name === p.name}
              onClick={() => { setName(p.name); setWatts(String(p.watts)); setHours(String(p.hours)); }}>
              {p.name}
            </button>
          ))}
        </div>
        <span className="field-hint">Typical values. Check the label on yours, and adjust the hours to how you use it.</span>
      </div>

      <Field label="Name">
        <input required maxLength={100} placeholder="e.g. Ceiling fan" value={name} onChange={(e) => setName(e.target.value)} />
      </Field>
      <div className="form-row">
        <Field label="Power" hint="On the label or manual">
          <div className="input-unit">
            <input type="number" required min="1" step="any" inputMode="decimal" placeholder="80" value={watts} onChange={(e) => setWatts(e.target.value)} />
            <span>W</span>
          </div>
        </Field>
        <Field label="Use per day">
          <div className="input-unit">
            <input type="number" required min="0" max="24" step="any" inputMode="decimal" placeholder="10" value={hours} onChange={(e) => setHours(e.target.value)} />
            <span>h</span>
          </div>
        </Field>
      </div>

      <div className="estimate-line" aria-live="polite">
        <span className="label">Estimate</span>
        <span>{preview === null ? "Enter power and hours" : <><strong>≈ {formatKwh(preview, 1)}</strong> a month</>}</span>
      </div>

      {error && <Notice tone="critical">{error}</Notice>}
      <button type="submit" className="button primary" disabled={busy || !name.trim() || preview === null}>
        <Icon name="plus" size={16} /> {busy ? "Adding…" : "Add appliance"}
      </button>
    </form>
  );
}

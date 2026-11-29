import { useState, type FormEvent } from "react";
import { api, type Cluster } from "../api";
import { Card, EmptyState, ErrorMessage, Field, Loading, Notice, PageHeader } from "../components/ui";
import { useAsync } from "../hooks";
import { formatDate, formatKwh, formatNumber } from "../lib";
import type { PageProps } from "./types";

const CLUSTER_TEXT: Record<string, string> = {
  low: "Your daily pattern looks like the low-use homes in the training data (about 5.5 kWh a day).",
  medium: "Your daily pattern looks like the medium-use homes in the training data (about 13 kWh a day).",
  high: "Your daily pattern looks like the high-use homes in the training data (about 29 kWh a day).",
};

export function Insights({ household, version, onDataChanged, navigate }: PageProps) {
  const hasReadings = household.reading_count > 0;
  const insights = useAsync(() => (hasReadings ? api.insights(household.id) : Promise.resolve(null)), [household.id, version, hasReadings]);

  if (!hasReadings) {
    return (
      <>
        <PageHeader title="Insights" />
        <EmptyState title="No readings yet"
          action={<button type="button" className="button primary" onClick={() => navigate("readings")}>Add readings</button>}>
          Tips, unusual days and your usage group appear once you have readings.
        </EmptyState>
      </>
    );
  }
  if (insights.error) return <><PageHeader title="Insights" /><ErrorMessage error={insights.error} onRetry={insights.reload} /></>;
  if (!insights.data) return <><PageHeader title="Insights" /><Loading /></>;

  const { tips, unusual_days: unusual, cluster, notes } = insights.data;

  return (
    <>
      <PageHeader title="Insights" subtitle="Saving tips, unusual days and how your usage pattern compares." />
      <div className="grid two">
        <Card title="Saving tips">
          {tips.length === 0 ? <p className="muted">No tips right now: your usage looks on track.</p> : (
            <ul className="tips">{tips.map((tip) => <li key={tip.id}>{tip.message}</li>)}</ul>
          )}
        </Card>

        <Card title="Unusual days">
          <p className="card-lead">
            {unusual.alerts.length === 0
              ? `No unusual days in the last ${unusual.checked_days} checked.`
              : `${unusual.alerts.length} of the last ${unusual.checked_days} checked days used much more than forecast.`}
          </p>
          <p className="footnote">
            A day is unusual when it uses more than {formatKwh(unusual.threshold_kwh, 2)} above the model's forecast for it.
          </p>
          {unusual.alerts.length > 0 && (
            <div className="table-scroll">
              <table className="data-table">
                <thead>
                  <tr><th scope="col">Date</th><th scope="col" className="num">Used</th><th scope="col" className="num">Expected</th><th scope="col" className="num">Extra</th></tr>
                </thead>
                <tbody>
                  {[...unusual.alerts].reverse().map((a) => (
                    <tr key={a.date}>
                      <td>{formatDate(a.date, { weekday: true })}</td>
                      <td className="num">{formatNumber(a.actual_kwh, 1)}</td>
                      <td className="num">{formatNumber(a.predicted_kwh, 1)}</td>
                      <td className="num">+{formatNumber(a.difference_kwh, 1)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </Card>

        <Card title="Usage group" className="span-2">
          <ClusterView cluster={cluster} householdId={household.id} onSaved={onDataChanged} />
        </Card>

        {notes.length > 0 && (
          <div className="span-2">
            {notes.map((note) => <Notice key={note}>{note}</Notice>)}
          </div>
        )}
      </div>
    </>
  );
}

function ClusterView({ cluster, householdId, onSaved }: { cluster: Cluster; householdId: number; onSaved: () => void }) {
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [open, setOpen] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    const values = text.split(/[\s,;]+/).filter(Boolean).map(Number);
    if (values.length !== 48 || values.some((v) => !Number.isFinite(v) || v < 0)) {
      setError(`Enter exactly 48 numbers of 0 or more (found ${values.length}).`);
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await api.setProfile(householdId, values);
      setText("");
      setOpen(false);
      onSaved();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      {cluster.cluster_name ? (
        <p className="card-lead">
          <span className="slab-badge">{cluster.cluster_name[0]!.toUpperCase() + cluster.cluster_name.slice(1)} use</span>{" "}
          {CLUSTER_TEXT[cluster.cluster_name] ?? ""}
        </p>
      ) : (
        <p className="muted">{cluster.reason}</p>
      )}

      {!open ? (
        <button type="button" className="button" onClick={() => setOpen(true)}>
          {cluster.cluster_name ? "Update half-hourly profile" : "Add half-hourly profile"}
        </button>
      ) : (
        <form className="form" onSubmit={submit}>
          <Field label="Average kWh for each half hour, 00:00 to 23:30 (48 numbers)" hint="Separated by spaces, commas or new lines. Smart meters and some utility portals export these.">
            <textarea rows={4} spellCheck={false} value={text} onChange={(e) => setText(e.target.value)} />
          </Field>
          <div className="button-row">
            <button type="submit" className="button primary" disabled={busy}>{busy ? "Saving…" : "Save profile"}</button>
            <button type="button" className="button ghost" onClick={() => { setOpen(false); setError(null); }}>Cancel</button>
          </div>
          {error && <Notice tone="critical">{error}</Notice>}
        </form>
      )}
    </>
  );
}

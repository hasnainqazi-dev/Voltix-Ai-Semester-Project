import { useMemo, useState, type FormEvent } from "react";
import { api, type Cluster, type UnusualDay } from "../api";
import { Sparkbars } from "../components/charts";
import { Icon } from "../components/icons";
import { EmptyState, ErrorMessage, errorText, Field, Loading, Notice, PageHeader, Panel, useToast } from "../components/ui";
import { useAsync } from "../hooks";
import { formatDate, formatKwh, formatNumber } from "../lib";
import type { PageProps } from "./types";

/** Typical daily use of each K-Means group in the training data (see notebook 05). */
const SCALE_MAX = 35;
/** Zones run between the midpoints of neighbouring group centres. */
const GROUPS = [
  { id: "low", label: "Low use", kwh: 5.5, from: 0, to: 9.25 },
  { id: "medium", label: "Medium use", kwh: 13, from: 9.25, to: 21 },
  { id: "high", label: "High use", kwh: 29, from: 21, to: SCALE_MAX },
] as const;

export function Insights({ household, version, onDataChanged, openLog }: PageProps) {
  const hasReadings = household.reading_count > 0;
  const insights = useAsync(() => (hasReadings ? api.insights(household.id) : Promise.resolve(null)), [household.id, version, hasReadings]);
  const analysis = useAsync(() => (hasReadings ? api.analysis(household.id) : Promise.resolve(null)), [household.id, version, hasReadings]);
  const header = <PageHeader eyebrow={household.name} title="Insights" subtitle="Ways to save, days that stood out, and how your pattern compares." />;

  if (!hasReadings) {
    return (
      <>
        {header}
        <EmptyState title="Nothing to say yet" icon="spark"
          action={<button type="button" className="button primary" onClick={openLog}><Icon name="plus" size={16} /> Log a reading</button>}>
          Tips, unusual days and your usage group appear once there are readings to learn from.
        </EmptyState>
      </>
    );
  }
  if (insights.error) return <>{header}<ErrorMessage error={insights.error} onRetry={insights.reload} /></>;
  if (!insights.data) return <>{header}<Loading lines={6} block /></>;

  const { tips, unusual_days: unusual, cluster, notes } = insights.data;

  return (
    <>
      {header}
      <div className="grid insights">
        <Panel label="Advice" title="Ways to save" className="span-7">
          {tips.length === 0 ? <p className="muted">No tips right now: your usage looks on track.</p> : (
            <ol className="tips large">{tips.map((tip) => <li key={tip.id}>{tip.message}</li>)}</ol>
          )}
        </Panel>

        <Panel label="K-Means" title="Usage group" className="span-5">
          <ClusterView cluster={cluster} averageDaily={analysis.data?.average_daily_kwh} householdId={household.id} onSaved={onDataChanged} />
        </Panel>

        <Panel label="Anomalies" title="Unusual days" className="span-12">
          <p className="lead-line">
            {unusual.alerts.length === 0
              ? <>Nothing unusual in the last <strong>{unusual.checked_days}</strong> days checked.</>
              : <><strong>{unusual.alerts.length}</strong> of the last {unusual.checked_days} days checked used much more than the model expected.</>}
            <span className="muted"> A day counts as unusual when it is more than {formatKwh(unusual.threshold_kwh, 2)} above its forecast.</span>
          </p>
          {unusual.alerts.length > 0 && <UnusualList alerts={unusual.alerts} />}
        </Panel>

        {notes.length > 0 && (
          <div className="span-12 notes">
            {notes.map((note) => <Notice key={note}>{note}</Notice>)}
          </div>
        )}
      </div>
    </>
  );
}

function UnusualList({ alerts }: { alerts: UnusualDay[] }) {
  const max = Math.max(...alerts.map((a) => a.actual_kwh), 0) || 1;
  return (
    <ul className="unusual">
      {[...alerts].reverse().map((a) => (
        <li key={a.date}>
          <span className="unusual-date">{formatDate(a.date, { weekday: true })}</span>
          <span className="unusual-bars" role="img"
            aria-label={`Expected ${formatNumber(a.predicted_kwh, 1)} kWh, used ${formatNumber(a.actual_kwh, 1)} kWh`}>
            <span className="expected" style={{ width: `${(a.predicted_kwh / max) * 100}%` }} />
            <span className="actual" style={{ width: `${(a.actual_kwh / max) * 100}%` }} />
          </span>
          <span className="unusual-values num">
            {formatNumber(a.actual_kwh, 1)} <span className="muted">vs {formatNumber(a.predicted_kwh, 1)} kWh</span>
          </span>
          <span className="delta up">+{formatNumber(a.difference_kwh, 1)}</span>
        </li>
      ))}
    </ul>
  );
}

function ClusterView({ cluster, averageDaily, householdId, onSaved }: {
  cluster: Cluster;
  averageDaily: number | undefined;
  householdId: number;
  onSaved: () => void;
}) {
  const toast = useToast();
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [open, setOpen] = useState(false);
  const values = useMemo(() => text.split(/[\s,;]+/).filter(Boolean).map(Number), [text]);
  const valid = values.length === 48 && values.every((v) => Number.isFinite(v) && v >= 0);
  const group = GROUPS.find((g) => g.id === cluster.cluster_name);
  const at = (kwh: number) => `${Math.min(100, (kwh / SCALE_MAX) * 100)}%`;

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!valid) {
      setError(`Enter exactly 48 numbers of 0 or more (found ${values.length}).`);
      return;
    }
    setBusy(true);
    setError(null);
    try {
      const result = await api.setProfile(householdId, values);
      toast({ tone: "good", text: <>Profile saved{result.cluster_name ? `: ${result.cluster_name} use` : ""}.</> });
      setText("");
      setOpen(false);
      onSaved();
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="cluster">
      {group ? (
        <p className="cluster-verdict"><strong>{group.label}</strong> household. Your half-hourly pattern looks most like the homes
          in the training data that use about {formatKwh(group.kwh, 1)} a day.</p>
      ) : (
        <p className="muted">{cluster.reason}</p>
      )}

      <div className="group-scale" role="img"
        aria-label={`Groups: low about 5.5, medium about 13, high about 29 kWh a day.${group ? ` You are in ${group.label.toLowerCase()}.` : ""}${averageDaily ? ` Your average is ${formatNumber(averageDaily, 1)} kWh a day.` : ""}`}>
        <div className="group-track">
          {GROUPS.map((g) => (
            <span key={g.id} className={`group-zone${g.id === group?.id ? " active" : ""}`}
              style={{ flexBasis: `${((g.to - g.from) / SCALE_MAX) * 100}%` }}>{g.label.split(" ")[0]}</span>
          ))}
          {GROUPS.map((g) => <span key={`m-${g.id}`} className="group-centre" style={{ left: at(g.kwh) }} />)}
          {averageDaily !== undefined && (
            <span className="group-you" style={{ left: at(averageDaily) }}>
              <span>You · {formatNumber(averageDaily, 1)}</span>
            </span>
          )}
        </div>
        <div className="group-axis"><span>0</span><span>kWh a day</span><span>{SCALE_MAX}+</span></div>
      </div>

      {!open ? (
        <button type="button" className="button" onClick={() => setOpen(true)}>
          {group ? "Update half-hourly profile" : "Add half-hourly profile"}
        </button>
      ) : (
        <form className="form" onSubmit={submit}>
          <Field label="Average kWh for each half hour, 00:00 to 23:30"
            hint="48 numbers, separated by spaces, commas or new lines. Smart meters and some utility portals export these.">
            <textarea rows={4} spellCheck={false} value={text} onChange={(e) => setText(e.target.value)} autoFocus />
          </Field>
          {values.length > 0 && (
            <div className="profile-preview">
              <Sparkbars values={values.map((v) => (Number.isFinite(v) && v > 0 ? v : 0))} label="Preview of the pasted profile" />
              <div className="profile-axis"><span>00:00</span><span>12:00</span><span>23:30</span></div>
              <span className={`parse-count ${valid ? "good" : "bad"}`}>
                <Icon name={valid ? "check" : "alert"} size={14} /> {values.length} of 48 values
              </span>
            </div>
          )}
          <div className="button-row">
            <button type="submit" className="button primary" disabled={busy || !valid}>{busy ? "Saving…" : "Save profile"}</button>
            <button type="button" className="button ghost" onClick={() => { setOpen(false); setError(null); }}>Cancel</button>
          </div>
          {error && <Notice tone="critical">{error}</Notice>}
        </form>
      )}
    </div>
  );
}

import { useState, type FormEvent } from "react";
import { api, type Reading } from "../api";
import { Card, ErrorMessage, Field, Loading, Notice, PageHeader } from "../components/ui";
import { useAsync } from "../hooks";
import { formatDate, formatKwh, nextReadingDate, parseReadings, todayIso } from "../lib";
import type { PageProps } from "./types";

type Status = { tone: "good" | "critical"; text: string } | null;

export function Readings({ household, version, onDataChanged }: PageProps) {
  const recent = useAsync(
    () => (household.reading_count > 0 ? api.analysis(household.id) : Promise.resolve(null)),
    [household.id, version, household.reading_count > 0],
  );

  async function save(readings: Reading[]): Promise<Status> {
    try {
      const result = await api.addReadings(household.id, readings);
      onDataChanged();
      const range = result.first_date === result.last_date
        ? formatDate(result.first_date)
        : `${formatDate(result.first_date)} to ${formatDate(result.last_date)}`;
      return { tone: "good", text: `Saved ${result.saved} reading${result.saved === 1 ? "" : "s"} (${range}).` };
    } catch (error) {
      return { tone: "critical", text: error instanceof Error ? error.message : String(error) };
    }
  }

  const daily = recent.data?.chart.daily;
  const rows = daily ? daily.dates.map((date, i) => ({ date, kwh: daily.kwh[i] ?? 0 })).slice(-14).reverse() : [];

  return (
    <>
      <PageHeader title="Readings" subtitle="Enter the kWh used each day. A date that already has a reading is replaced." />
      <div className="grid two">
        <div className="stack">
          <Card title="Add one day">
            <SingleReading lastDate={household.last_date} onSave={save} />
          </Card>
          <Card title="Paste several days">
            <BulkReadings onSave={save} />
          </Card>
        </div>

        <Card title="Latest readings">
          {household.reading_count === 0 ? <p className="muted">No readings yet.</p> :
            recent.error ? <ErrorMessage error={recent.error} onRetry={recent.reload} /> : !daily ? <Loading /> : (
              <table className="data-table">
                <thead><tr><th scope="col">Date</th><th scope="col" className="num">kWh</th></tr></thead>
                <tbody>
                  {rows.map((row) => (
                    <tr key={row.date}>
                      <td>{formatDate(row.date, { weekday: true })}</td>
                      <td className="num">{formatKwh(row.kwh, 2)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
        </Card>
      </div>
    </>
  );
}

function SingleReading({ lastDate, onSave }: { lastDate: string | null; onSave: (r: Reading[]) => Promise<Status> }) {
  const [date, setDate] = useState(() => nextReadingDate(lastDate));
  const [kwh, setKwh] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<Status>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    const result = await onSave([{ date, kwh: Number(kwh) }]);
    setStatus(result);
    setBusy(false);
    if (result?.tone === "good") {
      setKwh("");
      setDate((saved) => nextReadingDate(saved));
    }
  }

  return (
    <form className="form" onSubmit={submit}>
      <div className="form-row">
        <Field label="Date">
          <input type="date" required value={date} max={todayIso()} onChange={(e) => setDate(e.target.value)} />
        </Field>
        <Field label="Units used (kWh)">
          <input type="number" required min="0" step="any" inputMode="decimal" placeholder="e.g. 9.5"
            value={kwh} onChange={(e) => setKwh(e.target.value)} />
        </Field>
      </div>
      <button type="submit" className="button primary" disabled={busy}>{busy ? "Saving…" : "Save reading"}</button>
      {status && <Notice tone={status.tone}>{status.text}</Notice>}
    </form>
  );
}

function BulkReadings({ onSave }: { onSave: (r: Reading[]) => Promise<Status> }) {
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<Status>(null);
  const [errors, setErrors] = useState<string[]>([]);

  async function submit(event: FormEvent) {
    event.preventDefault();
    const parsed = parseReadings(text);
    setErrors(parsed.errors);
    setStatus(null);
    if (parsed.errors.length) return;
    if (!parsed.readings.length) {
      setErrors(["Paste at least one line like 2024-11-01, 9.5"]);
      return;
    }
    setBusy(true);
    const result = await onSave(parsed.readings);
    setStatus(result);
    setBusy(false);
    if (result?.tone === "good") setText("");
  }

  return (
    <form className="form" onSubmit={submit}>
      <Field label="One day per line: date, kWh" hint="Copied from a spreadsheet works too. Nothing is saved if any line is wrong.">
        <textarea rows={6} spellCheck={false} placeholder={"2024-11-01, 9.5\n2024-11-02, 8.1"}
          value={text} onChange={(e) => setText(e.target.value)} />
      </Field>
      <button type="submit" className="button" disabled={busy}>{busy ? "Saving…" : "Save all"}</button>
      {errors.length > 0 && (
        <Notice tone="critical" title="Please fix these lines">
          <ul className="plain-list">{errors.slice(0, 6).map((e) => <li key={e}>{e}</li>)}</ul>
          {errors.length > 6 && <span>and {errors.length - 6} more.</span>}
        </Notice>
      )}
      {status && <Notice tone={status.tone}>{status.text}</Notice>}
    </form>
  );
}

import { useEffect, useMemo, useRef, useState, type DragEvent, type FormEvent } from "react";
import { api, type Reading } from "../api";
import { MonthCalendar } from "../components/calendar";
import { Icon } from "../components/icons";
import { ErrorMessage, errorText, Field, Ledger, Loading, Notice, PageHeader, Panel, Stat, useToast } from "../components/ui";
import { useAsync } from "../hooks";
import {
  addMonths,
  daysInMonth,
  formatDate,
  formatKwh,
  formatMonthLong,
  formatNumber,
  missingDays,
  monthOf,
  parseReadings,
  todayIso,
} from "../lib";
import type { PageProps } from "./types";

export function Readings({ household, version, onDataChanged }: PageProps) {
  const today = todayIso();
  const lastMonth = monthOf(today);
  const firstMonth = household.first_date ? monthOf(household.first_date) : lastMonth;
  const [month, setMonth] = useState(() => (household.last_date ? monthOf(household.last_date) : lastMonth));
  const [selected, setSelected] = useState<string | null>(null);
  const readings = useAsync(() => api.readings(household.id, month), [household.id, month, version], true);
  const list = readings.data ?? [];
  const missing = missingDays(month, list, household.first_date, household.last_date);
  const total = list.reduce((sum, r) => sum + r.kwh, 0);

  function go(step: number) {
    setMonth((m) => addMonths(m, step));
    setSelected(null);
  }

  return (
    <>
      <PageHeader
        eyebrow={household.name}
        title="Readings"
        subtitle={household.reading_count
          ? <>{formatNumber(household.reading_count, 0)} days recorded, {formatDate(household.first_date!)} to {formatDate(household.last_date!)}</>
          : "No readings yet. Pick a day on the calendar, or paste several at once."}
      />

      <div className="grid readings">
        <Panel className="span-7"
          label="Calendar"
          title={formatMonthLong(month)}
          action={
            <div className="stepper" role="group" aria-label="Change month">
              <button type="button" className="icon-button" onClick={() => go(-1)} disabled={month <= firstMonth} aria-label="Previous month">
                <Icon name="left" />
              </button>
              <button type="button" className="icon-button" onClick={() => go(1)} disabled={month >= lastMonth} aria-label="Next month">
                <Icon name="right" />
              </button>
            </div>
          }>
          {readings.error ? <ErrorMessage error={readings.error} onRetry={readings.reload} /> : !readings.data ? <Loading lines={6} block /> : (
            <>
              <p className="muted small calendar-hint">Select a day to add, change or delete its reading.</p>
              <MonthCalendar month={month} readings={list} missing={missing} selected={selected}
                onSelect={setSelected} maxDate={today} />
            </>
          )}
          {selected && (
            <DayEditor key={selected} householdId={household.id} date={selected}
              current={list.find((r) => r.date === selected)?.kwh}
              onClose={() => setSelected(null)} onChanged={onDataChanged} />
          )}
        </Panel>

        <div className="stack span-5">
          <Panel label="Month" title="At a glance">
            <Ledger className="compact">
              <Stat label="Units recorded" value={formatKwh(total, 1)} />
              <Stat label="Days" value={`${list.length}`} detail={`of ${daysInMonth(month)}`} />
              <Stat label="Missing" value={missing.length} detail={missing.length ? "between readings" : "none"} />
            </Ledger>
            {missing.length > 0 && (
              <Notice tone="warning" className="spaced" title={`${missing.length} day${missing.length === 1 ? "" : "s"} without a reading`}>
                Forecasts need every day; a gap makes the units look too low.{" "}
                <button type="button" className="text-button" onClick={() => setSelected(missing[0]!)}>
                  Fill {formatDate(missing[0]!, { year: false })}
                </button>
              </Notice>
            )}
          </Panel>

          <Panel label="Import" title="Paste or drop several days">
            <BulkReadings householdId={household.id} onSaved={(last) => { onDataChanged(); setMonth(monthOf(last)); }} />
          </Panel>
        </div>
      </div>
    </>
  );
}

/** Add, change or delete one day's reading; deleting offers an undo. */
function DayEditor({ householdId, date, current, onClose, onChanged }: {
  householdId: number;
  date: string;
  current: number | undefined;
  onClose: () => void;
  onChanged: () => void;
}) {
  const toast = useToast();
  const [kwh, setKwh] = useState(current !== undefined ? String(current) : "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const input = useRef<HTMLInputElement>(null);

  useEffect(() => { input.current?.focus(); }, []);

  async function save(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await api.addReadings(householdId, [{ date, kwh: Number(kwh) }]);
      toast({ tone: "good", text: <>Saved {formatKwh(Number(kwh), 2)} for {formatDate(date, { weekday: true, year: false })}.</> });
      onChanged();
      onClose();
    } catch (e) {
      setError(errorText(e));
      setBusy(false);
    }
  }

  async function remove() {
    if (current === undefined) return;
    setBusy(true);
    try {
      await api.deleteReading(householdId, date);
      onChanged();
      onClose();
      toast({
        tone: "info",
        text: <>Deleted the reading for {formatDate(date, { year: false })}.</>,
        action: {
          label: "Undo",
          run: () => { api.addReadings(householdId, [{ date, kwh: current }]).then(onChanged, () => {}); },
        },
      });
    } catch (e) {
      setError(errorText(e));
      setBusy(false);
    }
  }

  return (
    <form className="day-editor" onSubmit={save} aria-label={`Reading for ${formatDate(date)}`}>
      <div className="day-editor-head">
        <div>
          <span className="label">{current === undefined ? "No reading" : "Recorded"}</span>
          <h3>{formatDate(date, { weekday: true })}</h3>
        </div>
        <button type="button" className="icon-button" onClick={onClose} aria-label="Close editor"><Icon name="close" /></button>
      </div>
      <div className="day-editor-row">
        <Field label="Units used">
          <div className="input-unit">
            <input ref={input} type="number" required min="0" step="any" inputMode="decimal" placeholder="e.g. 9.5"
              value={kwh} onChange={(e) => setKwh(e.target.value)} />
            <span>kWh</span>
          </div>
        </Field>
        <button type="submit" className="button primary" disabled={busy || kwh === ""}>
          {busy ? "Saving…" : current === undefined ? "Add" : "Update"}
        </button>
        {current !== undefined && (
          <button type="button" className="button danger-ghost" onClick={remove} disabled={busy}>
            <Icon name="trash" size={16} /> Delete
          </button>
        )}
      </div>
      {error && <Notice tone="critical">{error}</Notice>}
    </form>
  );
}

/** Paste lines like "2024-11-01, 9.5" (or drop a CSV). Lines are checked as you type. */
function BulkReadings({ householdId, onSaved }: { householdId: number; onSaved: (lastDate: string) => void }) {
  const toast = useToast();
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [dragging, setDragging] = useState(false);
  const parsed = useMemo(() => parseReadings(text), [text]);
  const hasText = text.trim().length > 0;

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (parsed.errors.length || !parsed.readings.length) return;
    setBusy(true);
    setError(null);
    try {
      const result = await api.addReadings(householdId, parsed.readings);
      toast({ tone: "good", text: <>Saved {result.saved} reading{result.saved === 1 ? "" : "s"}, {formatDate(result.first_date, { year: false })} to {formatDate(result.last_date)}.</> });
      setText("");
      onSaved(result.last_date);
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  }

  async function onDrop(event: DragEvent<HTMLTextAreaElement>) {
    event.preventDefault();
    setDragging(false);
    const file = event.dataTransfer.files[0];
    if (file) setText(await file.text());
  }

  const sorted: Reading[] = [...parsed.readings].sort((a, b) => a.date.localeCompare(b.date));

  return (
    <form className="form" onSubmit={submit}>
      <Field label="One day per line: date, kWh" hint="Comma, tab or space between them. Copy from a spreadsheet, or drop a .csv file here.">
        <textarea rows={7} spellCheck={false} className={dragging ? "dragging" : ""}
          placeholder={"2024-11-01, 9.5\n2024-11-02, 8.1\n2024-11-03, 10.2"}
          value={text} onChange={(e) => setText(e.target.value)}
          onDragOver={(e) => { e.preventDefault(); setDragging(true); }}
          onDragLeave={() => setDragging(false)} onDrop={onDrop} />
      </Field>

      {hasText && (
        <div className="parse-preview" aria-live="polite">
          <span className={`parse-count${parsed.errors.length ? " bad" : " good"}`}>
            <Icon name={parsed.errors.length ? "alert" : "check"} size={14} />
            {parsed.readings.length} valid line{parsed.readings.length === 1 ? "" : "s"}
            {parsed.errors.length > 0 && `, ${parsed.errors.length} to fix`}
          </span>
          {sorted.length > 0 && !parsed.errors.length && (
            <span className="muted small">
              {formatDate(sorted[0]!.date, { year: false })} to {formatDate(sorted[sorted.length - 1]!.date)} · {formatKwh(sorted.reduce((t, r) => t + r.kwh, 0), 1)} in total
            </span>
          )}
        </div>
      )}
      {parsed.errors.length > 0 && (
        <Notice tone="critical" title="Fix these lines first">
          <ul className="plain-list">{parsed.errors.slice(0, 5).map((e) => <li key={e}>{e}</li>)}</ul>
          {parsed.errors.length > 5 && <span>and {parsed.errors.length - 5} more.</span>}
        </Notice>
      )}
      {error && <Notice tone="critical">{error}</Notice>}

      <button type="submit" className="button" disabled={busy || !parsed.readings.length || parsed.errors.length > 0}>
        <Icon name="upload" size={16} />
        {busy ? "Saving…" : parsed.readings.length ? `Save ${parsed.readings.length} day${parsed.readings.length === 1 ? "" : "s"}` : "Save"}
      </button>
    </form>
  );
}

import { useCallback, useEffect, useState, type ComponentType, type FormEvent } from "react";
import { api, type Household, type Tariff } from "./api";
import { SlabLadder } from "./components/charts";
import { BrandMark, Icon, type IconName } from "./components/icons";
import { Dialog, ErrorMessage, errorText, Field, Loading, Notice, Segmented, ToastProvider, useToast } from "./components/ui";
import { useAsync, useShortcut, useTheme, type ThemeChoice } from "./hooks";
import { formatDate, formatKwh, nextReadingDate, todayIso } from "./lib";
import { Appliances } from "./pages/Appliances";
import { Insights } from "./pages/Insights";
import { Overview } from "./pages/Overview";
import { Readings } from "./pages/Readings";
import type { PageId, PageProps } from "./pages/types";
import { Usage } from "./pages/Usage";

const PAGES: { id: PageId; label: string; icon: IconName; component: ComponentType<PageProps> }[] = [
  { id: "overview", label: "This month", icon: "gauge", component: Overview },
  { id: "readings", label: "Readings", icon: "calendar", component: Readings },
  { id: "usage", label: "Usage & bills", icon: "bars", component: Usage },
  { id: "appliances", label: "Appliances", icon: "plug", component: Appliances },
  { id: "insights", label: "Insights", icon: "spark", component: Insights },
];

const HOUSEHOLD_KEY = "voltix.household";

function pageFromHash(): PageId {
  const id = window.location.hash.replace(/^#\/?/, "");
  return PAGES.some((p) => p.id === id) ? (id as PageId) : "overview";
}

export function App() {
  return (
    <ToastProvider>
      <Shell />
    </ToastProvider>
  );
}

function Shell() {
  const [page, setPage] = useState<PageId>(pageFromHash);
  const [version, setVersion] = useState(0);
  const [selectedId, setSelectedId] = useState<number | null>(() => Number(localStorage.getItem(HOUSEHOLD_KEY)) || null);
  const [logOpen, setLogOpen] = useState(false);
  const [newOpen, setNewOpen] = useState(false);
  const [theme, setTheme] = useTheme();
  const households = useAsync(api.households, [version]);
  const health = useAsync(api.health, []);
  const tariff = useAsync(api.tariff, []);

  useEffect(() => {
    const onHash = () => setPage(pageFromHash());
    window.addEventListener("hashchange", onHash);
    return () => window.removeEventListener("hashchange", onHash);
  }, []);

  const navigate = useCallback((next: PageId) => {
    window.location.hash = `/${next}`;
    window.scrollTo({ top: 0 });
  }, []);

  const selectHousehold = useCallback((id: number) => {
    localStorage.setItem(HOUSEHOLD_KEY, String(id));
    setSelectedId(id);
  }, []);

  const onDataChanged = useCallback(() => setVersion((v) => v + 1), []);
  const openLog = useCallback(() => setLogOpen(true), []);

  const list = households.data ?? [];
  const household = list.find((h) => h.id === selectedId) ?? list[0];
  const current = PAGES.find((p) => p.id === page)!;

  useShortcut(["1", "2", "3", "4", "5", "n"], (key) => {
    if (key === "n") { if (household) setLogOpen(true); return; }
    const target = PAGES[Number(key) - 1];
    if (target) navigate(target.id);
  });

  useEffect(() => {
    document.title = household ? `${current.label} · Voltix` : "Voltix";
  }, [current.label, household]);

  const created = (id: number) => { selectHousehold(id); onDataChanged(); navigate("readings"); };

  return (
    <div className="shell">
      <a className="skip-link" href="#main">Skip to content</a>

      <aside className="rail">
        <a className="brand" href="#/overview" aria-label="Voltix, this month">
          <BrandMark />
          <span className="brand-word">Voltix</span>
        </a>

        {household && (
          <div className="household">
            <label className="household-select">
              <span className="visually-hidden">Household</span>
              <Icon name="household" size={16} />
              <select value={household.id} onChange={(e) => selectHousehold(Number(e.target.value))}>
                {list.map((h) => <option key={h.id} value={h.id}>{h.name}</option>)}
              </select>
              <Icon name="down" size={14} />
            </label>
            <button type="button" className="text-button small" onClick={() => setNewOpen(true)}>
              <Icon name="plus" size={14} /> New household
            </button>
          </div>
        )}

        {household && <nav className="nav" aria-label="Main">
          {PAGES.map((p, i) => (
            <a key={p.id} href={`#/${p.id}`} aria-current={p.id === page ? "page" : undefined}>
              <Icon name={p.icon} />
              <span>{p.label}</span>
              <kbd aria-hidden="true">{i + 1}</kbd>
            </a>
          ))}
        </nav>}

        {household && (
          <button type="button" className="button primary log-button" onClick={openLog}>
            <Icon name="plus" size={16} /> Log reading <kbd aria-hidden="true">N</kbd>
          </button>
        )}

        <footer className="rail-foot">
          <ThemeSwitch value={theme} onChange={setTheme} />
          <p className="api-status">
            <span className={`status-dot ${health.error ? "off" : health.data ? "on" : ""}`} aria-hidden="true" />
            {health.error ? "API offline" : health.data ? <>API online · <span title="Slab classifier">{health.data.slab_model}</span></> : "Checking API…"}
          </p>
        </footer>
      </aside>

      <main className="content" id="main" tabIndex={-1}>
        {households.error && !households.data ? (
          <Offline error={households.error} onRetry={() => { households.reload(); health.reload(); tariff.reload(); }} />
        ) : !households.data ? (
          <Loading lines={4} block />
        ) : !household ? (
          <Welcome tariff={tariff.data} onCreated={created} />
        ) : (
          <div className="page" key={`${household.id}-${page}`}>
            <current.component household={household} tariff={tariff.data} version={version}
              onDataChanged={onDataChanged} navigate={navigate} openLog={openLog} />
          </div>
        )}
        <p className="disclaimer">
          Rupee amounts are estimates from the project's tariff file, which still holds placeholder rates. They are not an official bill.
        </p>
      </main>

      {household && (
        <nav className="tabbar" aria-label="Main (mobile)">
          {PAGES.map((p) => (
            <a key={p.id} href={`#/${p.id}`} aria-current={p.id === page ? "page" : undefined}>
              <Icon name={p.icon} size={20} />
              <span>{p.label.split(" ")[0]}</span>
            </a>
          ))}
        </nav>
      )}
      {household && (
        <button type="button" className="fab" onClick={openLog} aria-label="Log reading">
          <Icon name="plus" size={22} />
        </button>
      )}

      {household && (
        <Dialog open={logOpen} onClose={() => setLogOpen(false)} title="Log a reading">
          <QuickLog household={household} onSaved={() => { setLogOpen(false); onDataChanged(); }} />
        </Dialog>
      )}
      <Dialog open={newOpen} onClose={() => setNewOpen(false)} title="New household">
        <CreateHousehold onCreated={(id) => { setNewOpen(false); created(id); }} />
      </Dialog>
    </div>
  );
}

function ThemeSwitch({ value, onChange }: { value: ThemeChoice; onChange: (v: ThemeChoice) => void }) {
  return (
    <Segmented<ThemeChoice>
      label="Colour theme"
      size="sm"
      value={value}
      onChange={onChange}
      options={[
        { value: "light", label: <Icon name="sun" size={15} />, title: "Light" },
        { value: "system", label: <Icon name="system" size={15} />, title: "Match system" },
        { value: "dark", label: <Icon name="moon" size={15} />, title: "Dark" },
      ]}
    />
  );
}

function Offline({ error, onRetry }: { error: string; onRetry: () => void }) {
  return (
    <div className="center-stage">
      <span className="label">Connection</span>
      <h1 className="display">The meter can't be read.</h1>
      <p className="lede">Voltix needs its API running to forecast anything.</p>
      <ErrorMessage error={error} onRetry={onRetry} />
      <ol className="steps">
        <li>Open a terminal in the project folder.</li>
        <li>Run <code>flask --app api.app run</code></li>
        <li>Come back and press <em>Try again</em>.</li>
      </ol>
    </div>
  );
}

/** Quick entry from anywhere: one date and one number. */
function QuickLog({ household, onSaved }: { household: Household; onSaved: () => void }) {
  const toast = useToast();
  const [date, setDate] = useState(() => nextReadingDate(household.last_date));
  const [kwh, setKwh] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await api.addReadings(household.id, [{ date, kwh: Number(kwh) }]);
      toast({ tone: "good", text: <>Saved {formatKwh(Number(kwh), 2)} for {formatDate(date, { weekday: true, year: false })}.</> });
      onSaved();
    } catch (e) {
      setError(errorText(e));
      setBusy(false);
    }
  }

  return (
    <form className="form" onSubmit={submit}>
      <p className="muted small">
        {household.last_date ? <>Last reading: {formatDate(household.last_date, { weekday: true })}. </> : null}
        A date that already has a reading is replaced.
      </p>
      <div className="form-row">
        <Field label="Date">
          <input type="date" required value={date} max={todayIso()} onChange={(e) => setDate(e.target.value)} />
        </Field>
        <Field label="Units used">
          <div className="input-unit">
            <input type="number" required min="0" step="any" inputMode="decimal" placeholder="9.5" autoFocus
              value={kwh} onChange={(e) => setKwh(e.target.value)} />
            <span>kWh</span>
          </div>
        </Field>
      </div>
      {error && <Notice tone="critical">{error}</Notice>}
      <div className="button-row end">
        <button type="submit" className="button primary" disabled={busy || kwh === ""}>{busy ? "Saving…" : "Save reading"}</button>
      </div>
    </form>
  );
}

function Welcome({ tariff, onCreated }: { tariff: Tariff | undefined; onCreated: (id: number) => void }) {
  return (
    <div className="welcome">
      <div className="welcome-copy">
        <span className="label">Electricity, before the bill</span>
        <h1 className="display">Know which slab you'll land in, while there's still time to change it.</h1>
        <p className="lede">
          Log the units your meter adds each day. Voltix forecasts the month end, shows where that falls on the
          tariff's slabs, and tells you how much to cut to stay in a cheaper one.
        </p>
        <CreateHousehold onCreated={onCreated} />
        <p className="footnote">Want sample data instead? Run <code>python -m api.seed_demo</code> and reload.</p>
      </div>
      {tariff && (
        <figure className="welcome-figure">
          <SlabLadder slabs={tariff.slabs} used={128} projected={214} />
          <figcaption>
            Every slab is billed at its own rate. A month heading for 214 units crosses into slab 3, where each unit costs
            more. Voltix warns you before that line, not after.
          </figcaption>
        </figure>
      )}
    </div>
  );
}

function CreateHousehold({ onCreated }: { onCreated: (id: number) => void }) {
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const created = await api.createHousehold(name.trim());
      onCreated(created.id);
    } catch (e) {
      setError(errorText(e));
      setBusy(false);
    }
  }

  return (
    <form className="form inline-create" onSubmit={submit}>
      <Field label="Household name">
        <input required maxLength={100} placeholder="e.g. Home in Lahore" value={name} onChange={(e) => setName(e.target.value)} />
      </Field>
      <button type="submit" className="button primary" disabled={busy || !name.trim()}>
        {busy ? "Creating…" : "Create household"}
      </button>
      {error && <Notice tone="critical">{error}</Notice>}
    </form>
  );
}

import { useCallback, useEffect, useState, type ComponentType, type FormEvent } from "react";
import { api, type Household } from "./api";
import { ErrorMessage, Field, Loading, Notice } from "./components/ui";
import { useAsync } from "./hooks";
import { Appliances } from "./pages/Appliances";
import { Insights } from "./pages/Insights";
import { Overview } from "./pages/Overview";
import { Readings } from "./pages/Readings";
import type { PageId, PageProps } from "./pages/types";
import { Usage } from "./pages/Usage";

const PAGES: { id: PageId; label: string; component: ComponentType<PageProps> }[] = [
  { id: "overview", label: "Overview", component: Overview },
  { id: "readings", label: "Readings", component: Readings },
  { id: "usage", label: "Usage & bill", component: Usage },
  { id: "appliances", label: "Appliances", component: Appliances },
  { id: "insights", label: "Insights", component: Insights },
];

const HOUSEHOLD_KEY = "voltix.household";

function pageFromHash(): PageId {
  const id = window.location.hash.replace(/^#\/?/, "");
  return PAGES.some((p) => p.id === id) ? (id as PageId) : "overview";
}

export function App() {
  const [page, setPage] = useState<PageId>(pageFromHash);
  const [version, setVersion] = useState(0);
  const [selectedId, setSelectedId] = useState<number | null>(() => Number(localStorage.getItem(HOUSEHOLD_KEY)) || null);
  const households = useAsync(api.households, [version]);
  const health = useAsync(api.health, []);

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

  const list = households.data ?? [];
  const household = list.find((h) => h.id === selectedId) ?? list[0];
  const current = PAGES.find((p) => p.id === page)!;

  return (
    <div className="shell">
      <aside className="sidebar">
        <a className="brand" href="#/overview" aria-label="Voltix home">
          <svg viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="8" /><path d="M18 5 9 18h6l-2 9 10-14h-6l1-8z" /></svg>
          Voltix
        </a>

        {list.length > 0 && household && (
          <HouseholdSwitcher households={list} selected={household} onSelect={selectHousehold}
            onCreated={(id) => { selectHousehold(id); onDataChanged(); navigate("readings"); }} />
        )}

        <nav aria-label="Main">
          {PAGES.map((p) => (
            <a key={p.id} href={`#/${p.id}`} aria-current={p.id === page ? "page" : undefined}>{p.label}</a>
          ))}
        </nav>

        <footer className="sidebar-foot">
          <span className={`status-dot ${health.error ? "off" : health.data ? "on" : ""}`} aria-hidden="true" />
          {health.error ? "API offline" : health.data ? `API online · ${health.data.slab_model}` : "Checking API…"}
        </footer>
      </aside>

      <main className="content" id="main">
        {households.error && !households.data ? (
          <div className="narrow">
            <h1>Cannot reach the Voltix API</h1>
            <ErrorMessage error={households.error} onRetry={() => { households.reload(); health.reload(); }} />
            <p className="muted">From the project folder run <code>flask --app api.app run</code>, then try again.</p>
          </div>
        ) : !households.data ? (
          <Loading />
        ) : !household ? (
          <Welcome onCreated={(id) => { selectHousehold(id); onDataChanged(); navigate("readings"); }} />
        ) : (
          <current.component key={household.id} household={household} version={version}
            onDataChanged={onDataChanged} navigate={navigate} />
        )}
        <p className="disclaimer">
          Rupee amounts are estimates from the tariff file in the project, which still holds placeholder rates. They are not an official bill.
        </p>
      </main>
    </div>
  );
}

function HouseholdSwitcher({ households, selected, onSelect, onCreated }: {
  households: Household[];
  selected: Household;
  onSelect: (id: number) => void;
  onCreated: (id: number) => void;
}) {
  const [adding, setAdding] = useState(false);
  return (
    <div className="switcher">
      <label className="field">
        <span className="field-label">Household</span>
        <select value={selected.id} onChange={(e) => onSelect(Number(e.target.value))}>
          {households.map((h) => <option key={h.id} value={h.id}>{h.name}</option>)}
        </select>
      </label>
      {adding ? (
        <CreateHousehold compact onCreated={(id) => { setAdding(false); onCreated(id); }} onCancel={() => setAdding(false)} />
      ) : (
        <button type="button" className="link-button" onClick={() => setAdding(true)}>+ New household</button>
      )}
    </div>
  );
}

function Welcome({ onCreated }: { onCreated: (id: number) => void }) {
  return (
    <div className="narrow welcome">
      <h1>Know your bill before it arrives</h1>
      <p className="muted">
        Voltix forecasts your month-end electricity use from daily readings, shows which slab you will land in,
        and suggests how to stay in a cheaper one.
      </p>
      <CreateHousehold onCreated={onCreated} />
      <p className="footnote">Want sample data? Run <code>python -m api.seed_demo</code> and reload this page.</p>
    </div>
  );
}

function CreateHousehold({ onCreated, onCancel, compact = false }: {
  onCreated: (id: number) => void;
  onCancel?: () => void;
  compact?: boolean;
}) {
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
      setError(e instanceof Error ? e.message : String(e));
      setBusy(false);
    }
  }

  return (
    <form className="form" onSubmit={submit}>
      <Field label={compact ? "Name" : "Name your household"}>
        <input required maxLength={100} autoFocus={compact} placeholder="e.g. Home in Lahore" value={name} onChange={(e) => setName(e.target.value)} />
      </Field>
      <div className="button-row">
        <button type="submit" className="button primary" disabled={busy || !name.trim()}>{busy ? "Creating…" : "Create"}</button>
        {onCancel && <button type="button" className="button ghost" onClick={onCancel}>Cancel</button>}
      </div>
      {error && <Notice tone="critical">{error}</Notice>}
    </form>
  );
}

import { useCallback, useEffect, useRef, useState } from "react";

export interface AsyncState<T> {
  data: T | undefined;
  error: string | undefined;
  loading: boolean;
  reload: () => void;
}

interface Result<T> {
  key: string;
  data?: T;
  error?: string;
}

/**
 * Run `load` whenever `deps` change. While a reload runs, the previous answer for the
 * same deps stays visible; an answer for other deps (another household) is never shown,
 * and answers that arrive after a newer request started are ignored.
 * With `keepPrevious`, the last answer stays visible even while other deps load (for live inputs).
 */
export function useAsync<T>(load: () => Promise<T>, deps: readonly unknown[], keepPrevious = false): AsyncState<T> {
  const key = JSON.stringify(deps);
  const [result, setResult] = useState<Result<T>>({ key: "" });
  const [loading, setLoading] = useState(true);
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let current = true;
    setLoading(true);
    load().then(
      (data) => current && setResult({ key, data }),
      (error: unknown) => current && setResult({ key, error: error instanceof Error ? error.message : String(error) }),
    ).finally(() => current && setLoading(false));
    return () => {
      current = false;
    };
    // `load` is a new function on every render; `key` and `attempt` say when to run it again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, attempt]);

  const reload = useCallback(() => setAttempt((n) => n + 1), []);
  const same = keepPrevious || result.key === key;
  return { data: same ? result.data : undefined, error: same ? result.error : undefined, loading, reload };
}

/** `value`, but only after it has stopped changing for `delay` ms. */
export function useDebounced<T>(value: T, delay = 200): T {
  const [settled, setSettled] = useState(value);
  useEffect(() => {
    const timer = window.setTimeout(() => setSettled(value), delay);
    return () => window.clearTimeout(timer);
  }, [value, delay]);
  return settled;
}

export type ThemeChoice = "system" | "light" | "dark";
const THEME_KEY = "voltix.theme";

/** Light, dark or follow the system; stored in localStorage and applied as <html data-theme>. */
export function useTheme(): [ThemeChoice, (choice: ThemeChoice) => void] {
  const [choice, setChoice] = useState<ThemeChoice>(() => {
    const saved = localStorage.getItem(THEME_KEY);
    return saved === "light" || saved === "dark" ? saved : "system";
  });
  useEffect(() => {
    const root = document.documentElement;
    if (choice === "system") {
      root.removeAttribute("data-theme");
      localStorage.removeItem(THEME_KEY);
    } else {
      root.dataset.theme = choice;
      localStorage.setItem(THEME_KEY, choice);
    }
  }, [choice]);
  return [choice, setChoice];
}

/** Call `handler` for a single-key shortcut, unless the user is typing in a field or a dialog is open. */
export function useShortcut(keys: string[], handler: (key: string) => void) {
  const latest = useRef(handler);
  latest.current = handler;
  const joined = keys.join("");
  useEffect(() => {
    function onKey(event: KeyboardEvent) {
      if (event.metaKey || event.ctrlKey || event.altKey || event.repeat) return;
      const target = event.target as HTMLElement | null;
      if (target?.closest("input, textarea, select, [contenteditable], dialog[open]")) return;
      if (joined.includes(event.key.toLowerCase()) && event.key.length === 1) {
        event.preventDefault();
        latest.current(event.key.toLowerCase());
      }
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [joined]);
}

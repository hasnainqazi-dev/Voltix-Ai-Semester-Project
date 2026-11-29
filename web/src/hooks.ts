import { useCallback, useEffect, useState } from "react";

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
 */
export function useAsync<T>(load: () => Promise<T>, deps: readonly unknown[]): AsyncState<T> {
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
  const same = result.key === key;
  return { data: same ? result.data : undefined, error: same ? result.error : undefined, loading, reload };
}

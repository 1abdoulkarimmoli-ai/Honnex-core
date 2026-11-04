import { useCallback, useEffect, useRef, useState } from "react";
import { toUserMessage } from "./errors";

/** Charge des données ; une réponse tardive d'une requête obsolète (deps changées, démontage) est ignorée. */
export function useAsync<T>(fn: () => Promise<T>, deps: unknown[]) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [loading, setLoading] = useState(true);
  const requestId = useRef(0);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const run = useCallback(fn, deps);
  // Invalide toute requête en cours (appelé au changement de dépendances et au démontage).
  const invalidate = useCallback(() => { requestId.current += 1; }, []);
  const reload = useCallback(async () => {
    requestId.current += 1;
    const id = requestId.current;
    setLoading(true); setError(null);
    try {
      const result = await run();
      if (id === requestId.current) setData(result);
    } catch (e) {
      if (id === requestId.current) setError(e);
    } finally {
      if (id === requestId.current) setLoading(false);
    }
  }, [run]);
  useEffect(() => {
    void reload();
    return invalidate;
  }, [reload, invalidate]);
  return { data, error, errorMessage: error ? toUserMessage(error) : null, loading, reload };
}

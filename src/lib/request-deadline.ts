/* A bounded fetch for every Supabase request.

   Master 34 defect: with an unreachable or very slow database, a page's server-side read never
   settled. Next kept streaming loading.tsx, so the customer sat on the branded "Loading store…"
   screen indefinitely — which is worse than the blank screen it replaced, because it looks like
   the site is working.

   The storefront already distinguishes an outage from an empty catalogue and renders an honest
   "temporarily unavailable" state. It just never got the chance, because nothing ever failed.
   Giving every request a deadline turns a hang into that existing, honest state.

   Pure and dependency-free so the behaviour is unit-tested directly. */

export const DEFAULT_DEADLINE_MS = 8000;

export function deadlineMs(env: Record<string, string | undefined> = process.env): number {
  const raw = env.SUPABASE_TIMEOUT_MS?.trim();
  if (!raw) return DEFAULT_DEADLINE_MS;
  const value = Number(raw);
  // A nonsense value must not silently disable the deadline, which is the bug this exists to stop.
  if (!Number.isFinite(value) || value < 500 || value > 120000) return DEFAULT_DEADLINE_MS;
  return Math.round(value);
}

export class DatabaseTimeout extends Error {
  constructor(ms: number) {
    super(`Database did not respond within ${ms}ms`);
    this.name = 'DatabaseTimeout';
  }
}

/* Wraps a fetch so every request aborts at the deadline.

   An AbortSignal supplied by the caller is respected as well: whichever fires first wins, and the
   caller's own abort is never reported as a timeout. */
export function withDeadline(
  inner: typeof fetch,
  ms: number = DEFAULT_DEADLINE_MS,
): typeof fetch {
  return async function deadlineFetch(input: RequestInfo | URL, init?: RequestInit) {
    const controller = new AbortController();
    const caller = init?.signal ?? null;

    if (caller?.aborted) return inner(input, init);
    const onCallerAbort = () => controller.abort(caller?.reason);
    caller?.addEventListener('abort', onCallerAbort, {once: true});

    let timedOut = false;
    const timer = setTimeout(() => {timedOut = true; controller.abort();}, ms);

    try {
      return await inner(input, {...init, signal: controller.signal});
    } catch (error) {
      if (timedOut) throw new DatabaseTimeout(ms);
      throw error;
    } finally {
      clearTimeout(timer);
      caller?.removeEventListener('abort', onCallerAbort);
    }
  } as typeof fetch;
}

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
    const caller = init?.signal ?? (input instanceof Request ? input.signal : null);
    if (caller?.aborted) return inner(input, init);

    // Supabase JSON consumers read after fetch resolves. Keep the original deadline
    // active until the last byte, including for transports that ignore abort().
    const onAbort = () => controller.abort(caller?.reason);
    caller?.addEventListener('abort', onAbort, {once:true});
    const timer = setTimeout(() => controller.abort(new DatabaseTimeout(ms)), ms);
    const signal = controller.signal;
    let abortPending!: () => void;
    const aborted = new Promise<never>((_,reject) => {
      abortPending=()=>reject(signal.reason);
      signal.addEventListener('abort',abortPending,{once:true});
    });
    const clear = () => {
      clearTimeout(timer);
      caller?.removeEventListener('abort',onAbort);
      signal.removeEventListener('abort',abortPending);
    };
    try {
      const res=await Promise.race([inner(input,{...init,signal}),aborted]);
      if (!res.body) {clear();return res;}
      const reader=res.body.getReader();
      let stop!:()=>void;
      const finish=()=>{clear();signal.removeEventListener('abort',stop);};
      const stream=new ReadableStream<Uint8Array>({
        start(target){
          stop=()=>{
            finish();
            target.error(signal.reason);
            void reader.cancel(signal.reason).catch(()=>{});
          };
          signal.addEventListener('abort',stop,{once:true});
          if(signal.aborted)stop();
        },
        async pull(target){
          try{
            const chunk=await reader.read();
            if(signal.aborted)return;
            if(chunk.done){finish();target.close();}
            else target.enqueue(chunk.value);
          }catch(error){finish();if(!signal.aborted)target.error(error);}
        },
        cancel(reason){finish();return reader.cancel(reason);}
      });
      return new Response(stream,{headers:res.headers,status:res.status,statusText:res.statusText});
    } catch(error) {
      clear();
      throw signal.aborted?signal.reason:error;
    }
  } as typeof fetch;
}

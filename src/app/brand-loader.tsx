/* The recurring page-loading animation.

   Deliberately separate from <Splash>, which is the once-per-session welcome. This one appears
   whenever the application is actually waiting — a streaming route, a pending navigation — and
   ends when the content arrives, never on a timer of its own.

   It is presentational and has no hooks, so route-level loading.tsx files (server components)
   can render it directly, and RouteProgress can reuse it for the client-side overlay. */
export default function BrandLoader({
  label = 'Loading',
  logo = '/branding/pratap-mark-transparent.webp',
  overlay = false,
}: {label?: string; logo?: string; overlay?: boolean}) {
  return (
    <div
      className={overlay ? 'pt-brandload pt-brandload-overlay' : 'pt-brandload'}
      role="status"
      aria-live="polite"
      /* Inline, because a streamed loading state can paint before the stylesheet applies in
         development. Without this the loading screen briefly rendered as a short panel. */
      style={overlay ? {
        position: 'fixed', inset: 0, zIndex: 95, display: 'grid', placeItems: 'center',
        minHeight: '100dvh', margin: 0, borderRadius: 0, overflow: 'hidden',
        background: 'linear-gradient(135deg,#0a1c33 0%,#102a4c 52%,#0a1c33 100%)', color: '#fff',
      } : undefined}
    >
      <div className="pt-brandload-lines" aria-hidden="true">
        {[0, 1, 2, 3].map(n => <i key={n} className={'pt-brandload-line pt-brandload-line-' + n} />)}
      </div>
      <div className="pt-brandload-core">
        <img className="pt-brandload-logo" src={logo} alt="" referrerPolicy="no-referrer" />
        <strong className="pt-brandload-word">NEW PRATAP TOOL &amp; ABRASIVE</strong>
        <span className="pt-brandload-bar" aria-hidden="true"><i /></span>
        <span className="pt-brandload-label">{label}…</span>
      </div>
    </div>
  );
}

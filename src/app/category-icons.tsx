import {categoryIconKey, categoryTint, type IconKey} from '../lib/category-icon-core';

/* Original line-art for the category tiles.

   Drawn here rather than sourced, so nothing depends on a manufacturer's imagery and the set
   stays consistent: one 48-unit grid, one stroke weight, round caps and joins. They have to stay
   legible at about 40px, which is the size the tile renders them at, so detail is deliberately
   sparse. */

const S = {fill: 'none', stroke: 'currentColor', strokeWidth: 2, strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const};

const PATHS: Record<IconKey, React.ReactNode> = {
  // Corded drill: body, grip, chuck and bit.
  drill: <>
    <path d="M8 16h18v11H8z" {...S}/>
    <path d="M26 19h7l5 3-5 3h-7" {...S}/>
    <path d="M38 22h6" {...S}/>
    <path d="M13 27v8l-4 5" {...S}/>
    <path d="M8 20H4" {...S}/>
  </>,
  // Angle grinder: body with a guarded disc.
  grinder: <>
    <path d="M6 18h16v10H6z" {...S}/>
    <path d="M22 23h5" {...S}/>
    <circle cx="35" cy="23" r="9" {...S}/>
    <path d="M35 32a9 9 0 0 0 9-9" {...S} strokeWidth={3}/>
    <circle cx="35" cy="23" r="2" {...S}/>
  </>,
  // Circular blade with teeth.
  cutting: <>
    <circle cx="24" cy="24" r="13" {...S}/>
    <circle cx="24" cy="24" r="3" {...S}/>
    <path d="M24 11v4M24 33v4M11 24h4M33 24h4M15 15l3 3M30 30l3 3M33 15l-3 3M18 30l-3 3" {...S}/>
  </>,
  // Screw and bolt head.
  fastening: <>
    <path d="M14 8v22l-4 6 4 6" {...S}/>
    <path d="M10 13h8M10 19h8M10 25h8" {...S}/>
    <path d="M30 14h12l-3 6 3 6H30l3-6z" {...S}/>
    <path d="M36 26v14" {...S}/>
  </>,
  // Spanner over a wheel.
  automotive: <>
    <circle cx="19" cy="29" r="10" {...S}/>
    <circle cx="19" cy="29" r="3" {...S}/>
    <path d="M38 9a6 6 0 0 0-8 8L20 27l3 3 10-10a6 6 0 0 0 8-8l-4 4-4-1-1-4z" {...S}/>
  </>,
  // Orbital sander with a dust skirt.
  sanding: <>
    <path d="M12 12h18a5 5 0 0 1 5 5v7H12z" {...S}/>
    <path d="M9 24h30v6H9z" {...S}/>
    <path d="M12 30v4M20 30v4M28 30v4M36 30v4" {...S}/>
    <path d="M35 14h5" {...S}/>
  </>,
  // Spray gun.
  painting: <>
    <path d="M8 18h16l6 5-6 5H8z" {...S}/>
    <path d="M14 28v7h8" {...S}/>
    <path d="M18 10h8v8h-8z" {...S}/>
    <path d="M33 19l6-3M33 23h7M33 27l6 3" {...S}/>
  </>,
  // Pressure washer lance with spray.
  cleaning: <>
    <path d="M8 30l14-14 4 4-14 14z" {...S}/>
    <path d="M8 30l-2 6 6-2" {...S}/>
    <path d="M26 20l6-6" {...S}/>
    <path d="M34 10c3 0 5 2 5 5M38 18c3 0 5 2 5 5M30 6c3 0 5 2 5 5" {...S}/>
  </>,
  // Hand saw over a board.
  woodworking: <>
    <path d="M6 32h36" {...S}/>
    <path d="M6 38h36" {...S}/>
    <path d="M10 24l22-12 4 6-22 12z" {...S}/>
    <path d="M12 23l2 3 3-4 2 3 3-4 2 3 3-4 2 3" {...S} strokeWidth={1.5}/>
  </>,
  // Compressor tank with gauge.
  pneumatic: <>
    <rect x="8" y="18" width="24" height="16" rx="8" {...S}/>
    <path d="M14 34v6M26 34v6" {...S}/>
    <circle cx="36" cy="14" r="6" {...S}/>
    <path d="M36 11v3l2 2" {...S}/>
    <path d="M32 20l-4 2" {...S}/>
  </>,
  // Welding torch with an arc.
  welding: <>
    <path d="M10 38l16-16" {...S}/>
    <path d="M24 16l8 8-4 4-8-8z" {...S}/>
    <path d="M32 24l6-6" {...S}/>
    <path d="M36 8l-3 6 5-1-3 6" {...S}/>
    <path d="M8 40l4-4" {...S} strokeWidth={3}/>
  </>,
  // Tape measure.
  measuring: <>
    <path d="M6 30h36v8H6z" {...S}/>
    <path d="M12 30v-4M18 30v-6M24 30v-4M30 30v-6M36 30v-4" {...S}/>
    <circle cx="14" cy="16" r="7" {...S}/>
    <path d="M21 16h14v6" {...S}/>
  </>,
  // Safety helmet.
  safety: <>
    <path d="M8 30a16 16 0 0 1 32 0z" {...S}/>
    <path d="M6 30h36v5H6z" {...S}/>
    <path d="M19 15v-3h10v3" {...S}/>
    <path d="M24 14v16" {...S}/>
  </>,
  // Abrasive disc, edge on.
  abrasive: <>
    <ellipse cx="24" cy="24" rx="16" ry="7" {...S}/>
    <ellipse cx="24" cy="24" rx="4" ry="2" {...S}/>
    <path d="M8 24v4c0 3.9 7.2 7 16 7s16-3.1 16-7v-4" {...S}/>
  </>,
  // Bolt and nut.
  hardware: <>
    <path d="M16 12l7-4 7 4v8l-7 4-7-4z" {...S}/>
    <circle cx="23" cy="16" r="3" {...S}/>
    <path d="M20 24h6v16h-6z" {...S}/>
    <path d="M20 30h6M20 35h6" {...S}/>
    <path d="M34 28h8v8h-8z" {...S}/>
  </>,
  // Battery and bolt: cordless power.
  power: <>
    <rect x="8" y="16" width="26" height="16" rx="3" {...S}/>
    <path d="M34 21h4v6h-4" {...S}/>
    <path d="M22 18l-6 8h6l-2 6 7-9h-6z" {...S}/>
  </>,
  // Toolbox: the fallback.
  toolbox: <>
    <path d="M6 20h36v18H6z" {...S}/>
    <path d="M16 20v-5a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v5" {...S}/>
    <path d="M6 28h36" {...S}/>
    <path d="M20 24h8" {...S}/>
  </>,
};

/* Rendered in the tile when no approved photograph exists for the category. It is honest
   decoration, not a claim about a product. */
export default function CategoryIcon({name, slug = '', size = 40}: {name: string; slug?: string; size?: number}) {
  const key = categoryIconKey(name, slug);
  return (
    <svg viewBox="0 0 48 48" width={size} height={size} aria-hidden="true" focusable="false"
      className="pt-cat-icon" style={{color: categoryTint(key)}}>
      {PATHS[key]}
    </svg>
  );
}

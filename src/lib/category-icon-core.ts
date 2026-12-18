/* Which drawn icon belongs to a category.

   The storefront fell back to a single gear glyph for every category, so twelve tiles rendered
   identically and the page read as unfinished. Matching is on keywords rather than exact slugs,
   because the owner names categories freely and a new one should still get a sensible icon
   instead of the generic fallback.

   Pure and unit-tested: the matcher is the thing that can quietly regress, not the artwork. */

export type IconKey =
  | 'drill' | 'grinder' | 'cutting' | 'fastening' | 'automotive' | 'sanding'
  | 'painting' | 'cleaning' | 'woodworking' | 'pneumatic' | 'welding'
  | 'measuring' | 'safety' | 'abrasive' | 'hardware' | 'power' | 'toolbox';

/* Ordered: the first match wins, so a compound name like "Drilling and demolition" resolves on
   its leading, more specific word rather than on a later generic one. */
const RULES: [IconKey, RegExp][] = [
  ['drill', /\b(drill|drilling|demolition|hammer|rotary|breaker|chisel|impact)\b/],
  ['grinder', /\b(grind|grinder|grinding|angle\s*grinder|bench\s*grinder)\b/],
  ['cutting', /\b(cut|cutter|cutting|saw|blade|shear|metal\s*cut)\b/],
  ['woodworking', /\b(wood|woodwork|woodworking|router|planer|jigsaw|carpentry|timber)\b/],
  ['fastening', /\b(fasten|fastening|screw|screwdriver|driver|wrench|nut|bolt|rivet|torque)\b/],
  ['automotive', /\b(auto|automotive|car|vehicle|garage|workshop\s*auto|tyre|tire)\b/],
  ['sanding', /\b(sand|sander|sanding|finish|finishing|polish|polisher|buff)\b/],
  ['painting', /\b(paint|painting|spray|heat\s*gun|blower|coating)\b/],
  ['cleaning', /\b(clean|cleaning|washer|vacuum|pressure\s*wash|blow)\b/],
  ['pneumatic', /\b(pneumatic|air|compressor|nailer|stapler)\b/],
  ['welding', /\b(weld|welding|solder|torch|plasma|inverter)\b/],
  ['measuring', /\b(measure|measuring|level|laser|tape|gauge|caliper)\b/],
  ['safety', /\b(safety|protect|protection|glove|helmet|goggle|mask|ppe)\b/],
  ['abrasive', /\b(abrasive|abrasives|disc|wheel|emery|sanding\s*disc|flap)\b/],
  ['hardware', /\b(hardware|fitting|fittings|hinge|clamp|vice|vise)\b/],
  ['power', /\b(power\s*tool|powertool|cordless|battery|electric)\b/],
];

/* Matches on the category name and slug together, so either can carry the signal. */
export function categoryIconKey(name: string, slug = ''): IconKey {
  const text = `${name ?? ''} ${slug ?? ''}`.toLowerCase().replace(/[-_/]+/g, ' ');
  for (const [key, pattern] of RULES) if (pattern.test(text)) return key;
  return 'toolbox';
}

/* A stable tint per icon so tiles are distinguishable at a glance without being a rainbow.
   All of these sit in the approved navy-to-steel range, with red reserved for actions. */
const TINTS: Record<IconKey, string> = {
  drill: '#13365e', grinder: '#1b4a7a', cutting: '#16406b', fastening: '#1f5286',
  automotive: '#123152', sanding: '#1b4a7a', painting: '#16406b', cleaning: '#1f5286',
  woodworking: '#123152', pneumatic: '#1b4a7a', welding: '#13365e', measuring: '#16406b',
  safety: '#1f5286', abrasive: '#123152', hardware: '#13365e', power: '#1b4a7a',
  toolbox: '#16406b',
};

export const categoryTint = (key: IconKey) => TINTS[key] ?? TINTS.toolbox;

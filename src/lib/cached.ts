import {cache} from 'react';
import {unstable_cache} from 'next/cache';

/* Two kinds of caching, kept apart because they have different risks.

   A storefront page rendered 15 Supabase queries, and two of those were duplicates: the layout
   and the page each called content(), and two components each loaded the product list. Every
   duplicate is a full round trip to Supabase from Vercel, so the page waited for work it had
   already done.

   `perRequest` removes duplicates within one render. It cannot serve stale data — the cache lives
   and dies with the request — so it is safe on anything.

   `shared` keeps a result between requests for a few seconds. That is a real staleness trade, so
   it is only for reads an owner changes rarely: branding, categories, brands, display settings.
   Never for stock, prices or orders. Each entry carries a tag so a write can revalidate it
   immediately rather than waiting out the window. */

export const perRequest = cache;

/* Short by design. Long enough to collapse the burst of reads a single page view causes across
   its components, short enough that an owner editing content sees it without wondering. */
export const STOREFRONT_TTL_SECONDS = 60;

export function shared<A extends unknown[], R>(
  fn: (...args: A) => Promise<R>,
  key: string,
  {seconds = STOREFRONT_TTL_SECONDS, tags = []}: {seconds?: number; tags?: string[]} = {},
) {
  // Deduplicated within the request as well, so a cache miss is still fetched only once.
  return perRequest(unstable_cache(fn, [key], {revalidate: seconds, tags: [key, ...tags]}));
}

/* Tags used by the storefront, so an admin save can drop exactly what it changed. */
export const STOREFRONT_TAGS = {
  content: 'storefront-content',
  taxonomy: 'storefront-taxonomy',
  settings: 'storefront-settings',
} as const;

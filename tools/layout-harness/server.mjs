// LAYOUT HARNESS — NOT A DATABASE, NOT AN INTEGRATION TEST.
//
// Serves a small PostgREST-shaped subset over fixture rows so the storefront can be
// rendered and screenshotted at real breakpoints without a Supabase project.
//
// Model, brand, category and reference price values come from private-catalogue/catalogue.json
// (the client's own price sheets). STOCK AND SELLING PRICES ARE FIXTURES, marked below.
// Nothing this server returns is business data and nothing it does proves an integration works.
import {createServer} from 'node:http';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {dirname, join} from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const catalogue = JSON.parse(readFileSync(join(root, 'private-catalogue', 'catalogue.json'), 'utf8'));

const FIXTURE_STOCK = [12, 0, 7, 25, 3, 0, 18, 44, 9, 6];      // fixture
const slug = (s) => String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const uuid = (n) => `000000${n}`.slice(-6).padStart(8, '0') + '-0000-4000-8000-' + String(n).padStart(12, '0');

const brandNames = [...new Set(catalogue.products.map((p) => p.brand))];
const categoryNames = [...new Set(catalogue.products.map((p) => p.category).filter(Boolean))];

const shop_brands = brandNames.map((name, i) => ({
  id: uuid(100 + i), name, slug: slug(name), logo_url: null, active: true, display_order: i,
}));
const shop_categories = categoryNames.map((name, i) => ({
  id: uuid(200 + i), name, slug: slug(name), parent_id: null, active: true, display_order: i,
}));

const catalogue_references = catalogue.products.map((p, i) => ({
  id: uuid(1000 + i),
  candidate_key: p.catalogue_key,
  brand: p.brand,
  model: p.model,
  name: p.product_name,
  category: p.category ?? 'Tools',
  image_path: null,                                             // 127/169 genuinely have no approved photograph
  visible: true,
}));

// A published subset so grids, prices and buy controls render. Prices are the client's own
// reference price sheet figures; stock is a fixture cycle.
const products = catalogue.products.slice(0, 48).map((p, i) => {
  const exGst = p.reference_price_ex_gst ?? 1800 + i * 50;
  const paise = Math.round(exGst * (1 + (p.gst_percent ?? 18) / 100)) * 100;
  return {
    id: uuid(2000 + i),
    sku: p.proposed_sku,
    name: p.product_name,
    description: `${p.brand} ${p.model} · ${p.category ?? 'Tools'}`,
    price_paise: paise,
    stock: FIXTURE_STOCK[i % FIXTURE_STOCK.length],
    category: p.category ?? 'Tools',
    subcategory: null,
    gallery: [],
    created_at: new Date(Date.now() - i * 86400000).toISOString(),
    published_at: new Date(Date.now() - i * 86400000).toISOString(),
    reference_mrp_paise: i % 3 === 0 ? Math.round(paise * 1.18) : null,
    specifications: [
      {label: 'Brand', value: p.brand},
      {label: 'Model', value: p.model},
    ],
    specification_images: [],
    variant_group: null,
    variant_label: null,
    product_video_url: null,
    brand_id: shop_brands.find((b) => b.name === p.brand)?.id ?? null,
    category_id: shop_categories.find((c) => c.name === p.category)?.id ?? null,
    model_number: p.model,
    owner_featured: i < 6,
    active: true,
  };
});

const tables = {
  products,
  shop_brands,
  shop_categories,
  catalogue_references,
  carts: [],
  shop_combos: [],
  storefront_campaigns: [],
  category_artwork: [],
  storefront_content: [{
    id: true,
    headline: 'POWER TOOLS BUILT FOR WORK',
    message: 'Bosch, Makita, Eastman and more — sold and serviced in Ghaziabad since 1998.',
    logo_url: '/branding/pratap-logo.jpg',
    support_email: 'sales@example.invalid',
    support_phone: '+91 00000 00000',
    business_address: 'Ghaziabad, Uttar Pradesh',
    hero_video_url: null,
    hero_poster_url: null,
  }],
  marketplace_settings: [{
    id: true,
    settings: {motion: true, splash: true, live: true, reviews: true},
  }],
};

const rpc = {
  save_cart_revision: (body) => {
    const row = tables.carts.find(c => c.id === body.cid);
    if (!row) return null;
    if (row.revision !== body.expected)
      return {conflict: true, items: row.items, revision: row.revision, reason: 'Cart updated elsewhere. Review it and try again.'};
    row.items = Array.isArray(body.next_items) ? body.next_items : [];
    row.revision = randomUUID();
    return {conflict: false, items: row.items, revision: row.revision};
  },
  marketplace_ratings: () => [],
  live_activity: () => [],
};

function applyFilter(rows, key, raw) {
  const [op, ...rest] = String(raw).split('.');
  const value = rest.join('.');
  const coerce = (v) => (v === 'null' ? null : v === 'true' ? true : v === 'false' ? false : v);
  switch (op) {
    case 'eq': return rows.filter((r) => String(r[key]) === String(coerce(value)));
    case 'neq': return rows.filter((r) => String(r[key]) !== String(coerce(value)));
    case 'is': return rows.filter((r) => r[key] === coerce(value));
    case 'not': {
      const [innerOp, ...innerRest] = rest;
      const innerVal = coerce(innerRest.join('.'));
      if (innerOp === 'is') return rows.filter((r) => r[key] !== innerVal);
      return rows.filter((r) => String(r[key]) !== String(innerVal));
    }
    case 'in': {
      const set = new Set(value.replace(/^\(|\)$/g, '').split(',').map((v) => v.replace(/^"|"$/g, '')));
      return rows.filter((r) => set.has(String(r[key])));
    }
    case 'lte': return rows.filter((r) => r[key] != null && r[key] <= value);
    case 'gte': return rows.filter((r) => r[key] != null && r[key] >= value);
    case 'lt': return rows.filter((r) => r[key] != null && r[key] < value);
    case 'gt': return rows.filter((r) => r[key] != null && r[key] > value);
    default: return rows;
  }
}

const delayMs = Number(process.env.HARNESS_DELAY_MS || 0);
const REQUEST_LOG = [];
const server = createServer(async (req, res) => {
  if (req.url.startsWith('/__count')) { const n = REQUEST_LOG.length; const list = REQUEST_LOG.slice(); REQUEST_LOG.length = 0; res.writeHead(200,{'content-type':'application/json'}); return res.end(JSON.stringify({count:n, paths:list})); }
  REQUEST_LOG.push(req.url.split('?')[0].replace('/rest/v1/',''));
  if (delayMs) await new Promise(r => setTimeout(r, delayMs));
  const url = new URL(req.url, 'http://127.0.0.1');
  const send = (code, body) => {
    const text = JSON.stringify(body);
    res.writeHead(code, {
      'content-type': 'application/json',
      'content-range': `0-${Math.max(0, (Array.isArray(body) ? body.length : 1) - 1)}/*`,
      'access-control-allow-origin': '*',
    });
    res.end(text);
  };

  if (req.method === 'OPTIONS') { res.writeHead(204); return res.end(); }

  const rpcMatch = url.pathname.match(/^\/rest\/v1\/rpc\/([a-z_]+)$/);
  if (rpcMatch) {
    const fn = rpc[rpcMatch[1]];
    if (!fn) return send(404, {message: 'function not in harness'});
    let raw = '';
    req.on('data', c => {raw += c;});
    return req.on('end', () => {
      let body = {};
      try {body = raw ? JSON.parse(raw) : {};} catch {}
      send(200, fn(body));
    });
  }

  const tableMatch = url.pathname.match(/^\/rest\/v1\/([a-z_]+)$/);
  if (!tableMatch) return send(404, {message: 'not in harness'});
  const name = tableMatch[1];
  if (!(name in tables)) return send(200, []);
  if (req.method === 'POST' && name === 'carts') {
    let raw = '';
    req.on('data', c => {raw += c;});
    return req.on('end', () => {
      let body = {};
      try {body = raw ? JSON.parse(raw) : {};} catch {}
      const rows = Array.isArray(body) ? body : [body];
      for (const r of rows) {
        if (!r || !r.id) continue;
        if (!tables.carts.some(c => c.id === r.id)) tables.carts.push({id: r.id, items: [], revision: randomUUID()});
      }
      send(201, []);
    });
  }
  if (req.method !== 'GET') return send(200, []);

  let rows = tables[name].slice();
  let orders = [];
  for (const [key, raw] of url.searchParams) {
    if (key === 'select' || key === 'or' || key === 'and') continue;
    if (key === 'order') { orders.push(raw); continue; }
    if (key === 'limit') { continue; }
    if (key === 'offset') { continue; }
    rows = applyFilter(rows, key, raw);
  }
  for (const spec of orders.reverse()) {
    const [col, ...mods] = spec.split('.');
    const desc = mods.includes('desc');
    rows.sort((a, b) => {
      const x = a[col], y = b[col];
      if (x === y) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return (x > y ? 1 : -1) * (desc ? -1 : 1);
    });
  }

  const range = req.headers.range;
  if (range) {
    const [from, to] = String(range).split('-').map(Number);
    rows = rows.slice(from, to + 1);
  }
  const limit = Number(url.searchParams.get('limit') || 0);
  if (limit) rows = rows.slice(0, limit);

  const single = String(req.headers.accept || '').includes('pgrst.object');
  if (single) {
    if (!rows.length) return send(406, {message: 'no rows'});
    return send(200, rows[0]);
  }
  return send(200, rows);
});

const port = Number(process.env.HARNESS_PORT || 54321);
server.listen(port, '127.0.0.1', () => {
  console.log(`[layout-harness] PostgREST-shaped fixture server on http://127.0.0.1:${port}`);
  console.log('[layout-harness] Fixture data only. Not a database. Proves rendering, not integrations.');
});

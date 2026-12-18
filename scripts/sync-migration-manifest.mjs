#!/usr/bin/env node
/* Regenerate the migration manifest from the migrations directory.
 *
 * The expected schema version used to be written by hand in four places. It drifted: the launch
 * dashboard still expected 59 after 060, 061 and 062 had shipped, so a fully migrated workspace
 * was reported as behind. The manifest is now the single source, generated here and checked by
 * tests/migration-manifest.test.mjs, so adding a migration without running this fails the suite
 * rather than quietly misreporting readiness.
 *
 *   node scripts/sync-migration-manifest.mjs            rewrite the manifest
 *   node scripts/sync-migration-manifest.mjs --check    exit non-zero if it is stale
 */
import {readdirSync, readFileSync, writeFileSync} from 'node:fs';
import {join, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const dir = join(root, 'supabase', 'migrations');
const target = join(root, 'src', 'lib', 'migration-manifest.ts');

const names = readdirSync(dir).filter(n => /^\d{3}_.*\.sql$/.test(n)).sort();

if (!names.length) {
  console.error('No migrations found; refusing to write an empty manifest.');
  process.exit(1);
}
names.forEach((name, i) => {
  const expected = String(i + 1).padStart(3, '0');
  if (!name.startsWith(expected + '_')) {
    console.error(`Migration sequence breaks at ${name}; expected ${expected}_*.sql`);
    process.exit(1);
  }
});

const body = `/* GENERATED FILE — do not edit by hand.
   Run: node scripts/sync-migration-manifest.mjs

   The one place the expected schema version is recorded. The launch dashboard, the fresh-install
   builder and the test suite all read it from here, so they cannot disagree with each other or
   with the migrations directory. */

export const MIGRATIONS = [
${names.map(n => `  '${n}',`).join('\n')}
] as const;

export const MIGRATION_COUNT = MIGRATIONS.length;
export const LATEST_MIGRATION = MIGRATIONS[MIGRATIONS.length - 1];
`;

if (process.argv.includes('--check')) {
  let current = '';
  try {current = readFileSync(target, 'utf8');} catch {/* missing counts as stale */}
  // Git on Windows can check out the generated TypeScript file with CRLF.
  // Compare its logical lines without changing any migration SQL or checksums.
  if (current.replace(/\r\n/g, '\n') !== body) {
    console.error('Migration manifest is stale. Run: node scripts/sync-migration-manifest.mjs');
    process.exit(1);
  }
  console.log(`Manifest is current: ${names.length} migrations.`);
  process.exit(0);
}

writeFileSync(target, body);
console.log(`Manifest written: ${names.length} migrations, latest ${names[names.length - 1]}`);

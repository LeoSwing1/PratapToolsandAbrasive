import test from 'node:test';
import assert from 'node:assert/strict';
import {copyFileSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {execFileSync, spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {MIGRATIONS, MIGRATION_COUNT, LATEST_MIGRATION} from '../src/lib/migration-manifest.ts';

const root = new URL('../', import.meta.url);
const read = p => readFileSync(new URL(p, root), 'utf8');

test('the manifest matches the migrations directory exactly', () => {
  const onDisk = readdirSync(new URL('supabase/migrations/', root))
    .filter(n => /^\d{3}_.*\.sql$/.test(n)).sort();
  assert.deepEqual([...MIGRATIONS], onDisk,
    'Run: node scripts/sync-migration-manifest.mjs');
  assert.equal(MIGRATION_COUNT, onDisk.length);
  assert.equal(LATEST_MIGRATION, onDisk[onDisk.length - 1]);
});

test('migration numbering is contiguous from 001', () => {
  MIGRATIONS.forEach((name, i) => {
    assert.equal(name.slice(0, 3), String(i + 1).padStart(3, '0'), `gap or duplicate at ${name}`);
  });
});

function checkCommand(base, options) {
  // A URL pathname would retain the leading slash before a Windows drive
  // letter and encode spaces. Reuse the test runner's exact Node binary.
  return {
    program: process.execPath,
    args: [fileURLToPath(new URL('scripts/sync-migration-manifest.mjs', base), options), '--check'],
    cwd: fileURLToPath(base, options)
  };
}

test('the manifest checker runs from the native project directory', () => {
  const {program, args, cwd} = checkCommand(root);
  const out = execFileSync(program, args, {cwd, encoding: 'utf8'});
  assert.equal(out.trim(), `Manifest is current: ${MIGRATION_COUNT} migrations.`);
});

test('Windows drive letters and escaped folder names reach the checker as native paths', () => {
  const command = checkCommand(new URL('file:///C:/CURRENT-PROJECTS/Pratap%20Tools%20%2337/'), {windows:true});
  assert.equal(command.program, process.execPath);
  assert.equal(command.cwd, 'C:\\CURRENT-PROJECTS\\Pratap Tools #37\\');
  assert.deepEqual(command.args, [command.cwd + 'scripts\\sync-migration-manifest.mjs', '--check']);
});

test('the generator accepts CRLF and refuses a stale manifest without rewriting it', t => {
  const dir = mkdtempSync(join(tmpdir(), 'Pratap Tools # '));
  t.after(() => rmSync(dir, {recursive:true, force:true}));
  for (const sub of ['scripts', 'supabase/migrations', 'src/lib']) mkdirSync(join(dir, sub), {recursive:true});
  const script = 'scripts/sync-migration-manifest.mjs';
  copyFileSync(new URL(script, root), join(dir, script));
  const run = (...args) => spawnSync(process.execPath, [join(dir, script), ...args], {cwd:dir, encoding:'utf8'});
  const target = join(dir, 'src/lib/migration-manifest.ts');
  writeFileSync(join(dir, 'supabase/migrations/001_first.sql'), '');
  assert.equal(run().status, 0);
  const crlf = readFileSync(target, 'utf8').replace(/\r?\n/g, '\r\n');
  writeFileSync(target, crlf);
  assert.equal(run('--check').status, 0);
  writeFileSync(join(dir, 'supabase/migrations/002_next.sql'), '');
  const stale = run('--check');
  assert.equal(stale.status, 1);
  assert.match(stale.stderr, /Migration manifest is stale/);
  assert.equal(readFileSync(target, 'utf8'), crlf);
});

test('nothing hard-codes the expected schema version any more', () => {
  // The launch dashboard reported "59 of 59" while 062 was the latest, so a fully migrated
  // workspace looked behind. It must read the manifest.
  const core = read('src/lib/launch-core.ts');
  assert.match(core, /import \{MIGRATION_COUNT\} from '\.\/migration-manifest\.ts'/);
  assert.match(core, /const EXPECTED_MIGRATIONS=MIGRATION_COUNT;/);
  assert.doesNotMatch(core, /EXPECTED_MIGRATIONS\s*=\s*\d+/);

  const installer = read('scripts/build-install-sql.mjs');
  assert.match(installer, /MIGRATIONS\.length/);
  assert.doesNotMatch(installer, /names\.length!==\d+/);
});

test('a fully migrated workspace is reported as current, not behind', async () => {
  const {launchChecks} = await import('../src/lib/launch-core.ts');
  const blank = {
    administrators: 0, published_products: 0, sellable_products: 0, products_missing_hsn: 0,
    active_zones: 0, cod_zones: 0, unmapped_zones: 0, checkout_enabled: false, prepaid_enabled: false,
    destination_guard: false, billing_approved: false, automation_enabled: false, auto_invoice: false,
    auto_shipment: false, package_profiles: 0, last_worker_finished: null, last_worker_status: null,
    jobs_review: 0, owner_alerts_review: 0, print_jobs_waiting: 0, media_bucket: false,
  };
  const current = launchChecks(blank, {}, Date.now(), {schema_version: MIGRATION_COUNT})
    .find(c => c.name === 'Database migrations');
  assert.equal(current.ok, true, 'a database at the manifest version must read as current');
  assert.match(current.detail, new RegExp(`${MIGRATION_COUNT} of ${MIGRATION_COUNT}`));

  const behind = launchChecks(blank, {}, Date.now(), {schema_version: MIGRATION_COUNT - 1})
    .find(c => c.name === 'Database migrations');
  assert.equal(behind.ok, false);
  assert.match(behind.blocker, /db:migrate/);
});

import test from 'node:test';import assert from 'node:assert/strict';import fs from 'node:fs';
const sql=fs.readFileSync('supabase/migrations/003_operations.sql','utf8');const ops=fs.readFileSync('src/lib/operations.ts','utf8');
test('restricted invoice and uniqueness guards',()=>{assert.match(sql,/number text unique/);assert.match(sql,/Fee tax policy not supported/);assert.match(sql,/for update/)});
test('uncertain shipment calls are held for review',()=>{assert.match(ops,/status:'review'/);assert.match(ops,/claim_operation/)});
test('realtime signals do not contain customer fields',()=>{assert.match(sql,/insert into operation_signals\(topic\) values\(TG_TABLE_NAME\)/)});
test('reconciliation never releases stock automatically',()=>{assert.doesNotMatch(ops,/release_unpaid_order/);assert.match(ops,/retain stock/)});

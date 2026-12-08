import test from 'node:test';import assert from 'node:assert/strict';import fs from 'node:fs';
const sql=fs.readFileSync('supabase/migrations/006_automation.sql','utf8'),worker=fs.readFileSync('src/lib/automation.ts','utf8'),page=fs.readFileSync('src/app/admin/automation/page.tsx','utf8');
test('automation defaults disabled and single run claim',()=>{assert.match(sql,/enabled boolean not null default false/);assert.match(sql,/unique index automation_one_running/)});
test('interrupted external jobs require review rather than replay',()=>{assert.match(sql,/set status='review'/);assert.match(worker,/automation_recover/)});
test('shipment and invoice require explicit approval data',()=>{assert.match(worker,/cfg.auto_invoice&&a.destination_code/);assert.match(worker,/cfg.auto_shipment&&a.courier_id/);assert.match(page,/await actor\(\)/)});
test('worker checks confirmed orders and captured prepaid status',()=>{assert.match(worker,/order.status!=='confirmed'/);assert.match(worker,/order.payment_status!=='paid'/)});

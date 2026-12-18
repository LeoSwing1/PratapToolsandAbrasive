import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {dailyReportText} from '../src/lib/owner-digest-core.ts';

const snap=(o={})=>({
 sales_day:'2026-12-18',generated_at_ist:'2026-12-18 20:00',
 orders_received:12,confirmed_orders:10,cancelled_orders:2,total_sales_paise:354000,
 prepaid_orders:7,prepaid_value_paise:236000,cod_orders:5,cod_value_paise:118000,
 discount_paise:5000,gst_collected_paise:54000,
 online_received_paise:236000,cod_pending_paise:118000,cod_collected_paise:0,
 refunded_paise:0,gateway_fee_paise:6800,
 awaiting_packing:3,packed_today:6,dispatched_today:5,delivered_today:4,
 shipment_exceptions:1,needs_attention:2,
 active_products:169,units_sold:14,low_stock:4,out_of_stock:1,
 low_stock_items:[{sku:'PT-BOSCH-GSB501',name:'Impact drill',stock:2}],
 ...o});

test('an uncollected COD order is never presented as cash received', () => {
 const t=dailyReportText(snap());
 assert.match(t,/COD awaiting collection: INR 1,180\.00\s+NOT received — do not count as cash/);
 assert.match(t,/Online payments received: INR 2,360\.00\s+\(verified captures only\)/);
 // The received line must carry only the captured prepaid figure, never the COD total.
 const received=t.split('\n').find(l=>l.includes('Online payments received'));
 assert.ok(!received.includes('1,180.00')&&!received.includes('3,540.00'));
});

test('gross profit is omitted rather than estimated', () => {
 const t=dailyReportText(snap());
 assert.ok(!/gross profit: INR/i.test(t),'a profit figure must not be printed');
 assert.match(t,/Gross profit is not shown/);
});

test('every section the business asked for is present', () => {
 const t=dailyReportText(snap());
 for(const h of ['SALES','MONEY','OPERATIONS','STOCK'])assert.match(t,new RegExp('^'+h+'$','m'));
 assert.match(t,/Trading day: 2026-12-18 \(IST\)/);
 assert.match(t,/generated 2026-12-18 20:00/);
});

test('amounts are rupees in Indian grouping, counts are plain', () => {
 const t=dailyReportText(snap({total_sales_paise:1234567890}));
 assert.match(t,/Order value: INR 1,23,45,678\.90/);
 assert.match(t,/Orders received: 12\s+confirmed 10\s+cancelled 2/);
});

test('a snapshot that contradicts itself is refused, not printed', () => {
 assert.throws(()=>dailyReportText(snap({cancelled_orders:13})),/Cancelled orders exceed/);
 assert.throws(()=>dailyReportText(snap({prepaid_orders:9,cod_orders:9})),/Payment split exceeds/);
});

test('a missing or negative metric is refused by name', () => {
 assert.throws(()=>dailyReportText(snap({online_received_paise:-1})),/online_received_paise/);
 assert.throws(()=>dailyReportText(snap({units_sold:undefined})),/units_sold/);
 assert.throws(()=>dailyReportText(snap({gst_collected_paise:1.5})),/gst_collected_paise/);
 assert.throws(()=>dailyReportText(snap({sales_day:'18-12-2026'})),/Invalid report date/);
});

test('stock lines cannot inject extra lines into the email', () => {
 const t=dailyReportText(snap({low_stock_items:[{sku:'A\nB',name:'C\r\nD',stock:1}]}));
 assert.match(t,/A B — C D: 1/);
 assert.equal(t.split('\n').filter(l=>l.includes('— C D')).length,1);
});

test('no low-stock item means no empty heading', () => {
 const t=dailyReportText(snap({low_stock_items:[]}));
 assert.ok(!t.includes('Lowest stock:'));
 assert.throws(()=>dailyReportText(snap({low_stock_items:new Array(11).fill({sku:'A',name:'B',stock:1})})),/Invalid stock summary/);
});

test('a product below a raised threshold still prints, since the threshold is per product now', () => {
 // 028 capped a reported stock item at 5 units. The threshold is a product column as of 066,
 // so an item with 40 in stock can legitimately be low for that product.
 const t=dailyReportText(snap({low_stock_items:[{sku:'X',name:'Abrasive disc',stock:40}]}));
 assert.match(t,/X — Abrasive disc: 40/);
});

test('migration 066 fires in the evening and describes the same day', () => {
 const sql=readFileSync('supabase/migrations/066_daily_business_summary.sql','utf8');
 assert.match(sql,/after_hour integer default 20/,'default must be 20:00');
 assert.match(sql,/localnow::time < make_time\(after_hour,0,0\)/,'must not claim before the hour');
 assert.match(sql,/'sales_day', day\b/,'must summarise today, not yesterday');
 assert.match(sql,/Asia\/Kolkata/,'must be IST');
 assert.match(sql,/create or replace function public\.claim_owner_daily_report/,'must be re-runnable');
});

test('the worker is actually scheduled', () => {
 const v=JSON.parse(readFileSync('vercel.json','utf8'));
 const cron=v.crons.find(c=>c.path==='/api/operations/run');
 assert.ok(cron,'nothing scheduled the automation worker, which is why the heartbeat went stale');
 assert.match(cron.schedule,/^\*\/\d+ \* \* \* \*$/,'the worker must run through the day, not once');
});

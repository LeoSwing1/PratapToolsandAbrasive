begin;

-- Master 36, two business rules the owner described.
--
-- 1. HSN belongs to a lot, not permanently to a product.
--    Every piece in one lot shares an HSN. The next lot of the same drill can be classified
--    differently, so once a product sells out, the HSN must be confirmed again before the next
--    lot is received rather than silently inherited from the lot that just ended.
--
-- 2. A customer's GST invoice can be downloaded or emailed, and the business needs to know which
--    happened. "Was it sent?" and "did they open it?" are different questions and are recorded
--    separately.

-- ── 1. Per-lot HSN ──────────────────────────────────────────────────────────
alter table public.products
 add column if not exists hsn_needs_confirmation boolean not null default false,
 add column if not exists hsn_confirmed_at timestamptz,
 add column if not exists last_sold_out_at timestamptz;

comment on column public.products.hsn_needs_confirmation is
 'Set when the product sells out. The next lot must confirm its own HSN before it is received.';

create index if not exists products_hsn_confirmation_idx on public.products(hsn_needs_confirmation)
 where hsn_needs_confirmation;

/* Stock reaching zero ends a lot. The next lot is a new classification decision, so the flag is
   raised here rather than in application code: every path that moves stock goes through this
   table, so none of them can forget. */
create or replace function public.flag_hsn_on_stock_out() returns trigger language plpgsql
 set search_path = public as $$
begin
 if coalesce(old.stock, 0) > 0 and coalesce(new.stock, 0) <= 0 then
  new.hsn_needs_confirmation := true;
  new.last_sold_out_at := now();
 end if;
 return new;
end $$;

drop trigger if exists products_hsn_on_stock_out on public.products;
create trigger products_hsn_on_stock_out before update of stock on public.products
 for each row execute function public.flag_hsn_on_stock_out();

/* Confirming the HSN for an incoming lot. Supplying the same code as last time is a legitimate
   answer — the point is that someone decided, not that the value changed. */
create or replace function public.confirm_lot_hsn(who uuid, target uuid, code text, rate_bps integer)
 returns void language plpgsql set search_path = public as $$
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if code !~ '^[0-9]{4,8}$' then raise exception 'An HSN code is 4 to 8 digits'; end if;
 if rate_bps is null or rate_bps < 0 or rate_bps > 5000 then raise exception 'GST rate is out of range'; end if;

 update products set hsn = code, gst_bps = rate_bps,
  hsn_needs_confirmation = false, hsn_confirmed_at = now()
 where id = target;
 if not found then raise exception 'Product not found'; end if;

 insert into commerce_audit(actor, action, detail)
  values (who, 'lot_hsn_confirmed', jsonb_build_object('product', target, 'hsn', code, 'gst_bps', rate_bps));
end $$;

-- ── 2. Invoice delivery and download ────────────────────────────────────────
create table if not exists public.invoice_deliveries (
 order_id uuid primary key references public.orders(id) on delete cascade,
 emailed_at timestamptz,
 email_to text,
 email_attempts integer not null default 0,
 last_email_error text,
 first_downloaded_at timestamptz,
 last_downloaded_at timestamptz,
 download_count integer not null default 0,
 updated_at timestamptz not null default now()
);

comment on table public.invoice_deliveries is
 'Whether a customer GST invoice was emailed and whether the customer actually downloaded it.';

alter table public.invoice_deliveries enable row level security;
revoke all on public.invoice_deliveries from anon, authenticated;
grant select, insert, update on public.invoice_deliveries to service_role;

/* Called when the customer actually fetches the PDF. Counting downloads separately from sends is
   the point: an email that was delivered but never opened is not the same as a collected
   invoice. */
create or replace function public.record_invoice_download(oid uuid) returns void
 language plpgsql set search_path = public as $$
begin
 insert into invoice_deliveries(order_id, first_downloaded_at, last_downloaded_at, download_count)
  values (oid, now(), now(), 1)
 on conflict (order_id) do update set
  first_downloaded_at = coalesce(invoice_deliveries.first_downloaded_at, now()),
  last_downloaded_at = now(),
  download_count = invoice_deliveries.download_count + 1,
  updated_at = now();
end $$;

create or replace function public.record_invoice_email(oid uuid, recipient text, failure text default null)
 returns void language plpgsql set search_path = public as $$
begin
 insert into invoice_deliveries(order_id, emailed_at, email_to, email_attempts, last_email_error)
  values (oid, case when failure is null then now() end, recipient, 1, failure)
 on conflict (order_id) do update set
  emailed_at = case when failure is null then now() else invoice_deliveries.emailed_at end,
  email_to = coalesce(recipient, invoice_deliveries.email_to),
  email_attempts = invoice_deliveries.email_attempts + 1,
  last_email_error = failure,
  updated_at = now();
end $$;

revoke all on function public.confirm_lot_hsn(uuid,uuid,text,integer),
 public.record_invoice_download(uuid), public.record_invoice_email(uuid,text,text),
 public.flag_hsn_on_stock_out()
 from public, anon, authenticated;
grant execute on function public.confirm_lot_hsn(uuid,uuid,text,integer),
 public.record_invoice_download(uuid), public.record_invoice_email(uuid,text,text) to service_role;

commit;

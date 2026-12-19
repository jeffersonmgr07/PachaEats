-- Staged cutover only. Install atomically on the production database after
-- segregating QA devices, data and operators. No grants to mobile clients.
create table private.pe_mp_reservations(
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null, business_id uuid not null, request_id uuid not null,
 collector_id text not null check(collector_id ~ '^[1-9][0-9]*$'),
 total_cents bigint not null check(total_cents>0),
 snapshot jsonb not null check(jsonb_typeof(snapshot)='object'),
 expires_at timestamptz not null default now()+interval '15 minutes',
 payment_id text unique check(payment_id ~ '^[1-9][0-9]*$'),
 order_id uuid unique, paid_at timestamptz,
 unique(customer_id,request_id),
 check((payment_id is null)=(order_id is null) and (paid_at is null)=(order_id is null))
);
alter table private.pe_mp_reservations enable row level security;
revoke all on private.pe_mp_reservations from public,anon,authenticated,service_role;

-- The address and basket must match the immutable, server-priced reservation.
create function private.pe_mp_guard() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if not exists(select from private.pe_mp_reservations r
  where r.order_id=new.id and r.customer_id=new.customer_id and r.business_id=new.business_id
   and r.request_id=new.request_id and r.payment_id is not null
   and r.total_cents=new.subtotal_cents+new.delivery_cents
   and r.snapshot->'items'=new.items and r.snapshot->'address'=new.address_snapshot
   and (r.snapshot->>'subtotal')::bigint=new.subtotal_cents
   and r.snapshot->>'mode'=new.delivery_mode) then
   raise exception 'Verified payment required' using errcode='42501';
 end if;
 return new;
end $$;
revoke all on function private.pe_mp_guard() from public,anon,authenticated;
create trigger zz_pe_mp_guard before insert on private.pe_orders_qa
for each row execute function private.pe_mp_guard();
revoke execute on function public.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint),
 private.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated;

-- Only the trusted server may call this with the payment fetched from Mercado Pago.
create function private.pe_mp_settle(p_id uuid,p_payment jsonb) returns uuid
language plpgsql security invoker set search_path='' as $$
declare r private.pe_mp_reservations%rowtype; oid uuid:=gen_random_uuid(); b public.pe_businesses%rowtype;
begin
 select * into strict r from private.pe_mp_reservations where id=p_id for update;
 if (p_payment->>'id' ~ '^[1-9][0-9]*$'
  and p_payment->>'external_reference'=r.id::text
  and p_payment->>'collector_id'=r.collector_id
  and p_payment->'live_mode'='true'::jsonb
  and p_payment->>'currency_id'='PEN'
  and p_payment->>'status'='approved'
  and p_payment->>'status_detail'='accredited'
  and (p_payment->>'transaction_amount')::numeric*100=r.total_cents
  and (p_payment->>'transaction_amount_refunded')::numeric=0
  and p_payment->'refunds'='[]'::jsonb) is not true then raise exception 'Unverified payment';end if;
 if r.order_id is not null then
  if r.payment_id=p_payment->>'id' then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_mp_reservations set paid_at=clock_timestamp(),payment_id=p_payment->>'id',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $$;
revoke all on function private.pe_mp_settle(uuid,jsonb) from public,anon,authenticated,service_role;

-- The trusted backend supplies the authenticated customer and configured collector.
-- Keep the original price, basket and destination together until payment is verified.
create function private.pe_mp_reserve(p_customer uuid,p_business uuid,p_address uuid,p_lines jsonb,
 p_request uuid,p_expected bigint,p_collector text) returns uuid language plpgsql security invoker set search_path='' as $$
declare a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid; snap jsonb; existing private.pe_mp_reservations%rowtype;
begin
 if auth.uid() is distinct from p_customer or p_customer is null or public.pe_my_role() is distinct from 'customer'
 then raise exception 'Customer authentication required' using errcode='42501';end if;
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
 select * into strict b from public.pe_businesses where id=p_business and status='active';
 q:=public.pe_quote_delivery_qa(p_business,p_address);
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 select * into existing from private.pe_mp_reservations where customer_id=p_customer and request_id=p_request;
 if found then
  if existing.snapshot is distinct from snap or existing.business_id is distinct from p_business
    or existing.collector_id is distinct from p_collector or existing.total_cents<>p_expected
    or existing.expires_at<=clock_timestamp() or existing.order_id is not null then raise exception 'Request no longer valid';end if;
  return existing.id;
 end if;
 insert into private.pe_mp_reservations(customer_id,business_id,request_id,collector_id,total_cents,snapshot)
 values(p_customer,b.id,p_request,p_collector,p_expected,snap) returning id into rid;
 return rid;
end $$;
revoke all on function private.pe_mp_reserve(uuid,uuid,uuid,jsonb,uuid,bigint,text) from public,anon,authenticated,service_role;

create table private.pe_checkout_qa_testers(user_id uuid primary key references auth.users(id) on delete cascade);
alter table private.pe_checkout_qa_testers enable row level security;
revoke all on private.pe_checkout_qa_testers from public,anon,authenticated,service_role;
create table private.pe_checkout_qa_reservations(
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null, business_id uuid not null, request_id uuid not null,
 provider_id text unique check(provider_id ~ '^ORDTST[A-Z0-9]{10,58}$'),
 collector_id text check(collector_id ~ '^[1-9][0-9]*$'),
 total_cents bigint not null check(total_cents>0),
 snapshot jsonb not null check(jsonb_typeof(snapshot)='object'),
 expires_at timestamptz not null default now()+interval '30 minutes',
 payment_id text unique check(payment_id ~ '^[1-9][0-9]*$'),
 order_id uuid unique, paid_at timestamptz,
 unique(customer_id,request_id),
 check((payment_id is null)=(order_id is null) and (paid_at is null)=(order_id is null))
);
alter table private.pe_checkout_qa_reservations enable row level security;
revoke all on private.pe_checkout_qa_reservations from public,anon,authenticated,service_role;

-- Only the trusted server may call this with the payment fetched from Mercado Pago.
create function private.pe_checkout_qa_settle(p_id uuid,p_payment jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare r private.pe_checkout_qa_reservations%rowtype; oid uuid:=gen_random_uuid(); b public.pe_businesses%rowtype;
begin
 select * into strict r from private.pe_checkout_qa_reservations where id=p_id;
 perform pg_advisory_xact_lock(hashtextextended(r.customer_id::text||r.request_id::text,0));
 select * into strict r from private.pe_checkout_qa_reservations where id=p_id for update;
 if (p_payment->>'id'=r.provider_id and p_payment->>'external_reference'='pe-qa-'||r.id::text
  and p_payment->>'user_id'=r.collector_id and p_payment->>'country_code'='PER'
  and p_payment->>'currency'='PEN' and p_payment->>'type'='online' and p_payment->>'processing_mode'='manual'
  and coalesce(p_payment->>'live_mode','false')='false'
  and p_payment->>'status'='processed' and p_payment->>'status_detail'='accredited'
  and (p_payment->>'total_amount')::numeric*100=r.total_cents
  and (p_payment->>'total_paid_amount')::numeric*100=r.total_cents
  and coalesce((p_payment->>'total_refunded_amount')::numeric,0)=0
  and coalesce(p_payment->'refunds','[]')='[]'::jsonb and coalesce(p_payment#>'{transactions,refunds}','[]')='[]'::jsonb
  and jsonb_array_length(p_payment#>'{transactions,payments}')=1
  and p_payment#>>'{transactions,payments,0,status}'='processed'
  and p_payment#>>'{transactions,payments,0,status_detail}'='accredited'
  and (p_payment#>>'{transactions,payments,0,amount}')::numeric*100=r.total_cents
  and p_payment#>>'{transactions,payments,0,reference_id}' ~ '^[1-9][0-9]*$') is not true then raise exception 'Unverified payment';end if;
 if r.order_id is not null then
  if r.payment_id=p_payment#>>'{transactions,payments,0,reference_id}' then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_checkout_qa_reservations set paid_at=clock_timestamp(),payment_id=p_payment#>>'{transactions,payments,0,reference_id}',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $$;
revoke all on function private.pe_checkout_qa_settle(uuid,jsonb) from public,anon,authenticated,service_role;

-- The API supplies the customer session. Only the server can bind the seller.
-- Keep the original price, basket and destination together until payment is verified.
create function private.pe_checkout_qa_reserve(p_business uuid,p_address uuid,p_lines jsonb,
 p_request uuid,p_expected bigint) returns uuid language plpgsql security definer set search_path='' as $$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid; snap jsonb; existing private.pe_checkout_qa_reservations%rowtype;
begin
 if p_customer is null or not exists(select from private.pe_checkout_qa_testers where user_id=p_customer) or public.pe_my_role() is distinct from 'customer'
 then raise exception 'Customer authentication required' using errcode='42501';end if;
 delete from private.pe_checkout_qa_reservations where customer_id=p_customer and order_id is null and provider_id is null and expires_at<now()-interval '1 day';
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if (select count(*) from private.pe_checkout_qa_reservations where customer_id=p_customer and expires_at>now() and order_id is null and request_id<>p_request)>=5 then raise exception 'Too many pending attempts';end if;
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
 select * into existing from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request;
 if found then
  if existing.snapshot is distinct from snap or existing.business_id is distinct from p_business
    or existing.total_cents<>p_expected
    or existing.expires_at<=clock_timestamp() or existing.order_id is not null then raise exception 'Request no longer valid';end if;
  return existing.id;
 end if;
 insert into private.pe_checkout_qa_reservations(customer_id,business_id,request_id,total_cents,snapshot)
 values(p_customer,b.id,p_request,p_expected,snap) returning id into rid;
 return rid;
end $$;
revoke all on function private.pe_checkout_qa_reserve(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated,service_role;

create function public.pe_checkout_qa_reserve(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint)
returns uuid language sql security invoker set search_path='' as $$
 select private.pe_checkout_qa_reserve(p_business,p_address,p_lines,p_request,p_expected)
$$;
revoke all on function public.pe_checkout_qa_reserve(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated;
grant execute on function private.pe_checkout_qa_reserve(uuid,uuid,jsonb,uuid,bigint),public.pe_checkout_qa_reserve(uuid,uuid,jsonb,uuid,bigint) to authenticated;

-- The authenticated edge handler supplies the owner. A webhook can only find a bound provider ID.
create function private.pe_checkout_qa_lookup(p_owner uuid,p_id uuid,p_provider text,p_seller text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.pe_checkout_qa_reservations%rowtype;
begin
 if p_owner is null then
  select * into strict r from private.pe_checkout_qa_reservations where provider_id=p_provider and collector_id=p_seller;
 else
  select * into strict r from private.pe_checkout_qa_reservations where id=p_id and customer_id=p_owner for update;
  if p_provider is not null then
   if p_seller is null or r.expires_at<=now() or r.provider_id is not null and (r.provider_id<>p_provider or r.collector_id<>p_seller) then raise exception 'Invalid binding';end if;
   update private.pe_checkout_qa_reservations set provider_id=p_provider,collector_id=p_seller where id=r.id returning * into r;
  end if;
 end if;
 return jsonb_build_object('id',r.id,'total_cents',r.total_cents,'provider_id',r.provider_id,'order_id',r.order_id,'expired',r.expires_at<=now(),'owner',r.customer_id);
end $$;
create function public.pe_checkout_qa_lookup(p_owner uuid,p_id uuid,p_provider text,p_seller text)
returns jsonb language sql security invoker set search_path='' as $$
 select private.pe_checkout_qa_lookup(p_owner,p_id,p_provider,p_seller)
$$;
create function public.pe_checkout_qa_settle(p_id uuid,p_payment jsonb)
returns uuid language sql security invoker set search_path='' as $$
 select private.pe_checkout_qa_settle(p_id,p_payment)
$$;
revoke all on function private.pe_checkout_qa_lookup(uuid,uuid,text,text),public.pe_checkout_qa_lookup(uuid,uuid,text,text),public.pe_checkout_qa_settle(uuid,jsonb) from public,anon,authenticated;
grant execute on function private.pe_checkout_qa_lookup(uuid,uuid,text,text),public.pe_checkout_qa_lookup(uuid,uuid,text,text),private.pe_checkout_qa_settle(uuid,jsonb),public.pe_checkout_qa_settle(uuid,jsonb) to service_role;
-- Existing QA orders stay available. A reserved request cannot be submitted through the old API.
create function private.pe_checkout_qa_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
 perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text||new.request_id::text,0));
 if exists(select from private.pe_checkout_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id)
 then raise exception 'Reserved for payment' using errcode='42501'; end if;
 return new;
end $$;
revoke all on function private.pe_checkout_qa_guard() from public,anon,authenticated;
create trigger pe_checkout_qa_guard before insert on private.pe_orders_qa for each row execute function private.pe_checkout_qa_guard();
create view private.pe_checkout_qa_merchant_ledger with (security_invoker=true) as
 select r.business_id,r.order_id,r.provider_id,r.payment_id,r.total_cents,r.paid_at,o.status,f.gross_cents,
 f.commission_cents,f.igv_cents,f.net_cents,f.week_start,f.paid_simulated_at
 from private.pe_checkout_qa_reservations r join private.pe_orders_qa o on o.id=r.order_id
 left join private.pe_finance_qa f on f.order_id=o.id and f.kind='merchant' and f.recipient=r.business_id;
revoke all on private.pe_checkout_qa_merchant_ledger from public,anon,authenticated;


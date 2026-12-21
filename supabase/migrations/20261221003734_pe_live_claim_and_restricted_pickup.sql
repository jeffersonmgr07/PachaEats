-- No access from customer clients. The checkout server calculates the
-- authenticated customer, cart snapshot and authoritative total before claiming.
create table private.pe_live_attempts (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id),
  business_id uuid not null references public.pe_businesses(id),
  request_id uuid not null,
  method text not null check(method in ('card','yape')),
  cents bigint not null check(cents between 300 and 1000000),
  snapshot jsonb not null check(jsonb_typeof(snapshot)='object'),
  state text not null default 'claimed' check(state in ('claimed','pending','declined','credited','confirmed','review')),
  provider_id text,
  payment_ref text unique,
  order_id uuid unique,
  created_at timestamptz not null default now(),
  unique(customer_id,request_id),
  unique(method,provider_id),
  check ((state='confirmed')=(order_id is not null)),
  check (state not in ('credited','confirmed') or payment_ref is not null)
);
alter table private.pe_live_attempts enable row level security;
revoke all on private.pe_live_attempts from public,anon,authenticated;
-- One unresolved charge per customer across both gateways, including after app restart.
create unique index pe_live_single_charge on private.pe_live_attempts(customer_id)
 where state in ('claimed','pending','credited','review');

create function public.pe_live_claim(p_customer uuid,p_business uuid,p_request uuid,
 p_method text,p_cents bigint,p_snapshot jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r private.pe_live_attempts%rowtype;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text,0));
 select * into r from private.pe_live_attempts where customer_id=p_customer
   and (request_id=p_request or state in ('claimed','pending','credited','review'))
   order by (request_id=p_request) desc limit 1 for update;
 if found then
   return jsonb_build_object('id',r.id,'method',r.method,'state',r.state,'start',false,'order',r.order_id);
 end if;
 insert into private.pe_live_attempts(customer_id,business_id,request_id,method,cents,snapshot)
 values(p_customer,p_business,p_request,p_method,p_cents,p_snapshot) returning * into r;
 return jsonb_build_object('id',r.id,'method',r.method,'state',r.state,'start',true);
end $$;
revoke all on function public.pe_live_claim(uuid,uuid,uuid,text,bigint,jsonb) from public,anon,authenticated;
grant execute on function public.pe_live_claim(uuid,uuid,uuid,text,bigint,jsonb) to service_role;

create table private.pe_live_pickup_offers(
 customer_id uuid not null references auth.users(id),
 business_id uuid not null references public.pe_businesses(id),
 product_id uuid not null references public.pe_products(id),
 expires_at timestamptz not null,
 primary key(customer_id,business_id,product_id)
);
alter table private.pe_live_pickup_offers enable row level security;
revoke all on private.pe_live_pickup_offers from public,anon,authenticated;
create function private.pe_live_minimum_guard() returns trigger language plpgsql security definer set search_path='' as $$
declare item jsonb:=new.snapshot#>'{items,0}'; subtotal bigint:=(new.snapshot->>'subtotal')::bigint;
begin
 if subtotal is null or subtotal>new.cents or subtotal<300 then raise exception 'Invalid subtotal';end if;
 if subtotal<2000 and (new.cents=300 and subtotal=300 and new.snapshot#>>'{address,service}'='pickup'
 and jsonb_array_length(new.snapshot->'items')=1 and item->>'qty'='1' and item->>'unit_cents'='300'
 and item->>'line_cents'='300' and item->'options'='[]'::jsonb and exists(
 select from private.pe_live_pickup_offers o join public.pe_products p on p.id=o.product_id and p.business_id=o.business_id
 where o.customer_id=new.customer_id and o.business_id=new.business_id and o.product_id=(item->>'id')::uuid
 and p.price_cents=300 and p.available and o.expires_at>clock_timestamp())) is not true
 then raise exception 'Minimum purchase not met';end if;
 return new;
end $$;
revoke all on function private.pe_live_minimum_guard() from public,anon,authenticated;
create trigger guard_live_minimum before insert or update of snapshot,cents,customer_id,business_id on private.pe_live_attempts
 for each row execute function private.pe_live_minimum_guard();
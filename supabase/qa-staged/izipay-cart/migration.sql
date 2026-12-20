-- STAGED QA migration, not for production. Preserve current Mercado Pago reservations.
begin;
create table private.pe_izipay_cart_qa_reservations (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null,
 business_id uuid not null,
 request_id uuid not null,
 total_cents bigint not null check(total_cents between 2000 and 1500000),
 snapshot jsonb not null,
 expires_at timestamptz not null default now()+interval '30 min',
 state text not null default 'new' check(state in ('new','creating','ready','confirmed')),
 shop_id text check(shop_id ~ '^\d{8}$'),
 form_token text check(length(form_token) between 1 and 100000),
 transaction_id text unique check(transaction_id ~ '^[a-f0-9]{32}$'),
 order_id uuid unique,
 paid_at timestamptz,
 unique(customer_id,request_id),
 check((state='confirmed') = (order_id is not null and paid_at is not null and transaction_id is not null)),
 check((state='ready') = (form_token is not null))
);
alter table private.pe_izipay_cart_qa_reservations enable row level security;
revoke all on private.pe_izipay_cart_qa_reservations from public,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION private.pe_izipay_cart_qa_reserve(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid; snap jsonb; existing private.pe_izipay_cart_qa_reservations%rowtype;
begin
 if p_customer is null or not exists(select from private.pe_checkout_qa_testers where user_id=p_customer) or public.pe_my_role() is distinct from 'customer'
 then raise exception 'Customer authentication required' using errcode='42501';end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 delete from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and order_id is null and state='new' and expires_at<now()-interval '1 day';
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for another payment provider';end if;
 if (select count(*) from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and expires_at>now() and order_id is null and request_id<>p_request)>=5 then raise exception 'Too many pending attempts';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active';
 if b.slug is distinct from 'jijunas' or b.name is distinct from 'Jijunas (prueba)' then raise exception 'Solo restaurante de prueba autorizado';end if;
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 select * into existing from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request;
 if found then
  if existing.snapshot is distinct from snap or existing.business_id is distinct from p_business
    or existing.total_cents<>p_expected
    or existing.expires_at<=clock_timestamp() or existing.order_id is not null then raise exception 'Request no longer valid';end if;
  return existing.id;
 end if;
 insert into private.pe_izipay_cart_qa_reservations(customer_id,business_id,request_id,total_cents,snapshot)
 values(p_customer,b.id,p_request,p_expected,snap) returning id into rid;
 return rid;
end $function$
;
-- owner scope; service role only. State transition BEFORE network call: never create twice if response is uncertain.
create function private.pe_izipay_cart_qa_claim(p_id uuid,p_owner uuid,p_shop text,p_claim boolean,p_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.pe_izipay_cart_qa_reservations%rowtype; started boolean:=false;
begin
 select * into strict r from private.pe_izipay_cart_qa_reservations where id=p_id and customer_id=p_owner for update;
 if p_token is not null then
  if r.state='creating' and r.shop_id=p_shop and r.expires_at>clock_timestamp() then 
   update private.pe_izipay_cart_qa_reservations set state='ready',form_token=p_token where id=r.id returning * into r;
  end if;
 elsif p_claim and r.state='new' and r.expires_at>clock_timestamp() then
  if p_shop !~ '^\d{8}$' then raise exception 'Invalid shop';end if;
  update private.pe_izipay_cart_qa_reservations set state='creating',shop_id=p_shop where id=r.id returning * into r;
  started:=true;
 end if;
 return jsonb_build_object('id',r.id,'amount',r.total_cents,'state',r.state,'started',started,'order_id',r.order_id,'expired',r.expires_at<=clock_timestamp(),'formToken',case when r.expires_at>clock_timestamp() then r.form_token else null end);
end $$;
create function private.pe_izipay_cart_qa_lookup(p_owner uuid,p_request uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.pe_izipay_cart_qa_reservations%rowtype;
begin
 select * into r from private.pe_izipay_cart_qa_reservations where customer_id=p_owner and request_id=p_request;
 if not found then return jsonb_build_object('state','not_found');end if;
 return jsonb_build_object('id',r.id,'state',r.state,'order_id',r.order_id,'expired',r.expires_at<=clock_timestamp());
end $$;
create function private.pe_izipay_cart_qa_settle(p_id uuid,p_shop text,p_payment jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare r private.pe_izipay_cart_qa_reservations%rowtype; oid uuid:=gen_random_uuid(); b public.pe_businesses%rowtype; tx text;
begin
 select * into strict r from private.pe_izipay_cart_qa_reservations where id=p_id;
 perform pg_advisory_xact_lock(hashtextextended(r.customer_id::text||r.request_id::text,0));
 select * into strict r from private.pe_izipay_cart_qa_reservations where id=p_id for update;
 tx:=lower(p_payment#>>'{transactions,0,uuid}');
 if (r.state in ('creating','ready','confirmed') and r.shop_id=p_shop and p_payment->>'shopId'=p_shop and
    p_payment#>>'{orderDetails,mode}'='TEST' and p_payment#>>'{orderDetails,orderId}'='pe-izi-cart-'||replace(r.id::text,'-','')
    and p_payment#>>'{orderDetails,orderCurrency}'='PEN' and (p_payment#>>'{orderDetails,orderTotalAmount}')::bigint=r.total_cents
    and (p_payment#>>'{orderDetails,orderEffectiveAmount}')::bigint=r.total_cents
    and p_payment->>'orderCycle'='CLOSED' and p_payment->>'orderStatus'='PAID'
    and jsonb_array_length(p_payment->'transactions')=1
    and p_payment#>>'{transactions,0,shopId}'=p_shop and p_payment#>>'{transactions,0,status}'='PAID'
    and p_payment#>>'{transactions,0,currency}'='PEN' and (p_payment#>>'{transactions,0,amount}')::bigint=r.total_cents
    and tx ~ '^[a-f0-9]{32}$') is not true then raise exception 'Unverified TEST payment';end if;
 if r.order_id is not null then
  if r.transaction_id=tx then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if b.slug is distinct from 'jijunas' or b.name is distinct from 'Jijunas (prueba)' then raise exception 'Solo restaurante de prueba autorizado';end if;
 if r.snapshot#>>'{address,service}'='pickup' then b.delivery_mode:='own';elsif b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_izipay_cart_qa_reservations set paid_at=clock_timestamp(),state='confirmed',transaction_id=tx,order_id=oid,form_token=null where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $$;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text||new.request_id::text,0));
 if exists(select from private.pe_checkout_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id)
 then raise exception 'Reserved for payment' using errcode='42501'; end if;
 if exists(select from private.pe_izipay_cart_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id) then raise exception 'Reserved for Izipay' using errcode='42501';end if;
 if not exists(select from private.pe_checkout_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) and not exists(select from private.pe_izipay_cart_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) then raise exception 'Paga desde el checkout autorizado' using errcode='42501';end if;
 return new;
end $function$
;
create function public.pe_izipay_cart_qa_reserve(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint)
returns uuid language sql security invoker set search_path='' as $$ select private.pe_izipay_cart_qa_reserve(p_business,p_address,p_lines,p_request,p_expected) $$;
create function public.pe_izipay_cart_qa_claim(p_id uuid,p_owner uuid,p_shop text,p_claim boolean,p_token text default null)
returns jsonb language sql security invoker set search_path='' as $$ select private.pe_izipay_cart_qa_claim(p_id,p_owner,p_shop,p_claim,p_token) $$;
create function public.pe_izipay_cart_qa_lookup(p_owner uuid,p_request uuid)
returns jsonb language sql security invoker set search_path='' as $$ select private.pe_izipay_cart_qa_lookup(p_owner,p_request) $$;
revoke all on function private.pe_izipay_cart_qa_lookup(uuid,uuid),public.pe_izipay_cart_qa_lookup(uuid,uuid) from public,anon,authenticated;
grant execute on function private.pe_izipay_cart_qa_lookup(uuid,uuid),public.pe_izipay_cart_qa_lookup(uuid,uuid) to service_role;
create function public.pe_izipay_cart_qa_settle(p_id uuid,p_shop text,p_payment jsonb)
returns uuid language sql security invoker set search_path='' as $$ select private.pe_izipay_cart_qa_settle(p_id,p_shop,p_payment) $$;
revoke all on function private.pe_izipay_cart_qa_reserve(uuid,uuid,jsonb,uuid,bigint),public.pe_izipay_cart_qa_reserve(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated;
grant execute on function private.pe_izipay_cart_qa_reserve(uuid,uuid,jsonb,uuid,bigint),public.pe_izipay_cart_qa_reserve(uuid,uuid,jsonb,uuid,bigint) to authenticated;
revoke all on function private.pe_izipay_cart_qa_claim(uuid,uuid,text,boolean,text),public.pe_izipay_cart_qa_claim(uuid,uuid,text,boolean,text),private.pe_izipay_cart_qa_settle(uuid,text,jsonb),public.pe_izipay_cart_qa_settle(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function private.pe_izipay_cart_qa_claim(uuid,uuid,text,boolean,text),public.pe_izipay_cart_qa_claim(uuid,uuid,text,boolean,text),private.pe_izipay_cart_qa_settle(uuid,text,jsonb),public.pe_izipay_cart_qa_settle(uuid,text,jsonb) to service_role;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_reserve(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid; snap jsonb; existing private.pe_checkout_qa_reservations%rowtype;
begin
 if p_customer is null or not exists(select from private.pe_checkout_qa_testers where user_id=p_customer) or public.pe_my_role() is distinct from 'customer'
 then raise exception 'Customer authentication required' using errcode='42501';end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 delete from private.pe_checkout_qa_reservations where customer_id=p_customer and order_id is null and provider_id is null and expires_at<now()-interval '1 day';
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for Izipay';end if;
 if (select count(*) from private.pe_checkout_qa_reservations where customer_id=p_customer and expires_at>now() and order_id is null and request_id<>p_request)>=5 then raise exception 'Too many pending attempts';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active';
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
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
end $function$
;
commit;

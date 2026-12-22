begin;
create table private.pe_test_shops (
 business_id uuid primary key, identified_at timestamptz not null default now(),
 reason text not null default 'Comercio de prueba confirmado por el titular'
);
revoke all on private.pe_test_shops from public,anon,authenticated;
insert into private.pe_test_shops(business_id)
 select id from public.pe_businesses where name in ('Jijunas (prueba)','Pacha Wok (prueba)','Punto Marino','Pacha Maket');
create or replace view private.pe_verified_lines as
select f.kind,f.recipient,f.week_start monday,f.order_id,f.net_cents,
 jsonb_build_object('gross_cents',f.gross_cents,'commission_cents',f.commission_cents,
 'igv_cents',f.igv_cents,'net_cents',f.net_cents,'delivered_at',f.delivered_at,
 'attempt',a.id,'provider',a.provider_id,'payment',e.payment_id) snapshot
from private.pe_finance_qa f join private.pe_orders_qa o on o.id=f.order_id
join private.pe_live_attempts a on a.order_id=o.id and a.state='confirmed' and a.business_id=o.business_id and a.customer_id=o.customer_id
join private.pe_live_mp_events e on e.external_ref=a.id and e.provider_id=a.provider_id
where not exists(select from private.pe_test_shops ts where ts.business_id=o.business_id) and a.method='yape' and e.credited and not e.needs_review and e.provider_state='processed'
 and length(e.seller)>0 and length(e.payment_id)>0 and a.payment_ref='mercadopago:'||e.payment_id
 and e.amount_cents=a.cents and a.cents=o.subtotal_cents+o.delivery_cents
 and (select count(*) from private.pe_live_attempts x where x.order_id=o.id and x.state='confirmed')=1
 and (select count(*) from private.pe_live_mp_events x where x.credited and (x.external_ref=a.id or x.payment_id=e.payment_id))=1
 and o.status='delivered' and f.paid_simulated_at is null and f.settlement_id is null
 and f.week_start=date_trunc('week',f.delivered_at at time zone 'America/Lima')::date
 and f.net_cents=f.gross_cents-f.commission_cents-f.igv_cents and f.net_cents>0
 and f.commission_cents>=0 and f.igv_cents=round(f.commission_cents*0.18)
 and ((f.kind='merchant' and f.recipient=o.business_id and f.gross_cents=o.subtotal_cents+
 case when o.fulfillment='own' then o.delivery_cents else 0 end
 and f.commission_cents=round(o.subtotal_cents::numeric*o.commission_bps/10000))
 or (f.kind='rider' and f.recipient=o.rider_id and o.fulfillment='platform'
 and o.address_snapshot->>'service' is distinct from 'pickup' and f.gross_cents=o.delivery_cents and f.commission_cents=50));
revoke all on private.pe_verified_lines from public,anon,authenticated;

create or replace function public.pe_admin_weekly_review(p_before date default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then
  raise exception 'Verificación en dos pasos requerida' using errcode='42501';
 end if;
 with payments as (
  select order_id,count(*) as credits,min(cents) as cents
  from private.pe_live_attempts where state='confirmed' and order_id is not null group by order_id
 ), ledger as (
  select f.kind,f.recipient,f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,
   date_trunc('week',f.delivered_at at time zone 'America/Lima')::date as monday,
   case when f.kind='merchant' then o.business_name else r.display_name end as beneficiary,
   case
    when f.paid_simulated_at is not null or s.status='paid_simulated' then 'legacy'
    when f.settlement_id is not null then 'linked'
    when p.credits<>1 or p.cents is distinct from o.subtotal_cents+o.delivery_cents then 'payment'
    when f.recipient is distinct from (case when f.kind='merchant' then o.business_id else o.rider_id end)
      or (f.kind='rider' and (o.fulfillment is distinct from 'platform' or o.address_snapshot->>'service'='pickup')) then 'recipient'
    when f.week_start is distinct from date_trunc('week',f.delivered_at at time zone 'America/Lima')::date
      or f.gross_cents is distinct from (case when f.kind='merchant' then o.subtotal_cents+case when o.fulfillment='own' then o.delivery_cents else 0 end else o.delivery_cents end)
      or f.net_cents is null or least(f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents)<0
      or f.net_cents is distinct from f.gross_cents-f.commission_cents-f.igv_cents then 'amount'
    else null end as reason
  from private.pe_finance_qa f
  join private.pe_orders_qa o on o.id=f.order_id and o.status='delivered'
  join payments p on p.order_id=f.order_id
  left join private.pe_settlements_qa s on s.id=f.settlement_id
  left join private.pe_riders_qa r on f.kind='rider' and r.user_id=f.recipient
  where f.kind in ('merchant','rider') and f.delivered_at is not null
   and not exists(select 1 from private.pe_test_shops ts where ts.business_id=o.business_id and f.paid_simulated_at is not null and s.status='paid_simulated')
   and not exists(select 1 from private.pe_weekly_line wl where wl.order_id=f.order_id and wl.kind=f.kind)
 ), weeks as (
  select distinct monday from ledger where p_before is null or monday<p_before order by monday desc limit 12
 ), grouped as (
  select monday,kind,recipient,max(beneficiary) as name,
   count(*) as services,sum(gross_cents) as gross_cents,sum(commission_cents) as commission_cents,
   sum(igv_cents) as igv_cents,sum(net_cents) as net_cents,
   case when bool_or(reason is not null) then 'review'
    when now() at time zone 'America/Lima'<monday+7+time '01:00' then 'open' else 'closed' end as state,
   jsonb_agg(jsonb_build_object('code','PE-'||upper(left(order_id::text,8)),'reason',reason,
    'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,'net_cents',net_cents)
    order by order_id) as detail
  from ledger join weeks using(monday) group by monday,kind,recipient
 )
 select coalesce(jsonb_agg(jsonb_build_object('week',to_char(monday,'IYYY-"S"IW'),
  'start',monday,'end',monday+6,'scheduled',monday+8,'name',name,'kind',kind,'state',state,
  'services',services,'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,
  'net_cents',net_cents,'detail',detail) order by monday desc,kind,name,recipient),'[]'::jsonb)
 into result from grouped;
 return result;
end $$;
revoke all on function public.pe_admin_weekly_review(date) from public,anon;
grant execute on function public.pe_admin_weekly_review(date) to authenticated;
create table private.pe_cart_quotes(
 customer_id uuid primary key, nonce uuid not null, request_id uuid not null, business_id uuid not null,
 cents bigint not null, snapshot jsonb not null, phone text, expires_at timestamptz not null
);
revoke all on private.pe_cart_quotes from public,anon,authenticated;
create function public.pe_cart_quote(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint,p_phone text)
returns uuid language plpgsql security definer set search_path='' as $$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid:=gen_random_uuid();snap jsonb;
begin
 if p_customer is null or public.pe_my_role() is distinct from 'customer' then raise insufficient_privilege;end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 if p_request is null or p_expected is null or p_expected not between 2000 and 1000000 or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Reserved';end if;
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for another payment provider';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active'
 and exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')
 and not exists(select 1 from private.pe_test_shops t where t.business_id=p_business);
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  b.delivery_mode:='own';a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
  if (q->>'fee_cents')::int not between 600 and 3000 or b.delivery_mode not in ('own','platform','mixed') or coalesce(p_phone,'') !~ '^[+][1-9][0-9]{6,14}$' then raise exception 'Invalid delivery';end if;
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('version',2,'fee',(q->>'fee_cents')::int,'items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 insert into private.pe_cart_quotes values(p_customer,rid,p_request,p_business,p_expected,snap,
 case when snap#>>'{address,service}'='delivery' then p_phone end,clock_timestamp()+interval '30 seconds')
 on conflict(customer_id) do update set nonce=excluded.nonce,request_id=excluded.request_id,business_id=excluded.business_id,cents=excluded.cents,snapshot=excluded.snapshot,phone=excluded.phone,expires_at=excluded.expires_at;
 return rid;
end $$;
revoke all on function public.pe_cart_quote(uuid,uuid,jsonb,uuid,bigint,text) from public,anon;
grant execute on function public.pe_cart_quote(uuid,uuid,jsonb,uuid,bigint,text) to authenticated;
create function public.pe_claim_yape_cart(p_user uuid,p_request uuid,p_nonce uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare q private.pe_cart_quotes; old_attempt private.pe_live_attempts; v jsonb;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,0));
 perform pg_advisory_xact_lock(hashtextextended(p_user::text||p_request::text,0));
 select * into old_attempt from private.pe_live_attempts where customer_id=p_user and (request_id=p_request or state in ('claimed','pending','credited','review')) order by (request_id=p_request) desc limit 1 for update;
 if found then return jsonb_build_object('start',false,'request',old_attempt.request_id,'state',old_attempt.state);end if;
 delete from private.pe_cart_quotes where customer_id=p_user and request_id=p_request and nonce=p_nonce and expires_at>clock_timestamp() returning * into strict q;
 if exists(select from private.pe_test_shops t where t.business_id=q.business_id) or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=10
 or exists(select from private.pe_orders_qa where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_checkout_qa_reservations where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_user and request_id=p_request)
 then return jsonb_build_object('state','unavailable');end if;
 v:=public.pe_live_claim(p_user,q.business_id,p_request,'yape',q.cents,q.snapshot);
 if q.phone is not null and (v->>'start')::boolean then
 insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(p_user,p_request,q.phone);
 end if;
 return v||jsonb_build_object('cents',q.cents,'request',p_request);
end $$;
revoke all on function public.pe_claim_yape_cart(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.pe_claim_yape_cart(uuid,uuid,uuid) to service_role;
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
 if exists(select from private.pe_live_attempts a join private.pe_live_mp_events e on e.external_ref=a.id and e.provider_id=a.provider_id
 where a.customer_id=new.customer_id and a.request_id=new.request_id and a.business_id=new.business_id and a.order_id=new.id
 and a.method='yape' and a.state='confirmed' and e.credited and not e.needs_review and a.cents=e.amount_cents
 and a.cents=new.subtotal_cents+new.delivery_cents and (a.snapshot->>'subtotal')::bigint=new.subtotal_cents
 and coalesce((a.snapshot->>'fee')::int,0)=new.delivery_cents and a.snapshot->>'mode'=new.delivery_mode and new.items=a.snapshot->'items' and new.address_snapshot=a.snapshot->'address'
 and a.payment_ref='mercadopago:'||e.payment_id) then return new;end if;
 if new.subtotal_cents<2000 then raise exception 'Live payment required';end if;
 if not exists(select from private.pe_checkout_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) and not exists(select from private.pe_izipay_cart_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) then raise exception 'Paga desde el checkout autorizado' using errcode='42501';end if;
 return new;
end $function$;
CREATE OR REPLACE FUNCTION private.pe_sync_live_pickup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_live_attempts%rowtype; oid uuid:=gen_random_uuid(); shop text;
begin
 select * into r from private.pe_live_attempts where id=new.external_ref and method='yape' for update;
 if not found or r.order_id is not null then return new;end if;
 if (r.snapshot->>'version' is distinct from '2' and
 (r.business_id<>'eaf03000-0000-4000-8000-000000000001' or r.cents<>300 or r.snapshot#>>'{items,0,id}' is distinct from '1d59cce1-5fb7-415d-ad92-adaa81aa5326'))
 or (r.snapshot->>'version'='2' and ((r.snapshot->>'subtotal')::int<2000 or r.cents is distinct from (r.snapshot->>'subtotal')::int+(r.snapshot->>'fee')::int))
 or new.needs_review is distinct from false
 or (new.credited and (new.provider_state is distinct from 'processed' or new.payment_id is null or exists(select 1 from private.pe_live_attempts z where z.id<>r.id and z.payment_ref='mercadopago:'||new.payment_id)))
 or new.amount_cents<>r.cents or (r.provider_id is not null and r.provider_id<>new.provider_id) or r.state='review'
 or (r.state='declined' and new.credited) then
 update private.pe_live_attempts set state='review' where id=r.id;return new;end if;
 if not new.credited then
  update private.pe_live_attempts set provider_id=new.provider_id,state=case when new.provider_state in ('failed','canceled','cancelled','expired') then 'declined' else 'pending' end where id=r.id;
  return new;
 end if;
 begin
  select name into strict shop from public.pe_businesses where id=r.business_id and status='active' and (r.snapshot#>>'{address,service}'='pickup' or delivery_mode=r.snapshot->>'mode');
  if r.created_at<now()-interval '30 minutes' then raise exception 'Late payment';end if;
  update private.pe_live_attempts set provider_id=new.provider_id,state='confirmed',payment_ref='mercadopago:'||new.payment_id,order_id=oid where id=r.id;
  insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
  values(oid,r.customer_id,r.business_id,r.request_id,shop,r.snapshot->'address',r.snapshot->'items',(r.snapshot->>'subtotal')::int,coalesce((r.snapshot->>'fee')::int,0),r.snapshot->>'mode',
 case when r.snapshot->>'mode'='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
  jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now(),'source','yape_live')));
 exception when others then
  update private.pe_live_attempts set state='review',provider_id=new.provider_id where id=r.id;
  raise warning 'Review paid order % (%)',r.id,sqlstate;
 end;
 return new;
end $function$;
select cron.schedule('pe_clear_cart_quotes','*/5 * * * *','delete from private.pe_cart_quotes where expires_at<now()');
commit;

begin;
set local lock_timeout='4s';
create table private.pe_inner_menu(business_id uuid primary key,product_id uuid unique not null,enabled boolean not null default true);
create table private.pe_inner_rider(user_id uuid primary key);
revoke all on private.pe_inner_menu,private.pe_inner_rider from public,anon,authenticated;
insert into private.pe_inner_menu values('eaf03000-0000-4000-8000-000000000001','ea919001-deb3-4c9f-9aca-610de887f9b3',true),('783613f6-4073-4764-ab1c-6585aa15e6eb','61794f0c-97a0-4c1f-895f-96bddf3500ae',true);
insert into public.pe_businesses(id,slug,name,category,business_type,public_address,district,pickup_lat,pickup_lng,status,is_open,delivery_mode,service_week,logo_url,cover_url)
 select '783613f6-4073-4764-ab1c-6585aa15e6eb','jijunas-lurin','Jijunas Lurín',category,business_type,'Plaza de Armas de Lurín · Punto de encuentro','Lurín',-12.2732,-76.8690,'active',true,'platform','[["24h"],["24h"],["24h"],["24h"],["24h"],["24h"],["24h"]]'::jsonb,logo_url,cover_url
 from public.pe_businesses where id='eaf03000-0000-4000-8000-000000000001' and slug='jijunas';
insert into private.pe_business_members (business_id,user_id,role) select '783613f6-4073-4764-ab1c-6585aa15e6eb',user_id,role from private.pe_business_members where business_id='eaf03000-0000-4000-8000-000000000001' and role in ('owner','manager');
insert into private.pe_test_shops(business_id) values('783613f6-4073-4764-ab1c-6585aa15e6eb');
insert into private.pe_services_pilot(business_id,pickup,delivery) values('783613f6-4073-4764-ab1c-6585aa15e6eb',true,true);
insert into public.pe_products(id,business_id,name,description,price_cents,available,option_groups,image_url)
 select m.product_id,m.business_id,'Alitas','Porción de alitas',300,true,'[]'::jsonb,(select image_url from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and name='Alitas Broaster' limit 1)
 from private.pe_inner_menu m;
create function private.pe_inner_access() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_checkout_qa_testers where user_id=auth.uid()) or
 exists(select from private.pe_business_members where business_id='783613f6-4073-4764-ab1c-6585aa15e6eb' and user_id=auth.uid()) or
 exists(select from private.pe_inner_rider where user_id=auth.uid()) or public.pe_my_role()='superadmin'
$$;
revoke all on function private.pe_inner_access() from public;
grant execute on function private.pe_inner_access() to anon,authenticated;
create policy pe_inner_visibility on public.pe_businesses as restrictive for select to anon,authenticated using(id<>'783613f6-4073-4764-ab1c-6585aa15e6eb' or private.pe_inner_access());
create policy pe_inner_products on public.pe_products as restrictive for select to anon,authenticated using((business_id<>'783613f6-4073-4764-ab1c-6585aa15e6eb' and id<>'ea919001-deb3-4c9f-9aca-610de887f9b3') or private.pe_inner_access());
create function private.pe_inner_item(b uuid,lines jsonb,total int,fee int,service text) returns boolean language sql immutable set search_path='' as $$
 select (jsonb_array_length(lines)=1 and ((b='eaf03000-0000-4000-8000-000000000001' and lines#>>'{0,id}'='ea919001-deb3-4c9f-9aca-610de887f9b3') or (b='783613f6-4073-4764-ab1c-6585aa15e6eb' and lines#>>'{0,id}'='61794f0c-97a0-4c1f-895f-96bddf3500ae'))
 and lines#>>'{0,unit_cents}'='300' and lines#>'{0,options}'='[]'::jsonb and (lines#>>'{0,qty}')::int between 1 and 99
 and total=300*(lines#>>'{0,qty}')::int and total=(lines#>>'{0,line_cents}')::int
 and ((service='delivery' and fee=190) or (service='pickup' and fee=0))) is true
$$;
create function private.pe_inner_available(c uuid,b uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_inner_menu m join private.pe_test_shops t using(business_id)
 join public.pe_products p on p.business_id=m.business_id and p.id=m.product_id
 where m.enabled and m.business_id=b and p.available and p.price_cents=300 and exists(select from private.pe_checkout_qa_testers where user_id=c))
$$;
create function private.pe_inner_valid(c uuid,b uuid,s jsonb) returns boolean language sql stable security definer set search_path='' as $$
 select private.pe_inner_available(c,b) and private.pe_inner_item(b,s->'items',(s->>'subtotal')::int,(s->>'fee')::int,s#>>'{address,service}')
$$;
create function private.pe_inner_dispatch(b uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_inner_rider i join private.pe_riders_qa r using(user_id)
 join public.pe_businesses shop on shop.id=b where r.online and r.status='approved' and r.last_seen>now()-interval '2 minutes'
 and private.pe_distance_m(shop.pickup_lat,shop.pickup_lng,r.latitude,r.longitude)<=7000
 and not exists(select from private.pe_orders_qa o where o.rider_id=r.user_id and o.status not in ('delivered','rejected','cancelled')))
$$;
revoke all on function private.pe_inner_item(uuid,jsonb,int,int,text),private.pe_inner_available(uuid,uuid),private.pe_inner_valid(uuid,uuid,jsonb),private.pe_inner_dispatch(uuid) from public,anon,authenticated;
alter table private.pe_orders_qa drop constraint pe_order_minimum_with_pickup, add constraint pe_order_minimum_with_pickup check ((((subtotal_cents >= 2000) OR (((subtotal_cents = 300) AND (delivery_cents = 0) AND (business_id = 'eaf03000-0000-4000-8000-000000000001'::uuid) AND ((address_snapshot ->> 'service'::text) = 'pickup'::text) AND (jsonb_array_length(items) = 1) AND ((items #>> '{0,id}'::text[]) = '1d59cce1-5fb7-415d-ad92-adaa81aa5326'::text) AND ((items #>> '{0,qty}'::text[]) = '1'::text)) IS TRUE))) or private.pe_inner_item(business_id,items,subtotal_cents::int,delivery_cents::int,address_snapshot->>'service'));
alter table private.pe_orders_qa drop constraint pe_orders_qa_delivery_cents_check, add constraint pe_orders_qa_delivery_cents_check check ((
CASE
    WHEN ((address_snapshot ->> 'service'::text) = 'pickup'::text) THEN ((delivery_cents = 0) AND (delivery_mode = 'own'::text) AND (fulfillment = 'own'::text))
    ELSE ((delivery_cents >= 600) AND (delivery_cents <= 3000))
END) or private.pe_inner_item(business_id,items,subtotal_cents::int,delivery_cents::int,address_snapshot->>'service'));
CREATE OR REPLACE FUNCTION private.pe_service_catalog(viewer uuid, viewer_role text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_object_agg(s.key,case when t.business_id is null then s.value
   else s.value||jsonb_build_object('offer_id',m2.product_id,'delivery',coalesce((s.value->>'delivery')::boolean,false) and private.pe_inner_dispatch(b.id)) end),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 join public.pe_businesses b on b.id=s.key::uuid and b.status='active'
 left join private.pe_test_shops t on t.business_id=b.id
 left join private.pe_inner_menu m2 on b.id=m2.business_id
 where exists(select from public.pe_delivery_config_qa where id=1 and enabled)
 and ((t.business_id is null and exists(select from private.pe_merchant_applications_qa m
       where m.business_id=b.id and m.review_status='approved'))
 or (t.business_id is not null and viewer_role='customer' and private.pe_inner_available(viewer,b.id)));
$function$;
CREATE OR REPLACE FUNCTION public.pe_quote_delivery_qa(p_business uuid, p_address uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare cfg public.pe_delivery_config_qa%rowtype; a public.pe_addresses%rowtype; b public.pe_businesses%rowtype; d double precision; opened boolean;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
 select * into cfg from public.pe_delivery_config_qa where id=1;
 if cfg.enabled is not true then return jsonb_build_object('status','paused');end if;
 select * into a from public.pe_addresses where id=p_address and user_id=auth.uid();
 if not found then raise exception 'Dirección no disponible' using errcode='42501';end if;
 select * into b from public.pe_businesses where id=p_business and status='active';
 if not found then return jsonb_build_object('status','unavailable');end if;
 if not (public.pe_live_services()->p_business::text ? 'offer_id' is true) and (a.district<>'Pachacámac' or b.district<>'Pachacámac') then return jsonb_build_object('status','outside_district');end if;
 if a.latitude is null or a.longitude is null then return jsonb_build_object('status','address_missing');end if;
 if b.pickup_lat is null or b.pickup_lng is null then return jsonb_build_object('status','pickup_missing');end if;
 d=private.pe_distance_m(b.pickup_lat,b.pickup_lng,a.latitude,a.longitude);
 if d>cfg.radius_m then return jsonb_build_object('status','outside_radius','distance_m',round(d)::int,'radius_m',cfg.radius_m);end if;
 select is_open_now into opened from public.pe_business_open_state where id=b.id;
 return jsonb_build_object('status','estimated','distance_m',round(d)::int,'fee_cents',case when public.pe_live_services()->p_business::text ? 'offer_id' then 190 else public.pe_route_fee(d::numeric,cfg.fee_cents,cfg.included_m,cfg.extra_cents,cfg.price_mode) end,'radius_m',cfg.radius_m,'minimum_cents',case when public.pe_live_services()->p_business::text ? 'offer_id' then 300 else 2000 end,'is_open',coalesce(opened,false),'delivery_configured',b.delivery_mode<>'unconfigured','qa_only',true);
end $function$;
CREATE OR REPLACE FUNCTION public.pe_cart_quote(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint, p_phone text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare internal boolean:=private.pe_inner_available(auth.uid(),p_business);p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid:=gen_random_uuid();snap jsonb;
begin
 if not exists(select from public.pe_delivery_config_qa where id=1 and enabled) then raise exception 'Pedidos pausados';end if;
 if p_customer is null or public.pe_my_role() is distinct from 'customer' then raise insufficient_privilege;end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 if p_request is null or p_expected is null or p_expected not between 300 and 1000000 or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Reserved';end if;
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for another payment provider';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active'
 and (internal or (exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')
 and not exists(select 1 from private.pe_test_shops t where t.business_id=p_business)));
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  b.delivery_mode:='own';a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
  if (internal and not private.pe_inner_dispatch(p_business)) or (not internal and (q->>'fee_cents')::int not between 600 and 3000) or b.delivery_mode not in ('own','platform','mixed') or coalesce(p_phone,'') !~ '^[+][1-9][0-9]{6,14}$' then raise exception 'Invalid delivery';end if;
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if internal and not private.pe_inner_item(p_business,items,total::int,(q->>'fee_cents')::int,case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end) then raise exception 'Selección no disponible';end if;
 if total is null or (not internal and total<2000) or total>1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('version',2,'fee',(q->>'fee_cents')::int,'items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 insert into private.pe_cart_quotes values(p_customer,rid,p_request,p_business,p_expected,snap,
 case when snap#>>'{address,service}'='delivery' then p_phone end,clock_timestamp()+interval '30 seconds')
 on conflict(customer_id) do update set nonce=excluded.nonce,request_id=excluded.request_id,business_id=excluded.business_id,cents=excluded.cents,snapshot=excluded.snapshot,phone=excluded.phone,expires_at=excluded.expires_at;
 return rid;
end $function$;
CREATE OR REPLACE FUNCTION public.pe_claim_yape_cart(p_user uuid, p_request uuid, p_nonce uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q private.pe_cart_quotes; old_attempt private.pe_live_attempts; v jsonb;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,0));
 perform pg_advisory_xact_lock(hashtextextended(p_user::text||p_request::text,0));
 select * into old_attempt from private.pe_live_attempts where customer_id=p_user and (request_id=p_request or state in ('claimed','pending','credited','review')) order by (request_id=p_request) desc limit 1 for update;
 if found then return jsonb_build_object('start',false,'request',old_attempt.request_id,'state',old_attempt.state);end if;
 delete from private.pe_cart_quotes where customer_id=p_user and request_id=p_request and nonce=p_nonce and expires_at>clock_timestamp() returning * into strict q;
 if (exists(select from private.pe_test_shops t where t.business_id=q.business_id) and not private.pe_inner_valid(p_user,q.business_id,q.snapshot)) or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=10
 or exists(select from private.pe_orders_qa where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_checkout_qa_reservations where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_user and request_id=p_request)
 then return jsonb_build_object('state','unavailable');end if;
 v:=public.pe_live_claim(p_user,q.business_id,p_request,'yape',q.cents,q.snapshot);
 if q.phone is not null and (v->>'start')::boolean then
 insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(p_user,p_request,q.phone);
 end if;
 return v||jsonb_build_object('cents',q.cents,'request',p_request);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_live_minimum_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare item jsonb:=new.snapshot#>'{items,0}'; subtotal bigint:=(new.snapshot->>'subtotal')::bigint;
begin
 if subtotal is null or subtotal>new.cents or subtotal<300 then raise exception 'Invalid subtotal';end if;
 if new.method='yape' and new.cents=subtotal+(new.snapshot->>'fee')::int and private.pe_inner_valid(new.customer_id,new.business_id,new.snapshot) then return new;end if;
 if subtotal<2000 and (new.cents=300 and subtotal=300 and new.snapshot#>>'{address,service}'='pickup'
 and jsonb_array_length(new.snapshot->'items')=1 and item->>'qty'='1' and item->>'unit_cents'='300'
 and item->>'line_cents'='300' and item->'options'='[]'::jsonb and exists(
 select from private.pe_live_pickup_offers o join public.pe_products p on p.id=o.product_id and p.business_id=o.business_id
 where o.customer_id=new.customer_id and o.business_id=new.business_id and o.product_id=(item->>'id')::uuid
 and p.price_cents=300 and p.available and o.expires_at>clock_timestamp())) is not true
 then raise exception 'Minimum purchase not met';end if;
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
 or (r.snapshot->>'version'='2' and (((r.snapshot->>'subtotal')::int<2000 and not private.pe_inner_item(r.business_id,r.snapshot->'items',(r.snapshot->>'subtotal')::int,(r.snapshot->>'fee')::int,r.snapshot#>>'{address,service}')) or r.cents is distinct from (r.snapshot->>'subtotal')::int+(r.snapshot->>'fee')::int))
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
CREATE OR REPLACE FUNCTION private.pe_rider_feed_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; assigned jsonb; offers jsonb:='[]'; fresh boolean; completed int; revenue bigint;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved';if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 fresh=r.online and coalesce(r.last_seen>now()-interval '2 minutes',false);
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'pickup_pin_required',o.pickup_pin is not null,'pickup_verified_by_merchant',o.pickup_verified_by_merchant,'pickup_pin',case when o.pickup_verified_by_merchant and o.status='ready' then o.pickup_pin else null end,'pickup_pin_locked',o.pickup_pin_attempts>=5,'contact',case when o.status='on_the_way' and o.fulfillment='platform' and o.rider_id=u then
 (select c.phone from private.pe_delivery_contact_pilot c where c.customer_id=o.customer_id and c.request_id=o.request_id) end,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected','cancelled');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'search_radius_m',private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now()),'distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where (not exists(select from private.pe_inner_menu im where im.business_id=o.business_id) or exists(select from private.pe_inner_rider ir where ir.user_id=u)) and o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and not exists(select 1 from private.pe_rider_declined_qa x where x.order_id=o.id and x.rider_id=u) and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now())
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('rider_radius_m',7000,'online',fresh,'rider_position',case when fresh and r.latitude is not null and r.longitude is not null then jsonb_build_object('latitude',r.latitude,'longitude',r.longitude) else null end,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_action_qa(p_order uuid, p_action text, p_pin text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; o private.pe_orders_qa%rowtype; b public.pe_businesses%rowtype; next_status text; t timestamptz:=clock_timestamp();
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved' for update;if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 select * into o from private.pe_orders_qa where id=p_order for update;
 if not found or not (not exists(select from private.pe_inner_menu im where im.business_id=o.business_id) or exists(select from private.pe_inner_rider ir where ir.user_id=u)) or o.fulfillment<>'platform' then raise exception 'Pedido no disponible' using errcode='42501';end if;
 if p_action='decline' then
  if o.rider_id is not null or o.status not in ('accepted','preparing','ready') then return jsonb_build_object('ok',false,'message','El pedido ya fue tomado o no está disponible.');end if;
  if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' or o.customer_id=u then raise exception 'Oferta no disponible';end if;
  select * into b from public.pe_businesses where id=o.business_id and status='active';
  if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),t),true) then raise exception 'Oferta no disponible';end if;
  insert into private.pe_rider_declined_qa(order_id,rider_id) values(p_order,u) on conflict do nothing;
  update private.pe_rider_push_jobs_qa set finished_at=t,last_result='declined' where order_id=p_order and device_id in (select id from private.pe_push_devices_qa where user_id=u);
  return jsonb_build_object('ok',true);
 end if;
 if p_action='accept' then
 if o.rider_id is not null and o.rider_id<>u then return jsonb_build_object('ok',false,'message','Otro repartidor tomó el pedido antes que tú.');end if;
 if o.rider_id=u then return jsonb_build_object('ok',true);end if;
 if exists(select 1 from private.pe_rider_declined_qa where order_id=p_order and rider_id=u) then return jsonb_build_object('ok',false,'message','Ya rechazaste esta solicitud.');end if;
 if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' then raise exception 'Actualiza tu ubicación y disponibilidad';end if;
 if o.rider_id is not null or o.status not in ('accepted','preparing','ready') or o.customer_id=u then raise exception 'Pedido no disponible';end if;
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Ya tienes un pedido activo';end if;
 select * into b from public.pe_businesses where id=o.business_id and status='active';
 if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),t),true) then raise exception 'Fuera del radio de recojo';end if;
 update private.pe_orders_qa set rider_id=u,rider_assigned_at=t,pickup_pin=private.pe_unique_pickup_pin_qa(o.business_id,o.id),pickup_pin_attempts=0,pickup_pin_reset_at=null,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_assigned','at',t)) where id=p_order;
 return jsonb_build_object('ok',true);
 end if;
 if o.rider_id is distinct from u then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 if p_action='release' then
  if o.status not in ('accepted','preparing','ready') then raise exception 'Después del recojo contacta a administración';end if;
  update private.pe_orders_qa set rider_id=null,rider_assigned_at=null,dispatch_restarted_at=t,pickup_pin=private.pe_generate_pin_qa(),pickup_pin_attempts=0,pickup_pin_reset_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_released','at',t)) where id=p_order;
  update private.pe_rider_push_jobs_qa j set finished_at=null,next_at=t,attempts=0,sent_count=0,last_result=null,lease_id=null,lease_until=null where j.order_id=p_order and j.device_id in (select d.id from private.pe_push_devices_qa d where d.user_id<>u) and (j.lease_until is null or j.lease_until<t);
  return jsonb_build_object('ok',true);
 end if;
 if p_action='pickup' and o.pickup_verified_by_merchant then raise exception 'El restaurante debe confirmar el recojo con tu PIN';end if;
 if p_action='pickup' and o.status='ready' and o.pickup_pin is not null then
  if o.pickup_pin_attempts>=5 then return jsonb_build_object('ok',false,'message','Código de recojo bloqueado. Solicita uno nuevo al restaurante.');end if;
  if p_pin is distinct from o.pickup_pin then update private.pe_orders_qa set pickup_pin_attempts=pickup_pin_attempts+1 where id=p_order;return jsonb_build_object('ok',false,'message','Código de recojo incorrecto.');end if;
 end if;
 next_status=case when o.status='ready' and p_action='pickup' then 'picked_up' when o.status='picked_up' and p_action='dispatch' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_order;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',t)) where id=p_order;
 return jsonb_build_object('ok',true,'status',next_status);
end $function$;
create or replace view private.pe_rider_push_eligible_qa as  SELECT e.order_id,
    e.device_id,
    e.token
   FROM (( SELECT o.id AS order_id,
            d.id AS device_id,
            d.token
           FROM (((((private.pe_orders_qa o
             JOIN pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
             JOIN private.pe_riders_qa r ON (((r.status = 'approved'::text) AND r.online AND (r.last_seen > (now() - '00:02:00'::interval)) AND (r.vehicle <> 'quad'::text) AND ((r.vehicle <> ALL (ARRAY['motorcycle'::text, 'car'::text])) OR (r.vehicle_plate IS NOT NULL)))))
             JOIN private.pe_user_roles rr ON (((rr.user_id = r.user_id) AND (rr.role = 'rider'::text))))
             JOIN private.pe_push_devices_qa d ON (((d.user_id = r.user_id) AND (d.app_role = 'rider'::text) AND d.enabled)))
             JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
          WHERE (not exists(select from private.pe_inner_menu im where im.business_id=o.business_id) or exists(select from private.pe_inner_rider ir where ir.user_id=r.user_id)) and ((o.fulfillment = 'platform'::text) AND (o.rider_id IS NULL) AND (o.status = ANY (ARRAY['accepted'::text, 'preparing'::text, 'ready'::text])) AND (o.customer_id <> r.user_id) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())) AND (private.pe_distance_m(r.latitude, r.longitude, b.pickup_lat, b.pickup_lng) <= (private.pe_rider_radius_qa(COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at), now()))::double precision) AND (NOT (EXISTS ( SELECT 1
                   FROM private.pe_orders_qa a
                  WHERE ((a.rider_id = r.user_id) AND (a.status <> ALL (ARRAY['delivered'::text, 'rejected'::text, 'cancelled'::text])))))))) e
     JOIN private.pe_push_devices_qa dev ON ((dev.id = e.device_id)))
  WHERE (private.pe_operational_session_ok_qa(dev.user_id, dev.session_id) AND (NOT (EXISTS ( SELECT 1
           FROM private.pe_rider_declined_qa r
          WHERE ((r.order_id = e.order_id) AND (r.rider_id = dev.user_id))))));

do $verify$
declare v uuid; rec record; z jsonb; q jsonb;
begin
 select user_id into strict v from private.pe_checkout_qa_testers;
 if exists(select from private.pe_inner_menu m where private.pe_service_catalog(null,null)?m.business_id::text or private.pe_service_catalog(gen_random_uuid(),'customer')?m.business_id::text) then raise exception 'public exposure';end if;
 if not exists(select from private.pe_business_members where business_id='783613f6-4073-4764-ab1c-6585aa15e6eb' and role='owner') then raise exception 'owner';end if;
 for rec in select * from private.pe_inner_menu loop
  q:=private.pe_service_catalog(v,'customer')->rec.business_id::text;
  if q->>'offer_id' is distinct from rec.product_id::text or (q->>'pickup') is distinct from 'true' then raise exception 'catalog';end if;
  z:=jsonb_build_array(private.pe_price_line_qa(rec.business_id,jsonb_build_object('id',rec.product_id,'qty',1,'extraIds','[]'::jsonb)));
  if not private.pe_inner_item(rec.business_id,z,300,190,'delivery') or not private.pe_inner_item(rec.business_id,z,300,0,'pickup') or private.pe_inner_item(rec.business_id,z,300,0,'delivery') or private.pe_inner_item(rec.business_id,z||z,600,190,'delivery') or private.pe_inner_item(rec.business_id,jsonb_set(z,'{0,id}',to_jsonb(gen_random_uuid())),300,190,'delivery') then raise exception 'Invalid offer validation';end if;
 end loop;
end $verify$;
commit;

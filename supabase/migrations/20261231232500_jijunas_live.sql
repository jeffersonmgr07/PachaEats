alter table private.pe_test_shops add column commercial_since timestamptz;
create function private.pe_direct_live(p_shop uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_test_shops t join public.pe_businesses b on b.id=t.business_id
 where t.business_id=p_shop and t.commercial_since<=now() and b.status='active'
 and exists(select from private.pe_business_members m join private.pe_user_roles r using(user_id) where m.business_id=p_shop and m.role='owner' and r.role='merchant')
 and not exists(select from private.pe_merchant_applications_qa m where m.business_id=p_shop and m.review_status is distinct from 'approved'))
$$;
revoke all on function private.pe_direct_live(uuid) from public,anon,authenticated;
update private.pe_test_shops set commercial_since=now() where business_id='eaf03000-0000-4000-8000-000000000001';
update private.pe_inner_menu set enabled=false where business_id='eaf03000-0000-4000-8000-000000000001';
update public.pe_products set available=(id<>'ea919001-deb3-4c9f-9aca-610de887f9b3'),price_cents=case when id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' then 300 else price_cents end where business_id='eaf03000-0000-4000-8000-000000000001' and (not available or id in ('ea919001-deb3-4c9f-9aca-610de887f9b3','1d59cce1-5fb7-415d-ad92-adaa81aa5326'));

CREATE OR REPLACE FUNCTION private.pe_service_catalog(viewer uuid, viewer_role text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_object_agg(s.key,case when b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() then s.value||jsonb_build_object('offer_id','1d59cce1-5fb7-415d-ad92-adaa81aa5326','delivery',false,'offer_cents',200) when t.business_id is null or private.pe_direct_live(b.id) then s.value
   else s.value||jsonb_build_object('offer_id',m2.product_id,'delivery',coalesce((s.value->>'delivery')::boolean,false) and private.pe_inner_dispatch(b.id)) end),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 join public.pe_businesses b on b.id=s.key::uuid and b.status='active'
 left join private.pe_test_shops t on t.business_id=b.id
 left join private.pe_inner_menu m2 on b.id=m2.business_id
 where exists(select from public.pe_delivery_config_qa where id=1 and enabled)
 and ((b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() and exists(select from public.pe_products p where p.id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and p.available and p.price_cents=200)) or private.pe_direct_live(b.id) or (t.business_id is null and exists(select from private.pe_merchant_applications_qa m
       where m.business_id=b.id and m.review_status='approved'))
 or (t.business_id is not null and viewer_role='customer' and private.pe_inner_available(viewer,b.id)));
$function$;

CREATE OR REPLACE FUNCTION private.pe_inner_available(c uuid, b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select exists(select from private.pe_inner_menu m join private.pe_test_shops t using(business_id)
 join public.pe_products p on p.business_id=m.business_id and p.id=m.product_id
 where t.commercial_since is null and m.enabled and m.business_id=b and p.available and p.price_cents=300 and (exists(select from private.pe_checkout_qa_testers where user_id=c) or private.pe_inner_invited(c)))
$function$;

CREATE OR REPLACE FUNCTION private.pe_fries_visible()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select private.pe_direct_live('eaf03000-0000-4000-8000-000000000001') or private.pe_fries_open() or exists(select from private.pe_live_pickup_offers where customer_id=auth.uid() and product_id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and expires_at>now())
 or exists(select from private.pe_managed_business_ids() x where x='eaf03000-0000-4000-8000-000000000001'::uuid);
$function$;

CREATE OR REPLACE FUNCTION public.pe_cart_quote(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint, p_phone text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare fries boolean:=coalesce(p_business='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() and p_expected=200 and p_address='00000000-0000-4000-8000-000000000000',false); internal boolean:=fries or private.pe_inner_available(auth.uid(),p_business);p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid:=gen_random_uuid();snap jsonb;
begin
 if not exists(select from public.pe_delivery_config_qa where id=1 and enabled) then raise exception 'Pedidos pausados';end if;
 if p_customer is null or public.pe_my_role() is distinct from 'customer' then raise insufficient_privilege;end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 if p_request is null or p_expected is null or (not fries and p_expected not between 300 and 1000000) or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Reserved';end if;
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for another payment provider';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active'
 and (internal or private.pe_direct_live(p_business) or (exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')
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
 if (total=200 or fries) and not (fries and private.pe_fries_item(p_business,items,total::int,(q->>'fee_cents')::int,'pickup')) then raise exception 'Oferta no disponible';end if;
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
 if (exists(select from private.pe_test_shops t where t.business_id=q.business_id and t.commercial_since is null) and not private.pe_inner_valid(p_user,q.business_id,q.snapshot)) or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=10
 or exists(select from private.pe_orders_qa where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_checkout_qa_reservations where customer_id=p_user and request_id=p_request)
 or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_user and request_id=p_request)
 then return jsonb_build_object('state','unavailable');end if;

 if q.cents=200 and private.pe_fries_snapshot(q.business_id,q.snapshot) and exists(
 select from private.pe_card_live c where c.buyer=p_user and c.business=q.business_id and c.cents=200 and (c.request=p_request or c.state in ('pending','review'))
 ) then return '{"state":"unavailable"}'::jsonb;end if;
 v:=public.pe_live_claim(p_user,q.business_id,p_request,'yape',q.cents,q.snapshot);
 if q.phone is not null and (v->>'start')::boolean then
 insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(p_user,p_request,q.phone);
 end if;
 return v||jsonb_build_object('cents',q.cents,'request',p_request);
end $function$;

CREATE OR REPLACE FUNCTION private.pe_card_block_cross()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if exists(select 1 from private.pe_card_gate where buyer=new.customer_id) or private.pe_direct_live(new.business_id) then
  perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text,0));
  if exists(select from private.pe_card_live where buyer=new.customer_id and
   (request=new.request_id or state in ('pending','review'))) then raise exception 'Consultar pago anterior';end if;
 end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.pe_card_server(op text, v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare commercial boolean:=exists(select from public.pe_products p where p.id::text=v->>'product' and p.available and private.pe_direct_live(p.business_id));
 u uuid:=(v->>'buyer')::uuid; req uuid:=(v->>'request')::uuid; rid uuid:=(v->>'id')::uuid;
 a private.pe_card_live; q private.pe_cart_quotes; internal boolean; shop_name text;
 tid text:=v->>'tx'; oid uuid:=gen_random_uuid(); code text;
begin
 if op in ('config','reserve','status') then
  if not exists(select from private.pe_card_gate where buyer=u)
 and not commercial and not (private.pe_fries_open() and coalesce(v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326',false))
 and not exists(select from private.pe_card_live where buyer=u and business='eaf03000-0000-4000-8000-000000000001' and (request=req or state in ('pending','review'))) then return '{"enabled":false}'::jsonb;end if;
  if op='config' then return jsonb_build_object('enabled',exists(select from private.pe_card_gate where enabled and (commercial or buyer=u or (private.pe_fries_open() and v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326'))),
   'open',(select request from private.pe_card_live where buyer=u and state in ('pending','review'))); end if;
  if op='status' then
   select * into a from private.pe_card_live where buyer=u and request=req;
   return jsonb_build_object('state',coalesce(a.state,'not_found'),'order',a.order_id,'request',req);
  end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,0));
  perform pg_advisory_xact_lock(hashtextextended(u::text||req::text,0));
  select * into a from private.pe_card_live where buyer=u and (request=req or state in ('pending','review')) order by (request=req) desc limit 1;
  if found then return jsonb_build_object('state',a.state,'request',a.request,'order',a.order_id);end if;
  if not exists(select from private.pe_card_gate where enabled and (commercial or buyer=u or (v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and private.pe_fries_open())) for share)
   or exists(select from private.pe_live_attempts where customer_id=u and (request_id=req or state in ('claimed','pending','credited','review')))
   or exists(select from private.pe_orders_qa where customer_id=u and request_id=req)
   or exists(select from private.pe_checkout_qa_reservations where customer_id=u and request_id=req)
   or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=u and request_id=req)
   then return '{"state":"blocked"}'::jsonb; end if;
  delete from private.pe_cart_quotes where customer_id=u and request_id=req and nonce=(v->>'nonce')::uuid and expires_at>clock_timestamp() returning * into strict q;
  if not exists(select from private.pe_card_gate where buyer=u) and not (commercial and private.pe_direct_live(q.business_id)) and not (private.pe_fries_open() and private.pe_fries_snapshot(q.business_id,q.snapshot)) then return '{"state":"blocked"}'::jsonb;end if;
  internal:=exists(select from private.pe_test_shops where business_id=q.business_id and commercial_since is null);
  if not exists(select from public.pe_businesses where id=q.business_id and status='active')
   or (internal and (private.pe_inner_valid(u,q.business_id,q.snapshot) is not true or q.cents not in (300,490) and not (q.cents=200 and private.pe_fries_snapshot(q.business_id,q.snapshot) and private.pe_fries_open())))
   or (not internal and ((q.snapshot->>'subtotal')::bigint<2000 or not private.pe_direct_live(q.business_id) and not exists(select from private.pe_merchant_applications_qa where business_id=q.business_id and review_status='approved')))
   or q.cents is distinct from (q.snapshot->>'subtotal')::bigint+(q.snapshot->>'fee')::int
   or (v->>'shop') !~ '^[0-9]{8}$' then raise exception 'Recotizar';end if;
  insert into private.pe_card_live(buyer,request,business,shop,cents,snapshot,internal)
   values(u,req,q.business_id,v->>'shop',q.cents,q.snapshot,internal) returning * into a;
  if q.phone is not null then insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(u,req,q.phone);end if;
  return jsonb_build_object('start',true,'id',a.id,'amount',a.cents);
 end if;
 if op='lookup' then select * into a from private.pe_card_live where id=rid;
  if not found then return null;end if;
  return jsonb_build_object('id',a.id,'shop',a.shop,'cents',a.cents);end if;
 if op not in ('credit','review') or op is null then raise exception 'Invalid action';end if;
 select * into strict a from private.pe_card_live where id=rid for update;
 if op='review' or row(v->>'shop',(v->>'amount')::bigint,v->>'method',v->>'currency',v->>'env')
   is distinct from row(a.shop,a.cents,'CARD'::text,'PEN'::text,'PRODUCTION'::text)
   or (tid ~ '^[a-f0-9]{32}$') is not true or (a.tx is not null and a.tx<>tid) then
  insert into private.pe_card_log values(rid,'review',coalesce(tid,'')) on conflict do nothing;
  update private.pe_card_live set state='review' where id=rid and state='pending';
  return '{"state":"review"}'::jsonb;
 end if;
 if a.state='confirmed' then return '{"state":"confirmed"}'::jsonb;end if;
 perform pg_advisory_xact_lock(hashtextextended(a.buyer::text||a.request::text,0));
 insert into private.pe_card_log values(rid,'paid',tid) on conflict do nothing;
 begin
  if a.state<>'pending' or a.created_at<clock_timestamp()-interval '30 minutes' then raise exception 'reconcile';end if;
  select name into strict shop_name from public.pe_businesses where id=a.business and status='active'
    and (a.snapshot#>>'{address,service}'='pickup' or delivery_mode=a.snapshot->>'mode') for share;
  if a.internal and not private.pe_fries_snapshot(a.business,a.snapshot) and private.pe_inner_valid(a.buyer,a.business,a.snapshot) is not true then raise exception 'review';end if;
  update private.pe_card_live set state='confirmed',tx=tid,paid_at=now(),order_id=oid where id=rid;
  insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
  values(oid,a.buyer,a.business,a.request,shop_name,a.snapshot->'address',a.snapshot->'items',(a.snapshot->>'subtotal')::bigint,(a.snapshot->>'fee')::int,a.snapshot->>'mode',
   case when a.snapshot->>'mode'='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
   jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now(),'source','izipay_live')));
 exception when others then
  code:=sqlstate;
  update private.pe_card_live set state='review' where id=rid;
  insert into private.pe_card_log values(rid,'review_'||code,tid) on conflict do nothing;
  return '{"state":"review"}'::jsonb;
 end;
 return '{"state":"confirmed"}'::jsonb;
end $function$;
do $$ begin
 if not private.pe_direct_live('eaf03000-0000-4000-8000-000000000001') or private.pe_fries_open() or (select count(*) from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and available)<>17 or not exists(select from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and price_cents=300 and available) or not coalesce((public.pe_live_services()->'eaf03000-0000-4000-8000-000000000001'->>'pickup')::boolean,false) then raise exception 'Jijunas activation check failed';end if;
end $$;

create table private.pe_services_pilot(
 business_id uuid primary key references public.pe_businesses on delete cascade,
 delivery boolean not null,pickup boolean not null, check(delivery or pickup));
alter table private.pe_services_pilot enable row level security;
revoke all on private.pe_services_pilot from public,anon,authenticated;
insert into private.pe_services_pilot select id,true,true from public.pe_businesses where name='Jijunas (prueba)' and status='active';

create function public.pe_services_pilot(p_id uuid default null,p_delivery boolean default null,p_pickup boolean default null,p_mode text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if p_id is not null then
  if auth.uid() is null or not exists(select from private.pe_managed_business_ids() x where x=p_id) then raise exception 'Acceso restringido';end if;
  if p_delivery is not null then
   if p_pickup is null or not(p_delivery or p_pickup) or (p_delivery and coalesce(p_mode,'') not in ('platform','mixed','own')) then raise exception 'Elige los servicios y la modalidad de delivery';end if;
   if p_delivery then update public.pe_businesses set delivery_mode=p_mode where id=p_id;end if;
   insert into private.pe_services_pilot values(p_id,p_delivery,p_pickup) on conflict(business_id) do update set delivery=excluded.delivery,pickup=excluded.pickup;
  end if;
  return coalesce((select to_jsonb(s) from private.pe_services_pilot s where business_id=p_id),'{"delivery":true,"pickup":false}'::jsonb);
 end if;
 return (select coalesce(jsonb_object_agg(b.id,jsonb_build_object(
 'pickup',coalesce(s.pickup,false) and nullif(trim(b.public_address),'') is not null,
 'delivery',coalesce(s.delivery,true) and b.delivery_mode<>'unconfigured' and exists(
 select from private.pe_riders_qa r where r.online and r.status='approved' and r.vehicle<>'quad' and r.last_seen>now()-interval '2 minutes'
 and private.pe_distance_m(b.pickup_lat,b.pickup_lng,r.latitude,r.longitude)<=15000
 and not exists(select from private.pe_orders_qa o where o.rider_id=r.user_id and o.status not in ('delivered','cancelled','rejected'))
 ))),'{}') from public.pe_businesses b left join private.pe_services_pilot s on s.business_id=b.id where b.status='active');
end $$;
revoke all on function public.pe_services_pilot(uuid,boolean,boolean,text) from public;
grant execute on function public.pe_services_pilot(uuid,boolean,boolean,text) to authenticated,anon;
alter table private.pe_orders_qa drop constraint pe_orders_qa_delivery_cents_check,
 add constraint pe_orders_qa_delivery_cents_check check(case when address_snapshot->>'service'='pickup' then delivery_cents=0 and delivery_mode='own' and fulfillment='own' else delivery_cents between 600 and 3000 end);

alter table private.pe_riders_qa add column application_email text;
alter table private.pe_merchant_applications_qa add column pilot_checks jsonb not null default '{}';
create function public.pe_apply_pilot(p_name text,p_vehicle text,p_plate text,p_phone text,p_email text,p_docs jsonb)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); subject_name text; subjects text[]:=array['Identidad']; rev int; prev private.pe_riders_qa%rowtype;
begin
 if u is null or public.pe_my_role() is distinct from 'customer' or coalesce(p_phone,'') !~ '^9[0-9]{8}$' or length(p_email)>254 or coalesce(p_email,'') !~ '^[^ @[:space:]]+@[^ @[:space:]]+[.][^ @[:space:]]+$' then raise exception 'Revisa tu celular y correo';end if;
 if not exists(select from private.pe_profile_photos_qa where user_id=u) then raise exception 'Falta la foto de perfil';end if;
 select * into prev from private.pe_riders_qa where user_id=u for update;
 perform private.pe_rider_vehicle_qa(p_name,p_vehicle,p_plate);
 update private.pe_riders_qa set whatsapp='+51'||p_phone,phone_country='PE',application_email=p_email,review_checks='{}',review_started_at=null where user_id=u;
 if p_vehicle in ('motorcycle','car') then subjects:=subjects||array['Licencia de conducir','SOAT'];end if;
 foreach subject_name in array subjects loop
  insert into private.pe_evidence_qa(kind,target,subject,state,note) values('rider',u,subject_name,'requested','Adjunta una foto legible')
  on conflict do nothing;
  select revision into strict rev from private.pe_evidence_qa where kind='rider' and target=u and subject=subject_name for update;
  if nullif(p_docs->>subject_name,'') is not null then
   update private.pe_evidence_qa set state='requested',photo=null,note='Actualiza el documento' where kind='rider' and target=u and subject=subject_name;
   perform private.pe_evidence_qa('rider',null,'upload',subject_name,rev,null,p_docs->>subject_name);
  elsif not exists(select from private.pe_evidence_qa where kind='rider' and target=u and subject=subject_name and state in ('sent','accepted')) or
    (subject_name<>'Identidad' and (prev.vehicle is distinct from p_vehicle or prev.vehicle_plate is distinct from upper(regexp_replace(p_plate,'[ -]','','g')))) then raise exception 'Adjunta %',subject_name;
  end if;
 end loop;
 return true;
end $$;
revoke all on function public.pe_apply_pilot(text,text,text,text,text,jsonb) from public,anon;
grant execute on function public.pe_apply_pilot(text,text,text,text,text,jsonb) to authenticated;
create function public.pe_review_pilot(p_kind text,p_id uuid,p_checks jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; r private.pe_riders_qa%rowtype; a private.pe_merchant_applications_qa%rowtype; missing text[]:='{}'; doc text;
begin
 perform private.pe_require_admin_qa();
 if (auth.jwt()->>'aal') is distinct from 'aal2' then raise exception 'Verifica tu cuenta en dos pasos';end if;
 if p_kind='merchant' then
  if p_checks is not null then
   if jsonb_typeof(p_checks)<>'object' or exists(select from jsonb_each(p_checks) where key not in ('identity','municipal','health','location') or jsonb_typeof(value)<>'boolean') then raise exception 'Revisión inválida';end if;
   perform private.pe_admin_merchant_review_qa(p_id,'review','Revisión de requisitos del comercio');
   update private.pe_merchant_applications_qa set pilot_checks=p_checks where business_id=p_id;
  end if;
  select * into strict a from private.pe_merchant_applications_qa where business_id=p_id;
  return jsonb_build_object('email',(select email from auth.users where id=a.user_id),'phone',a.phone,'checks',a.pilot_checks,'contact',a.contact_name,'document',a.document_number,'address',a.fiscal_address,'category',(select category from public.pe_businesses where id=p_id));
 end if;
 if p_kind is distinct from 'rider' then raise exception 'Solicitud inválida';end if;
 select * into strict r from private.pe_riders_qa where user_id=p_id;
 if not exists(select from private.pe_profile_photos_qa where user_id=p_id) then missing:=array_append(missing,'foto de perfil');end if;
 if r.application_email is null or r.whatsapp is null then missing:=array_append(missing,'completar registro con celular y correo');end if;
 foreach doc in array (case when r.vehicle in ('motorcycle','car') then array['Identidad','Licencia de conducir','SOAT'] else array['Identidad'] end) loop
  if not exists(select from private.pe_evidence_qa where kind='rider' and target=p_id and subject=doc and state='accepted') then missing:=array_append(missing,doc||' sin validar');end if;
 end loop;
 if r.observation is not null then missing:=array_append(missing,'subsanar observación');end if;
 return jsonb_build_object('email',coalesce(r.application_email,(select email from auth.users where id=p_id)),'phone',r.whatsapp,'checks',r.review_checks,'missing',missing);
end $$;
revoke all on function public.pe_review_pilot(text,uuid,jsonb) from public,anon;
grant execute on function public.pe_review_pilot(text,uuid,jsonb) to authenticated;
create function private.pe_gate_pilot() returns trigger language plpgsql security definer set search_path='' as $$
declare msg jsonb;
begin
 if tg_table_name='pe_riders_qa' then
  if old.status='pending' and new.status='approved' then
   msg:=public.pe_review_pilot('rider',new.user_id)->'missing';
   if jsonb_array_length(msg)>0 then raise exception 'Pendiente: %',msg;end if;
  end if;
 elsif old.status is distinct from 'active' and new.status='active' and exists(select from private.pe_merchant_applications_qa where business_id=new.id and review_status in ('pending','review') and not(pilot_checks @> '{"identity":true,"municipal":true,"health":true,"location":true}')) then
  raise exception 'Completa la revisión del comercio';
 end if;
 return new;
end $$;
revoke all on function private.pe_gate_pilot() from public,anon,authenticated;
create trigger pe_gate_pilot before update of status on public.pe_businesses for each row execute function private.pe_gate_pilot();
create trigger pe_gate_pilot before update of status on private.pe_riders_qa for each row execute function private.pe_gate_pilot();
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
 if not exists(select from private.pe_checkout_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) then raise exception 'Actualiza Clientes y paga desde Mercado Pago de prueba' using errcode='42501';end if;
 return new;
end $function$;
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
 delete from private.pe_checkout_qa_reservations where customer_id=p_customer and order_id is null and provider_id is null and expires_at<now()-interval '1 day';
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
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
end $function$;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_settle(p_id uuid, p_payment jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 if r.snapshot#>>'{address,service}'='pickup' then b.delivery_mode:='own';elsif b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_checkout_qa_reservations set paid_at=clock_timestamp(),payment_id=p_payment#>>'{transactions,payments,0,reference_id}',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $function$;
CREATE OR REPLACE FUNCTION private.pe_list_orders_qa(p_business uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); customer boolean; result jsonb;
begin
 if u is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 customer=p_business is null and public.pe_my_role()='customer';
 if not customer and (p_business is null or not exists(select 1 from private.pe_managed_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 select coalesce(jsonb_agg(data order by created_at desc),'[]'::jsonb) into result from (
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'pickup_local',coalesce(address_snapshot->>'service'='pickup',false),'business_name',business_name,'business_logo',case when customer then (select b.logo_url from public.pe_businesses b where b.id=pe_orders_qa.business_id) else null end,'status',status,'items',items,'subtotal_cents',subtotal_cents,'commission_bps',case when not customer then commission_bps else null end,'commission_cents',case when not customer then coalesce((select f.commission_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(subtotal_cents*commission_bps/10000.0)) else null end,'commission_igv_cents',case when not customer then coalesce((select f.igv_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(round(subtotal_cents*commission_bps/10000.0)*0.18)) else null end,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'rating',case when customer then (select stars from private.pe_rider_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'restaurant_rating',case when customer then (select stars from private.pe_restaurant_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 (case when not customer and fulfillment='platform' and rider_id is not null and status='ready' then jsonb_build_object('pickup_verified_by_merchant',pickup_verified_by_merchant,'pickup_pin',case when not pickup_verified_by_merchant then pickup_pin else null end,'pickup_pin_locked',pickup_pin_attempts>=5) else '{}'::jsonb end)||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$;
CREATE OR REPLACE FUNCTION private.pe_advance_order_qa(p_id uuid, p_action text, p_pin text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o private.pe_orders_qa%rowtype; next_status text; now_at timestamptz:=clock_timestamp();
begin
 if auth.uid() is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 select * into o from private.pe_orders_qa where id=p_id for update;
 if not found or not exists(select 1 from private.pe_managed_business_ids() x where x=o.business_id) then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 if p_action='reset_pickup_pin' then
 if o.status<>'ready' or o.fulfillment<>'platform' or o.rider_id is null then raise exception 'Recojo no disponible';end if;
 if o.pickup_pin_reset_at is not null and o.pickup_pin_reset_at>now_at-interval '60 seconds' then raise exception 'Espera un minuto antes de generar otro código';end if;
 update private.pe_orders_qa set pickup_pin=private.pe_unique_pickup_pin_qa(o.business_id,o.id),pickup_pin_attempts=0,pickup_pin_reset_at=now_at,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','pickup_pin_reset','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true);
 end if;
 if p_action='confirm_pickup' then
 if not o.pickup_verified_by_merchant or o.fulfillment<>'platform' or o.status<>'ready' or o.rider_id is null or o.pickup_pin is null then raise exception 'Recojo no disponible';end if;
 if o.pickup_pin_attempts>=5 then return jsonb_build_object('ok',false,'message','Código bloqueado. Genera uno nuevo.');end if;
 if p_pin is distinct from o.pickup_pin then update private.pe_orders_qa set pickup_pin_attempts=pickup_pin_attempts+1 where id=p_id;return jsonb_build_object('ok',false,'message','Código de recojo incorrecto. Verifica el pedido y el repartidor.');end if;
 update private.pe_orders_qa set status='picked_up',updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','picked_up','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true,'status','picked_up');
 end if;
 if p_action='request_rider' then
 if o.delivery_mode<>'mixed' or o.fulfillment<>'own' or o.status not in ('accepted','preparing','ready') or o.accepted_at is null or now_at>=o.accepted_at+interval '5 minutes' then raise exception 'Ventana de solicitud vencida o no disponible';end if;
 update private.pe_orders_qa set fulfillment='platform',rider_requested_at=now_at,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','rider_requested','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true);
 end if;
 if o.address_snapshot->>'service'='pickup' and p_action='dispatch' then raise exception 'Recoger en el local';end if;
 next_status=case when o.address_snapshot->>'service'='pickup' and o.status='ready' and p_action='deliver' then 'delivered' when o.status='pending_restaurant' and p_action='accept' then 'accepted' when o.status='pending_restaurant' and p_action='reject' then 'rejected' when o.status='accepted' and p_action='prepare' then 'preparing' when o.status='preparing' and p_action='ready' then 'ready' when o.status='ready' and p_action='dispatch' and o.fulfillment='own' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' and o.fulfillment='own' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_id;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,accepted_at=case when next_status='accepted' then now_at else accepted_at end,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true,'status',next_status);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_me_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u;
 if not found then return jsonb_build_object('status','not_registered');end if;
 return jsonb_build_object('status',r.status,'email',r.application_email,'phone',r.whatsapp,'name',r.display_name,'vehicle',r.vehicle,'plate',r.vehicle_plate,'submitted_at',r.created_at,'review_started_at',r.review_started_at,'reviewed_at',r.reviewed_at,'observation',r.observation,'online',r.online and coalesce(r.last_seen>now()-interval '2 minutes',false),'last_seen',r.last_seen,'role',public.pe_my_role());
end $function$;

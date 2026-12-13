alter table private.pe_orders_qa add column pickup_pin text check(pickup_pin ~ '^[0-9]{4}$'),add column pickup_pin_attempts integer not null default 0 check(pickup_pin_attempts between 0 and 5),add column pickup_pin_reset_at timestamptz,add column dispatch_restarted_at timestamptz;
alter table private.pe_orders_qa alter column pickup_pin set default private.pe_generate_pin_qa();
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
 if not found or o.fulfillment<>'platform' then raise exception 'Pedido no disponible' using errcode='42501';end if;
 if p_action='accept' then
 if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' then raise exception 'Actualiza tu ubicación y disponibilidad';end if;
 if o.rider_id is not null or o.status not in ('accepted','preparing','ready') or o.customer_id=u then raise exception 'Pedido no disponible';end if;
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Ya tienes un pedido activo';end if;
 select * into b from public.pe_businesses where id=o.business_id and status='active';
 if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),t),true) then raise exception 'Fuera del radio de recojo';end if;
 update private.pe_orders_qa set rider_id=u,rider_assigned_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_assigned','at',t)) where id=p_order;
 return jsonb_build_object('ok',true);
 end if;
 if o.rider_id is distinct from u then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 if p_action='release' then
  if o.status not in ('accepted','preparing','ready') then raise exception 'Después del recojo contacta a administración';end if;
  update private.pe_orders_qa set rider_id=null,rider_assigned_at=null,dispatch_restarted_at=t,pickup_pin=private.pe_generate_pin_qa(),pickup_pin_attempts=0,pickup_pin_reset_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_released','at',t)) where id=p_order;
  update private.pe_rider_push_jobs_qa j set finished_at=null,next_at=t,attempts=0,sent_count=0,last_result=null,lease_id=null,lease_until=null where j.order_id=p_order and j.device_id in (select d.id from private.pe_push_devices_qa d where d.user_id<>u) and (j.lease_until is null or j.lease_until<t);
  return jsonb_build_object('ok',true);
 end if;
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
end $function$
;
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
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'pickup_pin_required',o.pickup_pin is not null,'pickup_pin_locked',o.pickup_pin_attempts>=5,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected','cancelled');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','search_radius_m',private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now()),'distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now())
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('rider_radius_m',7000,'online',fresh,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
end $function$
;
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
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'items',items,'subtotal_cents',subtotal_cents,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'rating',case when customer then (select stars from private.pe_rider_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'restaurant_rating',case when customer then (select stars from private.pe_restaurant_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 (case when not customer and fulfillment='platform' and rider_id is not null and status='ready' then jsonb_build_object('pickup_pin',pickup_pin,'pickup_pin_locked',pickup_pin_attempts>=5) else '{}'::jsonb end)||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$
;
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
 update private.pe_orders_qa set pickup_pin=private.pe_generate_pin_qa(),pickup_pin_attempts=0,pickup_pin_reset_at=now_at,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','pickup_pin_reset','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true);
 end if;
 if p_action='request_rider' then
 if o.delivery_mode<>'mixed' or o.fulfillment<>'own' or o.status not in ('accepted','preparing','ready') or o.accepted_at is null or now_at>=o.accepted_at+interval '5 minutes' then raise exception 'Ventana de solicitud vencida o no disponible';end if;
 update private.pe_orders_qa set fulfillment='platform',rider_requested_at=now_at,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','rider_requested','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true);
 end if;
 next_status=case when o.status='pending_restaurant' and p_action='accept' then 'accepted' when o.status='pending_restaurant' and p_action='reject' then 'rejected' when o.status='accepted' and p_action='prepare' then 'preparing' when o.status='preparing' and p_action='ready' then 'ready' when o.status='ready' and p_action='dispatch' and o.fulfillment='own' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' and o.fulfillment='own' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_id;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,accepted_at=case when next_status='accepted' then now_at else accepted_at end,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true,'status',next_status);
end $function$
;

create or replace view private.pe_rider_push_eligible_qa with (security_invoker=true) as
select o.id as order_id,d.id as device_id,d.token
from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id and b.status='active'
join private.pe_riders_qa r on r.status='approved' and r.online and r.last_seen>now()-interval '2 minutes' and r.vehicle<>'quad' and (r.vehicle not in ('motorcycle','car') or r.vehicle_plate is not null)
join private.pe_user_roles rr on rr.user_id=r.user_id and rr.role='rider'
join private.pe_push_devices_qa d on d.user_id=r.user_id and d.app_role='rider' and d.enabled
join auth.sessions s on s.id=d.session_id and s.user_id=d.user_id
where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>r.user_id
and coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at)>now()-interval '10 minutes' and coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at)>=d.updated_at and d.updated_at>now()-interval '30 days' and (s.not_after is null or s.not_after>now())
and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now())
and not exists(select 1 from private.pe_orders_qa a where a.rider_id=r.user_id and a.status not in ('delivered','rejected','cancelled'));
revoke all on private.pe_rider_push_eligible_qa from public,anon,authenticated;

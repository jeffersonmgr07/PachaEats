-- Administrative QA controls, no charges or actual payouts.
create table public.pe_delivery_config_qa(id smallint primary key check(id=1),enabled boolean not null default true,fee_cents integer not null default 600 check(fee_cents between 600 and 3000),radius_m integer not null default 3000 check(radius_m between 500 and 10000),rider_radius_m integer not null default 3000 check(rider_radius_m between 500 and 10000),updated_at timestamptz not null default now());
insert into public.pe_delivery_config_qa(id) values(1);
alter table public.pe_delivery_config_qa enable row level security;
revoke all on public.pe_delivery_config_qa from public,anon,authenticated;
grant select on public.pe_delivery_config_qa to authenticated;
create policy pe_qa_config_read on public.pe_delivery_config_qa for select to authenticated using(true);
create table private.pe_admin_audit_qa(id uuid primary key default gen_random_uuid(),actor_id uuid not null references public.pe_profiles(id),action text not null,target_id uuid,reason text not null,details jsonb not null default '{}',created_at timestamptz not null default now());
alter table private.pe_admin_audit_qa enable row level security;
revoke all on private.pe_admin_audit_qa from public,anon,authenticated;
alter table private.pe_orders_qa drop constraint pe_orders_qa_delivery_cents_check,add constraint pe_orders_qa_delivery_cents_check check(delivery_cents between 600 and 3000);
alter table private.pe_orders_qa drop constraint pe_orders_qa_status_check,add constraint pe_orders_qa_status_check check(status in ('pending_restaurant','accepted','preparing','ready','picked_up','on_the_way','delivered','rejected','cancelled'));
drop index private.pe_rider_one_active_qa;
create unique index pe_rider_one_active_qa on private.pe_orders_qa(rider_id) where rider_id is not null and status not in ('delivered','rejected','cancelled');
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
 if not cfg.enabled then return jsonb_build_object('status','paused');end if;
 select * into a from public.pe_addresses where id=p_address and user_id=auth.uid();
 if not found then raise exception 'Dirección no disponible' using errcode='42501';end if;
 select * into b from public.pe_businesses where id=p_business and status='active';
 if not found then return jsonb_build_object('status','unavailable');end if;
 if a.district<>'Pachacámac' or b.district<>'Pachacámac' then return jsonb_build_object('status','outside_district');end if;
 if a.latitude is null or a.longitude is null then return jsonb_build_object('status','address_missing');end if;
 if b.pickup_lat is null or b.pickup_lng is null then return jsonb_build_object('status','pickup_missing');end if;
 d=private.pe_distance_m(b.pickup_lat,b.pickup_lng,a.latitude,a.longitude);
 if d>cfg.radius_m then return jsonb_build_object('status','outside_radius','distance_m',round(d)::int,'radius_m',cfg.radius_m);end if;
 select is_open_now into opened from public.pe_business_open_state where id=b.id;
 return jsonb_build_object('status','estimated','distance_m',round(d)::int,'fee_cents',cfg.fee_cents,'radius_m',cfg.radius_m,'minimum_cents',2000,'is_open',coalesce(opened,false),'delivery_configured',b.delivery_mode<>'unconfigured','qa_only',true);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_create_order_qa(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); a public.pe_addresses%rowtype; b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb; items jsonb:='[]'; total bigint:=0; oid uuid;
begin
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
 if p_request is null then raise exception 'Identificador requerido';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text||p_request::text,0));
 select id into oid from private.pe_orders_qa where customer_id=u and request_id=p_request;if found then return oid;end if;
 if jsonb_typeof(p_lines) is distinct from 'array' then raise exception 'Carrito inválido';end if;
 if jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Carrito inválido';end if;
 q=public.pe_quote_delivery_qa(p_business,p_address);
 if q->>'status'<>'estimated' or not coalesce((q->>'is_open')::boolean,false) or not coalesce((q->>'delivery_configured')::boolean,false) then raise exception 'Local, cobertura o delivery no disponible';end if;
 select * into a from public.pe_addresses where id=p_address and user_id=u;if not found then raise exception 'Dirección no disponible';end if;
 select * into b from public.pe_businesses where id=p_business and status='active';if not found then raise exception 'Restaurante no disponible';end if;
 for l in select value from jsonb_array_elements(p_lines) loop item=private.pe_price_line_qa(p_business,l);total=total+(item->>'line_cents')::bigint;items=items||jsonb_build_array(item);end loop;
 if total<2000 then raise exception 'Compra mínima S/20';end if;
 if total>1000000 then raise exception 'Importe fuera del rango de prueba';end if;
 if p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'El precio cambió. Actualiza el carrito antes de confirmar';end if;
 insert into private.pe_orders_qa(customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(u,b.id,p_request,b.name,jsonb_build_object('label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude),items,total,(q->>'fee_cents')::int,b.delivery_mode,case when b.delivery_mode='platform' then 'platform' else 'own' end,lpad(floor(random()*1000000)::int::text,6,'0'),jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now()))) returning id into oid;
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
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'items',items,'subtotal_cents',subtotal_cents,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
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
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected','cancelled');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=(select rider_radius_m from public.pe_delivery_config_qa where id=1)
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('rider_radius_m',(select rider_radius_m from public.pe_delivery_config_qa where id=1),'online',fresh,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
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
 if not found or o.fulfillment<>'platform' then raise exception 'Pedido no disponible' using errcode='42501';end if;
 if p_action='accept' then
 if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' then raise exception 'Actualiza tu ubicación y disponibilidad';end if;
 if o.rider_id is not null or o.status not in ('accepted','preparing','ready') or o.customer_id=u then raise exception 'Pedido no disponible';end if;
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Ya tienes un pedido activo';end if;
 select * into b from public.pe_businesses where id=o.business_id and status='active';
 if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>(select rider_radius_m from public.pe_delivery_config_qa where id=1),true) then raise exception 'Fuera del radio de recojo';end if;
 update private.pe_orders_qa set rider_id=u,rider_assigned_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_assigned','at',t)) where id=p_order;
 return jsonb_build_object('ok',true);
 end if;
 if o.rider_id is distinct from u then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 next_status=case when o.status='ready' and p_action='pickup' then 'picked_up' when o.status='picked_up' and p_action='dispatch' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_order;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',t)) where id=p_order;
 return jsonb_build_object('ok',true,'status',next_status);
end $function$;
create function private.pe_require_admin_qa() returns void language plpgsql stable security invoker set search_path='' as $$
begin if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;end $$;
revoke all on function private.pe_require_admin_qa() from public,anon,authenticated;
create function private.pe_admin_dashboard_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform private.pe_require_admin_qa();
 return jsonb_build_object('metrics',jsonb_build_object('orders',(select count(*) from private.pe_orders_qa),'active',(select count(*) from private.pe_orders_qa where status not in ('delivered','rejected','cancelled')),'delivered',(select count(*) from private.pe_orders_qa where status='delivered'),'merchants',(select count(*) from public.pe_businesses where status='active'),'riders',(select count(*) from private.pe_riders_qa where status='approved'),'rider_pending',(select count(*) from private.pe_riders_qa where status='pending'),'gross_sales_cents',(select coalesce(sum(subtotal_cents),0) from private.pe_orders_qa where status='delivered'),'gross_delivery_cents',(select coalesce(sum(delivery_cents),0) from private.pe_orders_qa where status='delivered'),'platform_delivery_cents',(select coalesce(sum(delivery_cents),0) from private.pe_orders_qa where status='delivered' and fulfillment='platform')),
 'config',(select to_jsonb(c) from public.pe_delivery_config_qa c where id=1),
 'businesses',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'status',status,'district',district,'delivery_mode',delivery_mode,'located',pickup_lat is not null and pickup_lng is not null) order by name),'[]') from public.pe_businesses),
 'orders',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'subtotal_cents',o.subtotal_cents,'delivery_cents',o.delivery_cents,'fulfillment',o.fulfillment,'rider_assigned',o.rider_id is not null,'rider_name',r.display_name,'pin_locked',o.pin_attempts>=5,'district',o.address_snapshot->>'district','created_at',o.created_at,'items',o.items) order by o.created_at desc),'[]') from (select * from private.pe_orders_qa order by created_at desc limit 100) o left join private.pe_riders_qa r on r.user_id=o.rider_id),
 'audit',(select coalesce(jsonb_agg(jsonb_build_object('action',action,'reason',reason,'target_id',target_id,'created_at',created_at) order by created_at desc),'[]') from (select * from private.pe_admin_audit_qa order by created_at desc limit 50) a));
end $$;
create function private.pe_admin_config_qa(p_enabled boolean,p_fee integer,p_radius integer,p_rider_radius integer,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare old_config jsonb;
begin
 perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica el motivo (5 a 300 caracteres)';end if;
 select to_jsonb(c) into old_config from public.pe_delivery_config_qa c where id=1 for update;
 update public.pe_delivery_config_qa set enabled=p_enabled,fee_cents=p_fee,radius_m=p_radius,rider_radius_m=p_rider_radius,updated_at=now() where id=1;
 insert into private.pe_admin_audit_qa(actor_id,action,reason,details) values(auth.uid(),'delivery_config',btrim(p_reason),jsonb_build_object('before',old_config,'after',(select to_jsonb(c) from public.pe_delivery_config_qa c where id=1)));
 return jsonb_build_object('ok',true);
end $$;
create function private.pe_admin_business_qa(p_id uuid,p_status text,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.pe_businesses%rowtype;
begin
 perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica el motivo (5 a 300 caracteres)';end if;
 if p_status is null or p_status not in ('active','suspended') then raise exception 'Estado no permitido';end if;
 select * into b from public.pe_businesses where id=p_id for update;if not found or b.status=p_status then raise exception 'No hay cambio disponible';end if;
 if p_status='suspended' and exists(select 1 from private.pe_orders_qa where business_id=p_id and status not in ('delivered','rejected','cancelled')) then raise exception 'Resuelve los pedidos activos antes de suspender';end if;
 update public.pe_businesses set status=p_status where id=p_id;
 insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),'business_status',p_id,btrim(p_reason),jsonb_build_object('before',b.status,'after',p_status));
 return jsonb_build_object('ok',true);
end $$;
create function private.pe_admin_order_qa(p_id uuid,p_action text,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.pe_orders_qa%rowtype; evt text;
begin
 perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica el motivo (5 a 300 caracteres)';end if;
 select * into o from private.pe_orders_qa where id=p_id for update;if not found then raise exception 'Pedido no disponible';end if;
 if p_action='cancel' and o.status in ('pending_restaurant','accepted','preparing','ready') then
 update private.pe_orders_qa set status='cancelled',updated_at=now(),history=history||jsonb_build_array(jsonb_build_object('status','cancelled','at',now())) where id=p_id;evt='cancelled';
 elsif p_action='release_rider' and o.rider_id is not null and o.status in ('accepted','preparing','ready') then
 update private.pe_orders_qa set rider_id=null,rider_assigned_at=null,updated_at=now(),history=history||jsonb_build_array(jsonb_build_object('status','rider_released','at',now())) where id=p_id;evt='rider_released';
 elsif p_action='unlock_pin' and o.status='on_the_way' and o.pin_attempts>=5 then
 update private.pe_orders_qa set pin_attempts=0,updated_at=now(),history=history||jsonb_build_array(jsonb_build_object('status','pin_unlocked','at',now())) where id=p_id;evt='pin_unlocked';
 else raise exception 'Acción no permitida en este estado';end if;
 insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),evt,p_id,btrim(p_reason),jsonb_build_object('previous_status',o.status,'previous_rider',o.rider_id));
 return jsonb_build_object('ok',true);
end $$;
revoke all on function private.pe_admin_dashboard_qa() from public,anon,authenticated;
grant execute on function private.pe_admin_dashboard_qa() to authenticated;
create function public.pe_admin_dashboard_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_dashboard_qa() $$;
revoke all on function public.pe_admin_dashboard_qa() from public,anon,authenticated;
grant execute on function public.pe_admin_dashboard_qa() to authenticated;
revoke all on function private.pe_admin_config_qa(boolean,integer,integer,integer,text) from public,anon,authenticated;
grant execute on function private.pe_admin_config_qa(boolean,integer,integer,integer,text) to authenticated;
create function public.pe_admin_config_qa(p_enabled boolean,p_fee integer,p_radius integer,p_rider_radius integer,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_config_qa(p_enabled,p_fee,p_radius,p_rider_radius,p_reason) $$;
revoke all on function public.pe_admin_config_qa(boolean,integer,integer,integer,text) from public,anon,authenticated;
grant execute on function public.pe_admin_config_qa(boolean,integer,integer,integer,text) to authenticated;
revoke all on function private.pe_admin_business_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_admin_business_qa(uuid,text,text) to authenticated;
create function public.pe_admin_business_qa(p_id uuid,p_status text,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_business_qa(p_id,p_status,p_reason) $$;
revoke all on function public.pe_admin_business_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_admin_business_qa(uuid,text,text) to authenticated;
revoke all on function private.pe_admin_order_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_admin_order_qa(uuid,text,text) to authenticated;
create function public.pe_admin_order_qa(p_id uuid,p_action text,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_order_qa(p_id,p_action,p_reason) $$;
revoke all on function public.pe_admin_order_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_admin_order_qa(uuid,text,text) to authenticated;

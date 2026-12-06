alter table private.pe_riders_qa add column review_checks jsonb not null default '{}'::jsonb, add column active_seconds bigint not null default 0 check(active_seconds>=0);
create table private.pe_restaurant_ratings_qa(order_id uuid primary key references private.pe_orders_qa(id),business_id uuid not null references public.pe_businesses(id),stars smallint not null check(stars between 1 and 5),created_at timestamptz not null default now());
alter table private.pe_restaurant_ratings_qa enable row level security;
revoke all on private.pe_restaurant_ratings_qa from public,anon,authenticated;
create table private.pe_notifications_qa(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.pe_profiles(id),message text not null,created_at timestamptz not null default now(),read_at timestamptz);
alter table private.pe_notifications_qa enable row level security;
revoke all on private.pe_notifications_qa from public,anon,authenticated;
create function private.pe_rider_review_check_qa(p_user uuid,p_checks jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
begin perform private.pe_require_admin_qa();if jsonb_typeof(p_checks) is distinct from 'object' or exists(select 1 from jsonb_each(p_checks) e where e.key not in ('identity','licence','soat','ownership','circulation','plate','background','safety') or jsonb_typeof(e.value)<>'boolean') then raise exception 'Checklist inválido';end if;
update private.pe_riders_qa set review_checks=p_checks,review_started_at=coalesce(review_started_at,now()) where user_id=p_user and status='pending';if not found then raise exception 'Solicitud no pendiente';end if;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'rider_checklist',p_user,'Revisión documental manual');return jsonb_build_object('ok',true);end $$;
CREATE OR REPLACE FUNCTION private.pe_rider_review_qa(p_user uuid, p_approve boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_riders_qa%rowtype;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 if p_approve is null then raise exception 'Decisión requerida';end if;
 select * into r from private.pe_riders_qa where user_id=p_user for update;
 if not found or r.status<>'pending' then raise exception 'Solicitud no pendiente';end if;
 if not exists(select 1 from private.pe_user_roles where user_id=p_user and role='customer') then raise exception 'La cuenta ya tiene otro rol';end if;
 if p_approve and (not (r.review_checks @> '{"identity":true,"background":true,"safety":true}'::jsonb) or (r.vehicle in ('motorcycle','car') and not (r.review_checks @> '{"licence":true,"soat":true,"ownership":true,"circulation":true,"plate":true}'::jsonb))) then raise exception 'Completa el checklist aplicable antes de aprobar';end if;
 if p_approve and r.observation is not null then raise exception 'El repartidor debe subsanar la observación';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),review_started_at=coalesce(review_started_at,now()) where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_presence_qa(p_online boolean, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); n int;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_online is null or (p_online and (p_lat is null or p_lng is null or not(p_lat between -90 and 90 and p_lng between -180 and 180))) then raise exception 'Ubicación válida requerida';end if;
 update private.pe_riders_qa set active_seconds=active_seconds+case when online and last_seen is not null and now()-last_seen <= interval '2 minutes' then greatest(0,floor(extract(epoch from now()-last_seen)))::bigint else 0 end,online=p_online,latitude=case when p_online then p_lat else null end,longitude=case when p_online then p_lng else null end,last_seen=now() where user_id=u and status='approved';get diagnostics n=row_count;
 if n<>1 then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 return jsonb_build_object('ok',true);
end $function$;
create function private.pe_notify_rider_qa() returns trigger language plpgsql security invoker set search_path='' as $$
begin if new.observation is not null and new.observation is distinct from old.observation then insert into private.pe_notifications_qa(user_id,message) values(new.user_id,'Observación de tu solicitud: '||new.observation);end if;
if new.status is distinct from old.status then insert into private.pe_notifications_qa(user_id,message) values(new.user_id,case new.status when 'approved' then 'Tu solicitud fue aprobada.' when 'rejected' then 'Tu solicitud fue rechazada.' else 'Tu solicitud cambió de estado.' end);end if;return new;end $$;
revoke all on function private.pe_notify_rider_qa() from public,anon,authenticated;
create trigger pe_notify_rider_qa after update of observation,status on private.pe_riders_qa for each row execute function private.pe_notify_rider_qa();
create function private.pe_notifications_qa(p_read uuid default null) returns jsonb language plpgsql security definer set search_path='' as $$
begin if auth.uid() is null then raise exception 'Acceso requerido' using errcode='42501';end if;
if p_read is not null then update private.pe_notifications_qa set read_at=coalesce(read_at,now()) where id=p_read and user_id=auth.uid();end if;
return (select coalesce(jsonb_agg(to_jsonb(n)-'user_id' order by created_at desc),'[]') from (select * from private.pe_notifications_qa where user_id=auth.uid() order by created_at desc limit 100)n);end $$;
create function private.pe_rate_restaurant_qa(p_order uuid,p_stars integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.pe_orders_qa%rowtype;begin if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
select * into o from private.pe_orders_qa where id=p_order and customer_id=auth.uid() and status='delivered';if not found then raise exception 'Pedido no elegible' using errcode='42501';end if;
if p_stars is null or p_stars not between 1 and 5 then raise exception 'Elige 1 a 5 estrellas';end if;
insert into private.pe_restaurant_ratings_qa(order_id,business_id,stars) values(o.id,o.business_id,p_stars);return jsonb_build_object('ok',true);end $$;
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
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$;
create function private.pe_admin_entity_qa(p_kind text,p_id uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare info jsonb;stats jsonb;fin jsonb;rating jsonb;recent jsonb;begin perform private.pe_require_admin_qa();
if p_kind not in ('merchant','rider','customer') then raise exception 'Tipo inválido';end if;
if p_id is null then
if p_kind='merchant' then return (select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'status',status) order by name),'[]') from public.pe_businesses);
elsif p_kind='rider' then return (select coalesce(jsonb_agg(jsonb_build_object('id',user_id,'name',display_name,'status',status) order by display_name),'[]') from private.pe_riders_qa);
else return (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.display_name,''),'Cliente'),'status','customer') order by p.display_name),'[]') from public.pe_profiles p join private.pe_user_roles r on r.user_id=p.id where r.role='customer');end if;end if;
if p_kind='merchant' then select jsonb_build_object('name',name,'status',status,'district',district,'delivery_mode',delivery_mode,'address',public_address,'hours',service_week) into info from public.pe_businesses where id=p_id;
select jsonb_build_object('average',round(avg(stars),2),'count',count(*)) into rating from private.pe_restaurant_ratings_qa where business_id=p_id;
elsif p_kind='rider' then select jsonb_build_object('name',display_name,'status',status,'vehicle',vehicle,'plate',vehicle_plate,'active_seconds',active_seconds,'checklist',review_checks) into info from private.pe_riders_qa where user_id=p_id;
select jsonb_build_object('average',round(avg(stars),2),'count',count(*)) into rating from private.pe_rider_ratings_qa where rider_id=p_id;
else select jsonb_build_object('name',coalesce(nullif(p.display_name,''),'Cliente'),'status','customer') into info from public.pe_profiles p join private.pe_user_roles r on r.user_id=p.id where p.id=p_id and r.role='customer';end if;
if info is null then raise exception 'Ficha no disponible';end if;
select jsonb_build_object('orders',count(*),'delivered',count(*) filter(where status='delivered'),'cancelled',count(*) filter(where status in ('cancelled','rejected')),'sales_cents',coalesce(sum(subtotal_cents) filter(where status='delivered'),0),'interventions',(select count(*) from private.pe_admin_audit_qa a join private.pe_orders_qa o on a.target_id=o.id where (p_kind='merchant' and o.business_id=p_id) or (p_kind='rider' and o.rider_id=p_id) or (p_kind='customer' and o.customer_id=p_id))) into stats from private.pe_orders_qa where (p_kind='merchant' and business_id=p_id) or (p_kind='rider' and rider_id=p_id) or (p_kind='customer' and customer_id=p_id);
select jsonb_build_object('gross',coalesce(sum(gross_cents),0),'net',coalesce(sum(net_cents),0),'paid',coalesce(sum(net_cents) filter(where paid_simulated_at is not null),0),'pending',coalesce(sum(net_cents) filter(where paid_simulated_at is null),0)) into fin from private.pe_finance_qa where kind=p_kind and recipient=p_id;
select coalesce(jsonb_agg(to_jsonb(x) order by created_at desc),'[]') into recent from (select id,business_name,status,subtotal_cents,delivery_cents,created_at from private.pe_orders_qa where (p_kind='merchant' and business_id=p_id) or (p_kind='rider' and rider_id=p_id) or (p_kind='customer' and customer_id=p_id) order by created_at desc limit 30)x;
return jsonb_build_object('info',info,'stats',stats,'finance',fin,'rating',rating,'recent',recent);end $$;
revoke all on function private.pe_rider_review_check_qa(uuid,jsonb) from public,anon,authenticated;grant execute on function private.pe_rider_review_check_qa(uuid,jsonb) to authenticated;
create function public.pe_rider_review_check_qa(p_user uuid,p_checks jsonb) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_review_check_qa(p_user,p_checks) $$;revoke all on function public.pe_rider_review_check_qa(uuid,jsonb) from public,anon,authenticated;grant execute on function public.pe_rider_review_check_qa(uuid,jsonb) to authenticated;
revoke all on function private.pe_notifications_qa(uuid) from public,anon,authenticated;grant execute on function private.pe_notifications_qa(uuid) to authenticated;
create function public.pe_notifications_qa(p_read uuid default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_notifications_qa(p_read) $$;revoke all on function public.pe_notifications_qa(uuid) from public,anon,authenticated;grant execute on function public.pe_notifications_qa(uuid) to authenticated;
revoke all on function private.pe_rate_restaurant_qa(uuid,integer) from public,anon,authenticated;grant execute on function private.pe_rate_restaurant_qa(uuid,integer) to authenticated;
create function public.pe_rate_restaurant_qa(p_order uuid,p_stars integer) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rate_restaurant_qa(p_order,p_stars) $$;revoke all on function public.pe_rate_restaurant_qa(uuid,integer) from public,anon,authenticated;grant execute on function public.pe_rate_restaurant_qa(uuid,integer) to authenticated;
revoke all on function private.pe_admin_entity_qa(text,uuid) from public,anon,authenticated;grant execute on function private.pe_admin_entity_qa(text,uuid) to authenticated;
create function public.pe_admin_entity_qa(p_kind text,p_id uuid default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_entity_qa(p_kind,p_id) $$;revoke all on function public.pe_admin_entity_qa(text,uuid) from public,anon,authenticated;grant execute on function public.pe_admin_entity_qa(text,uuid) to authenticated;

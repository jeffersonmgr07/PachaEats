create table private.pe_operational_sessions_qa(user_id uuid primary key references auth.users(id) on delete cascade,session_id uuid not null,session_created_at timestamptz not null);
alter table private.pe_operational_sessions_qa enable row level security;
revoke all on private.pe_operational_sessions_qa from public,anon,authenticated;
create or replace function private.pe_operational_session_ok_qa(p_user uuid,p_session uuid) returns boolean language sql stable security definer set search_path='' as $$
select coalesce(exists(select 1 from auth.sessions s where s.user_id=p_user and s.id=p_session and (s.not_after is null or s.not_after>now())
and not exists(select 1 from auth.sessions n where n.user_id=s.user_id and (n.created_at,n.id)>(s.created_at,s.id))
and not exists(select 1 from private.pe_operational_sessions_qa w where w.user_id=s.user_id and (w.session_created_at,w.session_id)>(s.created_at,s.id))),false)
$$;
revoke all on function private.pe_operational_session_ok_qa(uuid,uuid) from public,anon,authenticated;
create or replace function public.pe_operational_session_qa() returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; role_name text; created timestamptz;
begin
 select role into role_name from private.pe_user_roles where user_id=u;
 if role_name not in ('merchant','rider') then return u is not null;end if;
 if not private.pe_operational_session_ok_qa(u,s) then return false;end if;
 select created_at into created from auth.sessions where id=s and user_id=u;
 insert into private.pe_operational_sessions_qa values(u,s,created) on conflict(user_id) do update set session_id=excluded.session_id,session_created_at=excluded.session_created_at where (pe_operational_sessions_qa.session_created_at,pe_operational_sessions_qa.session_id)<(excluded.session_created_at,excluded.session_id);
 if not private.pe_operational_session_ok_qa(u,s) then return false;end if;
 update private.pe_push_devices_qa set enabled=false where user_id=u and session_id<>s and enabled;
 if role_name='rider' then
  perform 1 from private.pe_riders_qa where user_id=u for update;
  if exists(select 1 from private.pe_rider_location_sessions_qa where user_id=u and session_id<>s) then
   delete from private.pe_rider_location_sessions_qa where user_id=u and session_id<>s;
   update private.pe_riders_qa set online=false,latitude=null,longitude=null,last_seen=now() where user_id=u;
  end if;
 end if;
 return true;
end;$$;
revoke all on function public.pe_operational_session_qa() from public,anon;
grant execute on function public.pe_operational_session_qa() to authenticated;
insert into private.pe_operational_sessions_qa select distinct on(s.user_id) s.user_id,s.id,s.created_at from auth.sessions s join private.pe_user_roles r on r.user_id=s.user_id and r.role in ('merchant','rider') order by s.user_id,s.created_at desc,s.id desc;
update private.pe_push_devices_qa d set enabled=false where d.app_role in ('merchant','rider') and d.enabled and not private.pe_operational_session_ok_qa(d.user_id,d.session_id);
CREATE OR REPLACE FUNCTION public.pe_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select role from private.pe_user_roles where user_id = (select auth.uid()) and (role not in ('merchant','rider') or private.pe_operational_session_ok_qa(user_id,nullif(auth.jwt()->>'session_id','')::uuid)) $function$
;
CREATE OR REPLACE FUNCTION private.pe_managed_business_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select m.business_id from private.pe_business_members m
 join private.pe_user_roles r on r.user_id=m.user_id
 join public.pe_businesses b on b.id=m.business_id
 where m.user_id=(select auth.uid()) and private.pe_operational_session_ok_qa(m.user_id,nullif(auth.jwt()->>'session_id','')::uuid) and r.role='merchant' and m.role in ('owner','manager') and b.status='active'
$function$
;
CREATE OR REPLACE FUNCTION private.pe_owned_business_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
select m.business_id from private.pe_business_members m join private.pe_user_roles r on r.user_id=m.user_id
join public.pe_businesses b on b.id=m.business_id where m.user_id=(select auth.uid()) and private.pe_operational_session_ok_qa(m.user_id,nullif(auth.jwt()->>'session_id','')::uuid) and r.role='merchant' and m.role='owner' and b.status='active'
$function$
;
CREATE OR REPLACE FUNCTION private.pe_push_device_qa(p_token text DEFAULT NULL::text, p_app_role text DEFAULT NULL::text, p_disable boolean DEFAULT false)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; actual text; old private.pe_push_devices_qa%rowtype;
begin
 if u is null or s is null or not exists(select 1 from auth.sessions x where x.id=s and x.user_id=u and (x.not_after is null or x.not_after>now())) then raise exception 'Sesión requerida' using errcode='42501';end if;
 if p_disable then update private.pe_push_devices_qa set enabled=false,updated_at=now() where user_id=u and session_id=s;return true;end if;
 select role into actual from private.pe_user_roles where user_id=u;
 if actual in ('merchant','rider') and not private.pe_operational_session_ok_qa(u,s) then raise exception 'Sesión iniciada en otro dispositivo' using errcode='42501';end if;
 if actual is null or actual is distinct from p_app_role or actual not in ('customer','merchant','rider','superadmin') then raise exception 'Módulo no autorizado' using errcode='42501';end if;
 if actual='merchant' and not exists(select 1 from private.pe_business_members m join public.pe_businesses b on b.id=m.business_id where m.user_id=u and b.status='active') then raise exception 'Restaurante no habilitado' using errcode='42501';end if;
 if actual='rider' and not exists(select 1 from private.pe_riders_qa x where x.user_id=u and x.status='approved') then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 if p_token is null or length(p_token) not between 40 and 4096 or p_token !~ '^[A-Za-z0-9_:\-]+$' then raise exception 'Token inválido';end if;
 perform pg_advisory_xact_lock(84762051);
 select * into old from private.pe_push_devices_qa where token=p_token;
 if found and old.session_id<>s then
  if old.enabled and old.user_id<>u and exists(select 1 from auth.sessions x where x.id=old.session_id and x.user_id=old.user_id and (x.not_after is null or x.not_after>now())) then raise exception 'Desactiva el registro anterior en el dispositivo' using errcode='42501';end if;
  delete from private.pe_push_devices_qa where id=old.id;
 end if;
 insert into private.pe_push_devices_qa(user_id,session_id,app_role,token) values(u,s,actual,p_token)
 on conflict(session_id) do update set token=excluded.token,app_role=excluded.app_role,enabled=true,updated_at=case when pe_push_devices_qa.token=excluded.token and pe_push_devices_qa.enabled then pe_push_devices_qa.updated_at else now() end where pe_push_devices_qa.user_id=u;
 return true;
end;$function$
;
CREATE OR REPLACE FUNCTION public.pe_rider_native_report_qa(p_cap text, p_online boolean, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h bytea; u uuid; s private.pe_rider_location_sessions_qa%rowtype; r private.pe_riders_qa%rowtype;
begin
 if p_cap is null or p_cap !~ '^[a-f0-9]{64}$' or p_online is null then return false;end if;
 if p_online and (p_lat is null or p_lng is null or not(p_lat between -90 and 90 and p_lng between -180 and 180)) then return false;end if;
 h:=extensions.digest(p_cap,'sha256');
 select user_id into u from private.pe_rider_location_sessions_qa where token_hash=h;
 if u is null then return false;end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 select * into s from private.pe_rider_location_sessions_qa where user_id=u and token_hash=h for update;
 if not found then return false;end if;
 if not p_online or s.expires_at<=now() or not private.pe_operational_session_ok_qa(u,s.session_id) or r.status is distinct from 'approved' or r.vehicle='quad' or (r.vehicle in ('motorcycle','car') and r.vehicle_plate is null)
 or not exists(select 1 from private.pe_user_roles a where a.user_id=u and a.role='rider')
 or not exists(select 1 from auth.sessions a where a.id=s.session_id and a.user_id=u and (a.not_after is null or a.not_after>now())) then
 delete from private.pe_rider_location_sessions_qa where user_id=u and token_hash=h;
 update private.pe_riders_qa set active_seconds=active_seconds+case when online and last_seen>now()-interval '2 minutes' then greatest(0,floor(extract(epoch from now()-last_seen)))::bigint else 0 end,online=false,latitude=null,longitude=null,last_seen=now() where user_id=u;
 return not p_online;
 end if;
 if s.last_report_at>now()-interval '15 seconds' then return true;end if;
 update private.pe_riders_qa set active_seconds=active_seconds+case when online and last_seen>now()-interval '2 minutes' then greatest(0,floor(extract(epoch from now()-last_seen)))::bigint else 0 end,online=true,latitude=p_lat,longitude=p_lng,last_seen=now() where user_id=u;
 update private.pe_rider_location_sessions_qa set last_report_at=now() where user_id=u and token_hash=h;
 return true;
end;$function$
;
create or replace view private.pe_merchant_push_eligible_qa with (security_invoker=true) as select e.* from (SELECT o.id AS order_id,
    d.id AS device_id,
    d.token
   FROM (((((private.pe_orders_qa o
     JOIN pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
     JOIN private.pe_business_members m ON (((m.business_id = b.id) AND (m.role = ANY (ARRAY['owner'::text, 'manager'::text])))))
     JOIN private.pe_user_roles r ON (((r.user_id = m.user_id) AND (r.role = 'merchant'::text))))
     JOIN private.pe_push_devices_qa d ON (((d.user_id = m.user_id) AND (d.app_role = 'merchant'::text) AND d.enabled)))
     JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
  WHERE ((o.status = 'pending_restaurant'::text) AND (o.created_at > (now() - '00:10:00'::interval)) AND (o.created_at >= d.updated_at) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())))) e join private.pe_push_devices_qa dev on dev.id=e.device_id where private.pe_operational_session_ok_qa(dev.user_id,dev.session_id);
revoke all on private.pe_merchant_push_eligible_qa from public,anon,authenticated;
create or replace view private.pe_rider_push_eligible_qa with (security_invoker=true) as select e.* from (SELECT o.id AS order_id,
    d.id AS device_id,
    d.token
   FROM (((((private.pe_orders_qa o
     JOIN pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
     JOIN private.pe_riders_qa r ON (((r.status = 'approved'::text) AND r.online AND (r.last_seen > (now() - '00:02:00'::interval)) AND (r.vehicle <> 'quad'::text) AND ((r.vehicle <> ALL (ARRAY['motorcycle'::text, 'car'::text])) OR (r.vehicle_plate IS NOT NULL)))))
     JOIN private.pe_user_roles rr ON (((rr.user_id = r.user_id) AND (rr.role = 'rider'::text))))
     JOIN private.pe_push_devices_qa d ON (((d.user_id = r.user_id) AND (d.app_role = 'rider'::text) AND d.enabled)))
     JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
  WHERE ((o.fulfillment = 'platform'::text) AND (o.rider_id IS NULL) AND (o.status = ANY (ARRAY['accepted'::text, 'preparing'::text, 'ready'::text])) AND (o.customer_id <> r.user_id) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) > (now() - '00:10:00'::interval)) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) >= d.updated_at) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())) AND (private.pe_distance_m(r.latitude, r.longitude, b.pickup_lat, b.pickup_lng) <= (private.pe_rider_radius_qa(COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at), now()))::double precision) AND (NOT (EXISTS ( SELECT 1
           FROM private.pe_orders_qa a
          WHERE ((a.rider_id = r.user_id) AND (a.status <> ALL (ARRAY['delivered'::text, 'rejected'::text, 'cancelled'::text])))))))) e join private.pe_push_devices_qa dev on dev.id=e.device_id where private.pe_operational_session_ok_qa(dev.user_id,dev.session_id);
revoke all on private.pe_rider_push_eligible_qa from public,anon,authenticated;

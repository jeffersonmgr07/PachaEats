create table private.pe_rider_location_sessions_qa(
 user_id uuid primary key references auth.users(id) on delete cascade,
 session_id uuid not null, token_hash bytea not null unique, expires_at timestamptz not null,last_report_at timestamptz
);
alter table private.pe_rider_location_sessions_qa enable row level security;
revoke all on private.pe_rider_location_sessions_qa from public,anon,authenticated;
create or replace function public.pe_rider_native_begin_qa() returns text language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; cap text:=encode(extensions.gen_random_bytes(32),'hex');
begin
 if u is null or s is null or public.pe_my_role() is distinct from 'rider' or not exists(select 1 from auth.sessions a where a.id=s and a.user_id=u and (a.not_after is null or a.not_after>now())) then raise exception 'Sesión requerida' using errcode='42501';end if;
 perform 1 from private.pe_riders_qa where user_id=u and status='approved' and vehicle<>'quad' and (vehicle not in ('motorcycle','car') or vehicle_plate is not null) for update;
 if not found then raise exception 'Repartidor no habilitado' using errcode='42501';end if;
 update private.pe_riders_qa set online=false,latitude=null,longitude=null,last_seen=now() where user_id=u;
 insert into private.pe_rider_location_sessions_qa(user_id,session_id,token_hash,expires_at,last_report_at) values(u,s,extensions.digest(cap,'sha256'),now()+interval '8 hours',null)
 on conflict(user_id) do update set session_id=excluded.session_id,token_hash=excluded.token_hash,expires_at=excluded.expires_at,last_report_at=null;
 return cap;
end;$$;
revoke all on function public.pe_rider_native_begin_qa() from public,anon;
grant execute on function public.pe_rider_native_begin_qa() to authenticated;
-- Restricted bearer capability: only update presence of its bound approved rider; no reads.
create or replace function public.pe_rider_native_report_qa(p_cap text,p_online boolean,p_lat double precision default null,p_lng double precision default null) returns boolean language plpgsql security definer set search_path='' as $$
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
 if not p_online or s.expires_at<=now() or r.status is distinct from 'approved' or r.vehicle='quad' or (r.vehicle in ('motorcycle','car') and r.vehicle_plate is null)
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
end;$$;
revoke all on function public.pe_rider_native_report_qa(text,boolean,double precision,double precision) from public;
grant execute on function public.pe_rider_native_report_qa(text,boolean,double precision,double precision) to anon,authenticated;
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
 update private.pe_riders_qa set active_seconds=active_seconds+case when online and last_seen is not null and now()-last_seen <= interval '2 minutes' then greatest(0,floor(extract(epoch from now()-last_seen)))::bigint else 0 end,online=p_online,latitude=case when p_online then p_lat else null end,longitude=case when p_online then p_lng else null end,last_seen=now() where user_id=u and status='approved' and vehicle<>'quad';get diagnostics n=row_count;
 if n<>1 then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 delete from private.pe_rider_location_sessions_qa where user_id=u;
 return jsonb_build_object('ok',true);
end $function$
;

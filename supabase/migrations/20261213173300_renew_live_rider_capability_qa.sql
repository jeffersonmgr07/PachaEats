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
 update private.pe_rider_location_sessions_qa set last_report_at=now(),expires_at=now()+interval '8 hours' where user_id=u and token_hash=h;
 return true;
end;$function$
;
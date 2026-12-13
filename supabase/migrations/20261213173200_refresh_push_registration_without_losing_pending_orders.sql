create or replace view private.pe_merchant_push_eligible_qa with (security_invoker=true) as  SELECT e.order_id,
    e.device_id,
    e.token
   FROM (( SELECT o.id AS order_id,
            d.id AS device_id,
            d.token
           FROM (((((private.pe_orders_qa o
             JOIN pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
             JOIN private.pe_business_members m ON (((m.business_id = b.id) AND (m.role = ANY (ARRAY['owner'::text, 'manager'::text])))))
             JOIN private.pe_user_roles r ON (((r.user_id = m.user_id) AND (r.role = 'merchant'::text))))
             JOIN private.pe_push_devices_qa d ON (((d.user_id = m.user_id) AND (d.app_role = 'merchant'::text) AND d.enabled)))
             JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
          WHERE ((o.status = 'pending_restaurant'::text) AND (o.created_at > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())))) e
     JOIN private.pe_push_devices_qa dev ON ((dev.id = e.device_id)))
  WHERE private.pe_operational_session_ok_qa(dev.user_id, dev.session_id);
revoke all on private.pe_merchant_push_eligible_qa from public,anon,authenticated;
create or replace view private.pe_rider_push_eligible_qa with (security_invoker=true) as  SELECT e.order_id,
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
          WHERE ((o.fulfillment = 'platform'::text) AND (o.rider_id IS NULL) AND (o.status = ANY (ARRAY['accepted'::text, 'preparing'::text, 'ready'::text])) AND (o.customer_id <> r.user_id) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())) AND (private.pe_distance_m(r.latitude, r.longitude, b.pickup_lat, b.pickup_lng) <= (private.pe_rider_radius_qa(COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at), now()))::double precision) AND (NOT (EXISTS ( SELECT 1
                   FROM private.pe_orders_qa a
                  WHERE ((a.rider_id = r.user_id) AND (a.status <> ALL (ARRAY['delivered'::text, 'rejected'::text, 'cancelled'::text])))))))) e
     JOIN private.pe_push_devices_qa dev ON ((dev.id = e.device_id)))
  WHERE private.pe_operational_session_ok_qa(dev.user_id, dev.session_id);
revoke all on private.pe_rider_push_eligible_qa from public,anon,authenticated;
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
 on conflict(session_id) do update set token=excluded.token,app_role=excluded.app_role,enabled=true,updated_at=now() where pe_push_devices_qa.user_id=u;
 return true;
end;$function$
;
create table private.pe_web_devices(id uuid primary key default gen_random_uuid(),user_id uuid not null,session_id uuid not null references auth.sessions(id) on delete cascade,app_role text not null,token text unique not null,subscription jsonb not null,enabled boolean default true,registered_at timestamptz default now(),updated_at timestamptz default now(),unique(session_id,app_role));
create table private.pe_web_state(id boolean primary key default true check(id),secret uuid default gen_random_uuid(),keys jsonb);
insert into private.pe_web_state(id) values(true);
create table private.pe_web_sent(device uuid references private.pe_web_devices on delete cascade,event text,tries int default 1,at_time timestamptz default now(),done boolean default false,primary key(device,event));
revoke all on private.pe_web_devices,private.pe_web_state,private.pe_web_sent from public,anon,authenticated;
create view private.pe_merchant_web as  SELECT e.order_id,
    e.device_id,
    e.token
   FROM (( SELECT o.id AS order_id,
            d.id AS device_id,
            d.token
           FROM (((((private.pe_orders_qa o
             JOIN public.pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
             JOIN private.pe_business_members m ON (((m.business_id = b.id) AND (m.role = ANY (ARRAY['owner'::text, 'manager'::text])))))
             JOIN private.pe_user_roles r ON (((r.user_id = m.user_id) AND (r.role = 'merchant'::text))))
             JOIN private.pe_web_devices d ON (((d.user_id = m.user_id) AND (d.app_role = 'merchant'::text) AND d.enabled)))
             JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
          WHERE ((o.status = 'pending_restaurant'::text) AND (o.created_at > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())))) e
     JOIN private.pe_web_devices dev ON ((dev.id = e.device_id)))
  WHERE private.pe_operational_session_ok_qa(dev.user_id, dev.session_id);
create view private.pe_rider_web as  SELECT e.order_id,
    e.device_id,
    e.token
   FROM (( SELECT o.id AS order_id,
            d.id AS device_id,
            d.token
           FROM (((((private.pe_orders_qa o
             JOIN public.pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
             JOIN private.pe_riders_qa r ON (((r.status = 'approved'::text) AND r.online AND (r.last_seen > (now() - '00:02:00'::interval)) AND (r.vehicle <> 'quad'::text) AND ((r.vehicle <> ALL (ARRAY['motorcycle'::text, 'car'::text])) OR (r.vehicle_plate IS NOT NULL)))))
             JOIN private.pe_user_roles rr ON (((rr.user_id = r.user_id) AND (rr.role = 'rider'::text))))
             JOIN private.pe_web_devices d ON (((d.user_id = r.user_id) AND (d.app_role = 'rider'::text) AND d.enabled)))
             JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
          WHERE (((NOT (EXISTS ( SELECT
                   FROM private.pe_inner_menu im
                  WHERE (im.business_id = o.business_id)))) OR (EXISTS ( SELECT
                   FROM private.pe_inner_rider ir
                  WHERE (ir.user_id = r.user_id)))) AND ((o.fulfillment = 'platform'::text) AND (o.rider_id IS NULL) AND (o.status = ANY (ARRAY['accepted'::text, 'preparing'::text, 'ready'::text])) AND (o.customer_id <> r.user_id) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())) AND (private.pe_distance_m(r.latitude, r.longitude, b.pickup_lat, b.pickup_lng) <= (private.pe_rider_radius_qa(COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at), now()))::double precision) AND (NOT (EXISTS ( SELECT 1
                   FROM private.pe_orders_qa a
                  WHERE ((a.rider_id = r.user_id) AND (a.status <> ALL (ARRAY['delivered'::text, 'rejected'::text, 'cancelled'::text]))))))))) e
     JOIN private.pe_web_devices dev ON ((dev.id = e.device_id)))
  WHERE (private.pe_operational_session_ok_qa(dev.user_id, dev.session_id) AND (NOT (EXISTS ( SELECT 1
           FROM private.pe_rider_declined_qa r
          WHERE ((r.order_id = e.order_id) AND (r.rider_id = dev.user_id))))));
create view private.pe_web_pending as
select x.*,d.subscription,d.app_role from (
 select device_id, 'merchant:'||order_id as event,'merchant' as kind from private.pe_merchant_web
 union all select device_id,'rider:'||order_id,'rider' from private.pe_rider_web
 union all select d.id,'order:'||o.id||':'||o.status,'order' from private.pe_orders_qa o join private.pe_web_devices d on d.user_id=o.customer_id and d.app_role='customer' where o.updated_at>=d.registered_at and o.updated_at>now()-interval '10 minutes' and o.status<>'pending_restaurant'
 union all select d.id,'admin:'||o.id,'admin' from private.pe_orders_qa o join private.pe_web_devices d on d.app_role='superadmin' where o.created_at>=d.registered_at and o.created_at>now()-interval '10 minutes'
 union all select d.id,'notice:'||n.id,'notice' from private.pe_notifications_qa n join private.pe_web_devices d on d.user_id=n.user_id and split_part(n.event_type,'_',1)=d.app_role where n.created_at>=d.registered_at and n.created_at>now()-interval '10 minutes'
) x join private.pe_web_devices d on d.id=x.device_id join auth.sessions s on s.id=d.session_id and s.user_id=d.user_id join private.pe_user_roles r on r.user_id=d.user_id and r.role=d.app_role
left join private.pe_web_sent t on t.device=d.id and t.event=x.event
where d.enabled and (s.not_after is null or s.not_after>now()) and (t.event is null or (not t.done and t.tries<3 and t.at_time<now()-interval '45 seconds'));
revoke all on private.pe_web_pending,private.pe_merchant_web,private.pe_rider_web from public,anon,authenticated;
create function public.pe_web_register(p_role text,p_sub jsonb default null) returns text language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();s uuid:=(auth.jwt()->>'session_id')::uuid;e text:=p_sub->>'endpoint';k text;
begin
 if u is null or s is null or p_role is null or public.pe_my_role() is distinct from p_role then raise exception 'Cuenta no habilitada';end if;
 select keys->>'publicKey' into k from private.pe_web_state;
 if p_sub is null then return k;end if;
 if e is null or e !~ '^https://([a-z0-9-]+\.)*push\.apple\.com/[A-Za-z0-9_/-]+$' or length(p_sub::text)>3000 or coalesce(p_sub#>>'{keys,p256dh}','') !~ '^[A-Za-z0-9_-]{87}={0,1}$' or coalesce(p_sub#>>'{keys,auth}','') !~ '^[A-Za-z0-9_-]{22}={0,2}$' then raise exception 'Suscripción inválida';end if;
 delete from private.pe_web_devices where (session_id=s and app_role=p_role and token<>e) or (token=e and session_id<>s);
 insert into private.pe_web_devices(user_id,session_id,app_role,token,subscription) values(u,s,p_role,e,p_sub)
 on conflict(token) do update set updated_at=now(),subscription=p_sub,enabled=true where pe_web_devices.session_id=s;
 return k;
end $$;
revoke all on function public.pe_web_register from public,anon;
grant execute on function public.pe_web_register to authenticated;
create function public.pe_web_work(p_secret text,p_keys jsonb default null,p_results jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare k jsonb;res jsonb;batch jsonb;
begin
 select keys into k from private.pe_web_state where secret::text=p_secret for update;
 if not found then raise insufficient_privilege;end if;
 if p_results is not null then
 for res in select * from jsonb_array_elements(p_results) loop
 update private.pe_web_sent set done=(res->>'ok')::boolean where device=(res->>'device_id')::uuid and event=res->>'event';
 if (res->>'gone')::boolean then delete from private.pe_web_devices where id=(res->>'device_id')::uuid;end if;
 end loop;return '{}'::jsonb;end if;
 if k is null then update private.pe_web_state set keys=p_keys returning keys into k;end if;
 with jobs as materialized (select * from private.pe_web_pending limit 20), claimed as (
 insert into private.pe_web_sent(device,event) select device_id,event from jobs on conflict(device,event) do update set tries=private.pe_web_sent.tries+1,at_time=now() returning device)
 select jsonb_agg(j) into batch from jobs j;
 return jsonb_build_object('keys',k,'jobs',coalesce(batch,'[]'::jsonb));
end $$;
revoke all on function public.pe_web_work from public,anon,authenticated;
grant execute on function public.pe_web_work to service_role;
create function private.pe_web_tick() returns void language plpgsql security definer set search_path='' as $$
begin
 if exists(select from private.pe_web_state where keys is null) or (exists(select from private.pe_web_devices) and exists(select from private.pe_web_pending)) then
 perform net.http_post(url:='https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/pe-web-push',headers:=jsonb_build_object('Content-Type','application/json','x-pe-key',(select secret from private.pe_web_state)),body:='{}'::jsonb,timeout_milliseconds:=30000);
 end if;
end $$;
revoke all on function private.pe_web_tick from public,anon,authenticated;

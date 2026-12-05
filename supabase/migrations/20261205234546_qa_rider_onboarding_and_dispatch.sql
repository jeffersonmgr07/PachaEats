-- Rider onboarding and dispatch, strictly QA. All state mutations use authorized RPCs.
create table private.pe_riders_qa(
 user_id uuid primary key references public.pe_profiles(id),
 display_name text not null check(char_length(btrim(display_name)) between 2 and 80),
 vehicle text not null check(vehicle in ('bike','motorcycle','car','walk')),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 online boolean not null default false,
 latitude double precision, longitude double precision,
 last_seen timestamptz, created_at timestamptz not null default now(), reviewed_at timestamptz,
 check((latitude is null and longitude is null) or (latitude is not null and longitude is not null and latitude between -90 and 90 and longitude between -180 and 180))
);
alter table private.pe_riders_qa enable row level security;
revoke all on private.pe_riders_qa from public,anon,authenticated;
alter table private.pe_orders_qa add column rider_id uuid references private.pe_riders_qa(user_id), add column rider_assigned_at timestamptz;
alter table private.pe_orders_qa drop constraint pe_orders_qa_status_check,
 add constraint pe_orders_qa_status_check check(status in ('pending_restaurant','accepted','preparing','ready','picked_up','on_the_way','delivered','rejected')),
 add constraint pe_orders_qa_rider_fulfillment check(rider_id is null or fulfillment='platform');
create unique index pe_rider_one_active_qa on private.pe_orders_qa(rider_id) where rider_id is not null and status not in ('delivered','rejected');
create index pe_rider_offers_qa on private.pe_orders_qa(created_at) where fulfillment='platform' and rider_id is null and status in ('accepted','preparing','ready');

create function private.pe_rider_apply_qa(p_name text,p_vehicle text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Usa una cuenta de cliente independiente para solicitar alta de repartidor' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle) values(u,btrim(p_name),p_vehicle) on conflict(user_id) do nothing;
 return jsonb_build_object('status',(select status from private.pe_riders_qa where user_id=u));
end $$;

create function private.pe_rider_me_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u;
 if not found then return jsonb_build_object('status','not_registered');end if;
 return jsonb_build_object('status',r.status,'name',r.display_name,'vehicle',r.vehicle,'online',r.online and coalesce(r.last_seen>now()-interval '2 minutes',false),'last_seen',r.last_seen,'role',public.pe_my_role());
end $$;

create function private.pe_rider_review_qa(p_user uuid,p_approve boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.pe_riders_qa%rowtype;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 if p_approve is null then raise exception 'Decisión requerida';end if;
 select * into r from private.pe_riders_qa where user_id=p_user for update;
 if not found or r.status<>'pending' then raise exception 'Solicitud no pendiente';end if;
 if not exists(select 1 from private.pe_user_roles where user_id=p_user and role='customer') then raise exception 'La cuenta ya tiene otro rol';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now() where user_id=p_user;
 return jsonb_build_object('ok',true);
end $$;

create function private.pe_rider_applications_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',user_id,'name',display_name,'vehicle',vehicle,'status',status,'created_at',created_at) order by created_at desc),'[]'::jsonb) from (select * from private.pe_riders_qa order by created_at desc limit 100) r);
end $$;

create function private.pe_rider_presence_qa(p_online boolean,p_lat double precision default null,p_lng double precision default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); n int;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_online is null or (p_online and (p_lat is null or p_lng is null or not(p_lat between -90 and 90 and p_lng between -180 and 180))) then raise exception 'Ubicación válida requerida';end if;
 update private.pe_riders_qa set online=p_online,latitude=case when p_online then p_lat else null end,longitude=case when p_online then p_lng else null end,last_seen=now() where user_id=u and status='approved';get diagnostics n=row_count;
 if n<>1 then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 return jsonb_build_object('ok',true);
end $$;

create function private.pe_rider_feed_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; assigned jsonb; offers jsonb:='[]'; fresh boolean; completed int; revenue bigint;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved';if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 fresh=r.online and coalesce(r.last_seen>now()-interval '2 minutes',false);
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=3000
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('online',fresh,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
end $$;

create function private.pe_rider_action_qa(p_order uuid,p_action text,p_pin text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; o private.pe_orders_qa%rowtype; b public.pe_businesses%rowtype; next_status text; t timestamptz:=clock_timestamp();
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved' for update;if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 select * into o from private.pe_orders_qa where id=p_order for update;
 if not found or o.fulfillment<>'platform' then raise exception 'Pedido no disponible' using errcode='42501';end if;
 if p_action='accept' then
 if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' then raise exception 'Actualiza tu ubicación y disponibilidad';end if;
 if o.rider_id is not null or o.status not in ('accepted','preparing','ready') or o.customer_id=u then raise exception 'Pedido no disponible';end if;
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected')) then raise exception 'Ya tienes un pedido activo';end if;
 select * into b from public.pe_businesses where id=o.business_id and status='active';
 if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>3000,true) then raise exception 'Fuera del radio de recojo';end if;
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
end $$;
revoke all on function private.pe_rider_apply_qa(text,text) from public,anon,authenticated;
grant execute on function private.pe_rider_apply_qa(text,text) to authenticated;
create function public.pe_rider_apply_qa(p_name text,p_vehicle text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_apply_qa(p_name,p_vehicle) $$;
revoke all on function public.pe_rider_apply_qa(text,text) from public,anon,authenticated;
grant execute on function public.pe_rider_apply_qa(text,text) to authenticated;
revoke all on function private.pe_rider_me_qa() from public,anon,authenticated;
grant execute on function private.pe_rider_me_qa() to authenticated;
create function public.pe_rider_me_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_me_qa() $$;
revoke all on function public.pe_rider_me_qa() from public,anon,authenticated;
grant execute on function public.pe_rider_me_qa() to authenticated;
revoke all on function private.pe_rider_review_qa(uuid,boolean) from public,anon,authenticated;
grant execute on function private.pe_rider_review_qa(uuid,boolean) to authenticated;
create function public.pe_rider_review_qa(p_user uuid,p_approve boolean) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_review_qa(p_user,p_approve) $$;
revoke all on function public.pe_rider_review_qa(uuid,boolean) from public,anon,authenticated;
grant execute on function public.pe_rider_review_qa(uuid,boolean) to authenticated;
revoke all on function private.pe_rider_applications_qa() from public,anon,authenticated;
grant execute on function private.pe_rider_applications_qa() to authenticated;
create function public.pe_rider_applications_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_applications_qa() $$;
revoke all on function public.pe_rider_applications_qa() from public,anon,authenticated;
grant execute on function public.pe_rider_applications_qa() to authenticated;
revoke all on function private.pe_rider_presence_qa(boolean,double precision,double precision) from public,anon,authenticated;
grant execute on function private.pe_rider_presence_qa(boolean,double precision,double precision) to authenticated;
create function public.pe_rider_presence_qa(p_online boolean,p_lat double precision default null,p_lng double precision default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_presence_qa(p_online,p_lat,p_lng) $$;
revoke all on function public.pe_rider_presence_qa(boolean,double precision,double precision) from public,anon,authenticated;
grant execute on function public.pe_rider_presence_qa(boolean,double precision,double precision) to authenticated;
revoke all on function private.pe_rider_feed_qa() from public,anon,authenticated;
grant execute on function private.pe_rider_feed_qa() to authenticated;
create function public.pe_rider_feed_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_feed_qa() $$;
revoke all on function public.pe_rider_feed_qa() from public,anon,authenticated;
grant execute on function public.pe_rider_feed_qa() to authenticated;
revoke all on function private.pe_rider_action_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_rider_action_qa(uuid,text,text) to authenticated;
create function public.pe_rider_action_qa(p_order uuid,p_action text,p_pin text default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_action_qa(p_order,p_action,p_pin) $$;
revoke all on function public.pe_rider_action_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_rider_action_qa(uuid,text,text) to authenticated;

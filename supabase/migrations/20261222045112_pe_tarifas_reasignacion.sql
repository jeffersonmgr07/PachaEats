begin;
alter table public.pe_delivery_config_qa
 add column included_m integer not null default 3000 check (included_m between 0 and 10000),
 add column extra_cents integer not null default 100 check (extra_cents between 0 and 3000),
 add column price_mode text not null default 'flat' check(price_mode in ('flat','started','proportional'));
create function public.pe_route_fee(p_m numeric,p_base integer,p_included integer,p_extra integer,p_mode text)
returns integer language sql immutable strict set search_path='' as $$
 select p_base+case p_mode when 'flat' then 0
 when 'started' then ceil(greatest(0,p_m-p_included)/1000)*p_extra
 when 'proportional' then round(greatest(0,p_m-p_included)*p_extra/1000) end::integer
$$;
revoke all on function public.pe_route_fee(numeric,int,int,int,text) from public,anon;
grant execute on function public.pe_route_fee(numeric,int,int,int,text) to authenticated;
alter table public.pe_delivery_config_qa add constraint pe_fee_range check (
 public.pe_route_fee(radius_m,fee_cents,included_m,extra_cents,price_mode) between 600 and 3000);
create function public.pe_admin_route_qa(p_enabled boolean,p_fee int,p_radius int,p_rider_radius int,p_reason text,p_included int,p_extra int,p_mode text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare before_row jsonb; after_row jsonb;
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or auth.jwt()->>'aal' is distinct from 'aal2' then raise insufficient_privilege;end if;
 if coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica el motivo del cambio';end if;
 select to_jsonb(c) into strict before_row from public.pe_delivery_config_qa c where id=1 for update;
 update public.pe_delivery_config_qa c set enabled=p_enabled,fee_cents=p_fee,radius_m=p_radius,rider_radius_m=p_rider_radius,
 included_m=p_included,extra_cents=p_extra,price_mode=p_mode,updated_at=now() where id=1 returning to_jsonb(c) into after_row;
 insert into private.pe_admin_audit_qa(actor_id,action,reason,details) values(auth.uid(),'delivery_config',btrim(p_reason),jsonb_build_object('before',before_row,'after',after_row));
 return after_row;
end $$;
revoke all on function public.pe_admin_route_qa(boolean,int,int,int,text,int,int,text) from public,anon;
grant execute on function public.pe_admin_route_qa(boolean,int,int,int,text,int,int,text) to authenticated;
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
 if cfg.enabled is not true then return jsonb_build_object('status','paused');end if;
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
 return jsonb_build_object('status','estimated','distance_m',round(d)::int,'fee_cents',public.pe_route_fee(d::numeric,cfg.fee_cents,cfg.included_m,cfg.extra_cents,cfg.price_mode),'radius_m',cfg.radius_m,'minimum_cents',2000,'is_open',coalesce(opened,false),'delivery_configured',b.delivery_mode<>'unconfigured','qa_only',true);
end $function$;
create function private.pe_restart_dispatch() returns trigger language plpgsql security definer set search_path='' as $$
declare t timestamptz:=clock_timestamp();
begin
 if old.rider_id is null or new.rider_id is not null or new.status in ('cancelled','rejected','delivered') then return new;end if;
 if old.status not in ('accepted','preparing','ready') or old.fulfillment is distinct from 'platform' or old.address_snapshot->>'service'='pickup'
 then raise exception 'No se puede liberar este servicio';end if;
 insert into private.pe_rider_declined_qa(order_id,rider_id) values(old.id,old.rider_id) on conflict do nothing;
 new.dispatch_restarted_at:=t;new.rider_assigned_at:=null;new.pickup_pin_attempts:=0;new.pickup_pin_reset_at:=t;
 new.pickup_pin:=private.pe_generate_pin_qa();
 if new.pickup_pin=old.pickup_pin then new.pickup_pin:=lpad(((old.pickup_pin::int+1)%10000)::text,4,'0');end if;
 update private.pe_rider_push_jobs_qa j set finished_at=null,next_at=t,attempts=0,sent_count=0,last_result=null,lease_id=null,lease_until=null
 from private.pe_push_devices_qa d where d.id=j.device_id and j.order_id=old.id and d.user_id<>old.rider_id
 and (j.lease_until is null or j.lease_until<t) and not exists(select from private.pe_rider_declined_qa x where x.order_id=old.id and x.rider_id=d.user_id);
 return new;
end $$;
revoke all on function private.pe_restart_dispatch() from public,anon,authenticated;
create trigger pe_restart_dispatch before update of rider_id on private.pe_orders_qa for each row execute function private.pe_restart_dispatch();
commit;

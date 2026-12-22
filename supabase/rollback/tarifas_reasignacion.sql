begin;
drop trigger pe_restart_dispatch on private.pe_orders_qa;
drop function private.pe_restart_dispatch();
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
drop function public.pe_admin_route_qa(boolean,int,int,int,text,int,int,text);
alter table public.pe_delivery_config_qa drop constraint pe_fee_range;
update public.pe_delivery_config_qa set price_mode='flat';
-- Keep the previous values for audit.
commit;

-- QA only: server-side radial estimate, never a binding delivery offer.
create function private.pe_distance_m(a_lat double precision,a_lng double precision,b_lat double precision,b_lng double precision)
returns double precision language sql immutable strict security invoker set search_path='' as $$
select 6371000.0*2*asin(sqrt(least(1.0,greatest(0.0,power(sin(radians(b_lat-a_lat)/2),2)+cos(radians(a_lat))*cos(radians(b_lat))*power(sin(radians(b_lng-a_lng)/2),2)))))
$$;
revoke all on function private.pe_distance_m(double precision,double precision,double precision,double precision) from public,anon,authenticated;
grant execute on function private.pe_distance_m(double precision,double precision,double precision,double precision) to authenticated;
create function public.pe_quote_delivery_qa(p_business uuid,p_address uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare a public.pe_addresses%rowtype; b public.pe_businesses%rowtype; d double precision; opened boolean;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
 select * into a from public.pe_addresses where id=p_address and user_id=auth.uid();
 if not found then raise exception 'Dirección no disponible' using errcode='42501';end if;
 select * into b from public.pe_businesses where id=p_business and status='active';
 if not found then return jsonb_build_object('status','unavailable');end if;
 if a.district<>'Pachacámac' or b.district<>'Pachacámac' then return jsonb_build_object('status','outside_district');end if;
 if a.latitude is null or a.longitude is null then return jsonb_build_object('status','address_missing');end if;
 if b.pickup_lat is null or b.pickup_lng is null then return jsonb_build_object('status','pickup_missing');end if;
 d=private.pe_distance_m(b.pickup_lat,b.pickup_lng,a.latitude,a.longitude);
 if d>3000 then return jsonb_build_object('status','outside_radius','distance_m',round(d)::int);end if;
 select is_open_now into opened from public.pe_business_open_state where id=b.id;
 return jsonb_build_object('status','estimated','distance_m',round(d)::int,'fee_cents',600,'radius_m',3000,'minimum_cents',2000,'is_open',coalesce(opened,false),'delivery_configured',b.delivery_mode<>'unconfigured','qa_only',true);
end $$;
revoke all on function public.pe_quote_delivery_qa(uuid,uuid) from public,anon,authenticated;
grant execute on function public.pe_quote_delivery_qa(uuid,uuid) to authenticated;

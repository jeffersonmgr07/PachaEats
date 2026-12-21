-- Additive entry points. Keep existing document checks and compatibility during transition.
begin;
create function public.pe_rider_register_vehicle(p_name text,p_vehicle text,p_plate text,p_phone text,p_docs jsonb,p_brand text,p_color text)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); current_vehicle private.pe_riders_qa%rowtype;
begin
 p_brand:=btrim(p_brand);p_color:=btrim(p_color);
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso denegado' using errcode='42501';end if;
 if coalesce(length(p_brand),0) not between 1 and 60 or coalesce(length(p_color),0) not between 1 and 40
  or p_brand !~ '[^[:space:]]' or p_color !~ '[^[:space:]]' then raise exception 'Completa la marca y el color';end if;
 if jsonb_typeof(p_docs) is distinct from 'object' or not (p_docs ?& array['given','family']) then raise exception 'Completa los datos de registro';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,0));
 select * into current_vehicle from private.pe_riders_qa where user_id=u for update;
 if found and (current_vehicle.status<>'pending'
   or (nullif(btrim(current_vehicle.vehicle_brand),'') is not null and btrim(current_vehicle.vehicle_brand) is distinct from p_brand)
   or (current_vehicle.vehicle is not null and current_vehicle.vehicle is distinct from p_vehicle)
   or (current_vehicle.vehicle_plate is not null and current_vehicle.vehicle_plate is distinct from upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'))))
 then raise exception 'La identidad del vehículo ya está registrada';end if;
 if public.pe_apply_pilot(p_name,p_vehicle,p_plate,p_phone,null,p_docs) is distinct from true then raise exception 'No se pudo registrar la solicitud';end if;
 update private.pe_riders_qa set vehicle_brand=p_brand,vehicle_color=p_color where user_id=u and status='pending';
 if not found then raise exception 'Solicitud no disponible';end if;
 return true;
end $$;
create function public.pe_rider_vehicle_color(p_brand text,p_color text)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null then raise exception 'Acceso denegado' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found or not ((r.status='approved' and public.pe_my_role() is not distinct from 'rider') or
    (r.status='pending' and public.pe_my_role() is not distinct from 'customer'))
 then raise exception 'Perfil no disponible' using errcode='42501'; end if;
 p_brand:=btrim(p_brand);p_color:=btrim(p_color);
 if coalesce(length(p_brand),0) not between 1 and 60 or coalesce(length(p_color),0) not between 1 and 40
  or p_brand !~ '[^[:space:]]' or p_color !~ '[^[:space:]]' then raise exception 'Completa la marca y el color';end if;
 if nullif(btrim(r.vehicle_brand),'') is not null and btrim(r.vehicle_brand) is distinct from p_brand
 then raise exception 'Usa Solicitar cambio para modificar la marca';end if;
 update private.pe_riders_qa set vehicle_brand=p_brand,vehicle_color=p_color where user_id=u;
 return true;
end $$;
revoke all on function public.pe_rider_register_vehicle(text,text,text,text,jsonb,text,text),public.pe_rider_vehicle_color(text,text) from public,anon;
grant execute on function public.pe_rider_register_vehicle(text,text,text,text,jsonb,text,text),public.pe_rider_vehicle_color(text,text) to authenticated;
commit;

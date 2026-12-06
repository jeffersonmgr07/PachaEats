alter table private.pe_riders_qa add column vehicle_plate text;
alter table private.pe_riders_qa add constraint pe_rider_plate_format_qa check(vehicle_plate is null or (vehicle in ('motorcycle','car') and vehicle_plate ~ '^[A-Z0-9]{5,8}$'));
create function private.pe_rider_vehicle_qa(p_name text,p_vehicle text,p_plate text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; plate text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_vehicle is null or p_vehicle not in ('bike','motorcycle','car','walk') or coalesce(char_length(btrim(p_name)),0) not between 2 and 80 then raise exception 'Revisa el nombre y medio de transporte';end if;
 if p_vehicle in ('motorcycle','car') then
 plate=upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'));
 if plate !~ '^[A-Z0-9]{5,8}$' then raise exception 'Ingresa una placa válida de 5 a 8 caracteres alfanuméricos';end if;
 end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found then
 if public.pe_my_role() is distinct from 'customer' then raise exception 'Cuenta no autorizada' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle,vehicle_plate) values(u,btrim(p_name),p_vehicle,plate);
 elsif r.status='pending' and public.pe_my_role()='customer' then
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null and p_vehicle=r.vehicle then
 update private.pe_riders_qa set vehicle_plate=plate where user_id=u;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function private.pe_rider_vehicle_qa(text,text,text) from public,anon,authenticated;
grant execute on function private.pe_rider_vehicle_qa(text,text,text) to authenticated;
create function public.pe_rider_vehicle_qa(p_name text,p_vehicle text,p_plate text default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_vehicle_qa(p_name,p_vehicle,p_plate) $$;
revoke all on function public.pe_rider_vehicle_qa(text,text,text) from public,anon,authenticated;
grant execute on function public.pe_rider_vehicle_qa(text,text,text) to authenticated;
create or replace function private.pe_rider_apply_qa(p_name text,p_vehicle text) returns jsonb language plpgsql security definer set search_path='' as $$
begin perform private.pe_rider_vehicle_qa(p_name,p_vehicle,null);return jsonb_build_object('status','pending');end $$;
CREATE OR REPLACE FUNCTION private.pe_rider_me_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u;
 if not found then return jsonb_build_object('status','not_registered');end if;
 return jsonb_build_object('status',r.status,'name',r.display_name,'vehicle',r.vehicle,'plate',r.vehicle_plate,'online',r.online and coalesce(r.last_seen>now()-interval '2 minutes',false),'last_seen',r.last_seen,'role',public.pe_my_role());
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_review_qa(p_user uuid, p_approve boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_riders_qa%rowtype;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 if p_approve is null then raise exception 'Decisión requerida';end if;
 select * into r from private.pe_riders_qa where user_id=p_user for update;
 if not found or r.status<>'pending' then raise exception 'Solicitud no pendiente';end if;
 if not exists(select 1 from private.pe_user_roles where user_id=p_user and role='customer') then raise exception 'La cuenta ya tiene otro rol';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now() where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_applications_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',user_id,'name',display_name,'vehicle',vehicle,'plate',vehicle_plate,'status',status,'created_at',created_at) order by created_at desc),'[]'::jsonb) from (select * from private.pe_riders_qa order by created_at desc limit 100) r);
end $function$;

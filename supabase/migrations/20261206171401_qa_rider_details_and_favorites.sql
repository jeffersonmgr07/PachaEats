alter table private.pe_riders_qa drop constraint pe_riders_qa_vehicle_check,add constraint pe_riders_qa_vehicle_check check(vehicle in ('bike','motorcycle','car','walk','quad'));
alter table private.pe_riders_qa add column first_names text,add column last_names text,add column whatsapp text,add column phone_country text,add column contact_address text,add column vehicle_brand text,add column vehicle_color text;
CREATE OR REPLACE FUNCTION private.pe_rider_vehicle_qa(p_name text, p_vehicle text, p_plate text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; plate text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_vehicle is null or p_vehicle not in ('bike','motorcycle','car','walk','quad') or coalesce(char_length(btrim(p_name)),0) not between 2 and 80 then raise exception 'Revisa el nombre y medio de transporte';end if;
 if p_vehicle in ('motorcycle','car') then
 plate=upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'));
 if plate !~ '^[A-Z0-9]{5,8}$' then raise exception 'Ingresa una placa válida de 5 a 8 caracteres alfanuméricos';end if;
 end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found then
 if public.pe_my_role() is distinct from 'customer' then raise exception 'Cuenta no autorizada' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle,vehicle_plate) values(u,btrim(p_name),p_vehicle,plate);
 elsif r.status='pending' and public.pe_my_role()='customer' then
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,observation=null,review_checks='{}'::jsonb where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' then
 if r.vehicle is distinct from p_vehicle or r.vehicle_plate is distinct from plate then
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Finaliza tu servicio activo antes de modificar el vehículo';end if;
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,status='pending',review_checks='{}',review_started_at=null,reviewed_at=null,observation=null,online=false,latitude=null,longitude=null where user_id=u;
 update private.pe_user_roles set role='customer' where user_id=u;
 else update private.pe_riders_qa set display_name=btrim(p_name) where user_id=u;end if;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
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
 if p_approve and r.vehicle='quad' then raise exception 'Cuatrimoto recreativa: no habilitada para reparto por vía pública';end if;
 if p_approve and (not (r.review_checks @> '{"identity":true,"background":true,"safety":true}'::jsonb) or (r.vehicle in ('motorcycle','car') and not (r.review_checks @> '{"licence":true,"soat":true,"ownership":true,"circulation":true,"plate":true}'::jsonb))) then raise exception 'Completa el checklist aplicable antes de aprobar';end if;
 if p_approve and r.observation is not null then raise exception 'El repartidor debe subsanar la observación';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),review_started_at=coalesce(review_started_at,now()) where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;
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
 return jsonb_build_object('ok',true);
end $function$;
create function private.pe_rider_details_qa(p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r private.pe_riders_qa%rowtype;fn text;ln text;wa text;pc text;ad text;br text;co text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u for update;if not found then raise exception 'Registra primero tu solicitud';end if;
 if p_data is not null then
 if r.status not in ('pending','approved') then raise exception 'Perfil no editable';end if;
 if p_data->>'section'='profile' then
 fn=btrim(coalesce(p_data->>'first_names',''));ln=btrim(coalesce(p_data->>'last_names',''));wa=nullif(btrim(p_data->>'whatsapp'),'');pc=nullif(upper(btrim(p_data->>'phone_country')),'');ad=nullif(btrim(p_data->>'contact_address'),'');
 if length(fn)<1 or length(ln)<1 or length(fn||' '||ln)>80 or length(ad)>250 or (wa is not null and (wa !~ '^\+[1-9][0-9]{6,14}$' or pc is null or pc !~ '^[A-Z]{2}$')) then raise exception 'Revisa nombres, apellidos, WhatsApp y dirección';end if;
 update private.pe_riders_qa set first_names=fn,last_names=ln,display_name=fn||' '||ln,whatsapp=wa,phone_country=case when wa is null then null else pc end,contact_address=ad where user_id=u;
 elsif p_data->>'section'='vehicle' then
 br=nullif(btrim(p_data->>'vehicle_brand'),'');co=nullif(btrim(p_data->>'vehicle_color'),'');if length(br)>60 or length(co)>40 then raise exception 'Revisa marca y color';end if;
 perform private.pe_rider_vehicle_qa(r.display_name,p_data->>'vehicle',p_data->>'plate');
 update private.pe_riders_qa set vehicle_brand=br,vehicle_color=co where user_id=u;
 else raise exception 'Sección no válida';end if;
 end if;
 return (select jsonb_build_object('first_names',first_names,'last_names',last_names,'name',display_name,'whatsapp',whatsapp,'phone_country',phone_country,'contact_address',contact_address,'vehicle',vehicle,'plate',vehicle_plate,'vehicle_brand',vehicle_brand,'vehicle_color',vehicle_color,'status',status,'email',(select email from auth.users where id=u)) from private.pe_riders_qa where user_id=u);
end $$;
revoke all on function private.pe_rider_details_qa(jsonb) from public,anon,authenticated;grant execute on function private.pe_rider_details_qa(jsonb) to authenticated;
create function public.pe_rider_details_qa(p_data jsonb default null) returns jsonb language sql security invoker set search_path='' as $$select private.pe_rider_details_qa(p_data)$$;
revoke all on function public.pe_rider_details_qa(jsonb) from public,anon,authenticated;grant execute on function public.pe_rider_details_qa(jsonb) to authenticated;
create table private.pe_favorites_qa(user_id uuid not null references public.pe_profiles(id),business_id uuid not null references public.pe_businesses(id),created_at timestamptz not null default now(),primary key(user_id,business_id));
alter table private.pe_favorites_qa enable row level security;revoke all on private.pe_favorites_qa from public,anon,authenticated;
create function private.pe_favorites_qa(p_business uuid default null,p_save boolean default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
if p_business is not null then if p_save is true then
if not exists(select 1 from public.pe_businesses where id=p_business and status='active') then raise exception 'Local no disponible';end if;
insert into private.pe_favorites_qa(user_id,business_id) values(u,p_business) on conflict do nothing;
elsif p_save is false then delete from private.pe_favorites_qa where user_id=u and business_id=p_business;
else raise exception 'Acción requerida';end if;end if;
return (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'name',b.name,'saved',f.user_id is not null) order by b.name),'[]') from public.pe_businesses b left join private.pe_favorites_qa f on f.business_id=b.id and f.user_id=u where b.status='active');end $$;
revoke all on function private.pe_favorites_qa(uuid,boolean) from public,anon,authenticated;grant execute on function private.pe_favorites_qa(uuid,boolean) to authenticated;
create function public.pe_favorites_qa(p_business uuid default null,p_save boolean default null) returns jsonb language sql security invoker set search_path='' as $$select private.pe_favorites_qa(p_business,p_save)$$;
revoke all on function public.pe_favorites_qa(uuid,boolean) from public,anon,authenticated;grant execute on function public.pe_favorites_qa(uuid,boolean) to authenticated;
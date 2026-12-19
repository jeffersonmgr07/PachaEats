create table private.pe_delivery_contact_pilot(
 customer_id uuid not null references auth.users(id) on delete cascade,
 request_id uuid not null, phone text not null check(phone ~ '^[+][1-9][0-9]{6,14}$'),
 created_at timestamptz not null default now(), primary key(customer_id,request_id));
alter table private.pe_delivery_contact_pilot enable row level security;
revoke all on private.pe_delivery_contact_pilot from public,anon,authenticated;
create function public.pe_delivery_contact_pilot(p_request uuid,p_phone text) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or public.pe_my_role() is distinct from 'customer' or not exists(select from private.pe_checkout_qa_testers where user_id=u) then raise exception 'Usa la cuenta de cliente habilitada para el piloto' using errcode='42501';end if;
 if p_request is null or coalesce(p_phone,'') !~ '^[+][1-9][0-9]{6,14}$' or (left(p_phone,3)='+51' and p_phone !~ '^[+]519[0-9]{8}$') then raise exception 'Celular inválido';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=u and request_id=p_request) then return true;end if;
 delete from private.pe_delivery_contact_pilot c where c.customer_id=u and c.created_at<now()-interval '1 day' and not exists(select from private.pe_orders_qa o where o.customer_id=u and o.request_id=c.request_id);
 insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(u,p_request,p_phone)
 on conflict(customer_id,request_id) do update set phone=excluded.phone,created_at=now();
 return true;
end $$;
revoke all on function public.pe_delivery_contact_pilot(uuid,text) from public,anon;
grant execute on function public.pe_delivery_contact_pilot(uuid,text) to authenticated;
create function private.pe_clear_delivery_contact_pilot() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status in ('delivered','rejected','cancelled') then
  delete from private.pe_delivery_contact_pilot where customer_id=new.customer_id and request_id=new.request_id;
 end if;
 return new;
end $$;
revoke all on function private.pe_clear_delivery_contact_pilot() from public,anon,authenticated;
create trigger pe_clear_delivery_contact_pilot after update of status on private.pe_orders_qa for each row execute function private.pe_clear_delivery_contact_pilot();
CREATE OR REPLACE FUNCTION private.pe_rider_feed_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; assigned jsonb; offers jsonb:='[]'; fresh boolean; completed int; revenue bigint;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved';if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 fresh=r.online and coalesce(r.last_seen>now()-interval '2 minutes',false);
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'pickup_pin_required',o.pickup_pin is not null,'pickup_verified_by_merchant',o.pickup_verified_by_merchant,'pickup_pin',case when o.pickup_verified_by_merchant and o.status='ready' then o.pickup_pin else null end,'pickup_pin_locked',o.pickup_pin_attempts>=5,'contact',case when o.status='on_the_way' and o.fulfillment='platform' and o.rider_id=u then
 (select c.phone from private.pe_delivery_contact_pilot c where c.customer_id=o.customer_id and c.request_id=o.request_id) end,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected','cancelled');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'search_radius_m',private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now()),'distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and not exists(select 1 from private.pe_rider_declined_qa x where x.order_id=o.id and x.rider_id=u) and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now())
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('rider_radius_m',7000,'online',fresh,'rider_position',case when fresh and r.latitude is not null and r.longitude is not null then jsonb_build_object('latitude',r.latitude,'longitude',r.longitude) else null end,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
end $function$;
CREATE OR REPLACE FUNCTION public.pe_apply_pilot(p_name text, p_vehicle text, p_plate text, p_phone text, p_email text, p_docs jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); subject_name text; subjects text[]:=array['Identidad']; rev int; prev private.pe_riders_qa%rowtype;
begin
 -- Keep the old argument for previously installed clients. Only trust the verified session's email.
 select email into p_email from auth.users where id=u and email_confirmed_at is not null;
 if u is null or public.pe_my_role() is distinct from 'customer' or coalesce(p_phone,'') !~ '^9[0-9]{8}$' or length(p_email)>254 or coalesce(p_email,'') !~ '^[^ @[:space:]]+@[^ @[:space:]]+[.][^ @[:space:]]+$' then raise exception 'Revisa tu celular y correo';end if;
 if not exists(select from private.pe_profile_photos_qa where user_id=u) then raise exception 'Falta la foto de perfil';end if;
 select * into prev from private.pe_riders_qa where user_id=u for update;
 perform private.pe_rider_vehicle_qa(p_name,p_vehicle,p_plate);
 update private.pe_riders_qa set whatsapp='+51'||p_phone,phone_country='PE',application_email=null,review_checks='{}',review_started_at=null where user_id=u;
 if p_vehicle in ('motorcycle','car') then subjects:=subjects||array['Licencia de conducir','SOAT'];end if;
 foreach subject_name in array subjects loop
  insert into private.pe_evidence_qa(kind,target,subject,state,note) values('rider',u,subject_name,'requested','Adjunta una foto legible')
  on conflict do nothing;
  select revision into strict rev from private.pe_evidence_qa where kind='rider' and target=u and subject=subject_name for update;
  if nullif(p_docs->>subject_name,'') is not null then
   update private.pe_evidence_qa set state='requested',photo=null,note='Actualiza el documento' where kind='rider' and target=u and subject=subject_name;
   perform private.pe_evidence_qa('rider',null,'upload',subject_name,rev,null,p_docs->>subject_name);
  elsif not exists(select from private.pe_evidence_qa where kind='rider' and target=u and subject=subject_name and state in ('sent','accepted')) or
    (subject_name<>'Identidad' and (prev.vehicle is distinct from p_vehicle or prev.vehicle_plate is distinct from upper(regexp_replace(p_plate,'[ -]','','g')))) then raise exception 'Adjunta %',subject_name;
  end if;
 end loop;
 return true;
end $function$;
CREATE OR REPLACE FUNCTION public.pe_review_pilot(p_kind text, p_id uuid, p_checks jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb; r private.pe_riders_qa%rowtype; a private.pe_merchant_applications_qa%rowtype; missing text[]:='{}'; doc text;
begin
 perform private.pe_require_admin_qa();
 if (auth.jwt()->>'aal') is distinct from 'aal2' then raise exception 'Verifica tu cuenta en dos pasos';end if;
 if p_kind='merchant' then
  if p_checks is not null then
   if jsonb_typeof(p_checks)<>'object' or exists(select from jsonb_each(p_checks) where key not in ('identity','municipal','health','location') or jsonb_typeof(value)<>'boolean') then raise exception 'Revisión inválida';end if;
   perform private.pe_admin_merchant_review_qa(p_id,'review','Revisión de requisitos del comercio');
   update private.pe_merchant_applications_qa set pilot_checks=p_checks where business_id=p_id;
  end if;
  select * into strict a from private.pe_merchant_applications_qa where business_id=p_id;
  return jsonb_build_object('email',(select email from auth.users where id=a.user_id),'phone',a.phone,'checks',a.pilot_checks,'contact',a.contact_name,'document',a.document_number,'address',a.fiscal_address,'category',(select category from public.pe_businesses where id=p_id));
 end if;
 if p_kind is distinct from 'rider' then raise exception 'Solicitud inválida';end if;
 select * into strict r from private.pe_riders_qa where user_id=p_id;
 if not exists(select from private.pe_profile_photos_qa where user_id=p_id) then missing:=array_append(missing,'foto de perfil');end if;
 if r.whatsapp is null or not exists(select from auth.users where id=p_id and email_confirmed_at is not null) then missing:=array_append(missing,'completar registro con celular y correo');end if;
 foreach doc in array (case when r.vehicle in ('motorcycle','car') then array['Identidad','Licencia de conducir','SOAT'] else array['Identidad'] end) loop
  if not exists(select from private.pe_evidence_qa where kind='rider' and target=p_id and subject=doc and state='accepted') then missing:=array_append(missing,doc||' sin validar');end if;
 end loop;
 if r.observation is not null then missing:=array_append(missing,'subsanar observación');end if;
 return jsonb_build_object('email',(select email from auth.users where id=p_id),'phone',r.whatsapp,'checks',r.review_checks,'missing',missing);
end $function$;

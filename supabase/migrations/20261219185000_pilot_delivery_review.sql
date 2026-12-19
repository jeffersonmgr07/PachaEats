CREATE OR REPLACE FUNCTION private.pe_rider_vehicle_qa(p_name text, p_vehicle text, p_plate text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; plate text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_vehicle is null or p_vehicle not in ('bike','motorcycle','car') or coalesce(char_length(btrim(p_name)),0) not between 2 and 80 then raise exception 'Revisa el nombre y medio de transporte';end if;
 if p_vehicle in ('motorcycle','car') then
 plate=upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'));
 if plate !~ '^[A-Z0-9]{5,8}$' then raise exception 'Ingresa una placa válida de 5 a 8 caracteres alfanuméricos';end if;
 end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found then
 if current_setting('pe.apply_complete',true) is distinct from 'yes' then raise exception 'Completa el registro y adjunta tus documentos';end if;
 if public.pe_my_role() is distinct from 'customer' then raise exception 'Cuenta no autorizada' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle,vehicle_plate) values(u,btrim(p_name),p_vehicle,plate);
 elsif r.status='pending' and public.pe_my_role()='customer' then
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,observation=null,review_checks='{}'::jsonb where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' then
 if r.vehicle is distinct from p_vehicle or r.vehicle_plate is distinct from plate then raise exception 'Vehículo aprobado: solicita un cambio a administración';
 else update private.pe_riders_qa set display_name=btrim(p_name) where user_id=u;end if;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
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
 if btrim(p_name) !~ '[[:alpha:]]+[[:space:]]+[[:alpha:]]+' then raise exception 'Ingresa nombres y apellidos';end if;
 perform set_config('pe.apply_complete','yes',true);
 perform private.pe_rider_vehicle_qa(p_name,p_vehicle,p_plate);
 perform set_config('pe.apply_complete','no',true);
 if p_docs ? 'given' and p_docs ? 'family' then
  if btrim(p_docs->>'given')||' '||btrim(p_docs->>'family') is distinct from p_name or least(length(btrim(p_docs->>'given')),length(btrim(p_docs->>'family')))<2 then raise exception 'Revisa nombres y apellidos';end if;
  update private.pe_riders_qa set first_names=btrim(p_docs->>'given'),last_names=btrim(p_docs->>'family') where user_id=u;
 end if;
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
CREATE OR REPLACE FUNCTION private.pe_evidence_guard_qa()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t uuid; k text:=tg_argv[0];
begin
 if k='merchant' then t:=new.id;
 else
  t:=new.user_id;
  if old.status='pending' and (old.vehicle,old.vehicle_plate) is distinct from (new.vehicle,new.vehicle_plate) then
   delete from private.pe_evidence_qa where kind=k and target=t and subject not in ('Identidad','Antecedentes') and new.vehicle not in ('car','motorcycle');
   update private.pe_evidence_qa set state='requested',note='Vuelve a enviar el documento del vehículo actualizado.',photo=null,revision=revision+1,updated_at=now()
    where kind=k and target=t and subject not in ('Identidad','Antecedentes');
  end if;
 end if;
 if old.status is distinct from new.status and old.status='pending' then
  if new.status in ('active','approved') and exists(select 1 from private.pe_evidence_qa where kind=k and target=t and state<>'accepted' and (k='merchant' or subject='Identidad' or (to_jsonb(new)->>'vehicle' in ('motorcycle','car') and subject in ('Licencia de conducir','SOAT')))) then
   raise exception 'Hay documentos pendientes de revisión o corrección';
  end if;
  if new.status in ('rejected','suspended') then delete from private.pe_evidence_qa where kind=k and target=t;end if;
 end if;
 return new;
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
 if p_approve and not exists(select 1 from private.pe_profile_photos_qa where user_id=p_user) then raise exception 'El repartidor debe cargar su foto de perfil';end if;
 if p_approve and r.vehicle not in ('bike','car','motorcycle') then raise exception 'Actualiza el vehículo';end if;
 if p_approve and (not (r.review_checks @> '{"safety":true}'::jsonb) or (r.vehicle in ('motorcycle','car') and not (r.review_checks @> '{"plate":true}'::jsonb))) then raise exception 'Completa el checklist aplicable antes de aprobar';end if;
 if p_approve and r.observation is not null then raise exception 'El repartidor debe subsanar la observación';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),review_started_at=coalesce(review_started_at,now()) where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_evidence_qa(p_kind text, p_target uuid DEFAULT NULL::uuid, p_action text DEFAULT 'list'::text, p_subject text DEFAULT NULL::text, p_revision integer DEFAULT NULL::integer, p_note text DEFAULT NULL::text, p_image text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid(); officer boolean:=false; owner_id uuid; target_id uuid; stage text; vehicle_type text; category_name text;
 d private.pe_evidence_qa%rowtype; photo_bytes bytea; new_state text; allowed text[]; msg text;
begin
 if u is null or p_kind is null or p_kind not in ('merchant','rider') or not exists(
  select 1 from auth.sessions where user_id=u and id=nullif(auth.jwt()->>'session_id','')::uuid and (not_after is null or not_after>now())
 ) then raise exception 'Sesión requerida' using errcode='42501';end if;
 if p_target is not null then
  perform private.pe_require_admin_qa();
  if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
  officer:=true;
 end if;
 if p_kind='merchant' then
  select a.user_id,a.business_id,a.review_status,b.category into owner_id,target_id,stage,category_name
   from private.pe_merchant_applications_qa a join public.pe_businesses b on b.id=a.business_id
   where (officer and a.business_id=p_target) or (not officer and a.user_id=u) for update of b;
  allowed:=array['Identidad','Registro fiscal','Licencia de funcionamiento'];
  if category_name in ('Farmacia','Botica') then allowed:=allowed||array['Autorización sanitaria'];end if;
 else
  select r.user_id,r.user_id,r.status,r.vehicle into owner_id,target_id,stage,vehicle_type
   from private.pe_riders_qa r where r.user_id=coalesce(p_target,u) for update;
  allowed:=array['Identidad','Antecedentes','Otro documento'];
  if vehicle_type in ('motorcycle','car') then allowed:=allowed||array['Licencia de conducir','SOAT','Tarjeta de propiedad','Permiso de circulación'];end if;
 end if;
 if owner_id is null or (not officer and owner_id<>u) then raise exception 'Solicitud no disponible' using errcode='42501';end if;
 if p_action is null or p_action not in ('list','request','upload','view','accept','observe') or
 (not officer and p_action not in ('list','upload')) or (officer and p_action='upload') then raise exception 'Acción no autorizada' using errcode='42501';end if;
 if p_action<>'list' then
  if stage not in ('pending','review') and not (p_kind='rider' and stage='approved' and p_subject in ('Antecedentes','Tarjeta de propiedad','Permiso de circulación','Otro documento')) then raise exception 'Solicitud cerrada';end if;
  if p_subject is null or not (p_subject=any(allowed)) then raise exception 'Documento no aplicable';end if;
  if p_action in ('request','observe') and coalesce(length(btrim(p_note)),0) not between 5 and 200 then raise exception 'Escribe una indicación de 5 a 200 caracteres';end if;
  if p_action='request' then
   insert into private.pe_evidence_qa(kind,target,subject,state,note) values(p_kind,target_id,p_subject,'requested',btrim(p_note));
   msg:='Documento solicitado';
  else
   select * into d from private.pe_evidence_qa where kind=p_kind and target=target_id and subject=p_subject for update;
   if not found or d.revision is distinct from p_revision then raise exception 'El documento cambió. Actualiza la lista.';end if;
   if p_action='upload' then
    if d.state not in ('requested','observed') then raise exception 'No hay una corrección pendiente';end if;
    if p_image is null or length(p_image) not between 100 and 699052 or p_image !~ '^/9j/[A-Za-z0-9+/]*={0,2}$' then raise exception 'Imagen JPEG inválida';end if;
    photo_bytes:=decode(p_image,'base64');
    if octet_length(photo_bytes)>524288 or right(encode(photo_bytes,'hex'),4)<>'ffd9' then raise exception 'Archivo incompleto o demasiado grande';end if;
    new_state:='sent';
   else
    if d.state<>'sent' then raise exception 'No hay imagen para revisar';end if;
    if p_action='view' then
     insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(u,'evidence_view',target_id,'Consulta documental',jsonb_build_object('subject',p_subject,'revision',d.revision,'kind',p_kind));
     return jsonb_build_object('image',replace(encode(d.photo,'base64'),chr(10),''));
    end if;
    new_state:=case when p_action='accept' then 'accepted' else 'observed' end;
    msg:=case when p_action='accept' then 'Documento aceptado' else 'Corrige el documento' end;
   end if;
   update private.pe_evidence_qa set state=new_state,revision=revision+1,photo=photo_bytes,
    note=case when new_state='observed' then btrim(p_note) end,updated_at=clock_timestamp()
    where kind=p_kind and target=target_id and subject=p_subject;
  end if;
  if officer then
   insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(u,'evidence_'||p_action,target_id,'Revisión de documentos',jsonb_build_object('subject',p_subject,'kind',p_kind,'revision',p_revision));
   if p_kind='merchant' then
    insert into private.pe_notifications_qa(user_id,message) values(owner_id,msg||' · '||p_subject||'. Consulta Documentos en tus avisos.');
   end if;
  end if;
  if p_kind='rider' and p_action in ('request','upload','accept','observe') then
   insert into private.pe_notifications_qa(user_id,message,event_type) values(owner_id,coalesce(msg,'Documento en revisión')||' · '||p_subject||case when p_action in ('request','observe') then ' · '||btrim(p_note) else '' end,'rider_observation');
  end if;
 end if;
 return jsonb_build_object('open',stage in ('pending','review') or (p_kind='rider' and stage='approved'),'options',case when stage='approved' and p_kind='rider' then array_remove(array_remove(array_remove(allowed,'Identidad'),'Licencia de conducir'),'SOAT') else allowed end,'items',
  (select coalesce(jsonb_agg(jsonb_build_object('subject',subject,'state',state,'revision',revision,'note',note) order by subject),'[]'::jsonb)
   from private.pe_evidence_qa where kind=p_kind and target=target_id and subject=any(allowed)));
end $function$;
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
 return jsonb_build_object('status',r.status,'email',r.application_email,'phone',r.whatsapp,'first_names',r.first_names,'last_names',r.last_names,'name',r.display_name,'vehicle',r.vehicle,'plate',r.vehicle_plate,'submitted_at',r.created_at,'review_started_at',r.review_started_at,'reviewed_at',r.reviewed_at,'observation',r.observation,'online',r.online and coalesce(r.last_seen>now()-interval '2 minutes',false),'last_seen',r.last_seen,'role',public.pe_my_role());
end $function$;

create or replace function public.pe_order_contact_pilot(p_order uuid,p_phone text default null) returns text
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); req uuid; tel text;
begin
 select request_id into req from private.pe_orders_qa where id=p_order and customer_id=u and coalesce(address_snapshot->>'service','delivery')<>'pickup' and status not in ('delivered','rejected','cancelled') for update;
 if not found then raise exception 'Esta entrega ya no está disponible';end if;
 if p_phone is not null then
  if p_phone !~ '^[+][1-9][0-9]{6,14}$' or (left(p_phone,3)='+51' and p_phone !~ '^[+]519[0-9]{8}$') then raise exception 'Revisa el número';end if;
  insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(u,req,p_phone)
  on conflict(customer_id,request_id) do update set phone=excluded.phone;
 end if;
 select phone into tel from private.pe_delivery_contact_pilot where customer_id=u and request_id=req;
 return coalesce(tel,(select whatsapp from private.pe_customer_details_qa where user_id=u));
end $$;
revoke all on function public.pe_order_contact_pilot(uuid,text) from public,anon;
grant execute on function public.pe_order_contact_pilot(uuid,text) to authenticated;
CREATE OR REPLACE FUNCTION private.pe_rider_vehicle_request_qa(p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$

declare u uuid:=auth.uid(); v text; p text; b text; c text;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' or not exists(select 1 from private.pe_riders_qa where user_id=u and status='approved') then raise exception 'Acceso de repartidor aprobado requerido';end if;
 if p_data is not null then
  v=p_data->>'vehicle';p=case when v in ('car','motorcycle') then upper(regexp_replace(coalesce(p_data->>'plate',''),'[ -]','','g')) else null end;b=btrim(coalesce(p_data->>'brand',''));c=nullif(btrim(p_data->>'color'),'');
  if v not in ('motorcycle','car','bike') or (v in ('motorcycle','car') and p !~ '^[A-Z0-9]{5,8}$') or length(b) not between 1 and 60 or length(c)>40 then raise exception 'Revisa los datos del nuevo vehículo';end if;
  insert into private.pe_vehicle_requests_qa(user_id,vehicle,plate,brand,color) values(u,v,p,b,c)
  on conflict(user_id) do update set vehicle=excluded.vehicle,plate=excluded.plate,brand=excluded.brand,color=excluded.color,status='pending',created_at=now(),reviewed_at=null,reason=null where pe_vehicle_requests_qa.status<>'pending';
  if not found then raise exception 'Ya tienes una solicitud pendiente';end if;
 end if;
 return (select to_jsonb(x)-'user_id' from private.pe_vehicle_requests_qa x where user_id=u);
end;

$function$
;

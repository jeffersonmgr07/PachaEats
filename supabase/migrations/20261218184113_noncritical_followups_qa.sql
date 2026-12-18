-- Add a noncritical follow-up to the existing approval transaction. Never relax original gates.
create table private.pe_application_followups_qa (
 id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('merchant','rider')),
 target_id uuid not null,
 applicant_id uuid not null references public.pe_profiles(id),
 reviewer_id uuid not null references public.pe_profiles(id),
 topic text not null check(topic in ('material_complementario','orientacion_adicional')),
 note text not null check(length(note) between 5 and 300),
 created_at timestamptz not null default now(),
 resolved_at timestamptz,
 unique(kind,target_id)
);
alter table private.pe_application_followups_qa enable row level security;
revoke all on private.pe_application_followups_qa from public,anon,authenticated;
create function private.pe_approve_with_followup_qa(p_kind text,p_id uuid,p_topic text,p_note text)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid;
begin
 perform private.pe_require_admin_qa();
 if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
 if p_kind is null or p_kind not in ('merchant','rider') or p_topic is null or p_topic not in ('material_complementario','orientacion_adicional') or coalesce(length(btrim(p_note)),0) not between 5 and 300 then raise exception 'Indica una observación complementaria válida';end if;
 -- The original approval functions enforce current checklist, identity/photo, plates, existing critical observations,
 -- and business/pharmacy guards. A failure aborts the entire transaction.
 if p_kind='rider' then
  perform private.pe_rider_review_qa(p_id,true);u:=p_id;
 else
  perform private.pe_admin_merchant_review_qa(p_id,'approve','Aprobación con seguimiento complementario: '||p_topic);
  select user_id into u from private.pe_merchant_applications_qa where business_id=p_id;
 end if;
 if u is null then raise exception 'Solicitud no disponible';end if;
 insert into private.pe_application_followups_qa(kind,target_id,applicant_id,reviewer_id,topic,note) values(p_kind,p_id,u,auth.uid(),p_topic,btrim(p_note));
 insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),'application_followup',p_id,'Aprobación con seguimiento no crítico',jsonb_build_object('kind',p_kind,'topic',p_topic));
 insert into private.pe_notifications_qa(user_id,message) values(u,'Seguimiento complementario de tu solicitud: '||btrim(p_note));
 return true;
end $$;
revoke all on function private.pe_approve_with_followup_qa(text,uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_approve_with_followup_qa(text,uuid,text,text) to authenticated;
create function public.pe_approve_with_followup_qa(p_kind text,p_id uuid,p_topic text,p_note text) returns boolean
language sql security invoker set search_path='' as $$ select private.pe_approve_with_followup_qa(p_kind,p_id,p_topic,p_note) $$;
revoke all on function public.pe_approve_with_followup_qa(text,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_approve_with_followup_qa(text,uuid,text,text) to authenticated;
create function private.pe_review_followup_qa(p_kind text,p_id uuid,p_resolve boolean default false,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare f private.pe_application_followups_qa%rowtype;
begin
 perform private.pe_require_admin_qa();
 if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
 select * into f from private.pe_application_followups_qa where kind=p_kind and target_id=p_id;
 if not found then return null;end if;
 if p_resolve then
  if coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica el motivo de la resolución';end if;
  update private.pe_application_followups_qa set resolved_at=now() where id=f.id and resolved_at is null returning * into f;
  if not found then raise exception 'La observación ya fue resuelta';end if;
  insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),'application_followup_resolved',p_id,btrim(p_reason),jsonb_build_object('kind',p_kind));
  insert into private.pe_notifications_qa(user_id,message) values(f.applicant_id,'El seguimiento complementario de tu solicitud fue resuelto.');
 end if;
 return jsonb_build_object('topic',f.topic,'note',f.note,'created_at',f.created_at,'resolved_at',f.resolved_at);
end $$;
revoke all on function private.pe_review_followup_qa(text,uuid,boolean,text) from public,anon,authenticated;
grant execute on function private.pe_review_followup_qa(text,uuid,boolean,text) to authenticated;
create function public.pe_review_followup_qa(p_kind text,p_id uuid,p_resolve boolean default false,p_reason text default null) returns jsonb
language sql security invoker set search_path='' as $$ select private.pe_review_followup_qa(p_kind,p_id,p_resolve,p_reason) $$;
revoke all on function public.pe_review_followup_qa(text,uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.pe_review_followup_qa(text,uuid,boolean,text) to authenticated;

-- Evidence is requested individually during QA. Keep only the pending review image.
create table private.pe_evidence_qa(
 kind text not null check(kind in ('merchant','rider')),
 target uuid not null, subject text not null, state text not null check(state in ('requested','sent','observed','accepted')),
 revision integer not null default 1, note text, photo bytea, updated_at timestamptz not null default now(),
 primary key(kind,target,subject),
 check((state='sent')=(photo is not null)), check(octet_length(photo)<=524288)
);
alter table private.pe_evidence_qa enable row level security;
revoke all on private.pe_evidence_qa from public,anon,authenticated;

create function private.pe_evidence_qa(p_kind text,p_target uuid default null,p_action text default 'list',p_subject text default null,p_revision integer default null,p_note text default null,p_image text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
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
  allowed:=array['Identidad','Antecedentes'];
  if vehicle_type in ('motorcycle','car') then allowed:=allowed||array['Licencia de conducir','SOAT','Tarjeta de propiedad','Permiso de circulación'];end if;
 end if;
 if owner_id is null or (not officer and owner_id<>u) then raise exception 'Solicitud no disponible' using errcode='42501';end if;
 if p_action is null or p_action not in ('list','request','upload','view','accept','observe') or
 (not officer and p_action not in ('list','upload')) or (officer and p_action='upload') then raise exception 'Acción no autorizada' using errcode='42501';end if;
 if p_action<>'list' then
  if stage not in ('pending','review') then raise exception 'Solicitud cerrada';end if;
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
   insert into private.pe_notifications_qa(user_id,message) values(owner_id,msg||' · '||p_subject||'. Consulta Documentos en tus avisos.');
  end if;
 end if;
 return jsonb_build_object('open',stage in ('pending','review'),'options',allowed,'items',
  (select coalesce(jsonb_agg(jsonb_build_object('subject',subject,'state',state,'revision',revision,'note',note) order by subject),'[]'::jsonb)
   from private.pe_evidence_qa where kind=p_kind and target=target_id and subject=any(allowed)));
end $$;
revoke all on function private.pe_evidence_qa(text,uuid,text,text,integer,text,text) from public,anon,authenticated;
grant execute on function private.pe_evidence_qa(text,uuid,text,text,integer,text,text) to authenticated;
create function public.pe_evidence_qa(p_kind text,p_target uuid default null,p_action text default 'list',p_subject text default null,p_revision integer default null,p_note text default null,p_image text default null)
returns jsonb language sql security invoker set search_path='' as $$ select private.pe_evidence_qa(p_kind,p_target,p_action,p_subject,p_revision,p_note,p_image) $$;
revoke all on function public.pe_evidence_qa(text,uuid,text,text,integer,text,text) from public,anon,authenticated;
grant execute on function public.pe_evidence_qa(text,uuid,text,text,integer,text,text) to authenticated;

create function private.pe_evidence_guard_qa() returns trigger language plpgsql security definer set search_path='' as $$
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
  if new.status in ('active','approved') and exists(select 1 from private.pe_evidence_qa where kind=k and target=t and state<>'accepted') then
   raise exception 'Hay documentos pendientes de revisión o corrección';
  end if;
  if new.status in ('rejected','suspended') then delete from private.pe_evidence_qa where kind=k and target=t;end if;
 end if;
 return new;
end $$;
revoke all on function private.pe_evidence_guard_qa() from public,anon,authenticated;
create trigger pe_evidence_business_qa before update of status on public.pe_businesses for each row execute function private.pe_evidence_guard_qa('merchant');
create trigger pe_evidence_rider_qa before update of status,vehicle,vehicle_plate on private.pe_riders_qa for each row execute function private.pe_evidence_guard_qa('rider');

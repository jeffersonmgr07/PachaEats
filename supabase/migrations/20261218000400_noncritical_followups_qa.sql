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

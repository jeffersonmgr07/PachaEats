create table if not exists private.pe_complaints_qa (
 id uuid primary key, folio bigint generated always as identity unique, created_at timestamptz not null default now(),
 form jsonb not null, response text, response_evidence text, responded_at timestamptz, responded_by uuid
);
alter table private.pe_complaints_qa enable row level security;
revoke all on private.pe_complaints_qa from public,anon,authenticated;
create or replace function public.pe_complaint_submit_qa(p_id uuid,p_form jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare rec private.pe_complaints_qa%rowtype; k text; v text; clean jsonb:='{}'::jsonb;
begin
if p_id is null or p_form is null or jsonb_typeof(p_form) <> 'object' or octet_length(p_form::text)>18000 then raise exception 'Formulario inválido';end if;
foreach k in array array['name','document_type','document_number','address','phone','email','representative','item_type','amount','description','kind','detail','request','order_ref','restaurant','reply_channel'] loop
 v:=btrim(coalesce(p_form->>k,'')); if char_length(v)>(case when k in ('detail','request','description') then 3000 else 300 end) then raise exception 'Campo demasiado largo';end if;
 clean:=clean||jsonb_build_object(k,v);
end loop;
foreach k in array array['name','document_type','document_number','address','phone','email','item_type','description','kind','detail','request','reply_channel'] loop
 if length(clean->>k)=0 then raise exception 'Completa los datos obligatorios';end if;
end loop;
if clean->>'kind' not in ('reclamo','queja') or clean->>'item_type' not in ('producto','servicio') or clean->>'document_type' not in ('DNI','CE','Pasaporte','Otro') or clean->>'reply_channel' not in ('correo','domicilio') then raise exception 'Selecciona opciones válidas';end if;
if clean->>'email' !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or clean->>'phone' !~ '^[+0-9 ()-]{6,25}$' then raise exception 'Verifica teléfono y correo';end if;
if clean->>'document_type'='DNI' and clean->>'document_number' !~ '^[0-9]{8}$' then raise exception 'DNI inválido';end if;
if clean->>'amount'<>'' and clean->>'amount' !~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' then raise exception 'Monto inválido';end if;
perform pg_advisory_xact_lock(67413219);
select * into rec from private.pe_complaints_qa where id=p_id;
if found then if rec.form<>clean then raise exception 'Identificador utilizado';end if;return jsonb_build_object('folio','QA-'||lpad(rec.folio::text,8,'0'),'created_at',rec.created_at);end if;
if (select count(*) from private.pe_complaints_qa where created_at>now()-interval '1 hour')>=100 or (select count(*) from private.pe_complaints_qa where lower(form->>'email')=lower(clean->>'email') and created_at>now()-interval '1 hour')>=5 then raise exception 'Límite temporal de envíos. Intenta más tarde';end if;
insert into private.pe_complaints_qa(id,form) values(p_id,clean) returning * into rec;
return jsonb_build_object('folio','QA-'||lpad(rec.folio::text,8,'0'),'created_at',rec.created_at);
end; $$;
revoke all on function public.pe_complaint_submit_qa(uuid,jsonb) from public;
grant execute on function public.pe_complaint_submit_qa(uuid,jsonb) to anon,authenticated;
create or replace function public.pe_complaints_admin_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso no autorizado' using errcode='42501';end if;
return (select coalesce(jsonb_agg(to_jsonb(x) order by folio desc),'[]'::jsonb) from (select id,folio,created_at,form,response,response_evidence,responded_at from private.pe_complaints_qa order by folio desc limit 200)x);
end; $$;
revoke all on function public.pe_complaints_admin_qa() from public,anon;
grant execute on function public.pe_complaints_admin_qa() to authenticated;
create or replace function public.pe_complaint_record_response_qa(p_id uuid,p_response text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
begin
if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso no autorizado' using errcode='42501';end if;
if coalesce(length(btrim(p_response)),0) not between 5 and 5000 or coalesce(length(btrim(p_evidence)),0) not between 5 and 500 then raise exception 'Completa respuesta y evidencia de envío externo';end if;
update private.pe_complaints_qa set response=btrim(p_response),response_evidence=btrim(p_evidence),responded_at=now(),responded_by=auth.uid() where id=p_id and responded_at is null;
if not found then raise exception 'Registro no disponible o ya respondido';end if;
end; $$;
revoke all on function public.pe_complaint_record_response_qa(uuid,text,text) from public,anon;
grant execute on function public.pe_complaint_record_response_qa(uuid,text,text) to authenticated;
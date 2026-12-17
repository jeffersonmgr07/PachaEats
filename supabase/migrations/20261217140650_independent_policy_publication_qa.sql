-- Versioning by normalized title + audience: independent documents no longer archive one another.
-- Preserve ACLs, existing roles and audit requirements on existing functions.
create unique index pe_policy_one_published_document_qa on private.pe_policies_qa (audience, lower(btrim(title))) where status='published';
drop index private.pe_policy_one_published_audience_qa;
create or replace function private.pe_policy_publish_qa(p_id uuid,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare d private.pe_policies_qa%rowtype;
begin
perform private.pe_require_admin_qa();
if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Motivo obligatorio';end if;
perform pg_advisory_xact_lock(7202606);
select * into d from private.pe_policies_qa where id=p_id and status='draft';if not found then raise exception 'Solo se publican borradores';end if;
update private.pe_policies_qa set status='archived' where status='published' and audience=d.audience and lower(btrim(title))=lower(btrim(d.title));
update private.pe_policies_qa set status='published',published_at=now(),approved_by=auth.uid() where id=p_id;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'policy_publish',p_id,btrim(p_reason));return jsonb_build_object('ok',true);
end $$;

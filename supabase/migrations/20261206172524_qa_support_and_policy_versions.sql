
create table private.pe_support_qa(
 id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.pe_profiles(id),order_id uuid references private.pe_orders_qa(id),subject text not null check(char_length(subject) between 5 and 100),status text not null default 'open' check(status in ('open','answered','closed')),created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table private.pe_support_messages_qa(
 id uuid primary key default gen_random_uuid(),ticket_id uuid not null references private.pe_support_qa(id),sender text not null check(sender in ('customer','admin')),body text not null check(char_length(body) between 5 and 2000),created_at timestamptz not null default now());
create index pe_support_customer_qa_idx on private.pe_support_qa(customer_id,updated_at desc);
create index pe_support_messages_qa_idx on private.pe_support_messages_qa(ticket_id,created_at);
alter table private.pe_support_qa enable row level security;
alter table private.pe_support_messages_qa enable row level security;
revoke all on private.pe_support_qa,private.pe_support_messages_qa from public,anon,authenticated;
create function private.pe_support_list_qa(p_ticket uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); role_name text:=public.pe_my_role();
begin
if u is null or coalesce(role_name,'') not in ('customer','superadmin') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
if p_ticket is null then return (select coalesce(jsonb_agg(to_jsonb(x) order by updated_at desc),'[]'::jsonb) from (select t.id,t.subject,t.status,t.order_id,t.created_at,t.updated_at,case when role_name='superadmin' then p.display_name else null end as customer_name from private.pe_support_qa t join public.pe_profiles p on p.id=t.customer_id where role_name='superadmin' or t.customer_id=u order by t.updated_at desc limit 100)x);end if;
if not exists(select 1 from private.pe_support_qa t where t.id=p_ticket and (role_name='superadmin' or t.customer_id=u)) then raise exception 'Solicitud no disponible' using errcode='42501';end if;
return jsonb_build_object('ticket',(select to_jsonb(t)-'customer_id' from private.pe_support_qa t where id=p_ticket),'messages',(select coalesce(jsonb_agg(to_jsonb(m)-'ticket_id' order by created_at,id),'[]'::jsonb) from private.pe_support_messages_qa m where ticket_id=p_ticket));end $$;
create function private.pe_support_create_qa(p_subject text,p_body text,p_order uuid default null) returns uuid language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); t uuid;
begin
if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
if coalesce(char_length(btrim(p_subject)),0) not between 5 and 100 or coalesce(char_length(btrim(p_body)),0) not between 5 and 2000 then raise exception 'Completa asunto y mensaje';end if;
if p_order is not null and not exists(select 1 from private.pe_orders_qa where id=p_order and customer_id=u) then raise exception 'Pedido no autorizado' using errcode='42501';end if;
perform pg_advisory_xact_lock(hashtextextended(u::text,42));
if (select count(*) from private.pe_support_qa where customer_id=u and created_at>now()-interval '1 hour')>=5 then raise exception 'Límite temporal de solicitudes';end if;
insert into private.pe_support_qa(customer_id,order_id,subject) values(u,p_order,btrim(p_subject)) returning id into t;
insert into private.pe_support_messages_qa(ticket_id,sender,body) values(t,'customer',btrim(p_body));return t;end $$;
create function private.pe_support_reply_qa(p_ticket uuid,p_body text,p_close boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); role_name text:=public.pe_my_role(); t private.pe_support_qa%rowtype;
begin
if u is null or coalesce(role_name,'') not in ('customer','superadmin') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
select * into t from private.pe_support_qa where id=p_ticket and (role_name='superadmin' or customer_id=u) for update;
if not found then raise exception 'Solicitud no disponible' using errcode='42501';end if;
if t.status='closed' then raise exception 'Solicitud cerrada';end if;
if p_close and role_name<>'superadmin' then raise exception 'Solo administración cierra solicitudes' using errcode='42501';end if;
if coalesce(char_length(btrim(p_body)),0) not between 5 and 2000 then raise exception 'Mensaje de 5 a 2000 caracteres';end if;
if (select count(*) from private.pe_support_messages_qa where ticket_id=p_ticket)>=100 then raise exception 'Límite de mensajes de esta solicitud';end if;
insert into private.pe_support_messages_qa(ticket_id,sender,body) values(p_ticket,case when role_name='superadmin' then 'admin' else 'customer' end,btrim(p_body));
update private.pe_support_qa set status=case when p_close then 'closed' when role_name='superadmin' then 'answered' else 'open' end,updated_at=now() where id=p_ticket;
if role_name='superadmin' then insert into private.pe_notifications_qa(user_id,message) values(t.customer_id,'Soporte: respuesta a tu solicitud «'||t.subject||'».');insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(u,'support_reply',p_ticket,case when p_close then 'Respuesta y cierre' else 'Respuesta de soporte' end);end if;
return jsonb_build_object('ok',true);end $$;
create table private.pe_policies_qa(id uuid primary key default gen_random_uuid(),version integer generated always as identity unique,title text not null check(char_length(title) between 5 and 100),body text not null check(char_length(body) between 20 and 12000),status text not null default 'draft' check(status in ('draft','published','archived')),created_at timestamptz not null default now(),published_at timestamptz,approved_by uuid references public.pe_profiles(id));
create unique index pe_policy_one_published_qa on private.pe_policies_qa((status)) where status='published';
alter table private.pe_policies_qa enable row level security;
revoke all on private.pe_policies_qa from public,anon,authenticated;
create function private.pe_policy_list_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin if auth.uid() is null then raise exception 'Acceso requerido' using errcode='42501';end if;return (select coalesce(jsonb_agg(to_jsonb(x)-'approved_by' order by version desc),'[]'::jsonb) from private.pe_policies_qa x where status='published' or public.pe_my_role()='superadmin');end $$;
create function private.pe_policy_draft_qa(p_title text,p_body text) returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid;begin perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_title)),0) not between 5 and 100 or coalesce(char_length(btrim(p_body)),0) not between 20 and 12000 then raise exception 'Revisa título y contenido';end if;insert into private.pe_policies_qa(title,body) values(btrim(p_title),btrim(p_body)) returning id into v;return v;end $$;
create function private.pe_policy_publish_qa(p_id uuid,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
begin perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Motivo obligatorio';end if;
perform pg_advisory_xact_lock(7202606);if not exists(select 1 from private.pe_policies_qa where id=p_id and status='draft') then raise exception 'Solo se publican borradores';end if;
update private.pe_policies_qa set status='archived' where status='published';
update private.pe_policies_qa set status='published',published_at=now(),approved_by=auth.uid() where id=p_id;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'policy_publish',p_id,btrim(p_reason));return jsonb_build_object('ok',true);end $$;
revoke all on function private.pe_support_list_qa(uuid) from public,anon,authenticated;grant execute on function private.pe_support_list_qa(uuid) to authenticated;create function public.pe_support_list_qa(p_ticket uuid default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_support_list_qa(p_ticket) $$;revoke all on function public.pe_support_list_qa(uuid) from public,anon,authenticated;grant execute on function public.pe_support_list_qa(uuid) to authenticated;
revoke all on function private.pe_support_create_qa(text,text,uuid) from public,anon,authenticated;grant execute on function private.pe_support_create_qa(text,text,uuid) to authenticated;create function public.pe_support_create_qa(p_subject text,p_body text,p_order uuid default null) returns uuid language sql security invoker set search_path='' as $$ select private.pe_support_create_qa(p_subject,p_body,p_order) $$;revoke all on function public.pe_support_create_qa(text,text,uuid) from public,anon,authenticated;grant execute on function public.pe_support_create_qa(text,text,uuid) to authenticated;
revoke all on function private.pe_support_reply_qa(uuid,text,boolean) from public,anon,authenticated;grant execute on function private.pe_support_reply_qa(uuid,text,boolean) to authenticated;create function public.pe_support_reply_qa(p_ticket uuid,p_body text,p_close boolean default false) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_support_reply_qa(p_ticket,p_body,p_close) $$;revoke all on function public.pe_support_reply_qa(uuid,text,boolean) from public,anon,authenticated;grant execute on function public.pe_support_reply_qa(uuid,text,boolean) to authenticated;
revoke all on function private.pe_policy_list_qa() from public,anon,authenticated;grant execute on function private.pe_policy_list_qa() to authenticated;create function public.pe_policy_list_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_policy_list_qa() $$;revoke all on function public.pe_policy_list_qa() from public,anon,authenticated;grant execute on function public.pe_policy_list_qa() to authenticated;
revoke all on function private.pe_policy_draft_qa(text,text) from public,anon,authenticated;grant execute on function private.pe_policy_draft_qa(text,text) to authenticated;create function public.pe_policy_draft_qa(p_title text,p_body text) returns uuid language sql security invoker set search_path='' as $$ select private.pe_policy_draft_qa(p_title,p_body) $$;revoke all on function public.pe_policy_draft_qa(text,text) from public,anon,authenticated;grant execute on function public.pe_policy_draft_qa(text,text) to authenticated;
revoke all on function private.pe_policy_publish_qa(uuid,text) from public,anon,authenticated;grant execute on function private.pe_policy_publish_qa(uuid,text) to authenticated;create function public.pe_policy_publish_qa(p_id uuid,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_policy_publish_qa(p_id,p_reason) $$;revoke all on function public.pe_policy_publish_qa(uuid,text) from public,anon,authenticated;grant execute on function public.pe_policy_publish_qa(uuid,text) to authenticated;

create or replace function private.pe_next_open_qa(w jsonb,t timestamptz) returns timestamptz language sql stable set search_path='' as $$
select min((d.day + case when s.slot='24h' then time '00:00' else left(s.slot,5)::time end) at time zone 'America/Lima') from (select ((t at time zone 'America/Lima')::date+i) as day from generate_series(0,7) i)d cross join lateral jsonb_array_elements_text(coalesce(w->(extract(isodow from d.day)::int-1),'[]'::jsonb)) s(slot) where (d.day+case when s.slot='24h' then time '00:00' else left(s.slot,5)::time end)>(t at time zone 'America/Lima') $$;
CREATE OR REPLACE FUNCTION public.pe_save_product_with_extras(p_business uuid, p_id uuid, p_product jsonb, p_attach uuid[], p_new jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare pid uuid; eid uuid; item jsonb; title text; n integer; targets uuid[]; scope_name text;
begin
 if p_business not in(select private.pe_managed_business_ids()) then raise exception 'Restaurante no autorizado' using errcode='42501';end if;
 if coalesce(cardinality(p_attach),0)>200 or jsonb_typeof(p_new) is distinct from 'array' or jsonb_array_length(p_new)>20 then raise exception 'Demasiados complementos';end if;
 if p_id is null then
 insert into public.pe_products(business_id,name,description,price_cents,category_id,image_url,available)
 values(p_business,btrim(p_product->>'name'),coalesce(p_product->>'description',''),(p_product->>'price_cents')::int,(p_product->>'category_id')::uuid,p_product->>'image_url',(p_product->>'available')::boolean) returning id into pid;
 else
 update public.pe_products set name=btrim(p_product->>'name'),description=coalesce(p_product->>'description',''),price_cents=(p_product->>'price_cents')::int,category_id=(p_product->>'category_id')::uuid,image_url=p_product->>'image_url',available=(p_product->>'available')::boolean where id=p_id and business_id=p_business returning id into pid;
 if pid is null then raise exception 'Producto no autorizado' using errcode='42501';end if;
 end if;
 foreach eid in array coalesce(p_attach,'{}'::uuid[]) loop
 update public.pe_shared_extras set product_ids=case when pid=any(product_ids) then product_ids else array_append(product_ids,pid) end
 where id=eid and business_id=p_business and scope='selected';
 get diagnostics n=row_count;if n<>1 then raise exception 'Complemento no autorizado' using errcode='42501';end if;
 end loop;
 for item in select value from jsonb_array_elements(p_new) loop
 title=btrim(item->>'label');
 if exists(select 1 from public.pe_shared_extras where business_id=p_business and lower(label)=lower(title)) then raise exception 'El complemento ya existe: selecciónalo en la lista';end if;
 scope_name=coalesce(item->>'scope','selected');if scope_name not in ('all','selected') then raise exception 'Alcance inválido';end if;
 if scope_name='all' then targets='{}';else
 select array_agg(distinct x) into targets from unnest(array[pid]||array(select value::uuid from jsonb_array_elements_text(coalesce(item->'product_ids','[]')))) x;
 if exists(select 1 from unnest(targets) x where not exists(select 1 from public.pe_products p where p.id=x and p.business_id=p_business)) then raise exception 'Producto ajeno al restaurante' using errcode='42501';end if;end if;
 insert into public.pe_shared_extras(business_id,label,price_cents,available,scope,product_ids) values(p_business,title,(item->>'price_cents')::int,true,scope_name,targets);
 end loop;
 if p_product ? 'option_groups' then update public.pe_products set option_groups=p_product->'option_groups' where id=pid and business_id=p_business;end if;
 return pid;
end $function$;
CREATE OR REPLACE FUNCTION private.pe_admin_entity_qa(p_kind text, p_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare info jsonb;stats jsonb;fin jsonb;rating jsonb;recent jsonb;begin perform private.pe_require_admin_qa();
if p_kind not in ('merchant','rider','customer') then raise exception 'Tipo inválido';end if;
if p_id is null then
if p_kind='merchant' then return (select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'status',status) order by name),'[]') from public.pe_businesses);
elsif p_kind='rider' then return (select coalesce(jsonb_agg(jsonb_build_object('id',user_id,'name',display_name,'status',status) order by display_name),'[]') from private.pe_riders_qa);
else return (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.display_name,''),'Cliente'),'status','customer','spent_cents',coalesce((select sum(o.subtotal_cents+o.delivery_cents) from private.pe_orders_qa o where o.customer_id=p.id and o.status='delivered'),0),'district',(select a.district from public.pe_addresses a where a.user_id=p.id order by a.created_at desc limit 1)) order by coalesce((select sum(o.subtotal_cents+o.delivery_cents) from private.pe_orders_qa o where o.customer_id=p.id and o.status='delivered'),0) desc,p.display_name),'[]') from public.pe_profiles p join private.pe_user_roles r on r.user_id=p.id where r.role='customer');end if;end if;
if p_kind='merchant' then select jsonb_build_object('name',name,'status',status,'district',district,'delivery_mode',delivery_mode,'address',public_address,'hours',service_week) into info from public.pe_businesses where id=p_id;
select jsonb_build_object('average',round(avg(stars),2),'count',count(*)) into rating from private.pe_restaurant_ratings_qa where business_id=p_id;
elsif p_kind='rider' then select jsonb_build_object('name',display_name,'status',status,'vehicle',vehicle,'plate',vehicle_plate,'active_seconds',active_seconds,'checklist',review_checks) into info from private.pe_riders_qa where user_id=p_id;
select jsonb_build_object('average',round(avg(stars),2),'count',count(*)) into rating from private.pe_rider_ratings_qa where rider_id=p_id;
else select jsonb_build_object('name',coalesce(nullif(p.display_name,''),'Cliente'),'status','customer') into info from public.pe_profiles p join private.pe_user_roles r on r.user_id=p.id where p.id=p_id and r.role='customer';end if;
if info is null then raise exception 'Ficha no disponible';end if;
select jsonb_build_object('orders',count(*),'delivered',count(*) filter(where status='delivered'),'cancelled',count(*) filter(where status in ('cancelled','rejected')),'sales_cents',coalesce(sum(subtotal_cents) filter(where status='delivered'),0),'interventions',(select count(*) from private.pe_admin_audit_qa a join private.pe_orders_qa o on a.target_id=o.id where (p_kind='merchant' and o.business_id=p_id) or (p_kind='rider' and o.rider_id=p_id) or (p_kind='customer' and o.customer_id=p_id))) into stats from private.pe_orders_qa where (p_kind='merchant' and business_id=p_id) or (p_kind='rider' and rider_id=p_id) or (p_kind='customer' and customer_id=p_id);
select jsonb_build_object('gross',coalesce(sum(gross_cents),0),'net',coalesce(sum(net_cents),0),'paid',coalesce(sum(net_cents) filter(where paid_simulated_at is not null),0),'pending',coalesce(sum(net_cents) filter(where paid_simulated_at is null),0)) into fin from private.pe_finance_qa where kind=p_kind and recipient=p_id;
select coalesce(jsonb_agg(to_jsonb(x) order by created_at desc),'[]') into recent from (select id,business_name,status,subtotal_cents,delivery_cents,created_at from private.pe_orders_qa where (p_kind='merchant' and business_id=p_id) or (p_kind='rider' and rider_id=p_id) or (p_kind='customer' and customer_id=p_id) order by created_at desc limit 30)x;
return jsonb_build_object('info',info,'stats',stats,'finance',fin,'rating',rating,'recent',recent);end $function$;
CREATE OR REPLACE FUNCTION private.pe_settlement_list_qa(p_kind text DEFAULT NULL::text, p_recipient uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare role_name text:=public.pe_my_role();u uuid:=auth.uid();
begin if u is null or not coalesce((role_name='superadmin' or (role_name='rider' and p_kind='rider' and p_recipient=u) or (role_name='merchant' and p_kind='merchant' and exists(select 1 from private.pe_owned_business_ids() x where x=p_recipient))),false) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
return (select coalesce(jsonb_agg(to_jsonb(x)-'created_by'-'paid_by' order by week_start desc,created_at desc),'[]') from (select s.*,case when s.kind='merchant' then (select name from public.pe_businesses where id=s.recipient) else (select display_name from private.pe_riders_qa where user_id=s.recipient) end as name from private.pe_settlements_qa s where (p_kind is null or kind=p_kind) and (p_recipient is null or recipient=p_recipient) order by week_start desc,created_at desc limit 200)x);end $function$;
alter table private.pe_riders_qa drop constraint pe_riders_qa_status_check,add constraint pe_riders_qa_status_check check(status in ('pending','approved','rejected','suspended'));
create function private.pe_admin_rider_status_qa(p_user uuid,p_suspend boolean,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.pe_riders_qa%rowtype;begin perform private.pe_require_admin_qa();if p_suspend is null or coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Motivo obligatorio';end if;
select * into r from private.pe_riders_qa where user_id=p_user for update;if not found or r.status<>(case when p_suspend then 'approved' else 'suspended' end) then raise exception 'Estado no permitido';end if;
if p_suspend and exists(select 1 from private.pe_orders_qa where rider_id=p_user and status not in ('delivered','rejected','cancelled')) then raise exception 'Resuelve el servicio activo antes de suspender';end if;
update private.pe_riders_qa set status=case when p_suspend then 'suspended' else 'approved' end,online=false,latitude=null,longitude=null where user_id=p_user;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),case when p_suspend then 'rider_suspended' else 'rider_reactivated' end,p_user,btrim(p_reason));return jsonb_build_object('ok',true);end $$;
alter table private.pe_policies_qa add column audience text not null default 'general' check(audience in ('general','customer','merchant','rider'));
drop index private.pe_policy_one_published_qa;
create unique index pe_policy_one_published_audience_qa on private.pe_policies_qa(audience) where status='published';
CREATE OR REPLACE FUNCTION private.pe_policy_publish_qa(p_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin perform private.pe_require_admin_qa();if coalesce(char_length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Motivo obligatorio';end if;
perform pg_advisory_xact_lock(7202606);if not exists(select 1 from private.pe_policies_qa where id=p_id and status='draft') then raise exception 'Solo se publican borradores';end if;
update private.pe_policies_qa set status='archived' where status='published' and audience=(select audience from private.pe_policies_qa where id=p_id);
update private.pe_policies_qa set status='published',published_at=now(),approved_by=auth.uid() where id=p_id;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'policy_publish',p_id,btrim(p_reason));return jsonb_build_object('ok',true);end $function$;
create function private.pe_policy_draft_audience_qa(p_title text,p_body text,p_audience text) returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid;begin perform private.pe_require_admin_qa();if p_audience is null or p_audience not in ('general','customer','merchant','rider') or coalesce(length(btrim(p_title)),0) not between 5 and 100 or coalesce(length(btrim(p_body)),0) not between 20 and 12000 then raise exception 'Revisa categoría, título y contenido';end if;insert into private.pe_policies_qa(title,body,audience) values(btrim(p_title),btrim(p_body),p_audience) returning id into v;return v;end $$;
create function private.pe_public_policies_qa() returns jsonb language sql stable security definer set search_path='' as $$select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'body',body,'audience',audience,'version',version,'published_at',published_at) order by audience),'[]') from private.pe_policies_qa where status='published'$$;
create function private.pe_admin_support_create_qa(p_customer uuid,p_subject text,p_body text) returns uuid language plpgsql security definer set search_path='' as $$
declare t uuid;begin perform private.pe_require_admin_qa();if not exists(select 1 from private.pe_user_roles where user_id=p_customer and role='customer') then raise exception 'Cliente no disponible';end if;
if coalesce(length(btrim(p_subject)),0) not between 5 and 100 or coalesce(length(btrim(p_body)),0) not between 5 and 2000 then raise exception 'Completa asunto y mensaje';end if;
insert into private.pe_support_qa(customer_id,subject,status) values(p_customer,btrim(p_subject),'answered') returning id into t;
insert into private.pe_support_messages_qa(ticket_id,sender,body) values(t,'admin',btrim(p_body));
insert into private.pe_notifications_qa(user_id,message) values(p_customer,'Soporte: nueva solicitud «'||btrim(p_subject)||'».');
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'support_created',t,'Solicitud iniciada por administración');return t;end $$;
revoke all on function private.pe_admin_rider_status_qa(uuid,boolean,text) from public,anon,authenticated;grant execute on function private.pe_admin_rider_status_qa(uuid,boolean,text) to authenticated;create function public.pe_admin_rider_status_qa(p_user uuid,p_suspend boolean,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_rider_status_qa(p_user,p_suspend,p_reason) $$;revoke all on function public.pe_admin_rider_status_qa(uuid,boolean,text) from public,anon,authenticated;grant execute on function public.pe_admin_rider_status_qa(uuid,boolean,text) to authenticated;
revoke all on function private.pe_policy_draft_audience_qa(text,text,text) from public,anon,authenticated;grant execute on function private.pe_policy_draft_audience_qa(text,text,text) to authenticated;create function public.pe_policy_draft_audience_qa(p_title text,p_body text,p_audience text) returns uuid language sql security invoker set search_path='' as $$ select private.pe_policy_draft_audience_qa(p_title,p_body,p_audience) $$;revoke all on function public.pe_policy_draft_audience_qa(text,text,text) from public,anon,authenticated;grant execute on function public.pe_policy_draft_audience_qa(text,text,text) to authenticated;
revoke all on function private.pe_admin_support_create_qa(uuid,text,text) from public,anon,authenticated;grant execute on function private.pe_admin_support_create_qa(uuid,text,text) to authenticated;create function public.pe_admin_support_create_qa(p_customer uuid,p_subject text,p_body text) returns uuid language sql security invoker set search_path='' as $$ select private.pe_admin_support_create_qa(p_customer,p_subject,p_body) $$;revoke all on function public.pe_admin_support_create_qa(uuid,text,text) from public,anon,authenticated;grant execute on function public.pe_admin_support_create_qa(uuid,text,text) to authenticated;
revoke all on function private.pe_public_policies_qa() from public,anon,authenticated;grant execute on function private.pe_public_policies_qa() to authenticated,anon;create function public.pe_public_policies_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_public_policies_qa() $$;revoke all on function public.pe_public_policies_qa() from public,anon,authenticated;grant execute on function public.pe_public_policies_qa() to authenticated,anon;

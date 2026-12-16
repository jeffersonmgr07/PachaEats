-- Administrative drilldowns. Existing orders, monetary amounts and approvals are preserved.
alter table private.pe_merchant_applications_qa
 add column review_status text not null default 'pending' check (review_status in ('pending','review','approved','rejected')),
 add column review_started_at timestamptz,
 add column reviewed_at timestamptz;
update private.pe_merchant_applications_qa a set review_status=case
 when b.status='active' or exists(select 1 from private.pe_admin_audit_qa x where x.target_id=b.id and x.action='business_status' and x.details->>'after'='active') then 'approved'
 when b.status='suspended' and exists(select 1 from private.pe_admin_audit_qa x where x.target_id=b.id and x.action='business_status' and x.details->>'before'='pending' and x.details->>'after'='suspended') then 'rejected'
 else 'pending' end from public.pe_businesses b where b.id=a.business_id;
create function private.pe_sync_merchant_review_qa() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='active' then
   update private.pe_merchant_applications_qa set review_status='approved',reviewed_at=now() where business_id=new.id and review_status<>'approved';
 elsif old.status='pending' and new.status='suspended' then
   update private.pe_merchant_applications_qa set review_status='rejected',reviewed_at=now() where business_id=new.id and review_status in ('pending','review');
 end if;
 return new;
end $$;
revoke all on function private.pe_sync_merchant_review_qa() from public,anon,authenticated;
create trigger pe_sync_merchant_review_qa after update of status on public.pe_businesses for each row when (old.status is distinct from new.status) execute function private.pe_sync_merchant_review_qa();
create function private.pe_admin_merchant_review_qa(p_id uuid,p_action text,p_reason text) returns boolean language plpgsql security definer set search_path='' as $$
declare a private.pe_merchant_applications_qa%rowtype;
begin
 perform private.pe_require_admin_qa();
 if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
 if coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Indica un motivo de 5 a 300 caracteres';end if;
 -- Match the status-update trigger's lock order: business first, application second.
 perform 1 from public.pe_businesses where id=p_id for update;
 select * into a from private.pe_merchant_applications_qa where business_id=p_id for update;
 if not found or a.review_status not in ('pending','review') then raise exception 'Esta solicitud ya fue resuelta';end if;
 if p_action='review' then
  update private.pe_merchant_applications_qa set review_status='review',review_started_at=coalesce(review_started_at,now()) where business_id=p_id;
  insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'merchant_review',p_id,btrim(p_reason));
 elsif p_action in ('approve','reject') then
  perform private.pe_admin_business_qa(p_id,case when p_action='approve' then 'active' else 'suspended' end,p_reason);
 else raise exception 'Acción no permitida';end if;
 return true;
end $$;
revoke all on function private.pe_admin_merchant_review_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_admin_merchant_review_qa(uuid,text,text) to authenticated;
create function public.pe_admin_merchant_review_qa(p_id uuid,p_action text,p_reason text) returns boolean language sql security invoker set search_path='' as $$ select private.pe_admin_merchant_review_qa(p_id,p_action,p_reason) $$;
revoke all on function public.pe_admin_merchant_review_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_admin_merchant_review_qa(uuid,text,text) to authenticated;

create function private.pe_admin_insights_qa(p_section text,p_id uuid default null,p_filter text default 'all',p_kind text default 'all',p_offset integer default 0,p_limit integer default 50) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; total bigint; waiting bigint; lim integer:=least(greatest(coalesce(p_limit,50),1),100); off integer:=greatest(coalesce(p_offset,0),0);
begin
 perform private.pe_require_admin_qa();
 if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
 if p_section='orders' then
  if p_filter not in ('all','active','delivered','rejected','cancelled','closed','platform') or p_kind not in ('all','merchant','rider','customer') then raise exception 'Filtro inválido';end if;
  with matched as (
   select o.*,r.display_name as rider_name,p.display_name as customer_name,f.gross_cents as ledger_gross
   from private.pe_orders_qa o left join private.pe_riders_qa r on r.user_id=o.rider_id left join public.pe_profiles p on p.id=o.customer_id
   left join private.pe_finance_qa f on f.order_id=o.id and f.kind=p_kind and f.recipient=p_id
   where (p_id is null or (p_kind='merchant' and o.business_id=p_id) or (p_kind='rider' and o.rider_id=p_id) or (p_kind='customer' and o.customer_id=p_id))
    and (p_filter='all' or p_filter='active' and o.status not in ('delivered','rejected','cancelled') or p_filter='closed' and o.status in ('rejected','cancelled') or p_filter='platform' and o.status='delivered' and o.fulfillment='platform' or o.status=p_filter)
  ), page as (select * from matched order by created_at desc,id desc limit lim offset off)
  select (select count(*) from matched),coalesce(jsonb_agg(jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'subtotal_cents',subtotal_cents,'delivery_cents',delivery_cents,'fulfillment',fulfillment,'rider_assigned',rider_id is not null,'rider_name',rider_name,'customer_name',coalesce(nullif(customer_name,''),'Cliente'),'pin_locked',pin_attempts>=5,'district',address_snapshot->>'district','created_at',created_at,'items',items,'ledger_gross',ledger_gross) order by created_at desc,id desc),'[]'::jsonb) into total,result from page;
 elsif p_section='ratings' then
  if p_id is null or p_kind not in ('merchant','rider') then raise exception 'Ficha inválida';end if;
  with matched as (
   select x.order_id,x.stars,x.created_at from private.pe_restaurant_ratings_qa x where p_kind='merchant' and x.business_id=p_id
   union all select x.order_id,x.stars,x.created_at from private.pe_rider_ratings_qa x where p_kind='rider' and x.rider_id=p_id
  ), page as (select * from matched order by created_at desc,order_id desc limit lim offset off)
  select (select count(*) from matched),coalesce(jsonb_agg(jsonb_build_object('order_id',x.order_id,'code','PE-'||upper(left(x.order_id::text,8)),'stars',x.stars,'created_at',x.created_at,'customer_name',coalesce(nullif(p.display_name,''),'Cliente')) order by x.created_at desc,x.order_id desc),'[]'::jsonb) into total,result from page x join private.pe_orders_qa o on o.id=x.order_id left join public.pe_profiles p on p.id=o.customer_id;
 elsif p_section='applications' then
  if p_kind not in ('all','merchant','rider') or p_filter not in ('all','open','pending','review','approved','rejected','suspended') then raise exception 'Filtro inválido';end if;
  with applications as (
   select r.user_id id,'rider' kind,r.display_name name,case when r.status='pending' and r.review_started_at is not null then 'review' else r.status end status,r.status original_status,r.created_at,r.vehicle,r.vehicle_plate plate,r.review_started_at,r.observation,null::text ruc,null::text contact
   from private.pe_riders_qa r where p_kind in ('all','rider')
   union all
   select b.id,'merchant',b.name,a.review_status,b.status,a.submitted_at,null,null,a.review_started_at,null,a.ruc,a.contact_name from private.pe_merchant_applications_qa a join public.pe_businesses b on b.id=a.business_id where p_kind in ('all','merchant')
  ), matched as (select * from applications where p_filter='all' or p_filter='open' and status in ('pending','review') or status=p_filter), page as (select * from matched order by (status in ('pending','review')) desc,created_at desc,id desc limit lim offset off)
  select (select count(*) from matched),(select count(*) from applications where status in ('pending','review')),coalesce(jsonb_agg(to_jsonb(x) order by (x.status in ('pending','review')) desc,x.created_at desc,x.id desc),'[]'::jsonb) into total,waiting,result from page x;
 elsif p_section='business' then
  select jsonb_build_object('logo_url',b.logo_url) into result from public.pe_businesses b where b.id=p_id;
  return coalesce(result,'{}'::jsonb);
 elsif p_section='audit' then
  with matched as (select a.action,a.reason,a.created_at from private.pe_admin_audit_qa a join private.pe_orders_qa o on o.id=a.target_id where o.business_id=p_id), page as(select * from matched order by created_at desc limit lim offset off)
  select (select count(*) from matched),coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) into total,result from page x;
 else raise exception 'Sección inválida';end if;
 return jsonb_build_object('rows',coalesce(result,'[]'::jsonb),'total',coalesce(total,0),'pending',coalesce(waiting,0));
end $$;
revoke all on function private.pe_admin_insights_qa(text,uuid,text,text,integer,integer) from public,anon,authenticated;
grant execute on function private.pe_admin_insights_qa(text,uuid,text,text,integer,integer) to authenticated;
create function public.pe_admin_insights_qa(p_section text,p_id uuid default null,p_filter text default 'all',p_kind text default 'all',p_offset integer default 0,p_limit integer default 50) returns jsonb language sql stable security invoker set search_path='' as $$ select private.pe_admin_insights_qa(p_section,p_id,p_filter,p_kind,p_offset,p_limit) $$;
revoke all on function public.pe_admin_insights_qa(text,uuid,text,text,integer,integer) from public,anon,authenticated;
grant execute on function public.pe_admin_insights_qa(text,uuid,text,text,integer,integer) to authenticated;

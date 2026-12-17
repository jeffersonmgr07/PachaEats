CREATE OR REPLACE FUNCTION private.pe_admin_insights_qa(p_section text, p_id uuid DEFAULT NULL::uuid, p_filter text DEFAULT 'all'::text, p_kind text DEFAULT 'all'::text, p_offset integer DEFAULT 0, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
   select x.order_id,x.stars,x.created_at,x.comment from private.pe_restaurant_ratings_qa x where p_kind='merchant' and x.business_id=p_id
   union all select x.order_id,x.stars,x.created_at,x.comment from private.pe_rider_ratings_qa x where p_kind='rider' and x.rider_id=p_id
  ), page as (select * from matched order by created_at desc,order_id desc limit lim offset off)
  select (select count(*) from matched),coalesce(jsonb_agg(jsonb_build_object('order_id',x.order_id,'code','PE-'||upper(left(x.order_id::text,8)),'stars',x.stars,'comment',x.comment,'created_at',x.created_at,'customer_name',coalesce(nullif(p.display_name,''),'Cliente')) order by x.created_at desc,x.order_id desc),'[]'::jsonb) into total,result from page x join private.pe_orders_qa o on o.id=x.order_id left join public.pe_profiles p on p.id=o.customer_id;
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
end $function$;

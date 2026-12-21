-- La publicación administrativa guarda auth.uid() y now() en el mismo UPDATE.
-- El estado publicado se consulta desde varias funciones. Proteger todas en origen.
-- Previo al despliegue guardar respaldo y comprobar que esta consulta devuelve cero.
-- SELECT count(*) FROM private.pe_policies_qa
-- WHERE status = 'published' AND (approved_by IS NULL OR published_at IS NULL);

SET LOCAL lock_timeout = '3s';
ALTER TABLE private.pe_policies_qa
  ADD CONSTRAINT pe_policies_publication_requires_approval
  CHECK (status <> 'published' OR (approved_by IS NOT NULL AND published_at IS NOT NULL))
  NOT VALID;
ALTER TABLE private.pe_policies_qa
  VALIDATE CONSTRAINT pe_policies_publication_requires_approval;

-- Reversión sin modificar documentos:
-- ALTER TABLE private.pe_policies_qa DROP CONSTRAINT pe_policies_publication_requires_approval;

-- Apply only after backup and verification with two independent merchants.

set local lock_timeout='3s';
create table private.pe_category_initialization(
 business_id uuid primary key references public.pe_businesses(id) on delete cascade,
 initialized_at timestamptz not null default now()
);
alter table private.pe_category_initialization enable row level security;
revoke all on private.pe_category_initialization from public, anon, authenticated;

create function public.pe_catalog_manage(p_business uuid,p_action text,
 p_category uuid default null,p_target uuid default null,p_names text[] default null)
returns integer language plpgsql security definer set search_path='' as $$
declare
 n integer:=0;
 last_position integer;
 ids uuid[];
 idx integer;
begin
 if auth.uid() is null or not exists (
  select 1 from private.pe_managed_business_ids() as allowed(id) where allowed.id=p_business
 ) then raise exception 'Acceso denegado' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_business::text,0));
 if p_action='initialize' then
  if coalesce(cardinality(p_names),0) not between 1 and 90 or exists(
   select 1 from unnest(p_names) as t(label) where label is null or length(btrim(label)) not between 1 and 100
  ) then raise exception 'Lista de categorías inválida'; end if;
  insert into private.pe_category_initialization(business_id) values (p_business) on conflict do nothing;
  if not found then return 0; end if;
  select coalesce(max(sort_order),0) into last_position from public.pe_categories where business_id=p_business;
  with incoming as (
   select distinct on (lower(btrim(label))) btrim(label) as name, pos
   from unnest(p_names) with ordinality as t(label,pos) order by lower(btrim(label)),pos
  )
  insert into public.pe_categories(business_id,slug,name,sort_order,active)
  select p_business,'menu-'||gen_random_uuid(),i.name,last_position+i.pos,true
  from incoming i where not exists(
    select 1 from public.pe_categories c where c.business_id=p_business and lower(btrim(c.name))=lower(i.name)
  );
  get diagnostics n=row_count;
  return n;
 end if;
 perform 1 from public.pe_categories where id=p_category and business_id=p_business for update;
 if not found then raise exception 'Categoría no disponible'; end if;
 if p_action='delete' then
  if exists(select 1 from public.pe_products where category_id=p_category and business_id is distinct from p_business)
  then raise exception 'Revisar asociaciones antes de eliminar'; end if;
  if p_target is not null then
   perform 1 from public.pe_categories where id=p_target and business_id=p_business and id<>p_category and active for update;
   if not found then raise exception 'Destino inválido'; end if;
   update public.pe_products set category_id=p_target where business_id=p_business and category_id=p_category;
   get diagnostics n=row_count;
  elsif exists(select 1 from public.pe_products where category_id=p_category) then
   raise exception 'Reasigna los productos antes de eliminar';
  end if;
  delete from public.pe_categories where id=p_category and business_id=p_business;
  return n;
 elsif p_action in ('up','down') then
  select array_agg(id order by sort_order,lower(name),id) into ids from public.pe_categories where business_id=p_business;
  idx:=array_position(ids,p_category);
  n:=idx+case when p_action='up' then -1 else 1 end;
  if n<1 or n>cardinality(ids) then return 0; end if;
  ids[idx]:=ids[n]; ids[n]:=p_category;
  update public.pe_categories c set sort_order=t.pos
  from unnest(ids) with ordinality as t(id,pos) where c.id=t.id and c.business_id=p_business;
  return n;
 end if;
 raise exception 'Acción no disponible';
end $$;
revoke all on function public.pe_catalog_manage(uuid,text,uuid,uuid,text[]) from public,anon;
grant execute on function public.pe_catalog_manage(uuid,text,uuid,uuid,text[]) to authenticated;

-- Read-only, additive report. Existing apps retain their original endpoints.

create function public.pe_admin_period_qa(
 p_start date default null, p_end date default null, p_filter text default 'all',
 p_offset integer default 0, p_summary boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
 result jsonb;
 lower_bound timestamptz := p_start::timestamp at time zone 'America/Lima';
 upper_bound timestamptz := (p_end+1)::timestamp at time zone 'America/Lima';
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then
  raise exception 'Verificación en dos pasos requerida' using errcode='42501';
 end if;
 if (p_start is null)<>(p_end is null) or p_start>p_end or p_offset is null or p_offset<0
 or p_filter is null or p_filter not in ('all','active','pending_restaurant','preparing','ready','on_the_way','delivered','rejected','cancelled','platform','review')
 then raise exception 'Periodo o filtro inválido'; end if;
 if p_summary then
  select jsonb_build_object(
   'delivered',count(*) filter(where status='delivered'),
   'active',count(*) filter(where status not in ('delivered','rejected','cancelled')),
   'gross_sales_cents',coalesce(sum(subtotal_cents) filter(where status='delivered'),0),
   'gross_delivery_cents',coalesce(sum(delivery_cents) filter(where status='delivered'),0),
   'online',(select count(*) from private.pe_riders_qa where status='approved' and online and last_seen>now()-interval '2 minutes')
  ) into result from private.pe_orders_qa
  where lower_bound is null or (created_at>=lower_bound and created_at<upper_bound);
  return result;
 end if;
 with candidates as (
  select o.id,o.created_at,o.status,
    coalesce(o.address_snapshot->>'service'='pickup',false) as local_pickup,
    o.pin_attempts>=5 as locked,
    mr.stars as merchant_stars,rr.stars as rider_stars,
    pay.method,pay.state,pay.cents,
    coalesce(pay.state<>'confirmed' or pay.cents<>o.subtotal_cents+o.delivery_cents,false) as inconsistent
  from private.pe_orders_qa o
  left join private.pe_restaurant_ratings_qa mr on mr.order_id=o.id
  left join private.pe_rider_ratings_qa rr on rr.order_id=o.id
  left join lateral (
   select a.method,a.state,a.cents from private.pe_live_attempts a where a.order_id=o.id
   order by (a.state='confirmed') desc,a.created_at desc,a.id desc limit 1
  ) pay on true
  where (lower_bound is null or (o.created_at>=lower_bound and o.created_at<upper_bound))
  and (p_filter in ('all','review') or o.status=p_filter
   or (p_filter='active' and o.status not in ('delivered','rejected','cancelled'))
   or (p_filter='preparing' and o.status='accepted')
   or (p_filter='on_the_way' and o.status='picked_up')
   or (p_filter='platform' and o.status='delivered' and o.fulfillment='platform'))
 ), matched as (
  select * from candidates where p_filter<>'review' or locked or inconsistent or merchant_stars<=2 or rider_stars<=2
 ), page as (
  select * from matched order by created_at desc,id desc limit 50 offset p_offset
 )
 select jsonb_build_object('total',(select count(*) from matched),'rows',coalesce(jsonb_agg(
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,
 'status',o.status,'created_at',o.created_at,'accepted_at',o.accepted_at,'subtotal_cents',o.subtotal_cents,
 'delivery_cents',o.delivery_cents,'fulfillment',o.fulfillment,'pickup_local',p.local_pickup,
 'rider_assigned',o.rider_id is not null,'rider_name',r.display_name,
 'customer_name',coalesce(nullif(c.display_name,''),'Cliente'),'pin_locked',p.locked,
 'district',o.address_snapshot->>'district','items',o.items,
 'payment_method',p.method,'payment_state',p.state,'payment_cents',p.cents,'payment_review',p.inconsistent,
 'merchant_stars',p.merchant_stars,'merchant_comment',mr.comment,
 'rider_stars',p.rider_stars,'rider_comment',rr.comment,
 'commission_cents',f.commission_cents,'igv_cents',f.igv_cents,
 'timeline',(select jsonb_agg(jsonb_build_object('status',h->>'status','at',h->>'at') order by ord)
  from jsonb_array_elements(case when jsonb_typeof(o.history)='array' then o.history else '[]'::jsonb end) with ordinality e(h,ord))
 ) order by o.created_at desc,o.id desc),'[]'::jsonb)) into result
 from page p join private.pe_orders_qa o on o.id=p.id
 left join private.pe_riders_qa r on r.user_id=o.rider_id
 left join public.pe_profiles c on c.id=o.customer_id
 left join private.pe_restaurant_ratings_qa mr on mr.order_id=o.id
 left join private.pe_rider_ratings_qa rr on rr.order_id=o.id
 left join private.pe_finance_qa f on f.order_id=o.id and f.kind='merchant' and f.recipient=o.business_id;
 return result;
end $$;
revoke all on function public.pe_admin_period_qa(date,date,text,integer,boolean) from public,anon;
grant execute on function public.pe_admin_period_qa(date,date,text,integer,boolean) to authenticated;

-- Additive entry points. Keep existing document checks and compatibility during transition.

create function public.pe_rider_register_vehicle(p_name text,p_vehicle text,p_plate text,p_phone text,p_docs jsonb,p_brand text,p_color text)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); current_vehicle private.pe_riders_qa%rowtype;
begin
 p_brand:=btrim(p_brand);p_color:=btrim(p_color);
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso denegado' using errcode='42501';end if;
 if coalesce(length(p_brand),0) not between 1 and 60 or coalesce(length(p_color),0) not between 1 and 40
  or p_brand !~ '[^[:space:]]' or p_color !~ '[^[:space:]]' then raise exception 'Completa la marca y el color';end if;
 if jsonb_typeof(p_docs) is distinct from 'object' or not (p_docs ?& array['given','family']) then raise exception 'Completa los datos de registro';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,0));
 select * into current_vehicle from private.pe_riders_qa where user_id=u for update;
 if found and (current_vehicle.status<>'pending'
   or (nullif(btrim(current_vehicle.vehicle_brand),'') is not null and btrim(current_vehicle.vehicle_brand) is distinct from p_brand)
   or (current_vehicle.vehicle is not null and current_vehicle.vehicle is distinct from p_vehicle)
   or (current_vehicle.vehicle_plate is not null and current_vehicle.vehicle_plate is distinct from upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'))))
 then raise exception 'La identidad del vehículo ya está registrada';end if;
 if public.pe_apply_pilot(p_name,p_vehicle,p_plate,p_phone,null,p_docs) is distinct from true then raise exception 'No se pudo registrar la solicitud';end if;
 update private.pe_riders_qa set vehicle_brand=p_brand,vehicle_color=p_color where user_id=u and status='pending';
 if not found then raise exception 'Solicitud no disponible';end if;
 return true;
end $$;
create function public.pe_rider_vehicle_color(p_brand text,p_color text)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null then raise exception 'Acceso denegado' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found or not ((r.status='approved' and public.pe_my_role() is not distinct from 'rider') or
    (r.status='pending' and public.pe_my_role() is not distinct from 'customer'))
 then raise exception 'Perfil no disponible' using errcode='42501'; end if;
 p_brand:=btrim(p_brand);p_color:=btrim(p_color);
 if coalesce(length(p_brand),0) not between 1 and 60 or coalesce(length(p_color),0) not between 1 and 40
  or p_brand !~ '[^[:space:]]' or p_color !~ '[^[:space:]]' then raise exception 'Completa la marca y el color';end if;
 if nullif(btrim(r.vehicle_brand),'') is not null and btrim(r.vehicle_brand) is distinct from p_brand
 then raise exception 'Usa Solicitar cambio para modificar la marca';end if;
 update private.pe_riders_qa set vehicle_brand=p_brand,vehicle_color=p_color where user_id=u;
 return true;
end $$;
revoke all on function public.pe_rider_register_vehicle(text,text,text,text,jsonb,text,text),public.pe_rider_vehicle_color(text,text) from public,anon;
grant execute on function public.pe_rider_register_vehicle(text,text,text,text,jsonb,text,text),public.pe_rider_vehicle_color(text,text) to authenticated;

-- This report does not create a debt or mark a settlement as paid.

create function public.pe_admin_weekly_review(p_before date default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then
  raise exception 'Verificación en dos pasos requerida' using errcode='42501';
 end if;
 with payments as (
  select order_id,count(*) as credits,min(cents) as cents
  from private.pe_live_attempts where state='confirmed' and order_id is not null group by order_id
 ), ledger as (
  select f.kind,f.recipient,f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,
   date_trunc('week',f.delivered_at at time zone 'America/Lima')::date as monday,
   case when f.kind='merchant' then o.business_name else r.display_name end as beneficiary,
   case
    when f.paid_simulated_at is not null or s.status='paid_simulated' then 'legacy'
    when f.settlement_id is not null then 'linked'
    when p.credits<>1 or p.cents is distinct from o.subtotal_cents+o.delivery_cents then 'payment'
    when f.recipient is distinct from (case when f.kind='merchant' then o.business_id else o.rider_id end)
      or (f.kind='rider' and (o.fulfillment is distinct from 'platform' or o.address_snapshot->>'service'='pickup')) then 'recipient'
    when f.week_start is distinct from date_trunc('week',f.delivered_at at time zone 'America/Lima')::date
      or f.gross_cents is distinct from (case when f.kind='merchant' then o.subtotal_cents else o.delivery_cents end)
      or f.net_cents is null or least(f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents)<0
      or f.net_cents is distinct from f.gross_cents-f.commission_cents-f.igv_cents then 'amount'
    else null end as reason
  from private.pe_finance_qa f
  join private.pe_orders_qa o on o.id=f.order_id and o.status='delivered'
  join payments p on p.order_id=f.order_id
  left join private.pe_settlements_qa s on s.id=f.settlement_id
  left join private.pe_riders_qa r on f.kind='rider' and r.user_id=f.recipient
  where f.kind in ('merchant','rider') and f.delivered_at is not null
 ), weeks as (
  select distinct monday from ledger where p_before is null or monday<p_before order by monday desc limit 12
 ), grouped as (
  select monday,kind,recipient,max(beneficiary) as name,
   count(*) as services,sum(gross_cents) as gross_cents,sum(commission_cents) as commission_cents,
   sum(igv_cents) as igv_cents,sum(net_cents) as net_cents,
   case when bool_or(reason is not null) then 'review'
    when now() at time zone 'America/Lima'<monday+7+time '01:00' then 'open' else 'closed' end as state,
   jsonb_agg(jsonb_build_object('code','PE-'||upper(left(order_id::text,8)),'reason',reason,
    'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,'net_cents',net_cents)
    order by order_id) as detail
  from ledger join weeks using(monday) group by monday,kind,recipient
 )
 select coalesce(jsonb_agg(jsonb_build_object('week',to_char(monday,'IYYY-"S"IW'),
  'start',monday,'end',monday+6,'scheduled',monday+8,'name',name,'kind',kind,'state',state,
  'services',services,'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,
  'net_cents',net_cents,'detail',detail) order by monday desc,kind,name,recipient),'[]'::jsonb)
 into result from grouped;
 return result;
end $$;
revoke all on function public.pe_admin_weekly_review(date) from public,anon;
grant execute on function public.pe_admin_weekly_review(date) to authenticated;


create function public.pe_active_contact(p_order uuid,p_target text,p_reveal boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); actor text:=public.pe_my_role(); o private.pe_orders_qa%rowtype;
 pickup boolean; tel text; profile jsonb:='{}'; ready_at timestamptz; recipient text;
begin
 if u is null or actor is null then return null; end if;
 select * into o from private.pe_orders_qa where id=p_order;
 if not found or o.status is null or o.status not in ('accepted','preparing','ready','on_the_way') then return null; end if;
 pickup:=coalesce(o.address_snapshot->>'service'='pickup',false);
 if actor='customer' and o.customer_id=u then
  if pickup and o.status in ('accepted','preparing','ready') then recipient:='merchant';
  elsif not pickup and o.status='on_the_way' and o.fulfillment='platform' and o.rider_id is not null then recipient:='rider'; end if;
 elsif actor='merchant' and o.status='ready' and o.business_id in (select private.pe_managed_business_ids()) then
  if pickup then
   select max((e->>'at')::timestamptz) into ready_at from jsonb_array_elements(o.history) e where e->>'status'='ready';
   if ready_at<=now()-interval '1 minute' then recipient:='customer'; end if;
  elsif o.fulfillment='platform' and o.rider_id is not null then recipient:='rider'; end if;
 elsif actor='rider' and not pickup and o.fulfillment='platform' and o.rider_id=u and
  exists(select from private.pe_riders_qa where user_id=u and status='approved') and
  private.pe_operational_session_ok_qa(u,nullif(auth.jwt()->>'session_id','')::uuid) then
  recipient:=case when o.status='on_the_way' then 'customer' else 'merchant' end;
 end if;
 if recipient is null or recipient is distinct from p_target then return null; end if;
 if recipient='merchant' then
  select a.phone,jsonb_build_object('name',o.business_name) into tel,profile
   from private.pe_merchant_applications_qa a where a.business_id=o.business_id and a.review_status='approved'
   order by a.reviewed_at desc nulls last limit 1;
 elsif recipient='customer' then
  select coalesce(nullif(d.phone,''),nullif(c.whatsapp,''),c.phone),jsonb_build_object('name',p.display_name)
  into tel,profile from public.pe_profiles p left join private.pe_customer_details_qa c on c.user_id=p.id
  left join private.pe_delivery_contact_pilot d on d.customer_id=p.id and d.request_id=o.request_id
  where p.id=o.customer_id;
 else
  select r.whatsapp,jsonb_build_object('name',r.display_name,'vehicle',r.vehicle,'brand',r.vehicle_brand,
   'color',r.vehicle_color,'plate',case when r.vehicle in ('motorcycle','car') then r.vehicle_plate end)
  into tel,profile from private.pe_riders_qa r where r.user_id=o.rider_id and r.status='approved';
 end if;
 tel:=regexp_replace(tel,'[ ()-]','','g');
 if tel is null or tel !~ '^[+][1-9][0-9]{6,14}$' or (left(tel,3)='+51' and tel !~ '^[+]519[0-9]{8}$') then return null;end if;
 return profile||jsonb_build_object('code','PE-'||upper(left(o.id::text,8)),'phone',case when p_reveal then tel end);
end $$;
revoke all on function public.pe_active_contact(uuid,text,boolean) from public,anon;
grant execute on function public.pe_active_contact(uuid,text,boolean) to authenticated;

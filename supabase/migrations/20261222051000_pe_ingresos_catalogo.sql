begin;
create view private.pe_actual_income as
select f.kind,f.recipient,f.order_id,f.week_start,f.delivered_at,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,t.recorded_at paid_at
from private.pe_finance_qa f join private.pe_verified_lines v using(order_id,kind,recipient)
left join private.pe_weekly_line wl using(order_id,kind)
left join private.pe_transfer t on t.batch=wl.batch;
revoke all on private.pe_actual_income from public,anon,authenticated;
create function public.pe_live_services() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_object_agg(s.key,s.value),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 where exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=s.key::uuid and m.review_status='approved')
 and not exists(select 1 from private.pe_test_shops t where t.business_id=s.key::uuid)
 and exists(select from public.pe_businesses b where b.id=s.key::uuid and b.status='active')
 and exists(select from public.pe_delivery_config_qa where id=1 and enabled)
$$;
revoke all on function public.pe_live_services() from public;
grant execute on function public.pe_live_services() to anon,authenticated;
CREATE OR REPLACE FUNCTION public.pe_merchant_income(p_business uuid, p_period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare start_at date;end_at date;today date:=(now() at time zone 'America/Lima')::date;
begin
if auth.uid() is null or not exists(select 1 from private.pe_owned_business_ids() x where x=p_business) then raise exception 'Solo el propietario autorizado puede ver las liquidaciones' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'yesterday' then today-1 when 'last_week' then date_trunc('week',today)::date-7 when 'last_month' then (date_trunc('month',today)-interval '1 month')::date when 'week' then date_trunc('week',today)::date when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;end_at=case p_period when 'yesterday' then today when 'last_week' then date_trunc('week',today)::date when 'last_month' then date_trunc('month',today)::date else today+1 end;if start_at is null then raise exception 'Periodo inválido';end if;
return jsonb_build_object('paid_cents',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='merchant' and recipient=p_business and paid_at is not null),'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='merchant' and recipient=p_business and paid_at is null),'period_count',(select count(*) from private.pe_actual_income where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),'period_net',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select order_id,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,paid_at from private.pe_actual_income where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at order by delivered_at desc )x));end $function$;
revoke all on function public.pe_merchant_income(uuid,text) from public,anon;
grant execute on function public.pe_merchant_income(uuid,text) to authenticated;
CREATE OR REPLACE FUNCTION public.pe_rider_income(p_period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); start_at date;end_at date; today date:=(now() at time zone 'America/Lima')::date; w date:=date_trunc('week',now() at time zone 'America/Lima')::date; n int; avg_stars numeric; ratings int; tier text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved','suspended')) or coalesce(public.pe_my_role(),'') <>'rider' then raise exception 'Acceso no autorizado' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'yesterday' then today-1 when 'last_week' then date_trunc('week',today)::date-7 when 'last_month' then (date_trunc('month',today)-interval '1 month')::date when 'week' then w when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;end_at=case p_period when 'yesterday' then today when 'last_week' then date_trunc('week',today)::date when 'last_month' then date_trunc('month',today)::date else today+1 end;if start_at is null then raise exception 'Periodo no válido';end if;
select count(*) into n from private.pe_actual_income where kind='rider' and recipient=u and week_start=w;
select round(avg(stars),2),count(*) into avg_stars,ratings from private.pe_rider_ratings_qa where rider_id=u;
tier=case when n>=60 and ratings>=5 and avg_stars>=4.8 then 'Platinum' when n>=35 and ratings>=3 and avg_stars>=4.5 then 'Gold' when n>=15 then 'Silver' else 'Bronze' end;
return jsonb_build_object('week_count',n,'rating',avg_stars,'rating_count',ratings,'tier',tier,'week_start',w,
'paid_cents',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='rider' and recipient=u and paid_at is not null),
'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='rider' and recipient=u and paid_at is null),
'period_count',(select count(*) from private.pe_actual_income where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),
'period_net',(select coalesce(sum(net_cents),0) from private.pe_actual_income where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),
'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,f.delivered_at,f.paid_at,o.business_name, o.items, o.pickup_snapshot, (select e->>'at' from jsonb_array_elements(o.history) e where e->>'status'='picked_up' order by e->>'at' desc limit 1) picked_up_at from private.pe_actual_income f join private.pe_orders_qa o on o.id=f.order_id where f.kind='rider' and f.recipient=u and (f.delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at order by f.delivered_at desc ) x));end $function$;
revoke all on function public.pe_rider_income(text) from public,anon;
grant execute on function public.pe_rider_income(text) to authenticated;
create or replace function public.pe_cart_quote(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint,p_phone text)
returns uuid language plpgsql security definer set search_path='' as $$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid:=gen_random_uuid();snap jsonb;
begin
 if not exists(select from public.pe_delivery_config_qa where id=1 and enabled) then raise exception 'Pedidos pausados';end if;
 if p_customer is null or public.pe_my_role() is distinct from 'customer' then raise insufficient_privilege;end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 if p_request is null or p_expected is null or p_expected not between 2000 and 1000000 or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_izipay_cart_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Reserved';end if;
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if exists(select from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request) then raise exception 'Request reserved for another payment provider';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active'
 and exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')
 and not exists(select 1 from private.pe_test_shops t where t.business_id=p_business);
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  b.delivery_mode:='own';a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
  if (q->>'fee_cents')::int not between 600 and 3000 or b.delivery_mode not in ('own','platform','mixed') or coalesce(p_phone,'') !~ '^[+][1-9][0-9]{6,14}$' then raise exception 'Invalid delivery';end if;
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('version',2,'fee',(q->>'fee_cents')::int,'items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 insert into private.pe_cart_quotes values(p_customer,rid,p_request,p_business,p_expected,snap,
 case when snap#>>'{address,service}'='delivery' then p_phone end,clock_timestamp()+interval '30 seconds')
 on conflict(customer_id) do update set nonce=excluded.nonce,request_id=excluded.request_id,business_id=excluded.business_id,cents=excluded.cents,snapshot=excluded.snapshot,phone=excluded.phone,expires_at=excluded.expires_at;
 return rid;
end $$;
revoke all on function public.pe_cart_quote(uuid,uuid,jsonb,uuid,bigint,text) from public,anon;
grant execute on function public.pe_cart_quote(uuid,uuid,jsonb,uuid,bigint,text) to authenticated;
commit;

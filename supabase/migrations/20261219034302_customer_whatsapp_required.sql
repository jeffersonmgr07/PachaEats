create function private.pe_valid_whatsapp_qa(n text,c text) returns boolean language sql immutable set search_path='' as $$
 select coalesce(c ~ '^[A-Z]{2}$' and n ~ '^[+][1-9][0-9]{6,14}$' and
 case when c='PE' or left(n,3)='+51' then c='PE' and n ~ '^[+]519[0-9]{8}$' else true end,false)
$$;
revoke all on function private.pe_valid_whatsapp_qa(text,text) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION private.pe_customer_details_qa(p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid();n text;a text;d date;v private.pe_customer_details_qa%rowtype;
begin if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
if p_data is not null then
 if not private.pe_valid_whatsapp_qa(p_data->>'whatsapp',coalesce(p_data->>'whatsapp_country','PE')) then
  raise exception 'Completa tu WhatsApp con el código de país correspondiente.' using errcode='22023';
 end if;
n=btrim(p_data->>'first_names');a=btrim(p_data->>'last_names');d=nullif(p_data->>'birth_date','')::date;
if coalesce(length(n),0) not between 1 and 60 or coalesce(length(a),0) not between 1 and 60 or (d is not null and (d>current_date or d<date '1900-01-01')) then raise exception 'Revisa nombres, apellidos y fecha';end if;
insert into private.pe_customer_details_qa(user_id,first_names,last_names,birth_date,phone,whatsapp,phone_country,whatsapp_country,promotions) values(u,n,a,d,nullif(p_data->>'phone',''),nullif(p_data->>'whatsapp',''),coalesce(p_data->>'phone_country','PE'),coalesce(p_data->>'whatsapp_country','PE'),coalesce((p_data->>'promotions')::boolean,false)) on conflict(user_id) do update set first_names=excluded.first_names,last_names=excluded.last_names,birth_date=excluded.birth_date,phone=excluded.phone,whatsapp=excluded.whatsapp,phone_country=excluded.phone_country,whatsapp_country=excluded.whatsapp_country,promotions_changed_at=case when pe_customer_details_qa.promotions is distinct from excluded.promotions then now() else pe_customer_details_qa.promotions_changed_at end,promotions=excluded.promotions;
update public.pe_profiles set display_name=n||' '||a where id=u;end if;
select * into v from private.pe_customer_details_qa where user_id=u;return coalesce(to_jsonb(v)-'user_id','{}')||jsonb_build_object('display_name',(select display_name from public.pe_profiles where id=u));end $function$;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_reserve(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid; snap jsonb; existing private.pe_checkout_qa_reservations%rowtype;
begin
 if p_customer is null or not exists(select from private.pe_checkout_qa_testers where user_id=p_customer) or public.pe_my_role() is distinct from 'customer'
 then raise exception 'Customer authentication required' using errcode='42501';end if;
 if not exists(select 1 from private.pe_customer_details_qa d where d.user_id=p_customer and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country)) then
  raise exception 'Registra tu WhatsApp en Mi cuenta antes de continuar.' using errcode='22023';
 end if;
 delete from private.pe_checkout_qa_reservations where customer_id=p_customer and order_id is null and provider_id is null and expires_at<now()-interval '1 day';
 if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Invalid cart';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text||p_request::text,0));
 if exists(select from private.pe_orders_qa where customer_id=p_customer and request_id=p_request) then raise exception 'Already submitted';end if;
 if (select count(*) from private.pe_checkout_qa_reservations where customer_id=p_customer and expires_at>now() and order_id is null and request_id<>p_request)>=5 then raise exception 'Too many pending attempts';end if;

 select * into strict b from public.pe_businesses where id=p_business and status='active';
 if p_address='00000000-0000-4000-8000-000000000000' then
  if (public.pe_services_pilot()->p_business::text->>'pickup')::boolean is not true then raise exception 'Recojo no disponible';end if;
  a.label:='Recojo en local';a.address:=b.public_address;a.district:=b.district;a.latitude:=b.pickup_lat;a.longitude:=b.pickup_lng;
  select jsonb_build_object('status','estimated','fee_cents',0,'delivery_configured',true,'is_open',is_open_now) into q from public.pe_business_open_state where id=p_business;
 else
  if (public.pe_services_pilot()->p_business::text->>'delivery')::boolean is not true then raise exception 'Sin repartidores disponibles';end if;
  select * into strict a from public.pe_addresses where id=p_address and user_id=p_customer;
  q:=public.pe_quote_delivery_qa(p_business,p_address);
 end if;
 if (q->>'status'='estimated' and (q->>'is_open')::boolean and (q->>'delivery_configured')::boolean and (q->>'fee_cents')::int>=0) is not true then raise exception 'Delivery unavailable';end if;
 for l in select value from jsonb_array_elements(p_lines) loop
  item:=private.pe_price_line_qa(p_business,l);
  total:=total+(item->>'line_cents')::bigint;
  items:=items||jsonb_build_array(item);
 end loop;
 if total is null or total not between 2000 and 1000000 or p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'Requote required';end if;
 snap:=jsonb_build_object('items',items,'mode',b.delivery_mode,'subtotal',total,
 'address',jsonb_build_object('service',case when p_address='00000000-0000-4000-8000-000000000000' then 'pickup' else 'delivery' end,'label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude));
 select * into existing from private.pe_checkout_qa_reservations where customer_id=p_customer and request_id=p_request;
 if found then
  if existing.snapshot is distinct from snap or existing.business_id is distinct from p_business
    or existing.total_cents<>p_expected
    or existing.expires_at<=clock_timestamp() or existing.order_id is not null then raise exception 'Request no longer valid';end if;
  return existing.id;
 end if;
 insert into private.pe_checkout_qa_reservations(customer_id,business_id,request_id,total_cents,snapshot)
 values(p_customer,b.id,p_request,p_expected,snap) returning id into rid;
 return rid;
end $function$;


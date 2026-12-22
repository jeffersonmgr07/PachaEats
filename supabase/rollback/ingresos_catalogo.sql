begin;
drop function public.pe_merchant_income(uuid,text),public.pe_rider_income(text),public.pe_live_services();
drop view private.pe_actual_income;
create or replace function public.pe_cart_quote(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint,p_phone text)
returns uuid language plpgsql security definer set search_path='' as $$
declare p_customer uuid:=auth.uid(); a public.pe_addresses%rowtype;b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb;
 items jsonb:='[]';total bigint:=0; rid uuid:=gen_random_uuid();snap jsonb;
begin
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

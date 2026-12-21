-- Stop intake first. Drain pending v2 orders before restoring the old handler.
begin;
do $$ begin if exists(select from private.pe_live_attempts where snapshot->>'version'='2' and state not in ('declined','confirmed')) then raise exception 'Reconcile active attempts first';end if;end $$;
revoke execute on function public.pe_cart_quote(uuid,uuid,jsonb,uuid,bigint,text) from authenticated;
revoke execute on function public.pe_claim_yape_cart(uuid,uuid,uuid) from service_role;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text||new.request_id::text,0));
 if exists(select from private.pe_checkout_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id)
 then raise exception 'Reserved for payment' using errcode='42501'; end if;
 if exists(select from private.pe_izipay_cart_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id) then raise exception 'Reserved for Izipay' using errcode='42501';end if;
 if exists(select from private.pe_live_attempts a join private.pe_live_mp_events e on e.external_ref=a.id and e.provider_id=a.provider_id
 where a.customer_id=new.customer_id and a.request_id=new.request_id and a.business_id=new.business_id and a.order_id=new.id
 and a.method='yape' and a.state='confirmed' and e.credited and not e.needs_review and a.cents=e.amount_cents
 and a.cents=new.subtotal_cents and new.delivery_cents=0 and new.items=a.snapshot->'items' and new.address_snapshot=a.snapshot->'address'
 and a.payment_ref='mercadopago:'||e.payment_id) then return new;end if;
 if new.subtotal_cents<2000 then raise exception 'Live payment required';end if;
 if not exists(select from private.pe_checkout_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) and not exists(select from private.pe_izipay_cart_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) then raise exception 'Paga desde el checkout autorizado' using errcode='42501';end if;
 return new;
end $function$;
CREATE OR REPLACE FUNCTION private.pe_sync_live_pickup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_live_attempts%rowtype; oid uuid:=gen_random_uuid(); shop text;
begin
 select * into r from private.pe_live_attempts where id=new.external_ref and method='yape' for update;
 if not found or r.order_id is not null then return new;end if;
 if r.business_id<>'eaf03000-0000-4000-8000-000000000001' or r.cents<>300 or r.snapshot#>>'{items,0,id}' is distinct from '1d59cce1-5fb7-415d-ad92-adaa81aa5326' or new.needs_review
 or new.amount_cents<>r.cents or (r.provider_id is not null and r.provider_id<>new.provider_id) or r.state='review'
 or (r.state='declined' and new.credited) then
 update private.pe_live_attempts set state='review' where id=r.id;return new;end if;
 if not new.credited then
  update private.pe_live_attempts set provider_id=new.provider_id,state=case when new.provider_state in ('failed','canceled','cancelled','expired') then 'declined' else 'pending' end where id=r.id;
  return new;
 end if;
 begin
  select name into strict shop from public.pe_businesses where id=r.business_id and status='active';
  if r.created_at<now()-interval '30 minutes' then raise exception 'Late payment';end if;
  update private.pe_live_attempts set provider_id=new.provider_id,state='confirmed',payment_ref='mercadopago:'||new.payment_id,order_id=oid where id=r.id;
  insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
  values(oid,r.customer_id,r.business_id,r.request_id,shop,r.snapshot->'address',r.snapshot->'items',300,0,'own','own',private.pe_generate_pin_qa(),
  jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now(),'source','yape_live')));
 exception when others then
  update private.pe_live_attempts set state='review',provider_id=new.provider_id where id=r.id;
  raise warning 'Review paid order % (%)',r.id,sqlstate;
 end;
 return new;
end $function$;
commit;

alter table private.pe_checkout_qa_reservations drop constraint pe_checkout_qa_reservations_payment_id_check,
add constraint pe_checkout_qa_reservations_payment_id_check check (payment_id ~ '^([1-9][0-9]*|[A-Za-z0-9]{10})$' and payment_id !~ '^0[0-9]*$');
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_settle(p_id uuid, p_payment jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_checkout_qa_reservations%rowtype; oid uuid:=gen_random_uuid(); b public.pe_businesses%rowtype;
begin
 select * into strict r from private.pe_checkout_qa_reservations where id=p_id;
 perform pg_advisory_xact_lock(hashtextextended(r.customer_id::text||r.request_id::text,0));
 select * into strict r from private.pe_checkout_qa_reservations where id=p_id for update;
 if (p_payment->>'id'=r.provider_id and p_payment->>'external_reference'='pe-qa-'||r.id::text
  and p_payment->>'user_id'=r.collector_id and p_payment->>'country_code'='PER'
  and p_payment->>'currency'='PEN' and p_payment->>'type'='online' and p_payment->>'processing_mode'='manual'
  and coalesce(p_payment->>'live_mode','false')='false'
  and p_payment->>'status'='processed' and p_payment->>'status_detail'='accredited'
  and (p_payment->>'total_amount')::numeric*100=r.total_cents
  and (p_payment->>'total_paid_amount')::numeric*100=r.total_cents
  and coalesce((p_payment->>'total_refunded_amount')::numeric,0)=0
  and coalesce(p_payment->'refunds','[]')='[]'::jsonb and coalesce(p_payment#>'{transactions,refunds}','[]')='[]'::jsonb
  and jsonb_array_length(p_payment#>'{transactions,payments}')=1
  and p_payment#>>'{transactions,payments,0,status}'='processed'
  and p_payment#>>'{transactions,payments,0,status_detail}'='accredited'
  and (p_payment#>>'{transactions,payments,0,amount}')::numeric*100=r.total_cents
  and p_payment#>>'{transactions,payments,0,reference_id}' ~ '^([1-9][0-9]*|[A-Za-z0-9]{10})) is not true then raise exception 'Unverified payment';end if;
 if r.order_id is not null then
  if r.payment_id=p_payment#>>'{transactions,payments,0,reference_id}' then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if r.snapshot#>>'{address,service}'='pickup' then b.delivery_mode:='own';elsif b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_checkout_qa_reservations set paid_at=clock_timestamp(),payment_id=p_payment#>>'{transactions,payments,0,reference_id}',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $function$
 and p_payment#>>'{transactions,payments,0,reference_id}' !~ '^0[0-9]*) is not true then raise exception 'Unverified payment';end if;
 if r.order_id is not null then
  if r.payment_id=p_payment#>>'{transactions,payments,0,reference_id}' then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if r.snapshot#>>'{address,service}'='pickup' then b.delivery_mode:='own';elsif b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_checkout_qa_reservations set paid_at=clock_timestamp(),payment_id=p_payment#>>'{transactions,payments,0,reference_id}',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $function$
) is not true then raise exception 'Unverified payment';end if;
 if r.order_id is not null then
  if r.payment_id=p_payment#>>'{transactions,payments,0,reference_id}' then return r.order_id;end if;
  raise exception 'Second payment needs reconciliation';
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'Expired reservation needs reconciliation';end if;
 select * into strict b from public.pe_businesses where id=r.business_id and status='active' for share;
 if r.snapshot#>>'{address,service}'='pickup' then b.delivery_mode:='own';elsif b.delivery_mode is distinct from (r.snapshot->>'mode') then raise exception 'Delivery changed';end if;
 update private.pe_checkout_qa_reservations set paid_at=clock_timestamp(),payment_id=p_payment#>>'{transactions,payments,0,reference_id}',order_id=oid where id=r.id;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(oid,r.customer_id,b.id,r.request_id,b.name,r.snapshot->'address',r.snapshot->'items',
 (r.snapshot->>'subtotal')::bigint,r.total_cents-(r.snapshot->>'subtotal')::bigint,b.delivery_mode,
 case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
 jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now())));
 return oid;
end $function$
;
-- Run inside a transaction after the staged cutover script, then roll back.
do $$
declare rid uuid:=gen_random_uuid(); payment jsonb; invalid jsonb; delivered uuid:=gen_random_uuid();
begin
 if has_function_privilege('authenticated','private.pe_mp_settle(uuid,jsonb)','execute')
 or has_function_privilege('authenticated','public.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint)','execute')
 then raise exception 'unsafe direct access';end if;
 insert into private.pe_mp_reservations(id,customer_id,business_id,request_id,collector_id,total_cents,snapshot)
 values(rid,gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),'123',2590,'{}');
 payment:=jsonb_build_object('external_reference',rid,'id','12345','collector_id','123','live_mode',true,
 'currency_id','PEN','status','approved','status_detail','accredited','transaction_amount',25.90,
 'transaction_amount_refunded',0,'refunds','[]'::jsonb);
 foreach invalid in array array['{}'::jsonb,payment-'id',payment||'{"live_mode":false}',payment||'{"transaction_amount":25.91}',
 payment||'{"currency_id":"USD"}',payment||'{"status":"pending"}',payment||'{"collector_id":321}',
 payment||'{"transaction_amount_refunded":1}',payment||'{"external_reference":"wrong"}'] loop
  begin
   perform private.pe_mp_settle(rid,invalid);
   raise exception 'unsafe payment';
  exception when raise_exception then if sqlerrm<>'Unverified payment' then raise;end if;end;
 end loop;
 update private.pe_mp_reservations set paid_at=now(),payment_id='12345',order_id=delivered where id=rid;
 if private.pe_mp_settle(rid,payment) is distinct from delivered then raise exception 'duplicate';end if;
end $$;
do $$
begin
 begin
  perform private.pe_mp_reserve(gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),'[]',gen_random_uuid(),2590,'123');
  raise exception 'anonymous reservation allowed';
 exception when insufficient_privilege then if sqlerrm<>'Customer authentication required' then raise;end if;end;
end $$;

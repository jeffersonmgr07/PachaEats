-- Synthetic customer, no committed orders or notifications.
begin;
set local lock_timeout='2s';
do $$
declare rid1 uuid:=gen_random_uuid(); rid2 uuid:=gen_random_uuid(); foo uuid; u uuid:=gen_random_uuid(); b public.pe_businesses%rowtype; a uuid; req uuid:=gen_random_uuid();
 rid uuid; oid uuid; pay jsonb; prov text:='ORDTST'||upper(replace(req::text,'-',''));
 item record; lines jsonb; unit bigint; total bigint; invalid jsonb; detail jsonb;
begin
 if has_function_privilege('authenticated','public.pe_checkout_qa_settle(uuid,jsonb)','execute')
 or has_function_privilege('anon','public.pe_checkout_qa_reserve(uuid,uuid,jsonb,uuid,bigint)','execute')
 or has_function_privilege('authenticated','public.pe_checkout_qa_lookup(uuid,uuid,text,text)','execute') then raise exception 'RPC permissions';end if;
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (u,u::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 select * into strict b from public.pe_businesses where name='Jijunas (prueba)' and status='active';
 insert into public.pe_addresses(user_id,label,address,district,latitude,longitude) values(u,'Casa','Prueba interna','Pachacámac',b.pickup_lat,b.pickup_lng) returning id into a;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);
 foreach foo in array array[rid1,rid2] loop
  insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values(foo,foo::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
  update private.pe_user_roles set role='rider' where user_id=foo;
  insert into auth.sessions(id,user_id,created_at,updated_at) values(foo,foo,now(),now());
  insert into private.pe_riders_qa(user_id,display_name,vehicle,status,online,latitude,longitude,last_seen) values(foo,'Piloto','bike','approved',true,b.pickup_lat,b.pickup_lng,now());
 end loop;
 for item in select id from public.pe_products where available and business_id=b.id and name='La Clásica' loop
  begin
   lines=jsonb_build_array(jsonb_build_object('id',item.id,'qty',2,'extraIds','["v:simple"]'::jsonb));
   unit=(private.pe_price_line_qa(b.id,lines->0)->>'line_cents')::bigint;
   if unit>=2000 then exit;end if;
  exception when others then unit:=null;end;
 end loop;
 total=unit+(public.pe_quote_delivery_qa(b.id,a)->>'fee_cents')::int;
 begin perform public.pe_checkout_qa_reserve(b.id,a,lines,req,total);raise exception 'allowlist bypass';exception when insufficient_privilege then null;end;
 insert into private.pe_checkout_qa_testers values(u);
 begin perform public.pe_checkout_qa_reserve(b.id,a,lines,req,total);raise exception 'WhatsApp missing';exception when invalid_parameter_value then null;end;
 perform public.pe_customer_details_qa('{"first_names":"Cliente","last_names":"Piloto","whatsapp_country":"PE","whatsapp":"+51912345678"}');
 
 execute 'set local role authenticated';
 perform public.pe_delivery_contact_pilot(req,'+51900000000');
 rid=public.pe_checkout_qa_reserve(b.id,a,lines,req,total);
 if rid is distinct from public.pe_checkout_qa_reserve(b.id,a,lines,req,total) then raise exception 'duplicate reservation';end if;
 begin perform public.pe_create_order_qa(b.id,a,lines,req,total);raise exception 'unpaid';exception when insufficient_privilege then if sqlerrm<>'Reserved for payment' then raise;end if;end;
 execute 'reset role';
 if exists(select from private.pe_orders_qa where customer_id=u) then raise exception 'early dispatch';end if;
 execute 'set local role service_role';
 detail=public.pe_checkout_qa_lookup(u,rid,prov,'123');
 pay=jsonb_build_object('id',prov,'user_id','123','country_code','PER','currency','PEN','type','online','processing_mode','manual',
 'external_reference','pe-qa-'||rid,'total_amount',total/100.0,'total_paid_amount',total/100.0,'status','processed','status_detail','accredited',
 'transactions',jsonb_build_object('payments',jsonb_build_array(jsonb_build_object('status','processed','status_detail','accredited','amount',total/100.0,'reference_id','987654321'))));
 foreach invalid in array array[pay-'id',pay||'{"status":"pending"}',pay||'{"live_mode":true}',pay||'{"user_id":1}',pay||'{"total_paid_amount":"0"}',pay||'{"total_refunded_amount":"1"}',pay||'{"currency":"USD"}'] loop
 begin perform public.pe_checkout_qa_settle(rid,invalid);raise exception 'unverified accepted';exception when raise_exception then if sqlerrm<>'Unverified payment' then raise;end if;end;
 end loop;
 oid=public.pe_checkout_qa_settle(rid,pay);
 if oid is distinct from public.pe_checkout_qa_settle(rid,pay) then raise exception 'duplicate payment';end if;
 execute 'reset role';
 if (select count(*) from private.pe_orders_qa where customer_id=u and status='pending_restaurant')<>1 then raise exception 'order count';end if;
 update private.pe_orders_qa set rider_id=rid1,status='ready' where id=oid;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',rid1,'session_id',rid1,'role','authenticated')::text,true);
 if public.pe_rider_feed_qa()#>>'{assigned,contact}' is not null then raise exception 'early';end if;
 update private.pe_orders_qa set status='on_the_way' where id=oid;
 if public.pe_rider_feed_qa()#>>'{assigned,contact}' is distinct from '+51900000000' then raise exception 'no contact';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',rid2,'session_id',rid2,'role','authenticated')::text,true);
 if public.pe_rider_feed_qa()::text like '%51900000000%' then raise exception 'contact leak';end if;
 update private.pe_orders_qa set status='delivered' where id=oid;
 if exists(select from private.pe_delivery_contact_pilot where customer_id=u and request_id=req) then raise exception 'contact not cleared';end if;
end $$;
select 'passed' as contact;
rollback;

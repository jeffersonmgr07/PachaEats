-- Synthetic customer, no committed orders or notifications.
begin;
set local lock_timeout='2s';
do $$
declare merchant uuid:=gen_random_uuid();sid uuid:=gen_random_uuid();pin text;u uuid:=gen_random_uuid(); b public.pe_businesses%rowtype; a uuid; req uuid:=gen_random_uuid();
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
 for item in select id from public.pe_products where available and business_id=b.id and name='La Clásica' loop
  begin
   lines=jsonb_build_array(jsonb_build_object('id',item.id,'qty',2,'extraIds','["v:simple"]'::jsonb));
   unit=(private.pe_price_line_qa(b.id,lines->0)->>'line_cents')::bigint;
   if unit>=2000 then exit;end if;
  exception when others then unit:=null;end;
 end loop;
 total=unit;
 update private.pe_riders_qa set online=false where online;
 if (public.pe_services_pilot()->b.id::text->>'delivery')::boolean then raise exception 'delivery without riders';end if;
 a:='00000000-0000-4000-8000-000000000000';
 begin perform public.pe_checkout_qa_reserve(b.id,a,lines,req,total);raise exception 'allowlist bypass';exception when insufficient_privilege then null;end;
 insert into private.pe_checkout_qa_testers values(u);
 begin perform public.pe_checkout_qa_reserve(b.id,a,lines,req,total);raise exception 'WhatsApp missing';exception when invalid_parameter_value then null;end;
 perform public.pe_customer_details_qa('{"first_names":"Cliente","last_names":"Piloto","whatsapp_country":"PE","whatsapp":"+51912345678"}');
 
 execute 'set local role authenticated';
 rid=public.pe_checkout_qa_reserve(b.id,a,lines,req,total);
 if rid is distinct from public.pe_checkout_qa_reserve(b.id,a,lines,req,total) then raise exception 'duplicate reservation';end if;
 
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
 if not exists(select from private.pe_orders_qa where id=oid and delivery_cents=0 and address_snapshot->>'service'='pickup' and fulfillment='own') then raise exception 'bad pickup';end if;
 select delivery_pin into pin from private.pe_orders_qa where id=oid;
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (merchant,merchant::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 insert into auth.sessions(id,user_id,created_at,updated_at) values(sid,merchant,now(),now());
 update private.pe_user_roles set role='merchant' where user_id=merchant;
 insert into private.pe_business_members(business_id,user_id,role) values(b.id,merchant,'manager');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',merchant,'session_id',sid,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 perform public.pe_services_pilot(b.id,false,true,null);
 if public.pe_services_pilot(b.id)->>'pickup'<>'true' then raise exception 'services';end if;
 perform public.pe_advance_order_qa(oid,'accept');
 perform public.pe_advance_order_qa(oid,'prepare');
 perform public.pe_advance_order_qa(oid,'ready');
 if (public.pe_advance_order_qa(oid,'deliver','bad')->>'ok')::boolean then raise exception 'accepted bad PIN';end if;
 perform public.pe_advance_order_qa(oid,'deliver',pin);
 execute 'reset role';
 if not exists(select from private.pe_checkout_qa_merchant_ledger where order_id=oid and net_cents=gross_cents-commission_cents-igv_cents and gross_cents=unit) then raise exception 'ledger';end if;
end $$;
select 'passed' as checkout;
rollback;

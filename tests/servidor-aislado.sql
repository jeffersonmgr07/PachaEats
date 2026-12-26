-- Run only in an empty disposable PostgreSQL instance.
create schema private;
create schema auth;
create role anon;
create role authenticated;
create function auth.uid() returns uuid language sql stable as $$ select current_setting('app.actor',true)::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select jsonb_build_object('aal',current_setting('app.aal',true)) $$;
create function public.pe_my_role() returns text language sql stable as $$ select current_setting('app.profile',true) $$;
create function private.pe_require_admin_qa() returns void language plpgsql stable as $$
begin if public.pe_my_role() is distinct from 'superadmin' then raise insufficient_privilege;end if;end $$;
create table public.pe_businesses(id uuid primary key,owner_id uuid);
create function private.pe_managed_business_ids() returns setof uuid language sql stable as $$
select id from public.pe_businesses where owner_id=auth.uid() and public.pe_my_role()='merchant' $$;
create table public.pe_categories(id uuid primary key default gen_random_uuid(),business_id uuid,name text,slug text unique,active boolean,sort_order integer);
create table public.pe_products(id uuid primary key default gen_random_uuid(),business_id uuid,category_id uuid references pe_categories on delete set null);
create table private.pe_policies_qa(status text,approved_by uuid,published_at timestamptz);
create table private.pe_riders_qa(user_id uuid primary key,display_name text,status text,online boolean,last_seen timestamptz,vehicle text,vehicle_brand text,vehicle_color text,vehicle_plate text);
create table public.pe_profiles(id uuid,display_name text);
create table private.pe_orders_qa(id uuid primary key default gen_random_uuid(),created_at timestamptz,status text,address_snapshot jsonb,pin_attempts int default 0,subtotal_cents int,delivery_cents int,accepted_at timestamptz,business_name text,fulfillment text,rider_id uuid,items jsonb,history jsonb,customer_id uuid,business_id uuid);
create table private.pe_restaurant_ratings_qa(order_id uuid,stars int,comment text);
create table private.pe_rider_ratings_qa(like private.pe_restaurant_ratings_qa);
create table private.pe_live_attempts(order_id uuid,method text,state text,cents int,created_at timestamptz,id uuid);
create table private.pe_finance_qa(order_id uuid,kind text,recipient uuid,commission_cents int,igv_cents int);
-- Stub only the pre-existing submission service.
create function public.pe_apply_pilot(text,text,text,text,text,jsonb) returns boolean language plpgsql as $$
begin insert into private.pe_riders_qa(user_id,vehicle,vehicle_plate,status) values(auth.uid(),$2,$3,'pending');return true;end $$;
alter table private.pe_finance_qa add column gross_cents integer, add column net_cents integer, add column delivered_at timestamptz, add column paid_simulated_at timestamptz, add column settlement_id uuid, add column week_start date;
create table private.pe_settlements_qa(id uuid primary key,status text);
alter table private.pe_orders_qa add column request_id uuid;
alter table private.pe_riders_qa add column whatsapp text;
create table private.pe_merchant_applications_qa(business_id uuid,phone text,review_status text,reviewed_at timestamptz);
create table private.pe_customer_details_qa(user_id uuid,whatsapp text,phone text);
create table private.pe_delivery_contact_pilot(customer_id uuid,request_id uuid,phone text);
create function private.pe_operational_session_ok_qa(uuid,uuid) returns boolean language sql as $$ select true $$;
begin;
\i /migrations/20261221215747_pe_produccion_politicas_catalogo_panel_vehiculos_conciliacion_contactos.sql
commit;
set app.actor='11111111-1111-1111-1111-111111111111';
set app.profile='merchant';
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); x uuid; y uuid;
begin
 begin
  insert into private.pe_policies_qa values('published',null,now());
  raise exception 'accepted policy without approval';
 exception when check_violation then null;end;
 insert into private.pe_policies_qa values('published',auth.uid(),now());
 insert into pe_businesses values (a,auth.uid()),(b,gen_random_uuid());
 perform public.pe_catalog_manage(a,'initialize',p_names=>array['Fruta','Pan','pan']);
 select id into strict x from pe_categories where name='Fruta';
 select id into strict y from pe_categories where name='Pan';
 insert into pe_products(business_id,category_id) values(a,x);
 begin
  perform public.pe_catalog_manage(b,'initialize',p_names=>array['Café']);
  raise exception 'foreign initialization';
 exception when insufficient_privilege then null;end;
 perform public.pe_catalog_manage(a,'delete',x,y);
 if not exists(select from pe_products where category_id=y) then raise exception 'lost product';end if;
 if public.pe_catalog_manage(a,'initialize',p_names=>array['Fruta'])<>0 then raise exception 'recreated category';end if;
end $test$;
set app.profile='customer';
do $test$
begin
 perform public.pe_rider_register_vehicle('Ana García','bike',null,'900000000','{"given":"Ana","family":"García"}','Marca','Rojo');
 update private.pe_riders_qa set status='approved' where user_id=auth.uid();
 perform set_config('app.profile','rider',true);
 perform public.pe_rider_vehicle_color('Marca','Azul');
 begin
  perform public.pe_rider_vehicle_color('Otra','Negro');
  raise exception 'brand changed';
 exception when raise_exception then if sqlerrm not like 'Usa Solicitar cambio%' then raise;end if;end;
 if not exists(select from private.pe_riders_qa where vehicle_color='Azul' and vehicle_brand='Marca') then raise exception 'invalid update';end if;
end $test$;
insert into private.pe_orders_qa(created_at,status,subtotal_cents,delivery_cents,address_snapshot)
values ('2026-12-21 04:59:59Z','delivered',100,0,'{}'),('2026-12-21 05:00Z','delivered',300,0,'{"service":"pickup"}'),('2026-12-22 05:00Z','delivered',200,0,'{}');
insert into private.pe_restaurant_ratings_qa select id,1,'Demora' from private.pe_orders_qa where subtotal_cents=300;
set app.profile='superadmin';
set app.aal='aal1';
set role authenticated;
do $test$
declare r jsonb;
begin
 begin perform public.pe_admin_period_qa();
 raise exception 'second factor not required';exception when insufficient_privilege then null;end;
 perform set_config('app.aal','aal2',true);
 r:=public.pe_admin_period_qa('2026-12-21','2026-12-21',p_summary=>true);
 if r->>'gross_sales_cents' is distinct from '300' then raise exception 'wrong Lima boundary %',r;end if;
 r:=public.pe_admin_period_qa(p_filter=>'review');
 if r->>'total' is distinct from '1' or r#>>'{rows,0,pickup_local}' is distinct from 'true' then raise exception 'wrong review %',r;end if;
end $test$;
reset role;
select 'Four migrations passed' as result;
update private.pe_orders_qa set business_id=auth.uid(),business_name='Local';
insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start)
select id,'merchant',business_id,subtotal_cents,30,5,subtotal_cents-35,'2021-01-04 04:59:59Z','2020-12-28' from private.pe_orders_qa;
insert into private.pe_live_attempts(order_id,cents,state) select id,subtotal_cents,'confirmed' from private.pe_orders_qa where subtotal_cents=300;
set app.aal='aal2';
do $test$
declare r jsonb;
begin
 r:=public.pe_admin_weekly_review();
 if jsonb_array_length(r)<>1 or r#>>'{0,week}' is distinct from '2020-S53' or r#>>'{0,scheduled}' is distinct from '2021-01-05' or r#>>'{0,net_cents}' is distinct from '265' or r#>>'{0,state}' is distinct from 'closed' then raise exception 'boundary %',r;end if;
 insert into private.pe_live_attempts(order_id,cents,state) select id,subtotal_cents,'confirmed' from private.pe_orders_qa where subtotal_cents=300;
 r:=public.pe_admin_weekly_review();
 if r#>>'{0,services}' is distinct from '1' or r#>>'{0,detail,0,reason}' is distinct from 'payment' then raise exception 'duplicate %',r;end if;
 update private.pe_finance_qa set paid_simulated_at=now();
 r:=public.pe_admin_weekly_review();
 if r#>>'{0,state}' is distinct from 'review' or r#>>'{0,detail,0,reason}' is distinct from 'legacy' then raise exception 'simulated %',r;end if;
 if public.pe_admin_weekly_review('2020-12-28')<>'[]'::jsonb then raise exception 'cursor';end if;
end $test$;
select 'Weekly review passed' as result;
do $test$
declare
 buyer uuid:=gen_random_uuid(); driver uuid:=auth.uid(); shop uuid; id1 uuid:=gen_random_uuid(); req uuid:=gen_random_uuid();
begin
 select id into strict shop from pe_businesses where owner_id=driver;
 insert into pe_profiles values(buyer,'Cliente');
 insert into private.pe_merchant_applications_qa values(shop,'+51900000001','approved',now());
 insert into private.pe_customer_details_qa values(buyer,'+51900000002',null);
 insert into private.pe_delivery_contact_pilot values(buyer,req,'+51900000003');
 update private.pe_riders_qa set whatsapp='+51900000004' where user_id=driver;
 insert into private.pe_orders_qa(id,business_id,customer_id,request_id,status,address_snapshot,history)
 values(id1,shop,buyer,req,'ready','{"service":"pickup"}',jsonb_build_array(jsonb_build_object('status','ready','at',now()-interval '59 seconds')));
 perform set_config('app.profile','merchant',true);
 if public.pe_active_contact(id1,'customer',true) is not null then raise exception 'premature access';end if;
 update private.pe_orders_qa set history=jsonb_build_array(jsonb_build_object('status','ready','at',now()-interval '60 seconds')) where id=id1;
 if public.pe_active_contact(id1,'customer',true)->>'phone' is distinct from '+51900000003' then raise exception 'temporary phone';end if;
 perform set_config('app.profile','customer',true);
 if public.pe_active_contact(id1,'merchant',true) is not null then raise exception 'unrelated buyer';end if;
 perform set_config('app.actor',buyer::text,true);
 if public.pe_active_contact(id1,'merchant',true)->>'phone' is distinct from '+51900000001' then raise exception 'store';end if;
 update private.pe_orders_qa set address_snapshot='{}',fulfillment='platform',rider_id=driver where id=id1;
 if public.pe_active_contact(id1,'rider',true) is not null then raise exception 'early rider';end if;
 perform set_config('app.actor',driver::text,true);
 perform set_config('app.profile','merchant',true);
 if public.pe_active_contact(id1,'rider',true)->>'phone' is distinct from '+51900000004' then raise exception 'assigned rider';end if;
 perform set_config('app.profile','rider',true);
 if public.pe_active_contact(id1,'merchant',true) is null then raise exception 'pickup contact';end if;
 update private.pe_orders_qa set status='on_the_way' where id=id1;
 if public.pe_active_contact(id1,'customer')->>'phone' is not null then raise exception 'premature disclosure';end if;
 if public.pe_active_contact(id1,'customer',true)->>'phone' is distinct from '+51900000003' then raise exception 'delivery contact';end if;
 update private.pe_orders_qa set rider_id=gen_random_uuid() where id=id1;
 if public.pe_active_contact(id1,'customer',true) is not null then raise exception 'old rider';end if;
 update private.pe_orders_qa set status='cancelled',rider_id=driver where id=id1;
 if public.pe_active_contact(id1,'customer',true) is not null then raise exception 'cancelled';end if;
end $test$;
select 'Contact rules passed' as result;
create table public.pe_payout_accounts(bank_name text,bank_holder text,cci text,yape_number text,plin_number text,business_id uuid);
create table private.pe_rider_payout_qa(bank_name text,bank_holder text,cci text,yape text,plin text,user_id uuid);
create schema cron;
create function cron.schedule(text,text,text) returns int language sql as $$ select 1 $$;
alter table private.pe_live_attempts add customer_id uuid, add business_id uuid,add provider_id text,add payment_ref text;
alter table private.pe_orders_qa add commission_bps int;
create table private.pe_live_mp_events(provider_id text,external_ref uuid,credited boolean,needs_review boolean,provider_state text,seller text,payment_id text,amount_cents bigint);
\i /migrations/20261221220725_pe_cierre_semanal.sql
begin;
set local app.profile='superadmin';
set local app.aal='aal2';
do $$
declare shop uuid:=gen_random_uuid();buyer uuid:=gen_random_uuid();driver uuid:=gen_random_uuid();oid uuid:=gen_random_uuid();a uuid:=gen_random_uuid();b uuid;d uuid;
 img text:=encode(decode('ffd8ff'||repeat('00',110)||'ffd9','hex'),'base64');
begin
 if private.pe_weekly_close()<>0 then raise exception 'legacy';end if;
 insert into private.pe_orders_qa(id,business_id,customer_id,rider_id,status,subtotal_cents,delivery_cents,commission_bps,fulfillment)
 values(oid,shop,buyer,driver,'delivered',2000,690,1000,'platform');
 insert into private.pe_live_attempts(id,order_id,customer_id,business_id,method,state,cents,provider_id,payment_ref)
 values(a,oid,buyer,shop,'yape','confirmed',2690,'order','mercadopago:pmt');
 insert into private.pe_live_mp_events values('order',a,true,false,'processed','seller','pmt',2691);
 insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start)
 values(oid,'merchant',shop,2000,200,36,1764,'2021-01-04 04:59:59Z','2020-12-28'),(oid,'rider',driver,690,50,9,631,'2021-01-04 04:59:59Z','2020-12-28');
 if private.pe_weekly_close()<>0 then raise exception 'mismatch';end if;
 update private.pe_live_mp_events set amount_cents=2690;
 if private.pe_weekly_close()<>2 then raise exception 'missing';end if;
 if private.pe_weekly_close()<>0 then raise exception 'replay';end if;
 select id into b from private.pe_weekly where kind='merchant';
 select id into d from private.pe_weekly where kind='rider';
 if public.pe_transfer_destination(d) is not null then raise exception 'missing destination';end if;
 begin update private.pe_finance_qa set paid_simulated_at=now() where order_id=oid;raise exception 'legacy write' using errcode='XX000';exception when raise_exception then null;end;
 if jsonb_array_length(public.pe_my_batches(true))<>2 then raise exception 'admin';end if;
 update private.pe_live_mp_events set needs_review=true;
 begin perform public.pe_transfer_record(b,1764,'OP-001',img);raise exception 'dispute' using errcode='XX000';exception when raise_exception then null;end;
 update private.pe_live_mp_events set needs_review=false;
 perform public.pe_transfer_record(b,1764,'OP-001',img);
 perform public.pe_transfer_record(b,1764,'OP-001',img);
 begin perform public.pe_transfer_record(d,631,'OP-002',img);raise exception 'duplicate' using errcode='XX000';exception when raise_exception then null;end;
 if (select count(*) from private.pe_transfer)<>1 then raise exception 'double';end if;
 perform set_config('app.profile','rider',true);
 perform set_config('app.actor',driver::text,true);
 if jsonb_array_length(public.pe_my_batches())<>1 then raise exception 'privacy';end if;
 begin perform public.pe_transfer_receipt(b); raise exception 'leak';exception when insufficient_privilege then null;end;
end $$;
rollback;
select 'Weekly batches passed';
create role service_role;
alter table private.pe_live_attempts add request_id uuid,add snapshot jsonb,alter column created_at set default now(),alter column id set default gen_random_uuid(),alter column state set default 'claimed';
alter table private.pe_orders_qa add delivery_mode text,add delivery_pin text;
alter table public.pe_businesses add name text,add status text,add public_address text,add district text,add pickup_lat numeric,add pickup_lng numeric,add delivery_mode text;
alter table private.pe_customer_details_qa add whatsapp_country text;
alter table public.pe_products add name text,add available boolean,add price_cents int,add option_groups jsonb;
create table public.pe_shared_extras(id uuid,label text,available boolean,price_cents int,business_id uuid,scope text,product_ids uuid[]);
create table public.pe_addresses(id uuid,user_id uuid,label text,address text,reference text,district text,latitude numeric,longitude numeric);
create table private.pe_checkout_qa_reservations(customer_id uuid,request_id uuid,order_id uuid,paid_at timestamptz,business_id uuid,total_cents bigint);
create table private.pe_izipay_cart_qa_reservations(like private.pe_checkout_qa_reservations);
create view public.pe_business_open_state as select id,true is_open_now from public.pe_businesses;
create function private.pe_valid_whatsapp_qa(text,text) returns boolean language sql as $$select true$$;
create function private.pe_generate_pin_qa() returns text language sql as $$select '1111'$$;
create function public.pe_services_pilot() returns jsonb language sql as $$select jsonb_object_agg(id::text,'{"pickup":true,"delivery":true}'::jsonb) from public.pe_businesses$$;
create function public.pe_quote_delivery_qa(uuid,uuid) returns jsonb language sql as $$select '{"status":"estimated","fee_cents":690,"is_open":true,"delivery_configured":true}'::jsonb$$;
CREATE OR REPLACE FUNCTION public.pe_live_claim(p_customer uuid, p_business uuid, p_request uuid, p_method text, p_cents bigint, p_snapshot jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_live_attempts%rowtype;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_customer::text,0));
 select * into r from private.pe_live_attempts where customer_id=p_customer
   and (request_id=p_request or state in ('claimed','pending','credited','review'))
   order by (request_id=p_request) desc limit 1 for update;
 if found then
   return jsonb_build_object('id',r.id,'method',r.method,'state',r.state,'start',false,'order',r.order_id);
 end if;
 insert into private.pe_live_attempts(customer_id,business_id,request_id,method,cents,snapshot)
 values(p_customer,p_business,p_request,p_method,p_cents,p_snapshot) returning * into r;
 return jsonb_build_object('id',r.id,'method',r.method,'state',r.state,'start',true);
end $function$
;
CREATE OR REPLACE FUNCTION private.pe_price_line_qa(p_business uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare p public.pe_products%rowtype; g jsonb; o jsonb; x text; ids text[]; opts jsonb:='[]'; n int; qty int; extra bigint:=0; e public.pe_shared_extras%rowtype; found_ids text[]:='{}';
begin
 if jsonb_typeof(p_line) is distinct from 'object' or coalesce(p_line->>'qty','') !~ '^[1-9][0-9]?$' or jsonb_typeof(p_line->'extraIds') is distinct from 'array' then raise exception 'Cantidad u opciones inválidas';end if;
 qty=(p_line->>'qty')::int;
 if jsonb_array_length(p_line->'extraIds')>100 then raise exception 'Demasiadas opciones';end if;
 select coalesce(array_agg(value),'{}') into ids from jsonb_array_elements_text(p_line->'extraIds');
 if (select count(distinct v) from unnest(ids) v)<>cardinality(ids) then raise exception 'Opciones duplicadas';end if;
 select * into p from public.pe_products where id=(p_line->>'id')::uuid and business_id=p_business and available and (category_id is null or exists(select 1 from public.pe_categories c where c.id=category_id and c.active));
 if not found then raise exception 'Plato no disponible';end if;
 for g in select value from jsonb_array_elements(p.option_groups) loop
 n=0;
 for o in select value from jsonb_array_elements(g->'options') loop
 if (o->>'id')=any(ids) then n=n+1;extra=extra+(o->>'price_cents')::int;found_ids=array_append(found_ids,o->>'id');opts=opts||jsonb_build_array(jsonb_build_object('label',(g->>'label')||': '||(o->>'label'),'price_cents',(o->>'price_cents')::int));end if;
 end loop;
 if n<(g->>'min')::int or n>(g->>'max')::int then raise exception 'Completa las opciones obligatorias';end if;
 end loop;
 foreach x in array ids loop
 if x=any(found_ids) then continue;end if;
 if x !~ '^[0-9a-fA-F-]{36}$' then raise exception 'Opción no disponible';end if;
 select * into e from public.pe_shared_extras where id=x::uuid and business_id=p_business and available and (scope='all' or (scope='selected' and p.id=any(product_ids)));
 if not found then raise exception 'Complemento no disponible';end if;
 extra=extra+e.price_cents;opts=opts||jsonb_build_array(jsonb_build_object('label',e.label,'price_cents',e.price_cents));
 end loop;
 return jsonb_build_object('id',p.id,'name',p.name,'qty',qty,'unit_cents',p.price_cents+extra,'line_cents',(p.price_cents+extra)*qty,'options',opts);
end $function$
;
\i /migrations/20261222044738_pe_carrito_yape.sql
create trigger guard_order before insert on private.pe_orders_qa for each row execute function private.pe_checkout_qa_guard();
create trigger sync_order after insert or update on private.pe_live_mp_events for each row execute function private.pe_sync_live_pickup();
begin;
set local app.profile='customer';
do $$
declare buyer uuid:=gen_random_uuid();shop uuid:=gen_random_uuid();product uuid:=gen_random_uuid();addr uuid:=gen_random_uuid();req uuid:=gen_random_uuid();lines jsonb;nonce uuid;claim jsonb;attempt uuid;
begin
 perform set_config('app.actor',buyer::text,true);
 insert into public.pe_businesses(id,name,status,delivery_mode) values(shop,'Local','active','platform');
 insert into private.pe_customer_details_qa(user_id,whatsapp) values(buyer,'+51900000001');
 insert into private.pe_merchant_applications_qa(business_id,review_status) values(shop,'approved');
 insert into public.pe_addresses(id,user_id) values(addr,buyer);
 insert into public.pe_products(id,business_id,name,available,price_cents,option_groups) values(product,shop,'Plato',true,1000,'[{"min":1,"max":1,"label":"Sabor","options":[{"label":"Extra","id":"one","price_cents":125}]}]');
 lines:=jsonb_build_array(jsonb_build_object('id',product,'qty',2,'extraIds',jsonb_build_array('one')));
 begin perform public.pe_cart_quote(shop,addr,lines,req,2250,'+51900000001');raise exception 'fee bypass' using errcode='XX000';exception when raise_exception then null;end;
 begin perform public.pe_cart_quote(shop,addr,jsonb_set(lines,'{0,extraIds}','[]'),req,2690,'+51900000001');raise exception 'option bypass' using errcode='XX000';exception when raise_exception then null;end;
 insert into private.pe_test_shops(business_id) values(shop);
 begin perform public.pe_cart_quote(shop,addr,lines,req,2940,'+51900000001');raise exception 'test shop charged';exception when no_data_found then null;end;
 delete from private.pe_test_shops where business_id=shop;
 nonce:=public.pe_cart_quote(shop,addr,lines,req,2940,'+51900000001');
 claim:=public.pe_claim_yape_cart(buyer,req,nonce);
 if claim->>'cents' is distinct from '2940' or claim->>'start' is distinct from 'true' then raise exception 'amount';end if;
 if public.pe_claim_yape_cart(buyer,req,nonce)->>'start' is distinct from 'false' then raise exception 'duplicate';end if;
 attempt:=(claim->>'id')::uuid;
 insert into private.pe_live_mp_events values('order2',attempt,false,false,'processing','seller','pmt2',2940);
 if exists(select from private.pe_orders_qa where request_id=req) then raise exception 'early order';end if;
 update private.pe_live_mp_events set credited=true,provider_state='processed' where external_ref=attempt;
 update private.pe_live_mp_events set credited=true where external_ref=attempt;
 if (select count(*) from private.pe_orders_qa where request_id=req and delivery_cents=690 and subtotal_cents=2250 and fulfillment='platform')<>1 then raise exception 'bad delivery';end if;
 req:=gen_random_uuid();
 nonce:=public.pe_cart_quote(shop,'00000000-0000-4000-8000-000000000000',lines,req,2250,null);
 claim:=public.pe_claim_yape_cart(buyer,req,nonce);
 insert into private.pe_live_mp_events values('order3',(claim->>'id')::uuid,true,false,'processed','seller','pmt3',2250);
 if (select count(*) from private.pe_orders_qa where request_id=req and delivery_cents=0 and subtotal_cents=2250 and fulfillment='own')<>1 then raise exception 'bad pickup';end if;
end $$;
rollback;
\i /rollback/carrito_yape.sql
select 'Yape cart passed';
create table public.pe_delivery_config_qa(id int primary key,enabled boolean,fee_cents int,radius_m int,rider_radius_m int,updated_at timestamptz);
insert into public.pe_delivery_config_qa values(1,true,690,5000,7000,now());
create table private.pe_admin_audit_qa(actor_id uuid, action text,reason text,details jsonb);
create table private.pe_rider_declined_qa(order_id uuid,rider_id uuid,primary key(order_id,rider_id));
create table private.pe_push_devices_qa(id uuid,user_id uuid);
create table private.pe_rider_push_jobs_qa(order_id uuid,device_id uuid,finished_at timestamptz,next_at timestamptz,attempts int,sent_count int,last_result text,lease_id uuid,lease_until timestamptz);
alter table private.pe_orders_qa add dispatch_restarted_at timestamptz,add rider_assigned_at timestamptz,add pickup_pin text,add pickup_pin_attempts int,add pickup_pin_reset_at timestamptz;
create function private.pe_distance_m(numeric,numeric,numeric,numeric) returns double precision language sql as $$select 3500::float8$$;
\i /migrations/20261222045112_pe_tarifas_reasignacion.sql
\i /migrations/20261226183459_pe_medios_km.sql
begin;
set local app.profile='superadmin';
set local app.aal='aal2';
do $$
declare oid uuid; driver uuid:=gen_random_uuid();a uuid:=gen_random_uuid();b uuid:=gen_random_uuid();
begin
 if (select price_mode from public.pe_delivery_config_qa where id=1) is distinct from 'half_started' then raise exception 'mode';end if;
 if public.pe_route_fee(3000,690,3000,100,'started')<>690 or public.pe_route_fee(3001,690,3000,100,'started')<>790
 or public.pe_route_fee(3500,690,3000,100,'started')<>790 or public.pe_route_fee(4000,690,3000,100,'started')<>790
 or public.pe_route_fee(5000,690,3000,100,'started')<>890 or public.pe_route_fee(3500,690,3000,100,'proportional')<>740 or public.pe_route_fee(5000,690,3000,100,'flat')<>690 then raise exception 'distance';end if;
 perform public.pe_admin_route_qa(true,690,5000,7000,'Tarifa por distancia',3000,100,'started');
 if (select count(*) from private.pe_admin_audit_qa)<>1 then raise exception 'audit';end if;
 perform set_config('app.profile','customer',true);
 insert into public.pe_addresses(id,user_id,latitude,longitude,district) values(a,auth.uid(),1,1,'Pachacámac');
 insert into public.pe_businesses(id,status,district,delivery_mode,pickup_lat,pickup_lng) values(b,'active','Pachacámac','platform',2,2);
 if public.pe_quote_delivery_qa(b,a)->>'fee_cents' is distinct from '790' then raise exception 'quote';end if;
 perform set_config('app.profile','superadmin',true);
 perform public.pe_admin_route_qa(true,690,5000,7000,'Medios kilómetros',3000,100,'half_started');
 perform set_config('app.profile','customer',true);
 if public.pe_quote_delivery_qa(b,a)->>'fee_cents' is distinct from '740' then raise exception 'half quote';end if;
 begin perform public.pe_admin_route_qa(true,690,5000,7000,'Tarifa por distancia',3000,100,'started');raise exception 'authorization';exception when insufficient_privilege then null;end;
 select id into oid from private.pe_orders_qa limit 1;
 update private.pe_orders_qa set rider_id=driver,status='ready',fulfillment='platform',address_snapshot='{"service":"delivery"}',pickup_pin='1111' where id=oid;
 update private.pe_orders_qa set rider_id=null where id=oid;
 if not exists(select from private.pe_orders_qa where id=oid and pickup_pin<>'1111' and dispatch_restarted_at is not null)
 or not exists(select from private.pe_rider_declined_qa where order_id=oid and rider_id=driver) then raise exception 'release';end if;
 update private.pe_orders_qa set rider_id=driver,status='picked_up' where id=oid;
 begin update private.pe_orders_qa set rider_id=null where id=oid;raise exception 'custody' using errcode='XX000';exception when raise_exception then null;end;
end $$;
rollback;
select 'Dispatch passed';
alter table private.pe_orders_qa add pickup_snapshot jsonb;
alter table private.pe_rider_ratings_qa add rider_id uuid;
create function private.pe_owned_business_ids() returns setof uuid language sql as $$ select id from public.pe_businesses where owner_id=auth.uid() $$;
\i /migrations/20261222045352_pe_ingresos_catalogo.sql
alter table public.pe_businesses add slug text;
create table private.pe_checkout_qa_testers(user_id uuid primary key);
\i /migrations/20261226212245_pe_catalogo_privado.sql
begin;
do $$
declare shop uuid:=gen_random_uuid();tester uuid:=gen_random_uuid();other_user uuid:=gen_random_uuid();
begin
 perform set_config('app.actor',tester::text,true);perform set_config('app.profile','customer',true);
 insert into public.pe_businesses(id,name,slug,status) values(shop,'Local','jijunas','active');
 insert into private.pe_test_shops(business_id) values(shop);
 insert into private.pe_checkout_qa_testers values(tester);
 update private.pe_orders_qa set business_id=shop,customer_id=tester,status='delivered' where id=(select id from private.pe_orders_qa limit 1);
 if public.pe_live_services()?shop::text then raise exception 'empty';end if;
 insert into public.pe_products(business_id,name,available,price_cents) values(shop,'Plato',true,2000);
 if (public.pe_live_services()->(shop::text)->>'preview_only') is distinct from 'true' then raise exception 'preview';end if;
 perform set_config('app.actor',other_user::text,true);
 if public.pe_live_services()?shop::text or private.pe_service_catalog(null,null)?shop::text then raise exception 'leak';end if;
 if has_function_privilege('authenticated','private.pe_service_catalog(uuid,text)','execute') then raise exception 'caller';end if;
 perform set_config('app.actor',tester::text,true);
 update public.pe_delivery_config_qa set enabled=false;
 if public.pe_live_services()?shop::text then raise exception 'paused';end if;
end $$;
rollback;
select 'Private catalog passed';
begin;
do $$
declare shop uuid:=gen_random_uuid();driver uuid:=gen_random_uuid();
begin
 insert into public.pe_businesses(id,owner_id,name,status) values(shop,auth.uid(),'Local','active');
 insert into private.pe_merchant_applications_qa(business_id,review_status) values(shop,'approved');
 if not(public.pe_live_services()?shop::text) then raise exception 'missing shop';end if;
 insert into private.pe_test_shops(business_id) values(shop);
 if public.pe_live_services()?shop::text then raise exception 'test shop visible';end if;
 if public.pe_merchant_income(shop,'all')->>'paid_cents' is distinct from '0' then raise exception 'legacy';end if;
 insert into private.pe_riders_qa(user_id,status) values(driver,'approved');
 perform set_config('app.actor',driver::text,true);
 perform set_config('app.profile','rider',true);
 if public.pe_rider_income('all')->>'pending_cents' is distinct from '0' then raise exception 'debt';end if;
 begin perform public.pe_merchant_income(shop,'all');raise exception 'access';exception when insufficient_privilege then null;end;
end $$;
rollback;
alter table private.pe_admin_audit_qa add target_id uuid;
alter table private.pe_orders_qa add updated_at timestamptz,add rider_requested_at timestamptz;
alter table private.pe_push_devices_qa add enabled boolean, add token text, add app_role text,add session_id uuid,add updated_at timestamptz;
create table private.pe_user_roles(user_id uuid,role text);
create table private.pe_business_members(business_id uuid,user_id uuid,role text);
create table auth.sessions(id uuid,user_id uuid,not_after timestamptz);
\i /migrations/20261226172351_pe_avisos_operacion.sql
\i /migrations/20261226173005_pe_aviso_semanal.sql
begin;
do $$ 
declare u uuid:=gen_random_uuid();s uuid:=gen_random_uuid();o uuid:=gen_random_uuid();j jsonb;b uuid:=gen_random_uuid();
begin
 insert into auth.sessions values(s,u,null);
 insert into private.pe_user_roles values(u,'customer');
 insert into private.pe_push_devices_qa(id,user_id,enabled,token,app_role,session_id,updated_at) values(gen_random_uuid(),u,true,'fake','customer',s,now());
 select id into strict o from private.pe_orders_qa limit 1; update private.pe_orders_qa set customer_id=u,status='preparing',address_snapshot=jsonb_build_object('service','pickup') where id=o;
 update private.pe_orders_qa set status='ready' where id=o;
 update auth.sessions set not_after=now()-interval '1 day';
 if public.pe_notice_claim()<>'[]' then raise exception 'expired';end if;
 update auth.sessions set not_after=null;
 j:=public.pe_notice_claim();
 if jsonb_array_length(j)<>1 or j->0->>'kind'<>'pickup_ready' or public.pe_notice_claim()<>'[]' then raise exception 'lease';end if;
 perform public.pe_notice_finish((j->0->>'id')::uuid,(j->0->>'lease')::uuid);
 update private.pe_orders_qa set status='ready',updated_at=now()-interval '15 minutes' where id=o;
 perform private.pe_watch_orders();perform private.pe_watch_orders();
 perform set_config('app.profile','customer',true);
 begin perform public.pe_watch_list();raise exception 'permissions';exception when insufficient_privilege then null;end;
 perform set_config('app.profile','superadmin',true);
 if (select count(*) from private.pe_incidents where order_id=o)<>1 then raise exception 'incident duplicate';end if;
 perform public.pe_watch_list((select id from private.pe_incidents where order_id=o),'Resuelto en tienda');
 if exists(select from private.pe_incidents where order_id=o and closed is null) then raise exception 'resolution';end if;
 update private.pe_push_devices_qa set app_role='rider' where user_id=u;
 update private.pe_user_roles set role='rider' where user_id=u;
 insert into private.pe_weekly(id,kind,recipient,monday,net) values(b,'rider',u,current_date,100);
 insert into private.pe_transfer(batch,recorded_by,operation,proof) values(b,u,'DEMO1','fake');
 if public.pe_notice_claim()->0->>'kind' is distinct from 'payment_recorded' then raise exception 'transfer';end if;
 insert into private.pe_business_members values(o,u,'owner');
 update private.pe_push_devices_qa set app_role='merchant' where user_id=u;
 update private.pe_user_roles set role='merchant' where user_id=u;
 insert into private.pe_weekly(kind,recipient,monday,net) values('merchant',o,current_date,100) returning id into b;
 insert into private.pe_transfer(batch,recorded_by,operation,proof) values(b,u,'DEMO2','fake2');
 j:=public.pe_notice_claim()->0;
 if j->>'net_cents' is distinct from '100' or j->>'week' is distinct from to_char(current_date,'IYYY-"S"IW') or j->>'role' is distinct from 'merchant' then raise exception 'merchant transfer';end if;
 if has_function_privilege('authenticated','public.pe_notice_claim()','execute') then raise exception 'privilege';end if;
end $$;
rollback;
select 'Notices passed';
-- Deployed support RPCs, disposable fixtures only.
begin;
create table private.pe_support_qa(id uuid primary key default gen_random_uuid(),customer_id uuid,order_id uuid,subject text,status text default 'open',created_at timestamptz default now(),updated_at timestamptz default now(),request_type text,category text);
create table private.pe_support_messages_qa(id bigint generated always as identity,ticket_id uuid,sender text,body text,created_at timestamptz default clock_timestamp());
create table private.pe_notifications_qa(user_id uuid,message text);
CREATE OR REPLACE FUNCTION private.pe_support_create_qa(p_subject text, p_body text, p_order uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); t uuid;
begin
if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
if coalesce(char_length(btrim(p_subject)),0) not between 5 and 100 or coalesce(char_length(btrim(p_body)),0) not between 5 and 2000 then raise exception 'Completa asunto y mensaje';end if;
if p_order is not null and not exists(select 1 from private.pe_orders_qa where id=p_order and customer_id=u) then raise exception 'Pedido no autorizado' using errcode='42501';end if;
perform pg_advisory_xact_lock(hashtextextended(u::text,42));
if (select count(*) from private.pe_support_qa where customer_id=u and created_at>now()-interval '1 hour')>=5 then raise exception 'Límite temporal de solicitudes';end if;
insert into private.pe_support_qa(customer_id,order_id,subject) values(u,p_order,btrim(p_subject)) returning id into t;
insert into private.pe_support_messages_qa(ticket_id,sender,body) values(t,'customer',btrim(p_body));return t;end $function$
;
CREATE OR REPLACE FUNCTION private.pe_support_list_qa(p_ticket uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); role_name text:=public.pe_my_role();
begin
if u is null or coalesce(role_name,'') not in ('customer','superadmin') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
if p_ticket is null then return (select coalesce(jsonb_agg(to_jsonb(x) order by updated_at desc),'[]'::jsonb) from (select t.id,t.subject,t.status,t.order_id,t.created_at,t.updated_at,t.request_type,t.category,case when role_name='superadmin' then p.display_name else null end as customer_name from private.pe_support_qa t join public.pe_profiles p on p.id=t.customer_id where role_name='superadmin' or t.customer_id=u order by t.updated_at desc limit 100)x);end if;
if not exists(select 1 from private.pe_support_qa t where t.id=p_ticket and (role_name='superadmin' or t.customer_id=u)) then raise exception 'Solicitud no disponible' using errcode='42501';end if;
return jsonb_build_object('ticket',(select to_jsonb(t)-'customer_id' from private.pe_support_qa t where id=p_ticket),'messages',(select coalesce(jsonb_agg(to_jsonb(m)-'ticket_id' order by created_at,id),'[]'::jsonb) from private.pe_support_messages_qa m where ticket_id=p_ticket));end $function$
;
CREATE OR REPLACE FUNCTION private.pe_support_reply_qa(p_ticket uuid, p_body text, p_close boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); role_name text:=public.pe_my_role(); t private.pe_support_qa%rowtype;
begin
if u is null or coalesce(role_name,'') not in ('customer','superadmin') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
select * into t from private.pe_support_qa where id=p_ticket and (role_name='superadmin' or customer_id=u) for update;
if not found then raise exception 'Solicitud no disponible' using errcode='42501';end if;
if t.status='closed' then raise exception 'Solicitud cerrada';end if;
if p_close and role_name<>'superadmin' then raise exception 'Solo administración cierra solicitudes' using errcode='42501';end if;
if coalesce(char_length(btrim(p_body)),0) not between 5 and 2000 then raise exception 'Mensaje de 5 a 2000 caracteres';end if;
if (select count(*) from private.pe_support_messages_qa where ticket_id=p_ticket)>=100 then raise exception 'Límite de mensajes de esta solicitud';end if;
insert into private.pe_support_messages_qa(ticket_id,sender,body) values(p_ticket,case when role_name='superadmin' then 'admin' else 'customer' end,btrim(p_body));
update private.pe_support_qa set status=case when p_close then 'closed' when role_name='superadmin' then 'answered' else 'open' end,updated_at=now() where id=p_ticket;
if role_name='superadmin' then insert into private.pe_notifications_qa(user_id,message) values(t.customer_id,'Soporte: respuesta a tu solicitud «'||t.subject||'».');insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(u,'support_reply',p_ticket,case when p_close then 'Respuesta y cierre' else 'Respuesta de soporte' end);end if;
return jsonb_build_object('ok',true);end $function$
;
CREATE OR REPLACE FUNCTION public.pe_support_classified_qa(p_subject text, p_body text, p_order uuid, p_type text, p_category text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t uuid;
begin
if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
if p_type is null or p_type not in ('solicitud','consulta','queja','reclamo','sugerencia') or p_category is null or p_category not in ('Pedido no recibido','Pedido incompleto','Pedido equivocado','Pedido cancelado o rechazado','Demora del pedido','Modificar o cancelar pedido','Problema con PIN de entrega','Estado o seguimiento','Mala atención del restaurante','Calidad o temperatura de alimentos','Producto en mal estado o higiene','Ingredientes, alérgenos o restricciones','Producto diferente a lo anunciado','Precios o disponibilidad incorrectos','Problemas con variantes o complementos','Demora en la entrega','Conducta del repartidor','Entrega en dirección incorrecta','Pedido dañado o derramado','Cobro adicional o propina','Cobertura, dirección o GPS','Incidente de seguridad','Cobro incorrecto o duplicado','Pago rechazado o pendiente','Reembolso o devolución','Comprobante de pago','Tarifa de envío o descuentos','Métodos de pago','Registro o acceso','Contraseña o correo','Datos personales o privacidad','Error de aplicación','Notificaciones','Favoritos o carrito','Eliminar mi cuenta','Cupón o promoción','Sugerencia de mejora','Nuevo restaurante o zona','Consulta general','Otro motivo') then raise exception 'Selecciona tipo y motivo'; end if;
t:=private.pe_support_create_qa(p_subject,p_body,p_order);
update private.pe_support_qa set request_type=p_type,category=p_category where id=t and customer_id=auth.uid();
return t;
end $function$
;
CREATE OR REPLACE FUNCTION public.pe_support_reply_qa(p_ticket uuid, p_body text, p_close boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.pe_support_reply_qa(p_ticket,p_body,p_close) $function$
;
CREATE OR REPLACE FUNCTION public.pe_support_list_qa(p_ticket uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.pe_support_list_qa(p_ticket) $function$
;
do $$
declare client uuid:=gen_random_uuid();admin uuid:=gen_random_uuid();ticket uuid;j jsonb;
begin
 insert into public.pe_profiles(id,display_name) values(client,'Cliente');
 perform set_config('app.profile','customer',true);perform set_config('app.actor',client::text,true);
 ticket:=public.pe_support_classified_qa('Avisos','Revisar estado',null,'consulta','Notificaciones');
 begin perform public.pe_support_reply_qa(ticket,'Cerrando',true);raise exception 'customer closure';exception when insufficient_privilege then null;end;
 perform set_config('app.actor',gen_random_uuid()::text,true);
 begin perform public.pe_support_list_qa(ticket);raise exception 'leak';exception when insufficient_privilege then null;end;
 perform set_config('app.actor',admin::text,true);perform set_config('app.profile','superadmin',true);
 if public.pe_support_list_qa()->0->>'category' is distinct from 'Notificaciones' then raise exception 'inbox';end if;
 perform public.pe_support_reply_qa(ticket,'Respondido',false);
 perform set_config('app.actor',client::text,true);perform set_config('app.profile','customer',true);
 perform public.pe_support_reply_qa(ticket,'Confirmado',false);
 perform set_config('app.actor',admin::text,true);perform set_config('app.profile','superadmin',true);
 perform public.pe_support_reply_qa(ticket,'Cierre confirmado',true);
 perform set_config('app.actor',client::text,true);perform set_config('app.profile','customer',true);
 j:=public.pe_support_list_qa(ticket);
 if j->'ticket'->>'status' is distinct from 'closed' or jsonb_array_length(j->'messages')<>4 or (select count(*) from private.pe_notifications_qa where user_id=client)<>2 or (select count(*) from private.pe_admin_audit_qa where target_id=ticket)<>2 then raise exception 'timeline';end if;
end $$;
rollback;
select 'Support passed';
\i /rollback/avisos_operacion.sql
\i /rollback/catalogo_privado.sql
\i /rollback/ingresos_catalogo.sql
select 'Income tests passed';\i /rollback/produccion_20261221.sql
do $verify$
begin
 if (select count(*) from private.pe_category_initialization)<>1 or
    (select count(*) from private.pe_finance_qa)<>3 or
    (select count(*) from private.pe_policies_qa)<>1 or
    (select count(*) from public.pe_products)<>1 or
    to_regprocedure('public.pe_admin_weekly_review(date)') is not null then
  raise exception 'rollback verification failed';
 end if;
end $verify$;
select 'Rollback passed' as result;

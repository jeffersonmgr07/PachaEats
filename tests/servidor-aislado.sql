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
\i /rollback/produccion_20261221.sql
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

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
\i /migrations/20261221060000_pe_policies_require_approval.sql
\i /migrations/20261221143000_pe_catalog_by_store.sql
\i /migrations/20261221170000_pe_admin_period.sql
\i /migrations/20261221171000_pe_vehicle_profile.sql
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

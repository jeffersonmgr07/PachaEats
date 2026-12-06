alter table private.pe_riders_qa add column review_started_at timestamptz, add column observation text;
CREATE OR REPLACE FUNCTION private.pe_rider_me_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u;
 if not found then return jsonb_build_object('status','not_registered');end if;
 return jsonb_build_object('status',r.status,'name',r.display_name,'vehicle',r.vehicle,'plate',r.vehicle_plate,'submitted_at',r.created_at,'review_started_at',r.review_started_at,'reviewed_at',r.reviewed_at,'observation',r.observation,'online',r.online and coalesce(r.last_seen>now()-interval '2 minutes',false),'last_seen',r.last_seen,'role',public.pe_my_role());
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_review_qa(p_user uuid, p_approve boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_riders_qa%rowtype;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 if p_approve is null then raise exception 'Decisión requerida';end if;
 select * into r from private.pe_riders_qa where user_id=p_user for update;
 if not found or r.status<>'pending' then raise exception 'Solicitud no pendiente';end if;
 if not exists(select 1 from private.pe_user_roles where user_id=p_user and role='customer') then raise exception 'La cuenta ya tiene otro rol';end if;
 if p_approve and r.observation is not null then raise exception 'El repartidor debe subsanar la observación';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),review_started_at=coalesce(review_started_at,now()) where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_applications_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',user_id,'name',display_name,'vehicle',vehicle,'plate',vehicle_plate,'review_started_at',review_started_at,'observation',observation,'status',status,'created_at',created_at) order by created_at desc),'[]'::jsonb) from (select * from private.pe_riders_qa order by created_at desc limit 100) r);
end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_vehicle_qa(p_name text, p_vehicle text, p_plate text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; plate text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_vehicle is null or p_vehicle not in ('bike','motorcycle','car','walk') or coalesce(char_length(btrim(p_name)),0) not between 2 and 80 then raise exception 'Revisa el nombre y medio de transporte';end if;
 if p_vehicle in ('motorcycle','car') then
 plate=upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'));
 if plate !~ '^[A-Z0-9]{5,8}$' then raise exception 'Ingresa una placa válida de 5 a 8 caracteres alfanuméricos';end if;
 end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found then
 if public.pe_my_role() is distinct from 'customer' then raise exception 'Cuenta no autorizada' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle,vehicle_plate) values(u,btrim(p_name),p_vehicle,plate);
 elsif r.status='pending' and public.pe_my_role()='customer' then
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,observation=null where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null and p_vehicle=r.vehicle then
 update private.pe_riders_qa set vehicle_plate=plate where user_id=u;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
end $function$;
create function private.pe_rider_review_stage_qa(p_user uuid,p_note text default null) returns jsonb language plpgsql security definer set search_path='' as $$
begin perform private.pe_require_admin_qa();if p_note is not null and char_length(btrim(p_note)) not between 5 and 300 then raise exception 'Observación de 5 a 300 caracteres';end if;
update private.pe_riders_qa set review_started_at=coalesce(review_started_at,now()),observation=nullif(btrim(p_note),'') where user_id=p_user and status='pending';if not found then raise exception 'Solicitud no pendiente';end if;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'rider_review',p_user,coalesce(p_note,'Inicio de revisión'));return jsonb_build_object('ok',true);end $$;
create table private.pe_rider_payout_qa(user_id uuid primary key references private.pe_riders_qa(user_id),bank_name text,bank_holder text,cci text,yape text,plin text,updated_at timestamptz not null default now(),check((bank_name is null and bank_holder is null and cci is null) or (bank_name is not null and bank_holder is not null and cci ~ '^[0-9]{20}$')),check(yape is null or yape ~ '^9[0-9]{8}$'),check(plin is null or plin ~ '^9[0-9]{8}$'));
alter table private.pe_rider_payout_qa enable row level security;
revoke all on private.pe_rider_payout_qa from public,anon,authenticated;
create function private.pe_rider_payout_qa(p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();b text;h text;c text;y text;p text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved')) or public.pe_my_role() not in ('customer','rider') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
if p_data is not null then
b=nullif(btrim(p_data->>'bank_name'),'');h=nullif(btrim(p_data->>'bank_holder'),'');c=nullif(btrim(p_data->>'cci'),'');y=nullif(btrim(p_data->>'yape'),'');p=nullif(btrim(p_data->>'plin'),'');
if length(b)>80 or length(h)>100 or ((b is not null or h is not null or c is not null) and (b is null or h is null or c is null or c !~ '^[0-9]{20}$')) or (y is not null and y !~ '^9[0-9]{8}$') or (p is not null and p !~ '^9[0-9]{8}$') then raise exception 'Revisa titular, banco, CCI o números de billetera';end if;
insert into private.pe_rider_payout_qa(user_id,bank_name,bank_holder,cci,yape,plin) values(u,b,h,c,y,p) on conflict(user_id) do update set bank_name=excluded.bank_name,bank_holder=excluded.bank_holder,cci=excluded.cci,yape=excluded.yape,plin=excluded.plin,updated_at=now();end if;
return coalesce((select to_jsonb(x)-'user_id' from private.pe_rider_payout_qa x where user_id=u),'{}'::jsonb);end $$;
create table private.pe_finance_qa(order_id uuid references private.pe_orders_qa(id),kind text check(kind in ('merchant','rider')),recipient uuid not null,gross_cents bigint not null,commission_cents bigint not null,igv_cents bigint not null,net_cents bigint not null,delivered_at timestamptz not null,week_start date not null,paid_simulated_at timestamptz,primary key(order_id,kind),check(net_cents=gross_cents-commission_cents-igv_cents and net_cents>=0));
alter table private.pe_finance_qa enable row level security;
revoke all on private.pe_finance_qa from public,anon,authenticated;
create function private.pe_finance_capture_qa() returns trigger language plpgsql security invoker set search_path='' as $$
declare w date; c bigint; tax bigint; g bigint;
begin if new.status='delivered' and old.status<>'delivered' then
w=date_trunc('week',new.updated_at at time zone 'America/Lima')::date;
g=new.subtotal_cents+case when new.fulfillment='own' then new.delivery_cents else 0 end;c=round(new.subtotal_cents*0.075);tax=round(c*0.18);
insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start) values(new.id,'merchant',new.business_id,g,c,tax,g-c-tax,new.updated_at,w) on conflict do nothing;
if new.fulfillment='platform' and new.rider_id is not null then g=new.delivery_cents;c=50;tax=9;insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start) values(new.id,'rider',new.rider_id,g,c,tax,g-c-tax,new.updated_at,w) on conflict do nothing;end if;
end if;return new;end $$;
revoke all on function private.pe_finance_capture_qa() from public,anon,authenticated;
create trigger pe_finance_capture_qa after update of status on private.pe_orders_qa for each row execute function private.pe_finance_capture_qa();
create table private.pe_rider_ratings_qa(order_id uuid primary key references private.pe_orders_qa(id),rider_id uuid not null references private.pe_riders_qa(user_id),stars smallint not null check(stars between 1 and 5),created_at timestamptz not null default now());
alter table private.pe_rider_ratings_qa enable row level security;
revoke all on private.pe_rider_ratings_qa from public,anon,authenticated;
create function private.pe_rate_rider_qa(p_order uuid,p_stars integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.pe_orders_qa%rowtype;begin
if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
select * into o from private.pe_orders_qa where id=p_order and customer_id=auth.uid() and status='delivered' and rider_id is not null;
if not found then raise exception 'Pedido no elegible' using errcode='42501';end if;
if p_stars is null or p_stars not between 1 and 5 then raise exception 'Elige entre 1 y 5 estrellas';end if;
insert into private.pe_rider_ratings_qa(order_id,rider_id,stars) values(o.id,o.rider_id,p_stars);return jsonb_build_object('ok',true);end $$;
CREATE OR REPLACE FUNCTION private.pe_list_orders_qa(p_business uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); customer boolean; result jsonb;
begin
 if u is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 customer=p_business is null and public.pe_my_role()='customer';
 if not customer and (p_business is null or not exists(select 1 from private.pe_managed_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 select coalesce(jsonb_agg(data order by created_at desc),'[]'::jsonb) into result from (
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'items',items,'subtotal_cents',subtotal_cents,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'rating',case when customer then (select stars from private.pe_rider_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$;
create function private.pe_rider_finance_qa(p_period text default 'week') returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); start_at date; today date:=(now() at time zone 'America/Lima')::date; w date:=date_trunc('week',now() at time zone 'America/Lima')::date; n int; avg_stars numeric; ratings int; tier text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved')) or public.pe_my_role() not in ('customer','rider') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'week' then w when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;if start_at is null then raise exception 'Periodo no válido';end if;
select count(*) into n from private.pe_finance_qa where kind='rider' and recipient=u and week_start=w;
select round(avg(stars),2),count(*) into avg_stars,ratings from private.pe_rider_ratings_qa where rider_id=u;
tier=case when n>=60 and ratings>=5 and avg_stars>=4.8 then 'Platinum' when n>=35 and ratings>=3 and avg_stars>=4.5 then 'Gold' when n>=15 then 'Silver' else 'Bronze' end;
return jsonb_build_object('week_count',n,'rating',avg_stars,'rating_count',ratings,'tier',tier,'week_start',w,
'paid_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is not null),
'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is null),
'period_count',(select count(*) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at),
'period_net',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at),
'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,f.delivered_at,f.paid_simulated_at,o.business_name from private.pe_finance_qa f join private.pe_orders_qa o on o.id=f.order_id where f.kind='rider' and f.recipient=u and (f.delivered_at at time zone 'America/Lima')::date>=start_at order by f.delivered_at desc limit 100) x));end $$;
create function private.pe_admin_finance_qa() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin perform private.pe_require_admin_qa();return (select coalesce(jsonb_agg(to_jsonb(x) order by week_start desc,kind),'[]') from (select kind,recipient,week_start,coalesce((select name from public.pe_businesses b where b.id=f.recipient and f.kind='merchant'),(select display_name from private.pe_riders_qa r where r.user_id=f.recipient and f.kind='rider')) as name,count(*) as services,sum(gross_cents) as gross_cents,sum(commission_cents) as commission_cents,sum(igv_cents) as igv_cents,sum(net_cents) as net_cents,sum(net_cents) filter(where paid_simulated_at is null) as pending_cents,max(paid_simulated_at) as last_paid from private.pe_finance_qa f group by kind,recipient,week_start order by week_start desc limit 200) x);end $$;
create function private.pe_admin_settle_qa(p_kind text,p_recipient uuid,p_week date,p_reason text) returns jsonb language plpgsql security definer set search_path='' as $$
declare n int;begin perform private.pe_require_admin_qa();if p_kind not in ('merchant','rider') or p_week is null or extract(isodow from p_week)<>1 or p_week+7>(now() at time zone 'America/Lima')::date or coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Solo semanas cerradas y motivo válido';end if;
update private.pe_finance_qa set paid_simulated_at=now() where kind=p_kind and recipient=p_recipient and week_start=p_week and paid_simulated_at is null;get diagnostics n=row_count;if n=0 then raise exception 'No hay saldo pendiente';end if;
insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),'settlement_simulated',p_recipient,btrim(p_reason),jsonb_build_object('kind',p_kind,'week',p_week,'lines',n));return jsonb_build_object('ok',true,'lines',n);end $$;
revoke all on function private.pe_rider_review_stage_qa(uuid,text) from public,anon,authenticated;
grant execute on function private.pe_rider_review_stage_qa(uuid,text) to authenticated;
create function public.pe_rider_review_stage_qa(p_user uuid,p_note text default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_review_stage_qa(p_user,p_note) $$;
revoke all on function public.pe_rider_review_stage_qa(uuid,text) from public,anon,authenticated;grant execute on function public.pe_rider_review_stage_qa(uuid,text) to authenticated;
revoke all on function private.pe_rider_payout_qa(jsonb) from public,anon,authenticated;
grant execute on function private.pe_rider_payout_qa(jsonb) to authenticated;
create function public.pe_rider_payout_qa(p_data jsonb default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_payout_qa(p_data) $$;
revoke all on function public.pe_rider_payout_qa(jsonb) from public,anon,authenticated;grant execute on function public.pe_rider_payout_qa(jsonb) to authenticated;
revoke all on function private.pe_rate_rider_qa(uuid,integer) from public,anon,authenticated;
grant execute on function private.pe_rate_rider_qa(uuid,integer) to authenticated;
create function public.pe_rate_rider_qa(p_order uuid,p_stars integer) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rate_rider_qa(p_order,p_stars) $$;
revoke all on function public.pe_rate_rider_qa(uuid,integer) from public,anon,authenticated;grant execute on function public.pe_rate_rider_qa(uuid,integer) to authenticated;
revoke all on function private.pe_rider_finance_qa(text) from public,anon,authenticated;
grant execute on function private.pe_rider_finance_qa(text) to authenticated;
create function public.pe_rider_finance_qa(p_period text default 'week') returns jsonb language sql security invoker set search_path='' as $$ select private.pe_rider_finance_qa(p_period) $$;
revoke all on function public.pe_rider_finance_qa(text) from public,anon,authenticated;grant execute on function public.pe_rider_finance_qa(text) to authenticated;
revoke all on function private.pe_admin_finance_qa() from public,anon,authenticated;
grant execute on function private.pe_admin_finance_qa() to authenticated;
create function public.pe_admin_finance_qa() returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_finance_qa() $$;
revoke all on function public.pe_admin_finance_qa() from public,anon,authenticated;grant execute on function public.pe_admin_finance_qa() to authenticated;
revoke all on function private.pe_admin_settle_qa(text,uuid,date,text) from public,anon,authenticated;
grant execute on function private.pe_admin_settle_qa(text,uuid,date,text) to authenticated;
create function public.pe_admin_settle_qa(p_kind text,p_recipient uuid,p_week date,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_admin_settle_qa(p_kind,p_recipient,p_week,p_reason) $$;
revoke all on function public.pe_admin_settle_qa(text,uuid,date,text) from public,anon,authenticated;grant execute on function public.pe_admin_settle_qa(text,uuid,date,text) to authenticated;

CREATE OR REPLACE FUNCTION private.pe_rider_finance_qa(p_period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); start_at date; today date:=(now() at time zone 'America/Lima')::date; w date:=date_trunc('week',now() at time zone 'America/Lima')::date; n int; avg_stars numeric; ratings int; tier text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved','suspended')) or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'week' then w when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;if start_at is null then raise exception 'Periodo no válido';end if;
select count(*) into n from private.pe_finance_qa where kind='rider' and recipient=u and week_start=w;
select round(avg(stars),2),count(*) into avg_stars,ratings from private.pe_rider_ratings_qa where rider_id=u;
tier=case when n>=60 and ratings>=5 and avg_stars>=4.8 then 'Platinum' when n>=35 and ratings>=3 and avg_stars>=4.5 then 'Gold' when n>=15 then 'Silver' else 'Bronze' end;
return jsonb_build_object('week_count',n,'rating',avg_stars,'rating_count',ratings,'tier',tier,'week_start',w,
'paid_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is not null),
'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is null),
'period_count',(select count(*) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at),
'period_net',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at),
'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,f.delivered_at,f.paid_simulated_at,o.business_name from private.pe_finance_qa f join private.pe_orders_qa o on o.id=f.order_id where f.kind='rider' and f.recipient=u and (f.delivered_at at time zone 'America/Lima')::date>=start_at order by f.delivered_at desc limit 100) x));end $function$;
CREATE OR REPLACE FUNCTION private.pe_rider_payout_qa(p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid();b text;h text;c text;y text;p text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved','suspended')) or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
if p_data is not null then
b=nullif(btrim(p_data->>'bank_name'),'');h=nullif(btrim(p_data->>'bank_holder'),'');c=nullif(btrim(p_data->>'cci'),'');y=nullif(btrim(p_data->>'yape'),'');p=nullif(btrim(p_data->>'plin'),'');
if length(b)>80 or length(h)>100 or ((b is not null or h is not null or c is not null) and (b is null or h is null or c is null or c !~ '^[0-9]{20}$')) or (y is not null and y !~ '^9[0-9]{8}$') or (p is not null and p !~ '^9[0-9]{8}$') then raise exception 'Revisa titular, banco, CCI o números de billetera';end if;
insert into private.pe_rider_payout_qa(user_id,bank_name,bank_holder,cci,yape,plin) values(u,b,h,c,y,p) on conflict(user_id) do update set bank_name=excluded.bank_name,bank_holder=excluded.bank_holder,cci=excluded.cci,yape=excluded.yape,plin=excluded.plin,updated_at=now();end if;
return coalesce((select to_jsonb(x)-'user_id' from private.pe_rider_payout_qa x where user_id=u),'{}'::jsonb);end $function$;
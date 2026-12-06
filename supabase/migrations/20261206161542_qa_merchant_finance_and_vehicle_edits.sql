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
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,observation=null,review_checks='{}'::jsonb where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' then
 if r.vehicle is distinct from p_vehicle or r.vehicle_plate is distinct from plate then
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Finaliza tu servicio activo antes de modificar el vehículo';end if;
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,status='pending',review_checks='{}',review_started_at=null,reviewed_at=null,observation=null,online=false,latitude=null,longitude=null where user_id=u;
 update private.pe_user_roles set role='customer' where user_id=u;
 else update private.pe_riders_qa set display_name=btrim(p_name) where user_id=u;end if;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
end $function$;
create function private.pe_merchant_finance_qa(p_business uuid,p_period text default 'week') returns jsonb language plpgsql stable security definer set search_path='' as $$
declare start_at date;today date:=(now() at time zone 'America/Lima')::date;
begin
if auth.uid() is null or not exists(select 1 from private.pe_owned_business_ids() x where x=p_business) then raise exception 'Solo el propietario autorizado puede ver las liquidaciones' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'week' then date_trunc('week',today)::date when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;if start_at is null then raise exception 'Periodo inválido';end if;
return jsonb_build_object('paid_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and paid_simulated_at is not null),'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and paid_simulated_at is null),'period_count',(select count(*) from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at),'period_net',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at),'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select order_id,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,paid_simulated_at from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at order by delivered_at desc limit 100)x));end $$;
revoke all on function private.pe_merchant_finance_qa(uuid,text) from public,anon,authenticated;grant execute on function private.pe_merchant_finance_qa(uuid,text) to authenticated;
create function public.pe_merchant_finance_qa(p_business uuid,p_period text default 'week') returns jsonb language sql security invoker set search_path='' as $$ select private.pe_merchant_finance_qa(p_business,p_period) $$;
revoke all on function public.pe_merchant_finance_qa(uuid,text) from public,anon,authenticated;grant execute on function public.pe_merchant_finance_qa(uuid,text) to authenticated;
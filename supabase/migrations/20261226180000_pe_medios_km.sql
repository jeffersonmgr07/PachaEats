begin;
set local lock_timeout='4s';
-- 26 diciembre 2026. Tarifa solicitada para el despliegue. No modificar órdenes ni pagos previos.
alter table public.pe_delivery_config_qa drop constraint pe_delivery_config_qa_price_mode_check,
 add constraint pe_delivery_config_qa_price_mode_check check(price_mode in ('flat','started','proportional','half_started')),
 add constraint pe_even_half_price check(price_mode<>'half_started' or extra_cents%2=0);
create or replace function public.pe_route_fee(p_m numeric,p_base integer,p_included integer,p_extra integer,p_mode text)
returns integer language sql immutable strict set search_path='' as $$
 select p_base+case p_mode when 'flat' then 0
 when 'half_started' then ceil(greatest(0,p_m-p_included)/500)*(p_extra/2)
 when 'started' then ceil(greatest(0,p_m-p_included)/1000)*p_extra
 when 'proportional' then round(greatest(0,p_m-p_included)*p_extra/1000) end::integer
$$;

do $$
declare m numeric; expected int;
begin
 for m,expected in select * from (values(0,690),(2999,690),(3000,690),(3000.01,740),(3250,740),(3500,740),(3500.01,790),(3999,790),(4000,790),(4001,840),(4500,840),(4501,890),(5000,890)) as samples(meters,cents)
 loop
 if public.pe_route_fee(m,690,3000,100,'half_started') is distinct from expected then raise exception 'Revisar tarifa en % m',m;end if;
 end loop;
 update public.pe_delivery_config_qa set price_mode='half_started',updated_at=now()
 where id=1 and fee_cents=690 and included_m=3000 and extra_cents=100 and radius_m=5000 and price_mode='flat';
 if not found then raise exception 'La tarifa anterior cambió. Revisar antes de desplegar.';end if;
end $$;
commit;

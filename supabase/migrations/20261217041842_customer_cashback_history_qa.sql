create or replace function private.pe_customer_cashback_history_qa(p_offset integer default 0) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); off int:=greatest(0,coalesce(p_offset,0)); result jsonb;
begin
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso requerido' using errcode='42501'; end if;
 select jsonb_build_object('total',(select count(*) from private.pe_orders_qa where customer_id=u and status='delivered'),'rows',coalesce((select jsonb_agg(to_jsonb(x) order by x.at desc,x.code) from (select 'PE-'||upper(left(id::text,8)) code,business_name,round(subtotal_cents*0.01)::integer amount_cents,updated_at as at from private.pe_orders_qa where customer_id=u and status='delivered' order by updated_at desc,id limit 50 offset off) x),'[]'::jsonb)) into result;
 return result;
end $$;
revoke all on function private.pe_customer_cashback_history_qa(integer) from public,anon,authenticated;
grant execute on function private.pe_customer_cashback_history_qa(integer) to authenticated;
create or replace function public.pe_customer_cashback_history_qa(p_offset integer default 0) returns jsonb language sql stable security invoker set search_path='' as $$ select private.pe_customer_cashback_history_qa(p_offset) $$;
revoke all on function public.pe_customer_cashback_history_qa(integer) from public,anon,authenticated;
grant execute on function public.pe_customer_cashback_history_qa(integer) to authenticated;

create or replace function public.pe_checkout_qa_resume(p_owner uuid)
returns uuid language sql stable security definer set search_path=''
as $$
 select id from private.pe_checkout_qa_reservations
 where customer_id=p_owner and provider_id is not null and order_id is null
 and expires_at>now() order by expires_at desc limit 1
$$;
revoke all on function public.pe_checkout_qa_resume(uuid) from public,anon,authenticated;
grant execute on function public.pe_checkout_qa_resume(uuid) to service_role;

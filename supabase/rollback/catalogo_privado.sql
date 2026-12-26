begin;
create or replace function public.pe_live_services() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_object_agg(s.key,s.value),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 where exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=s.key::uuid and m.review_status='approved')
 and not exists(select 1 from private.pe_test_shops t where t.business_id=s.key::uuid)
 and exists(select from public.pe_businesses b where b.id=s.key::uuid and b.status='active')
 and exists(select from public.pe_delivery_config_qa where id=1 and enabled)
$$;
drop function private.pe_service_catalog(uuid,text);
commit;

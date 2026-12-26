begin;
-- Explicit preview only. No checkout, payment, settlement or shop approvals change.
create function private.pe_service_catalog(viewer uuid, viewer_role text)
returns jsonb language sql stable security invoker set search_path='' as $$
 select coalesce(jsonb_object_agg(s.key,case when t.business_id is null then s.value
   else s.value||jsonb_build_object('preview_only',true) end),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 join public.pe_businesses b on b.id=s.key::uuid and b.status='active'
 left join private.pe_test_shops t on t.business_id=b.id
 where exists(select from public.pe_delivery_config_qa where id=1 and enabled)
 and ((t.business_id is null and exists(select from private.pe_merchant_applications_qa m
       where m.business_id=b.id and m.review_status='approved'))
 or (t.business_id is not null and b.slug='jijunas' and viewer_role='customer'
   and exists(select from private.pe_checkout_qa_testers u where u.user_id=viewer)
   and exists(select from private.pe_orders_qa o where o.customer_id=viewer and o.business_id=b.id and o.status='delivered')
   and exists(select from public.pe_products p where p.business_id=b.id and p.available and
     (p.category_id is null or exists(select from public.pe_categories c where c.id=p.category_id and c.active and (c.business_id is null or c.business_id=b.id))))));
$$;
revoke all on function private.pe_service_catalog(uuid,text) from public,anon,authenticated;
create or replace function public.pe_live_services() returns jsonb language sql stable security definer set search_path='' as $$
 select private.pe_service_catalog(auth.uid(),public.pe_my_role())
$$;
commit;

CREATE OR REPLACE FUNCTION private.pe_service_catalog(viewer uuid, viewer_role text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_object_agg(s.key,case when b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() then s.value||jsonb_build_object('offer_id','1d59cce1-5fb7-415d-ad92-adaa81aa5326','delivery',false,'offer_cents',200) when t.business_id is null or private.pe_direct_live(b.id) then s.value
   else s.value||jsonb_build_object('offer_id',m2.product_id,'delivery',coalesce((s.value->>'delivery')::boolean,false) and private.pe_inner_dispatch(b.id)) end),'{}'::jsonb)
 from jsonb_each(public.pe_services_pilot()) s
 join public.pe_businesses b on b.id=s.key::uuid and b.status='active'
 left join private.pe_test_shops t on t.business_id=b.id
 left join private.pe_inner_menu m2 on b.id=m2.business_id
 where exists(select from public.pe_delivery_config_qa where id=1 and enabled)
 and ((b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() and exists(select from public.pe_products p where p.id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and p.available and p.price_cents=200)) or private.pe_direct_live(b.id) or (t.business_id is null and exists(select from private.pe_merchant_applications_qa m
       where m.business_id=b.id and m.review_status='approved'))
 or (t.business_id is not null and viewer_role='customer' and private.pe_inner_available(viewer,b.id)));
$function$;

CREATE OR REPLACE FUNCTION private.pe_inner_available(c uuid, b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select exists(select from private.pe_inner_menu m join private.pe_test_shops t using(business_id)
 join public.pe_products p on p.business_id=m.business_id and p.id=m.product_id
 where t.commercial_since is null and m.enabled and m.business_id=b and p.available and p.price_cents=300 and (exists(select from private.pe_checkout_qa_testers where user_id=c) or private.pe_inner_invited(c)))
$function$;

CREATE OR REPLACE FUNCTION private.pe_fries_visible()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select private.pe_direct_live('eaf03000-0000-4000-8000-000000000001') or private.pe_fries_open() or exists(select from private.pe_live_pickup_offers where customer_id=auth.uid() and product_id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and expires_at>now())
 or exists(select from private.pe_managed_business_ids() x where x='eaf03000-0000-4000-8000-000000000001'::uuid);
$function$;

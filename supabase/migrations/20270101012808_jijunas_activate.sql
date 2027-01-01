update private.pe_test_shops set commercial_since=now() where business_id='eaf03000-0000-4000-8000-000000000001';
update private.pe_inner_menu set enabled=false where business_id='eaf03000-0000-4000-8000-000000000001';
update public.pe_products set available=(id<>'ea919001-deb3-4c9f-9aca-610de887f9b3'),price_cents=case when id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' then 300 else price_cents end where business_id='eaf03000-0000-4000-8000-000000000001' and (not available or id in ('ea919001-deb3-4c9f-9aca-610de887f9b3','1d59cce1-5fb7-415d-ad92-adaa81aa5326'));

do $$ begin
 if not private.pe_direct_live('eaf03000-0000-4000-8000-000000000001') or private.pe_fries_open() or (select count(*) from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and available)<>17 or not exists(select from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and price_cents=300 and available) or not coalesce((public.pe_live_services()->'eaf03000-0000-4000-8000-000000000001'->>'pickup')::boolean,false) then raise exception 'Jijunas activation check failed';end if;
end $$;

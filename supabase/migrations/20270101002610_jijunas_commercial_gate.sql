alter table private.pe_test_shops add column commercial_since timestamptz;
create function private.pe_direct_live(p_shop uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_test_shops t join public.pe_businesses b on b.id=t.business_id
 where t.business_id=p_shop and t.commercial_since<=now() and b.status='active'
 and exists(select from private.pe_business_members m join private.pe_user_roles r using(user_id) where m.business_id=p_shop and m.role='owner' and r.role='merchant')
 and not exists(select from private.pe_merchant_applications_qa m where m.business_id=p_shop and m.review_status is distinct from 'approved'))
$$;
revoke all on function private.pe_direct_live(uuid) from public,anon,authenticated;

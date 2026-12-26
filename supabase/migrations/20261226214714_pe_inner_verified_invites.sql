create table private.pe_inner_invites(email text primary key check(email=lower(email)));
revoke all on private.pe_inner_invites from public,anon,authenticated;
create function private.pe_inner_invited(c uuid) returns boolean language sql stable security definer set search_path='' as $$
select exists(select from auth.users u join private.pe_inner_invites i on lower(u.email)=i.email where u.id=c and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<now()))
$$;
revoke all on function private.pe_inner_invited(uuid) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION private.pe_inner_access()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select (exists(select from private.pe_checkout_qa_testers where user_id=auth.uid()) or private.pe_inner_invited(auth.uid())) or
 exists(select from private.pe_business_members where business_id='783613f6-4073-4764-ab1c-6585aa15e6eb' and user_id=auth.uid()) or
 exists(select from private.pe_inner_rider where user_id=auth.uid()) or public.pe_my_role()='superadmin'
$function$
;
CREATE OR REPLACE FUNCTION private.pe_inner_available(c uuid, b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select exists(select from private.pe_inner_menu m join private.pe_test_shops t using(business_id)
 join public.pe_products p on p.business_id=m.business_id and p.id=m.product_id
 where m.enabled and m.business_id=b and p.available and p.price_cents=300 and (exists(select from private.pe_checkout_qa_testers where user_id=c) or private.pe_inner_invited(c)))
$function$
;

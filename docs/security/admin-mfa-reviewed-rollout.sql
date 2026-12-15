-- REVIEW FIRST. Do not apply until the admin UI and recovery process are tested.
-- Restrict admin authorization to password-authenticated AAL2 sessions.
begin;
create or replace function public.pe_admin_mfa_eligible()
returns boolean
language sql stable security definer
set search_path to ''
as $function$
 select exists (
   select 1 from private.pe_user_roles
   where user_id = (select auth.uid())
     and role = 'superadmin'
     and coalesce(auth.jwt()->'amr','[]'::jsonb) @> '[{"method":"password"}]'::jsonb
 );
$function$;
revoke all on function public.pe_admin_mfa_eligible() from public, anon;
grant execute on function public.pe_admin_mfa_eligible() to authenticated;

create or replace function public.pe_my_role()
returns text
language sql stable security definer
set search_path to ''
as $function$
 select role from private.pe_user_roles
 where user_id = (select auth.uid())
 and (role not in ('merchant','rider')
   or private.pe_operational_session_ok_qa(user_id,nullif(auth.jwt()->>'session_id','')::uuid))
 and (role <> 'superadmin'
   or (auth.jwt()->>'aal' = 'aal2' and
       coalesce(auth.jwt()->'amr','[]'::jsonb) @> '[{"method":"password"}]'::jsonb));
$function$;
commit;

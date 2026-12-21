-- Restore the previous clients before running this rollback. Retain all data.
-- The five functions, the initialization table and the new policy constraint
-- did not exist at preflight. No previous function definitions are replaced.
begin;
set local lock_timeout='3s';
drop function if exists public.pe_active_contact(uuid,text,boolean);
drop function if exists public.pe_admin_weekly_review(date);
drop function if exists public.pe_rider_vehicle_color(text,text);
drop function if exists public.pe_rider_register_vehicle(text,text,text,text,jsonb,text,text);
drop function if exists public.pe_admin_period_qa(date,date,text,integer,boolean);
drop function if exists public.pe_catalog_manage(uuid,text,uuid,uuid,text[]);
alter table private.pe_policies_qa drop constraint if exists pe_policies_publication_requires_approval;
-- Keep this private marker if already used. Never recreate deleted categories.
do $rollback$
begin
 if to_regclass('private.pe_category_initialization') is not null then
  lock table private.pe_category_initialization in access exclusive mode;
  if not exists(select from private.pe_category_initialization) then
   drop table private.pe_category_initialization;
  end if;
 end if;
end $rollback$;
commit;

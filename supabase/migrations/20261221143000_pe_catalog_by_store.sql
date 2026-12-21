-- Apply only after backup and verification with two independent merchants.
begin;
set local lock_timeout='3s';
create table private.pe_category_initialization(
 business_id uuid primary key references public.pe_businesses(id) on delete cascade,
 initialized_at timestamptz not null default now()
);
alter table private.pe_category_initialization enable row level security;
revoke all on private.pe_category_initialization from public, anon, authenticated;

create function public.pe_catalog_manage(p_business uuid,p_action text,
 p_category uuid default null,p_target uuid default null,p_names text[] default null)
returns integer language plpgsql security definer set search_path='' as $$
declare
 n integer:=0;
 last_position integer;
 ids uuid[];
 idx integer;
begin
 if auth.uid() is null or not exists (
  select 1 from private.pe_managed_business_ids() as allowed(id) where allowed.id=p_business
 ) then raise exception 'Acceso denegado' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_business::text,0));
 if p_action='initialize' then
  if coalesce(cardinality(p_names),0) not between 1 and 90 or exists(
   select 1 from unnest(p_names) as t(label) where label is null or length(btrim(label)) not between 1 and 100
  ) then raise exception 'Lista de categorías inválida'; end if;
  insert into private.pe_category_initialization(business_id) values (p_business) on conflict do nothing;
  if not found then return 0; end if;
  select coalesce(max(sort_order),0) into last_position from public.pe_categories where business_id=p_business;
  with incoming as (
   select distinct on (lower(btrim(label))) btrim(label) as name, pos
   from unnest(p_names) with ordinality as t(label,pos) order by lower(btrim(label)),pos
  )
  insert into public.pe_categories(business_id,slug,name,sort_order,active)
  select p_business,'menu-'||gen_random_uuid(),i.name,last_position+i.pos,true
  from incoming i where not exists(
    select 1 from public.pe_categories c where c.business_id=p_business and lower(btrim(c.name))=lower(i.name)
  );
  get diagnostics n=row_count;
  return n;
 end if;
 perform 1 from public.pe_categories where id=p_category and business_id=p_business for update;
 if not found then raise exception 'Categoría no disponible'; end if;
 if p_action='delete' then
  if exists(select 1 from public.pe_products where category_id=p_category and business_id is distinct from p_business)
  then raise exception 'Revisar asociaciones antes de eliminar'; end if;
  if p_target is not null then
   perform 1 from public.pe_categories where id=p_target and business_id=p_business and id<>p_category and active for update;
   if not found then raise exception 'Destino inválido'; end if;
   update public.pe_products set category_id=p_target where business_id=p_business and category_id=p_category;
   get diagnostics n=row_count;
  elsif exists(select 1 from public.pe_products where category_id=p_category) then
   raise exception 'Reasigna los productos antes de eliminar';
  end if;
  delete from public.pe_categories where id=p_category and business_id=p_business;
  return n;
 elsif p_action in ('up','down') then
  select array_agg(id order by sort_order,lower(name),id) into ids from public.pe_categories where business_id=p_business;
  idx:=array_position(ids,p_category);
  n:=idx+case when p_action='up' then -1 else 1 end;
  if n<1 or n>cardinality(ids) then return 0; end if;
  ids[idx]:=ids[n]; ids[n]:=p_category;
  update public.pe_categories c set sort_order=t.pos
  from unnest(ids) with ordinality as t(id,pos) where c.id=t.id and c.business_id=p_business;
  return n;
 end if;
 raise exception 'Acción no disponible';
end $$;
revoke all on function public.pe_catalog_manage(uuid,text,uuid,uuid,text[]) from public,anon;
grant execute on function public.pe_catalog_manage(uuid,text,uuid,uuid,text[]) to authenticated;
commit;

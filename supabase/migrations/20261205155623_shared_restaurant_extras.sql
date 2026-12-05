-- Single shared extra per business; all includes future products automatically.
create table public.pe_shared_extras (
 id uuid primary key default gen_random_uuid(),
 business_id uuid not null references public.pe_businesses(id) on delete restrict,
 label text not null check(char_length(btrim(label)) between 1 and 100),
 price_cents integer not null check(price_cents between 0 and 100000),
 available boolean not null default true,
 scope text not null check(scope in ('all','selected')),
 product_ids uuid[] not null default '{}',
 check ((scope='all' and cardinality(product_ids)=0) or
        (scope='selected' and cardinality(product_ids)>0)),
 check(array_position(product_ids,null) is null)
);
create index pe_shared_extras_business_idx on public.pe_shared_extras(business_id);
alter table public.pe_shared_extras enable row level security;
revoke all on public.pe_shared_extras from public,anon,authenticated;
grant select on public.pe_shared_extras to anon,authenticated;
grant insert(business_id,label,price_cents,available,scope,product_ids),update(label,price_cents,available,scope,product_ids) on public.pe_shared_extras to authenticated;
create policy pe_shared_extras_public_read on public.pe_shared_extras for select to anon,authenticated
using(available and exists(select 1 from public.pe_businesses b where b.id=business_id and b.status='active'));
create policy pe_shared_extras_merchant_read on public.pe_shared_extras for select to authenticated
using(business_id in (select private.pe_managed_business_ids()));
create policy pe_shared_extras_merchant_insert on public.pe_shared_extras for insert to authenticated
with check(business_id in (select private.pe_managed_business_ids()));
create policy pe_shared_extras_merchant_update on public.pe_shared_extras for update to authenticated
using(business_id in (select private.pe_managed_business_ids()))
with check(business_id in (select private.pe_managed_business_ids()));
create function private.pe_validate_shared_extra() returns trigger
language plpgsql security invoker set search_path='' as $$
begin
 if new.scope='selected' then
   if cardinality(new.product_ids)<>(select count(distinct x) from unnest(new.product_ids) x)
      or exists(select 1 from unnest(new.product_ids) x where not exists(select 1 from public.pe_products p where p.id=x and p.business_id=new.business_id))
   then raise exception 'Selecciona productos válidos del mismo restaurante' using errcode='23514';end if;
 end if;
 return new;
end $$;
revoke all on function private.pe_validate_shared_extra() from public,anon,authenticated;
create trigger pe_shared_extra_validate before insert or update on public.pe_shared_extras for each row execute function private.pe_validate_shared_extra();
-- Preserve the existing exact product assignments, prices and availability.
insert into public.pe_shared_extras(business_id,label,price_cents,available,scope,product_ids)
select p.business_id,e.label,e.price_cents,e.available,'selected',array_agg(e.product_id order by e.product_id)
from public.pe_product_extras e join public.pe_products p on p.id=e.product_id
group by p.business_id,e.label,e.price_cents,e.available;
-- Historical table retained for rollback/read compatibility; prevent stale clients modifying it.
revoke insert(product_id,label,price_cents,available),update(label,price_cents,available) on public.pe_product_extras from authenticated;

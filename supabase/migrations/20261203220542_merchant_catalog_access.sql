-- Merchant catalog: permission scope comes exclusively from private memberships.
alter table public.pe_categories add column business_id uuid references public.pe_businesses(id) on delete restrict;
create index pe_categories_business_idx on public.pe_categories(business_id);
create function private.pe_managed_business_ids() returns setof uuid
language sql stable security definer set search_path=''
as $$
 select m.business_id from private.pe_business_members m
 join private.pe_user_roles r on r.user_id=m.user_id
 join public.pe_businesses b on b.id=m.business_id
 where m.user_id=(select auth.uid()) and r.role='merchant' and m.role in ('owner','manager') and b.status='active'
$$;
revoke all on function private.pe_managed_business_ids() from public,anon,authenticated;
grant usage on schema private to authenticated;
grant execute on function private.pe_managed_business_ids() to authenticated;
create function public.pe_my_businesses() returns table(business_id uuid)
language sql stable security invoker set search_path=''
as $$ select private.pe_managed_business_ids() $$;
revoke all on function public.pe_my_businesses() from public,anon,authenticated;
grant execute on function public.pe_my_businesses() to authenticated;

-- A merchant can only update opening status, not approval or ownership.
grant update(is_open) on public.pe_businesses to authenticated;
create policy pe_business_merchant_edit on public.pe_businesses for update to authenticated
using (id in (select private.pe_managed_business_ids()))
with check (id in (select private.pe_managed_business_ids()));

-- Category scope is immutable to merchants; public sees only active categories of active stores.
drop policy pe_category_public_read on public.pe_categories;
create policy pe_category_public_read on public.pe_categories for select to anon,authenticated
using (active and (business_id is null or exists(select 1 from public.pe_businesses b where b.id=business_id and b.status='active')));
create policy pe_category_merchant_read on public.pe_categories for select to authenticated
using (business_id in (select private.pe_managed_business_ids()));
grant insert(business_id,slug,name,sort_order,active), update(name,sort_order,active) on public.pe_categories to authenticated;
create policy pe_category_merchant_insert on public.pe_categories for insert to authenticated
with check (business_id in (select private.pe_managed_business_ids()) and char_length(name) between 1 and 100 and char_length(slug) between 1 and 120);
create policy pe_category_merchant_edit on public.pe_categories for update to authenticated
using (business_id in (select private.pe_managed_business_ids()))
with check (business_id in (select private.pe_managed_business_ids()) and char_length(name) between 1 and 100);

create policy pe_product_merchant_read on public.pe_products for select to authenticated
using (business_id in (select private.pe_managed_business_ids()));
grant insert(business_id,category_id,name,description,price_cents,image_url,available), update(category_id,name,description,price_cents,image_url,available) on public.pe_products to authenticated;
create policy pe_product_merchant_insert on public.pe_products for insert to authenticated
with check (business_id in (select private.pe_managed_business_ids()) and
 (category_id is null or exists(select 1 from public.pe_categories c where c.id=category_id and (c.business_id is null or c.business_id=pe_products.business_id))) and
 char_length(description)<=3000 and (image_url is null or (char_length(image_url)<=1000 and image_url ~ '^(https://|assets/img/)')));
create policy pe_product_merchant_edit on public.pe_products for update to authenticated
using (business_id in (select private.pe_managed_business_ids()))
with check (business_id in (select private.pe_managed_business_ids()) and
 (category_id is null or exists(select 1 from public.pe_categories c where c.id=category_id and (c.business_id is null or c.business_id=pe_products.business_id))) and
 char_length(description)<=3000 and (image_url is null or (char_length(image_url)<=1000 and image_url ~ '^(https://|assets/img/)')));

create policy pe_extra_merchant_read on public.pe_product_extras for select to authenticated
using (exists(select 1 from public.pe_products p where p.id=product_id and p.business_id in (select private.pe_managed_business_ids())));
grant insert(product_id,label,price_cents,available), update(label,price_cents,available) on public.pe_product_extras to authenticated;
create policy pe_extra_merchant_insert on public.pe_product_extras for insert to authenticated
with check (exists(select 1 from public.pe_products p where p.id=product_id and p.business_id in (select private.pe_managed_business_ids())));
create policy pe_extra_merchant_edit on public.pe_product_extras for update to authenticated
using (exists(select 1 from public.pe_products p where p.id=product_id and p.business_id in (select private.pe_managed_business_ids())))
with check (exists(select 1 from public.pe_products p where p.id=product_id and p.business_id in (select private.pe_managed_business_ids())));

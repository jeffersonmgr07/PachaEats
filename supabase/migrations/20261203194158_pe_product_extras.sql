create table public.pe_product_extras (
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.pe_products(id) on delete cascade,
 label text not null check (char_length(label) between 1 and 100),
 price_cents integer not null check (price_cents between 0 and 100000),
 available boolean not null default true,
 unique(product_id,label)
);
alter table public.pe_product_extras enable row level security;
revoke all on public.pe_product_extras from public, anon, authenticated;
grant select on public.pe_product_extras to anon, authenticated;
create policy pe_extra_public_read on public.pe_product_extras for select to anon, authenticated
using (available and exists(select 1 from public.pe_products p where p.id=product_id and p.available));

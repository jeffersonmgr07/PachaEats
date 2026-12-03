-- Pacha Eats: reconstrucción inicial de la fundación Supabase.
-- Ejecutar en un proyecto de desarrollo nuevo. No elimina datos existentes.
begin;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.pe_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 100),
  created_at timestamptz not null default now()
);
create table private.pe_user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'customer' check (role in ('customer','merchant','rider','superadmin','operations','support','finance','marketing'))
);
alter table private.pe_user_roles enable row level security;
revoke all on private.pe_user_roles from public, anon, authenticated;

create function private.pe_on_signup() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.pe_profiles(id) values (new.id) on conflict (id) do nothing;
  insert into private.pe_user_roles(user_id,role) values (new.id,'customer') on conflict (user_id) do nothing;
  return new;
end;
$$;
revoke all on function private.pe_on_signup() from public, anon, authenticated;
create trigger pe_auth_signup after insert on auth.users
for each row execute function private.pe_on_signup();
insert into public.pe_profiles(id) select id from auth.users on conflict (id) do nothing;
insert into private.pe_user_roles(user_id,role) select id,'customer' from auth.users on conflict (user_id) do nothing;

create function public.pe_my_role() returns text
language sql stable security definer set search_path = ''
as $$ select role from private.pe_user_roles where user_id = (select auth.uid()) $$;
revoke all on function public.pe_my_role() from public, anon, authenticated;
grant execute on function public.pe_my_role() to authenticated;

create table public.pe_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.pe_profiles(id) on delete cascade,
  label text not null check (char_length(label) between 1 and 60),
  address text not null check (char_length(address) between 1 and 300),
  reference text not null default '' check (char_length(reference) <= 300),
  district text not null check (char_length(district) between 1 and 100),
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  created_at timestamptz not null default now(),
  check ((latitude is null) = (longitude is null))
);
create index pe_addresses_user_idx on public.pe_addresses(user_id);

create table public.pe_businesses (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (char_length(name) between 1 and 120),
  business_type text not null default 'restaurant' check (business_type in ('restaurant','market','store','other')),
  category text not null default '',
  description text not null default '',
  public_address text not null default '',
  district text not null default 'Pachacámac',
  logo_url text,
  cover_url text,
  status text not null default 'pending' check (status in ('pending','active','suspended')),
  is_open boolean not null default false,
  created_at timestamptz not null default now()
);
create table private.pe_business_members (
  business_id uuid not null references public.pe_businesses(id) on delete cascade,
  user_id uuid not null references public.pe_profiles(id) on delete cascade,
  role text not null check (role in ('owner','manager','cashier','kitchen','staff')),
  primary key(business_id,user_id)
);
alter table private.pe_business_members enable row level security;
revoke all on private.pe_business_members from public, anon, authenticated;

create table public.pe_categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  image_url text,
  sort_order integer not null default 0,
  active boolean not null default true
);
create table public.pe_products (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.pe_businesses(id) on delete restrict,
  category_id uuid references public.pe_categories(id) on delete set null,
  name text not null check (char_length(name) between 1 and 150),
  description text not null default '',
  price_cents integer not null check (price_cents >= 0),
  image_url text,
  available boolean not null default false,
  created_at timestamptz not null default now()
);
create index pe_products_business_idx on public.pe_products(business_id);
create index pe_products_category_idx on public.pe_products(category_id);

alter table public.pe_profiles enable row level security;
alter table public.pe_addresses enable row level security;
alter table public.pe_businesses enable row level security;
alter table public.pe_categories enable row level security;
alter table public.pe_products enable row level security;

revoke all on public.pe_profiles, public.pe_addresses, public.pe_businesses, public.pe_categories, public.pe_products from public, anon, authenticated;
grant select on public.pe_profiles to authenticated;
grant update(display_name) on public.pe_profiles to authenticated;
grant select, delete on public.pe_addresses to authenticated;
grant insert(label,address,reference,district,latitude,longitude) on public.pe_addresses to authenticated;
grant update(label,address,reference,district,latitude,longitude) on public.pe_addresses to authenticated;
grant select on public.pe_businesses, public.pe_categories, public.pe_products to anon, authenticated;

create policy pe_profile_read on public.pe_profiles for select to authenticated using (id = (select auth.uid()));
create policy pe_profile_edit on public.pe_profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy pe_address_read on public.pe_addresses for select to authenticated using (user_id = (select auth.uid()));
create policy pe_address_insert on public.pe_addresses for insert to authenticated with check (user_id = (select auth.uid()));
create policy pe_address_edit on public.pe_addresses for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy pe_address_delete on public.pe_addresses for delete to authenticated using (user_id = (select auth.uid()));
create policy pe_business_public_read on public.pe_businesses for select to anon, authenticated using (status = 'active');
create policy pe_category_public_read on public.pe_categories for select to anon, authenticated using (active);
create policy pe_product_public_read on public.pe_products for select to anon, authenticated
using (available and exists (select 1 from public.pe_businesses b where b.id = business_id and b.status = 'active')
  and (category_id is null or exists (select 1 from public.pe_categories c where c.id = category_id and c.active)));

commit;

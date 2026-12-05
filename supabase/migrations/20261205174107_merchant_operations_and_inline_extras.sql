-- Operating configuration. NULL hours retains manual opening until configured.
create function private.pe_valid_hours(h text[]) returns boolean language sql immutable security invoker set search_path='' as $$
select h is null or (array_ndims(h)=1 and array_lower(h,1)=1 and cardinality(h)=7 and not exists(
 select 1 from unnest(h) v where v is null or (v not in ('','24h') and (v !~ '^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$' or left(v,5)=right(v,5)))
));
$$;
revoke all on function private.pe_valid_hours(text[]) from public,anon,authenticated;
grant execute on function private.pe_valid_hours(text[]) to authenticated;
alter table public.pe_businesses
 add column service_hours text[] check(private.pe_valid_hours(service_hours)),
 add column delivery_mode text not null default 'unconfigured' check(delivery_mode in ('unconfigured','own','platform','mixed')),
 add column mixed_request_minutes integer not null default 5 check(mixed_request_minutes between 1 and 15),
 add column pickup_lat double precision,
 add column pickup_lng double precision,
 add constraint pe_pickup_coordinates_check check((pickup_lat is null and pickup_lng is null) or (pickup_lat is not null and pickup_lng is not null and pickup_lat between -90 and 90 and pickup_lng between -180 and 180));
grant update(service_hours,delivery_mode,mixed_request_minutes,public_address,district,pickup_lat,pickup_lng) on public.pe_businesses to authenticated;

-- Current open state uses database time in Peru, including overnight intervals.
create view public.pe_business_open_state with (security_invoker=true) as
with clock as (select now() at time zone 'America/Lima' as local_now),
slots as (select b.id,b.is_open,b.service_hours,
 b.service_hours[extract(isodow from c.local_now)::int] as today,
 b.service_hours[((extract(isodow from c.local_now)::int+5)%7)+1] as yesterday,
 to_char(c.local_now,'HH24:MI') as hhmm
 from public.pe_businesses b cross join clock c where b.status='active')
select id, is_open and (service_hours is null or today='24h' or
 (today not in ('','24h') and ((left(today,5)<right(today,5) and hhmm>=left(today,5) and hhmm<right(today,5)) or (left(today,5)>right(today,5) and hhmm>=left(today,5)))) or
 (yesterday not in ('','24h') and left(yesterday,5)>right(yesterday,5) and hhmm<right(yesterday,5))) as is_open_now
from slots;
revoke all on public.pe_business_open_state from public,anon,authenticated;
grant select on public.pe_business_open_state to anon,authenticated;

-- Financial data: separate table, only owner access, never catalog.
create function private.pe_owned_business_ids() returns setof uuid language sql stable security definer set search_path='' as $$
select m.business_id from private.pe_business_members m join private.pe_user_roles r on r.user_id=m.user_id
join public.pe_businesses b on b.id=m.business_id where m.user_id=(select auth.uid()) and r.role='merchant' and m.role='owner' and b.status='active'
$$;
revoke all on function private.pe_owned_business_ids() from public,anon,authenticated;
grant execute on function private.pe_owned_business_ids() to authenticated;
create table public.pe_payout_accounts(
 business_id uuid primary key references public.pe_businesses(id) on delete restrict,
 bank_name text check(char_length(bank_name) between 1 and 100),
 cci text check(cci ~ '^[0-9]{20}$'),
 bank_holder text check(char_length(bank_holder) between 1 and 150),
 yape_number text check(yape_number ~ '^9[0-9]{8}$'),
 plin_number text check(plin_number ~ '^9[0-9]{8}$'),
 check ((bank_name is null and cci is null and bank_holder is null) or (bank_name is not null and cci is not null and bank_holder is not null))
);
alter table public.pe_payout_accounts enable row level security;
revoke all on public.pe_payout_accounts from public,anon,authenticated;
grant select,insert on public.pe_payout_accounts to authenticated;
grant update(bank_name,cci,bank_holder,yape_number,plin_number) on public.pe_payout_accounts to authenticated;
create policy pe_payout_owner_read on public.pe_payout_accounts for select to authenticated using(business_id in(select private.pe_owned_business_ids()));
create policy pe_payout_owner_insert on public.pe_payout_accounts for insert to authenticated with check(business_id in(select private.pe_owned_business_ids()));
create policy pe_payout_owner_update on public.pe_payout_accounts for update to authenticated using(business_id in(select private.pe_owned_business_ids())) with check(business_id in(select private.pe_owned_business_ids()));

-- Atomic save from dish editor, adding existing selected extras or creating new ones.
create function public.pe_save_product_with_extras(p_business uuid,p_id uuid,p_product jsonb,p_attach uuid[],p_new jsonb)
returns uuid language plpgsql security invoker set search_path='' as $$
declare pid uuid; eid uuid; item jsonb; title text; n integer;
begin
 if p_business not in(select private.pe_managed_business_ids()) then raise exception 'Restaurante no autorizado' using errcode='42501';end if;
 if coalesce(cardinality(p_attach),0)>200 or jsonb_typeof(p_new) is distinct from 'array' or jsonb_array_length(p_new)>20 then raise exception 'Demasiados complementos';end if;
 if p_id is null then
 insert into public.pe_products(business_id,name,description,price_cents,category_id,image_url,available)
 values(p_business,btrim(p_product->>'name'),coalesce(p_product->>'description',''),(p_product->>'price_cents')::int,(p_product->>'category_id')::uuid,p_product->>'image_url',(p_product->>'available')::boolean) returning id into pid;
 else
 update public.pe_products set name=btrim(p_product->>'name'),description=coalesce(p_product->>'description',''),price_cents=(p_product->>'price_cents')::int,category_id=(p_product->>'category_id')::uuid,image_url=p_product->>'image_url',available=(p_product->>'available')::boolean where id=p_id and business_id=p_business returning id into pid;
 if pid is null then raise exception 'Producto no autorizado' using errcode='42501';end if;
 end if;
 foreach eid in array coalesce(p_attach,'{}'::uuid[]) loop
 update public.pe_shared_extras set product_ids=case when pid=any(product_ids) then product_ids else array_append(product_ids,pid) end
 where id=eid and business_id=p_business and scope='selected';
 get diagnostics n=row_count;if n<>1 then raise exception 'Complemento no autorizado' using errcode='42501';end if;
 end loop;
 for item in select value from jsonb_array_elements(p_new) loop
 title=btrim(item->>'label');
 if exists(select 1 from public.pe_shared_extras where business_id=p_business and lower(label)=lower(title)) then raise exception 'El complemento ya existe: selecciónalo en la lista';end if;
 insert into public.pe_shared_extras(business_id,label,price_cents,available,scope,product_ids)
 values(p_business,title,(item->>'price_cents')::int,true,'selected',array[pid]);
 end loop;
 return pid;
end $$;
revoke all on function public.pe_save_product_with_extras(uuid,uuid,jsonb,uuid[],jsonb) from public,anon,authenticated;
grant execute on function public.pe_save_product_with_extras(uuid,uuid,jsonb,uuid[],jsonb) to authenticated;

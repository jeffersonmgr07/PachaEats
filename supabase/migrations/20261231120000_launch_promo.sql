create table private.pe_launch_entries (
 customer_id uuid primary key references auth.users(id) on delete cascade,
 entered_at timestamptz not null default now()
);
alter table private.pe_launch_entries enable row level security;
revoke all on private.pe_launch_entries from public,anon,authenticated;
create function public.pe_launch_promo(p_join boolean default false) returns text
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or public.pe_my_role() is distinct from 'customer' then
   raise insufficient_privilege;
 end if;
 if exists(select 1 from private.pe_launch_entries where customer_id=u) then return 'entered';end if;
 if not exists(select 1 from private.pe_customer_details_qa d join auth.users a on a.id=d.user_id
 where d.user_id=u and nullif(trim(d.first_names),'') is not null and nullif(trim(d.last_names),'') is not null
 and nullif(trim(a.email),'') is not null and private.pe_valid_whatsapp_qa(d.whatsapp,d.whatsapp_country))
 then return 'incomplete';end if;
 if p_join is not true then return 'ready';end if;
 insert into private.pe_launch_entries(customer_id) values(u) on conflict(customer_id) do nothing;
 return 'entered';
end $$;
revoke all on function public.pe_launch_promo(boolean) from public,anon;
grant execute on function public.pe_launch_promo(boolean) to authenticated;

create table private.pe_live_mp_events (
 provider_id text primary key check(provider_id ~ '^ORDPE[A-Z0-9]{10,58}$'),
 seller text not null check(seller ~ '^[0-9]+$'),
 external_ref uuid not null,
 amount_cents bigint not null check(amount_cents>0),
 payment_id text,
 provider_state text not null,
 credited boolean not null,
 observed_at timestamptz not null default now(),
 needs_review boolean not null default false
);
alter table private.pe_live_mp_events enable row level security;
revoke all on private.pe_live_mp_events from public, anon, authenticated;
create function public.pe_live_mp_observe(p_id text,p_seller text,p_ref uuid,p_cents bigint,p_payment text,p_state text,p_credited boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
 if p_credited and (p_state is distinct from 'processed' or p_payment is null) then raise exception 'Invalid evidence'; end if;
 insert into private.pe_live_mp_events as e(provider_id,seller,external_ref,amount_cents,payment_id,provider_state,credited)
 values(p_id,p_seller,p_ref,p_cents,p_payment,p_state,p_credited)
 on conflict(provider_id) do update set
 observed_at=clock_timestamp(), provider_state=excluded.provider_state,
 needs_review=e.needs_review or (e.credited and not excluded.credited) or
   e.external_ref<>excluded.external_ref or e.seller<>excluded.seller or e.amount_cents<>excluded.amount_cents or
   (e.payment_id is not null and e.payment_id is distinct from excluded.payment_id),
 payment_id=coalesce(e.payment_id,excluded.payment_id),
 credited=excluded.credited and e.external_ref=excluded.external_ref and e.seller=excluded.seller and e.amount_cents=excluded.amount_cents
 and (e.payment_id is null or e.payment_id=excluded.payment_id);
end $$;
revoke all on function public.pe_live_mp_observe(text,text,uuid,bigint,text,text,boolean) from public,anon,authenticated;
grant execute on function public.pe_live_mp_observe(text,text,uuid,bigint,text,text,boolean) to service_role;
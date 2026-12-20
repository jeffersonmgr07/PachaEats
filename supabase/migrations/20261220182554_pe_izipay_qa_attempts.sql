create table public.pe_izipay_qa_attempts (
 order_id text primary key check (order_id ~ '^pe-izi-qa-[a-f0-9]{32}$'),
 owner_id uuid not null,
 amount_cents integer not null check (amount_cents = 2500),
 currency text not null check (currency = 'PEN'),
 status text not null default 'pending' check (status in ('pending','paid','failed')),
 provider_transaction_id text unique check (provider_transaction_id is null or provider_transaction_id ~ '^[a-f0-9]{32}$'),
 payment_method text,
 created_at timestamptz not null default now(),
 confirmed_at timestamptz,
 check ((status='paid' and provider_transaction_id is not null and confirmed_at is not null) or (status<>'paid' and provider_transaction_id is null and confirmed_at is null))
);
alter table public.pe_izipay_qa_attempts enable row level security;
revoke all on table public.pe_izipay_qa_attempts from public, anon, authenticated;
grant select, insert, update on table public.pe_izipay_qa_attempts to service_role;

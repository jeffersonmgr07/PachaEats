create table public.pe_google_welcome (
 user_id uuid primary key references auth.users(id) on delete cascade,
 claimed_at timestamptz not null default now(),
 sent_at timestamptz
);
alter table public.pe_google_welcome enable row level security;
revoke all on public.pe_google_welcome from public,anon,authenticated;
grant select,insert,update,delete on public.pe_google_welcome to service_role;

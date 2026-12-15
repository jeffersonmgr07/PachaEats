-- TikTok Sandbox: one-time browser-bound proof and explicit verified-customer linking.
-- No session issuance, role changes, or token storage.
create table if not exists private.pe_tiktok_sandbox_proofs (
 proof_hash text primary key check (proof_hash ~ '^[a-f0-9]{64}$'),
 challenge text not null check (challenge ~ '^[a-f0-9]{64}$'),
 identity_hash text not null check (identity_hash ~ '^[a-f0-9]{64}$'),
 expires_at timestamptz not null default (now()+interval '15 minutes')
);
create table if not exists private.pe_tiktok_sandbox_links (
 identity_hash text primary key check (identity_hash ~ '^[a-f0-9]{64}$'),
 user_id uuid not null unique references auth.users(id) on delete cascade,
 linked_at timestamptz not null default now()
);
alter table private.pe_tiktok_sandbox_proofs enable row level security;
alter table private.pe_tiktok_sandbox_links enable row level security;
revoke all on private.pe_tiktok_sandbox_proofs, private.pe_tiktok_sandbox_links from public, anon, authenticated;
create or replace function private.pe_tiktok_sandbox_link_op(p_action text,p_proof text,p_challenge text,p_identity text,p_user uuid)
returns text language plpgsql security definer set search_path to '' as $$
declare v_identity text; v_owner uuid;
begin
 if p_proof is null or p_proof !~ '^[a-f0-9]{64}$' or p_challenge is null or p_challenge !~ '^[a-f0-9]{64}$' then return 'invalid'; end if;
 if p_action='issue' then
   if p_identity is null or p_identity !~ '^[a-f0-9]{64}$' then return 'invalid'; end if;
   delete from private.pe_tiktok_sandbox_proofs where expires_at<=now();
   insert into private.pe_tiktok_sandbox_proofs(proof_hash,challenge,identity_hash) values(p_proof,p_challenge,p_identity);
   return 'issued';
 elsif p_action='link' then
   if p_user is null or not exists(select 1 from private.pe_user_roles r join auth.users u on u.id=r.user_id where r.user_id=p_user and r.role='customer' and u.email_confirmed_at is not null and nullif(u.email,'') is not null) then return 'customer_required'; end if;
   select identity_hash into v_identity from private.pe_tiktok_sandbox_proofs where proof_hash=p_proof and challenge=p_challenge and expires_at>now() for update;
   if not found then return 'expired'; end if;
   insert into private.pe_tiktok_sandbox_links(identity_hash,user_id) values(v_identity,p_user) on conflict do nothing;
   select user_id into v_owner from private.pe_tiktok_sandbox_links where identity_hash=v_identity;
   if v_owner is distinct from p_user then return 'conflict'; end if;
   delete from private.pe_tiktok_sandbox_proofs where proof_hash=p_proof;
   return 'linked';
 end if;
 return 'invalid';
end; $$;
revoke all on function private.pe_tiktok_sandbox_link_op(text,text,text,text,uuid) from public, anon, authenticated;
grant execute on function private.pe_tiktok_sandbox_link_op(text,text,text,text,uuid) to service_role;
create or replace function public.pe_tiktok_sandbox_link_op(p_action text,p_proof text,p_challenge text,p_identity text default null,p_user uuid default null)
returns text language sql security invoker set search_path to '' as $$select private.pe_tiktok_sandbox_link_op(p_action,p_proof,p_challenge,p_identity,p_user)$$;
revoke all on function public.pe_tiktok_sandbox_link_op(text,text,text,text,uuid) from public, anon, authenticated;
grant execute on function public.pe_tiktok_sandbox_link_op(text,text,text,text,uuid) to service_role;
grant usage on schema private to service_role;

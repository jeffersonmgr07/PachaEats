create extension if not exists pg_net with schema extensions;
create table private.pe_push_devices_qa(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 session_id uuid not null unique,
 app_role text not null check(app_role in ('customer','merchant','rider','superadmin')),
 token text not null unique check(length(token) between 40 and 4096),
 enabled boolean not null default true,
 updated_at timestamptz not null default now(),
 last_test_at timestamptz
);
alter table private.pe_push_devices_qa enable row level security;
revoke all on private.pe_push_devices_qa from public,anon,authenticated;
create or replace function private.pe_push_device_qa(p_token text default null,p_app_role text default null,p_disable boolean default false) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; actual text; old private.pe_push_devices_qa%rowtype;
begin
 if u is null or s is null or not exists(select 1 from auth.sessions x where x.id=s and x.user_id=u and (x.not_after is null or x.not_after>now())) then raise exception 'Sesión requerida' using errcode='42501';end if;
 if p_disable then update private.pe_push_devices_qa set enabled=false,updated_at=now() where user_id=u and session_id=s;return true;end if;
 select role into actual from private.pe_user_roles where user_id=u;
 if actual is null or actual is distinct from p_app_role or actual not in ('customer','merchant','rider','superadmin') then raise exception 'Módulo no autorizado' using errcode='42501';end if;
 if actual='merchant' and not exists(select 1 from private.pe_business_members m join public.pe_businesses b on b.id=m.business_id where m.user_id=u and b.status='active') then raise exception 'Restaurante no habilitado' using errcode='42501';end if;
 if actual='rider' and not exists(select 1 from private.pe_riders_qa x where x.user_id=u and x.status='approved') then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 if p_token is null or length(p_token) not between 40 and 4096 or p_token !~ '^[A-Za-z0-9_:\-]+$' then raise exception 'Token inválido';end if;
 perform pg_advisory_xact_lock(84762051);
 select * into old from private.pe_push_devices_qa where token=p_token;
 if found and old.session_id<>s then
  if old.enabled and old.user_id<>u and exists(select 1 from auth.sessions x where x.id=old.session_id and x.user_id=old.user_id and (x.not_after is null or x.not_after>now())) then raise exception 'Desactiva el registro anterior en el dispositivo' using errcode='42501';end if;
  delete from private.pe_push_devices_qa where id=old.id;
 end if;
 insert into private.pe_push_devices_qa(user_id,session_id,app_role,token) values(u,s,actual,p_token)
 on conflict(session_id) do update set token=excluded.token,app_role=excluded.app_role,enabled=true,updated_at=now() where pe_push_devices_qa.user_id=u;
 return true;
end;$$;
create or replace function public.pe_push_device_qa(p_token text default null,p_app_role text default null,p_disable boolean default false) returns boolean language sql set search_path='' as $$select private.pe_push_device_qa(p_token,p_app_role,p_disable)$$;
revoke all on function private.pe_push_device_qa(text,text,boolean),public.pe_push_device_qa(text,text,boolean) from public,anon;
grant execute on function private.pe_push_device_qa(text,text,boolean),public.pe_push_device_qa(text,text,boolean) to authenticated;
create or replace function private.pe_push_reserve_test_qa() returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; d private.pe_push_devices_qa%rowtype;
begin
 if u is null or s is null then raise exception 'Sesión requerida' using errcode='42501';end if;
 update private.pe_push_devices_qa x set last_test_at=now() where x.user_id=u and x.session_id=s and x.enabled and x.app_role=public.pe_my_role() and x.updated_at>now()-interval '30 days'
 and (x.last_test_at is null or x.last_test_at<now()-interval '45 seconds') and exists(select 1 from auth.sessions a where a.id=s and a.user_id=u and (a.not_after is null or a.not_after>now()))
 and (x.app_role<>'merchant' or exists(select 1 from private.pe_business_members m join public.pe_businesses b on b.id=m.business_id where m.user_id=u and b.status='active'))
 and (x.app_role<>'rider' or exists(select 1 from private.pe_riders_qa r where r.user_id=u and r.status='approved'))
 returning * into d;
 if not found then return null;end if;
 return jsonb_build_object('token',d.token,'role',d.app_role);
end;$$;
create or replace function public.pe_push_reserve_test_qa() returns jsonb language sql set search_path='' as $$select private.pe_push_reserve_test_qa()$$;
revoke all on function private.pe_push_reserve_test_qa(),public.pe_push_reserve_test_qa() from public,anon;
grant execute on function private.pe_push_reserve_test_qa(),public.pe_push_reserve_test_qa() to authenticated;
-- A separately generated internal capability authenticates the dry-run probe. No credential is exported.
do $$begin if not exists(select 1 from vault.secrets where name='pe_fcm_probe_qa') then perform vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),'pe_fcm_probe_qa','Pacha Eats internal QA FCM validation capability');end if;end$$;
create or replace function private.pe_fcm_probe_authorize_qa(p_secret text) returns boolean language sql stable security definer set search_path='' as $$select coalesce(length(p_secret)=64 and exists(select 1 from vault.decrypted_secrets where name='pe_fcm_probe_qa' and extensions.digest(decrypted_secret,'sha256')=extensions.digest(p_secret,'sha256')),false)$$;
create or replace function public.pe_fcm_probe_authorize_qa(p_secret text) returns boolean language sql set search_path='' as $$select private.pe_fcm_probe_authorize_qa(p_secret)$$;
revoke all on function private.pe_fcm_probe_authorize_qa(text),public.pe_fcm_probe_authorize_qa(text) from public,anon,authenticated;
grant execute on function private.pe_fcm_probe_authorize_qa(text),public.pe_fcm_probe_authorize_qa(text) to service_role;
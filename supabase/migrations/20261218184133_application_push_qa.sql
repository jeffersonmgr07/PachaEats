-- Independent non-operational push path for application status. Does not change order/offer registrations,
-- outboxes, cron, reminder cadence, sound, default channel or operational session rules.
alter table private.pe_notifications_qa add column event_type text not null default 'general';
create table private.pe_application_push_devices_qa (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.pe_profiles(id),
 session_id uuid not null,
 app_role text not null check(app_role in ('merchant','rider')),
 token text not null unique check(length(token) between 40 and 4096),
 enabled boolean not null default true,
 registered_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(session_id,app_role)
);
create table private.pe_application_push_jobs_qa (
 id uuid primary key default gen_random_uuid(), notice_id uuid not null references private.pe_notifications_qa(id) on delete cascade,
 device_id uuid not null references private.pe_application_push_devices_qa(id) on delete cascade,
 attempts integer not null default 0, next_at timestamptz not null default now(),
 lease_id uuid, lease_until timestamptz, finished_at timestamptz, outcome text,
 unique(notice_id,device_id)
);
create table private.pe_application_push_nonces_qa(nonce_hash bytea primary key,expires_at timestamptz not null);
create table private.pe_application_push_control_qa(id smallint primary key check(id=1),enabled boolean not null default false);
insert into private.pe_application_push_control_qa(id) values(1);
alter table private.pe_application_push_devices_qa enable row level security;
alter table private.pe_application_push_jobs_qa enable row level security;
alter table private.pe_application_push_nonces_qa enable row level security;
alter table private.pe_application_push_control_qa enable row level security;
revoke all on private.pe_application_push_devices_qa,private.pe_application_push_jobs_qa,private.pe_application_push_nonces_qa,private.pe_application_push_control_qa from public,anon,authenticated;
create index pe_application_push_due_qa on private.pe_application_push_jobs_qa(next_at) where finished_at is null;

create function private.pe_application_push_device_qa(p_role text,p_token text default null,p_disable boolean default false)
returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); sid uuid:=nullif(auth.jwt()->>'session_id','')::uuid; existing private.pe_application_push_devices_qa%rowtype;
begin
 if u is null or sid is null or p_role is null or p_role not in ('merchant','rider') or not exists(select 1 from auth.sessions where id=sid and user_id=u and (not_after is null or not_after>now())) then raise exception 'Sesión válida requerida' using errcode='42501';end if;
 if p_disable then update private.pe_application_push_devices_qa set enabled=false,updated_at=now() where user_id=u and session_id=sid and app_role=p_role;return true;end if;
 if p_role='merchant' and not exists(select 1 from private.pe_merchant_applications_qa a join private.pe_user_roles r on r.user_id=a.user_id and r.role='merchant' where a.user_id=u) then raise exception 'Solicitud de comercio requerida' using errcode='42501';end if;
 if p_role='rider' and not exists(select 1 from private.pe_riders_qa a join private.pe_user_roles r on r.user_id=a.user_id and r.role in ('customer','rider') where a.user_id=u) then raise exception 'Solicitud de repartidor requerida' using errcode='42501';end if;
 if p_token is null or length(p_token) not between 40 and 4096 or p_token !~ '^[A-Za-z0-9_:\-]+$' then raise exception 'Token inválido';end if;
 perform pg_advisory_xact_lock(84762052);
 select * into existing from private.pe_application_push_devices_qa where token=p_token;
 if found and (existing.session_id<>sid or existing.app_role<>p_role) then
  if existing.enabled and existing.user_id<>u and exists(select 1 from auth.sessions where id=existing.session_id and user_id=existing.user_id and (not_after is null or not_after>now())) then raise exception 'Desvincula la cuenta anterior antes de activar los avisos' using errcode='42501';end if;
  delete from private.pe_application_push_devices_qa where id=existing.id;
 end if;
 if exists(select 1 from private.pe_push_devices_qa d join auth.sessions s on s.id=d.session_id and s.user_id=d.user_id where d.token=p_token and d.enabled and d.user_id<>u and (s.not_after is null or s.not_after>now())) then raise exception 'Token vinculado a otra cuenta' using errcode='42501';end if;
 insert into private.pe_application_push_devices_qa(user_id,session_id,app_role,token) values(u,sid,p_role,p_token)
 on conflict(session_id,app_role) do update set token=excluded.token,enabled=true,updated_at=now(),
 registered_at=case when not pe_application_push_devices_qa.enabled or pe_application_push_devices_qa.token<>excluded.token then now() else pe_application_push_devices_qa.registered_at end
 where pe_application_push_devices_qa.user_id=u;
 return true;
end $$;
revoke all on function private.pe_application_push_device_qa(text,text,boolean) from public,anon,authenticated;
grant execute on function private.pe_application_push_device_qa(text,text,boolean) to authenticated;
create function public.pe_application_push_device_qa(p_role text,p_token text default null,p_disable boolean default false)
returns boolean language sql security invoker set search_path='' as $$ select private.pe_application_push_device_qa(p_role,p_token,p_disable) $$;
revoke all on function public.pe_application_push_device_qa(text,text,boolean) from public,anon,authenticated;
grant execute on function public.pe_application_push_device_qa(text,text,boolean) to authenticated;

-- Tag only new application events; historical notices remain in the private inbox without being resent.
create or replace function private.pe_notify_merchant_application_qa() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.review_status is distinct from old.review_status then
  insert into private.pe_notifications_qa(user_id,message,event_type) values(new.user_id,case new.review_status when 'approved' then 'Tu solicitud de comercio fue aprobada.' when 'rejected' then 'Tu solicitud de comercio no fue aprobada. Contacta a administración.' when 'review' then 'Tu solicitud de comercio está en revisión.' else 'Tu solicitud de comercio cambió de estado.' end,'merchant_'||new.review_status);
 end if;return new;
end $$;
create or replace function private.pe_notify_rider_qa() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if new.observation is not null and new.observation is distinct from old.observation then insert into private.pe_notifications_qa(user_id,message,event_type) values(new.user_id,'Observación de tu solicitud: '||new.observation,'rider_observation');end if;
 if new.status is distinct from old.status then insert into private.pe_notifications_qa(user_id,message,event_type) values(new.user_id,case new.status when 'approved' then 'Tu solicitud fue aprobada.' when 'rejected' then 'Tu solicitud fue rechazada.' else 'Tu solicitud cambió de estado.' end,'rider_'||new.status);end if;return new;
end $$;
revoke all on function private.pe_notify_merchant_application_qa(),private.pe_notify_rider_qa() from public,anon,authenticated;

create view private.pe_application_push_eligible_qa with (security_invoker=true) as
 select n.id notice_id,d.id device_id,d.token,d.app_role,n.event_type
 from private.pe_notifications_qa n join private.pe_application_push_devices_qa d on d.user_id=n.user_id and d.enabled
 join auth.sessions s on s.id=d.session_id and s.user_id=d.user_id
 where n.created_at>=d.registered_at and n.created_at>now()-interval '24 hours' and d.updated_at>now()-interval '30 days'
 and n.event_type in ('merchant_approved','merchant_rejected','merchant_review','rider_approved','rider_rejected','rider_observation','rider_suspended')
 and split_part(n.event_type,'_',1)=d.app_role and (s.not_after is null or s.not_after>now())
 and not exists(select 1 from private.pe_push_devices_qa x join auth.sessions sx on sx.id=x.session_id and sx.user_id=x.user_id where x.token=d.token and x.enabled and x.user_id<>d.user_id and (sx.not_after is null or sx.not_after>now()));
revoke all on private.pe_application_push_eligible_qa from public,anon,authenticated;

create function private.pe_application_push_prepare_qa() returns integer language plpgsql security definer set search_path='' as $$
declare n integer;
begin
 insert into private.pe_application_push_jobs_qa(notice_id,device_id) select notice_id,device_id from private.pe_application_push_eligible_qa on conflict(notice_id,device_id) do nothing;
 update private.pe_application_push_jobs_qa j set finished_at=now(),outcome='expired' where j.finished_at is null and (j.attempts>=4 or not exists(select 1 from private.pe_application_push_eligible_qa e where e.notice_id=j.notice_id and e.device_id=j.device_id)) and (j.lease_until is null or j.lease_until<now());
 select count(*) into n from private.pe_application_push_jobs_qa where finished_at is null and next_at<=now() and (lease_until is null or lease_until<now());
 return n;
end $$;
revoke all on function private.pe_application_push_prepare_qa() from public,anon,authenticated;
create function public.pe_application_push_claim_qa() returns jsonb language plpgsql security definer set search_path='' as $$
declare v jsonb;
begin
 with chosen as(select j.id from private.pe_application_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and j.attempts<4 and (j.lease_until is null or j.lease_until<now()) and exists(select 1 from private.pe_application_push_eligible_qa e where e.notice_id=j.notice_id and e.device_id=j.device_id) order by j.next_at,j.id limit 5 for update of j skip locked),
 leased as(update private.pe_application_push_jobs_qa j set lease_id=gen_random_uuid(),lease_until=now()+interval '2 minutes',attempts=j.attempts+1 from chosen where j.id=chosen.id returning j.id,j.lease_id,j.notice_id,j.device_id)
 select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'lease',l.lease_id,'notice',l.notice_id,'token',e.token,'role',e.app_role,'event',e.event_type)),'[]'::jsonb) into v
 from leased l join private.pe_application_push_eligible_qa e on e.notice_id=l.notice_id and e.device_id=l.device_id;
 return v;
end $$;
revoke all on function public.pe_application_push_claim_qa() from public,anon,authenticated;
grant execute on function public.pe_application_push_claim_qa() to service_role;
create function public.pe_application_push_finish_qa(p_id uuid,p_lease uuid,p_outcome text) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_outcome is null or p_outcome not in ('sent','retry','permanent') then raise exception 'Resultado inválido';end if;
 update private.pe_application_push_jobs_qa set outcome=p_outcome,finished_at=case when p_outcome in ('sent','permanent') or attempts>=4 then now() end,
 next_at=now()+interval '1 minute',lease_id=null,lease_until=null where id=p_id and lease_id=p_lease and finished_at is null;
 return found;
end $$;
revoke all on function public.pe_application_push_finish_qa(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.pe_application_push_finish_qa(uuid,uuid,text) to service_role;
create function public.pe_application_push_consume_qa(p_nonce text) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_nonce is null or p_nonce !~ '^[a-f0-9]{64}$' then return false;end if;
 delete from private.pe_application_push_nonces_qa where nonce_hash=extensions.digest(p_nonce,'sha256') and expires_at>now();
 return found;
end $$;
revoke all on function public.pe_application_push_consume_qa(text) from public,anon,authenticated;
grant execute on function public.pe_application_push_consume_qa(text) to service_role;
create function private.pe_application_push_tick_qa() returns bigint language plpgsql security definer set search_path='' as $$
declare nonce text; req bigint;
begin
 if not exists(select 1 from private.pe_application_push_control_qa where id=1 and enabled) then return null;end if;
 if private.pe_application_push_prepare_qa()=0 then return null;end if;
 nonce:=encode(extensions.gen_random_bytes(32),'hex');
 delete from private.pe_application_push_nonces_qa where expires_at<=now();
 insert into private.pe_application_push_nonces_qa values(extensions.digest(nonce,'sha256'),now()+interval '60 seconds');
 select net.http_post(url:='https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/pe-fcm-qa',headers:=jsonb_build_object('Content-Type','application/json','x-pe-notice-probe',nonce),body:='{"mode":"dispatch_application"}'::jsonb,timeout_milliseconds:=60000) into req;
 return req;
end $$;
revoke all on function private.pe_application_push_tick_qa() from public,anon,authenticated;
-- A separate disabled scheduler; enable only after Edge deployment, APK installation and FCM tests.
select cron.schedule('pe-application-push-qa','30 seconds','select private.pe_application_push_tick_qa();');

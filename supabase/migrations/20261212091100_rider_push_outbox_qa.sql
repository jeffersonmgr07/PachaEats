create table private.pe_rider_push_jobs_qa(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references private.pe_orders_qa(id) on delete cascade,device_id uuid not null references private.pe_push_devices_qa(id) on delete cascade,
 created_at timestamptz not null default now(),next_at timestamptz not null default now(),lease_id uuid,lease_until timestamptz,attempts int not null default 0,sent_count int not null default 0,last_result text check(last_result in ('sent','retry','permanent','expired')),finished_at timestamptz,unique(order_id,device_id)
);
alter table private.pe_rider_push_jobs_qa enable row level security;
revoke all on private.pe_rider_push_jobs_qa from public,anon,authenticated;
create index pe_rider_push_due_qa on private.pe_rider_push_jobs_qa(next_at) where finished_at is null;
create view private.pe_rider_push_eligible_qa with (security_invoker=true) as
select o.id as order_id,d.id as device_id,d.token
from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id and b.status='active'
join private.pe_riders_qa r on r.status='approved' and r.online and r.last_seen>now()-interval '2 minutes' and r.vehicle<>'quad' and (r.vehicle not in ('motorcycle','car') or r.vehicle_plate is not null)
join private.pe_user_roles rr on rr.user_id=r.user_id and rr.role='rider'
join private.pe_push_devices_qa d on d.user_id=r.user_id and d.app_role='rider' and d.enabled
join auth.sessions s on s.id=d.session_id and s.user_id=d.user_id
where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>r.user_id
and o.accepted_at>now()-interval '10 minutes' and o.accepted_at>=d.updated_at and d.updated_at>now()-interval '30 days' and (s.not_after is null or s.not_after>now())
and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(o.accepted_at,now())
and not exists(select 1 from private.pe_orders_qa a where a.rider_id=r.user_id and a.status not in ('delivered','rejected','cancelled'));
revoke all on private.pe_rider_push_eligible_qa from public,anon,authenticated;
create or replace function private.pe_push_prepare_rider_qa() returns integer language plpgsql set search_path='' as $$
declare n integer;
begin
 insert into private.pe_rider_push_jobs_qa(order_id,device_id) select distinct order_id,device_id from private.pe_rider_push_eligible_qa on conflict(order_id,device_id) do nothing;
 update private.pe_rider_push_jobs_qa j set finished_at=now(),last_result='expired',lease_id=null,lease_until=null
 where j.finished_at is null and (j.attempts>=4 or j.sent_count>=1 or not exists(select 1 from private.pe_rider_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id)) and (j.lease_until is null or j.lease_until<now());
 select count(*) into n from private.pe_rider_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and (j.lease_until is null or j.lease_until<now());return n;
end;$$;
revoke all on function private.pe_push_prepare_rider_qa() from public,anon,authenticated;
create or replace function public.pe_push_claim_rider_qa() returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 with picked as (select j.id from private.pe_rider_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and j.attempts<4 and j.sent_count=0 and (j.lease_until is null or j.lease_until<now()) and exists(select 1 from private.pe_rider_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id) order by j.next_at,j.id limit 5 for update of j skip locked),
 leased as (update private.pe_rider_push_jobs_qa j set lease_id=gen_random_uuid(),lease_until=now()+interval '2 minutes',attempts=j.attempts+1 from picked p where j.id=p.id returning j.id,j.order_id,j.device_id,j.lease_id)
 select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'lease',l.lease_id,'order',l.order_id,'token',e.token)),'[]'::jsonb) into result from leased l join private.pe_rider_push_eligible_qa e on e.order_id=l.order_id and e.device_id=l.device_id;
 return result;
end;$$;
revoke all on function public.pe_push_claim_rider_qa() from public,anon,authenticated;
grant execute on function public.pe_push_claim_rider_qa() to service_role;
create or replace function public.pe_push_finish_rider_qa(p_id uuid,p_lease uuid,p_outcome text) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_outcome is null or p_outcome not in ('sent','retry','permanent') then raise exception 'Invalid result';end if;
 update private.pe_rider_push_jobs_qa set last_result=p_outcome,sent_count=sent_count+(case when p_outcome='sent' then 1 else 0 end),finished_at=case when p_outcome in ('sent','permanent') or attempts>=4 then now() else null end,next_at=now()+interval '20 seconds',lease_id=null,lease_until=null where id=p_id and lease_id=p_lease and finished_at is null;return found;
end;$$;
revoke all on function public.pe_push_finish_rider_qa(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.pe_push_finish_rider_qa(uuid,uuid,text) to service_role;
begin;
create table private.pe_incidents(
 id uuid primary key default gen_random_uuid(),order_id uuid not null,kind text not null,
 opened timestamptz not null default now(),actor uuid,action text,closed timestamptz,
 occurrence timestamptz not null,unique(order_id,kind,occurrence));
create table private.pe_notice_jobs(
 id uuid primary key default gen_random_uuid(),event_id uuid not null,kind text not null,device uuid not null,
 recipient uuid not null,sid uuid not null,role text not null, due timestamptz not null default now(),
 expires timestamptz not null,attempts int not null default 0,lease uuid,done boolean not null default false,
 unique(event_id,kind,device));
create index pe_notice_pending on private.pe_notice_jobs(due) where not done;
create table private.pe_watch_limits(key text primary key,minutes int check(minutes between 1 and 720) not null);
insert into private.pe_watch_limits values('kitchen',20),('waiting',10),('no_rider',5),('custody',45);
revoke all on private.pe_incidents,private.pe_notice_jobs,private.pe_watch_limits from public,anon,authenticated;

create function private.pe_queue_notice() returns trigger language plpgsql security definer set search_path='' as $$
declare who uuid; app text; event uuid; category text; life interval:='30 minutes';
begin
 if tg_table_name='pe_orders_qa' then
  if new.status='ready' and old.status is distinct from new.status and new.address_snapshot->>'service'='pickup' then
   event:=new.id;who:=new.customer_id;app:='customer';category:='pickup_ready';
  elsif old.rider_id is not null and new.rider_id is null and new.status in ('accepted','preparing','ready') and new.fulfillment='platform' and new.address_snapshot->>'service' is distinct from 'pickup' then
   insert into private.pe_incidents(order_id,kind,occurrence) values(new.id,'released',coalesce(old.rider_assigned_at,now())) on conflict do nothing;
   return new;
  else return new;end if;
 elsif tg_table_name='pe_transfer' then
  event:=new.batch;category:='payment_recorded';life:='1 day';
  select w.kind,w.recipient into app,who from private.pe_weekly w where w.id=new.batch;
 else
  event:=new.id;category:='order_incident';app:='superadmin';
 end if;
 insert into private.pe_notice_jobs(event_id,kind,device,recipient,sid,role,expires)
 select event,category,d.id,d.user_id,d.session_id,app,now()+life from private.pe_push_devices_qa d
 where d.enabled and d.session_id is not null and d.app_role=app and (app='superadmin' or (app<>'merchant' and d.user_id=who) or (app='merchant' and exists(select from private.pe_business_members m where m.business_id=who and m.user_id=d.user_id and m.role='owner')))
 and d.updated_at>now()-interval '30 days' on conflict do nothing;
 return new;
end $$;
create trigger pe_notice_pickup after update of status,rider_id on private.pe_orders_qa for each row execute function private.pe_queue_notice();
create trigger pe_notice_paid after insert on private.pe_transfer for each row execute function private.pe_queue_notice();
create trigger pe_notice_incident after insert on private.pe_incidents for each row execute function private.pe_queue_notice();

create function private.pe_watch_orders() returns void language plpgsql security definer set search_path='' as $$
begin
 delete from private.pe_notice_jobs where expires<now()-interval '1 day';
 insert into private.pe_incidents(order_id,kind,occurrence)
 select o.id,l.key,t.since_at from private.pe_orders_qa o cross join private.pe_watch_limits l
 cross join lateral (select case
 when l.key='kitchen' and o.status in ('accepted','preparing') then o.accepted_at
 when l.key='waiting' and o.status='ready' then coalesce((select max((item->>'at')::timestamptz) from jsonb_array_elements(o.history) item where item->>'status'='ready'),o.updated_at)
 when l.key='no_rider' and o.rider_id is null and o.fulfillment='platform' and o.address_snapshot->>'service' is distinct from 'pickup' and o.status in ('accepted','preparing','ready') then coalesce(o.dispatch_restarted_at,o.rider_requested_at)
 when l.key='custody' and o.status in ('picked_up','on_the_way') and o.rider_id is not null then o.updated_at end since_at) t
 where o.status in ('accepted','preparing','ready','picked_up','on_the_way') and t.since_at<=now()-make_interval(mins=>l.minutes)
 on conflict do nothing;
end $$;
select cron.schedule('pe_watch_orders','* * * * *','select private.pe_watch_orders()');
create function public.pe_watch_list(p_close uuid default null,p_action text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare target uuid;
begin
 perform private.pe_require_admin_qa();
 if p_close is not null then
  if coalesce(length(trim(p_action)),0) not between 5 and 300 then raise exception 'Indica la intervención realizada';end if;
  update private.pe_incidents set closed=now(),actor=auth.uid(),action=trim(p_action) where id=p_close and closed is null returning order_id into target;
  if found then insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(auth.uid(),'incident_closed',target,trim(p_action),jsonb_build_object('incident',p_close));end if;
 end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'kind',i.kind,'opened',i.opened,'order',o.id,'business',o.business_name,'status',o.status,'created',o.created_at,'total',o.subtotal_cents+o.delivery_cents,'items',o.items) order by i.opened desc),'[]') from private.pe_incidents i join private.pe_orders_qa o on o.id=i.order_id where i.closed is null);
end $$;
create view private.pe_due_notices as
 select j.id,d.token from private.pe_notice_jobs j join private.pe_push_devices_qa d on d.id=j.device and d.user_id=j.recipient and d.session_id=j.sid and d.app_role=j.role and d.enabled
 join auth.sessions s on s.id=j.sid and s.user_id=j.recipient and (s.not_after is null or s.not_after>now())
 where not j.done and j.attempts<4 and j.due<=now() and j.expires>now()
 and exists(select from private.pe_user_roles r where r.user_id=j.recipient and r.role=j.role)
 and (j.role not in ('merchant','rider') or private.pe_operational_session_ok_qa(j.recipient,j.sid))
 and (case j.kind
 when 'pickup_ready' then exists(select from private.pe_orders_qa o where o.id=j.event_id and o.customer_id=j.recipient and o.status='ready' and o.address_snapshot->>'service'='pickup')
 when 'order_incident' then exists(select from private.pe_incidents i where i.id=j.event_id and i.closed is null)
 when 'payment_recorded' then exists(select from private.pe_transfer t join private.pe_weekly w on t.batch=w.id left join private.pe_business_members b on b.business_id=w.recipient and b.role='owner' where w.id=j.event_id and w.kind=j.role and j.recipient=case when w.kind='merchant' then b.user_id else w.recipient end)
 else false end);
revoke all on private.pe_due_notices from public,anon,authenticated;
create function public.pe_notice_claim() returns jsonb language sql security definer set search_path='' as $$
 with picked as (select j.id,v.token from private.pe_notice_jobs j join private.pe_due_notices v using(id) order by j.due limit 8 for update of j skip locked),
 leased as (update private.pe_notice_jobs j set due=now()+interval '2 minutes',attempts=attempts+1,lease=gen_random_uuid() from picked p where j.id=p.id returning j.id,j.lease,j.event_id,j.kind,j.role,p.token)
 select coalesce(jsonb_agg(to_jsonb(leased)),'[]') from leased
$$;
create function public.pe_notice_finish(p_id uuid,p_lease uuid) returns void language sql security definer set search_path='' as $$
 update private.pe_notice_jobs set done=true where id=p_id and lease=p_lease
$$;
revoke all on function private.pe_watch_orders(),private.pe_queue_notice(),public.pe_notice_claim(),public.pe_notice_finish(uuid,uuid),public.pe_watch_list(uuid,text) from public,anon,authenticated;
grant execute on function public.pe_watch_list(uuid,text) to authenticated;
grant execute on function public.pe_notice_claim(),public.pe_notice_finish(uuid,uuid) to service_role;
CREATE OR REPLACE FUNCTION private.pe_push_tick_qa()
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare merchant_due integer; rider_due integer;
begin
 merchant_due:=private.pe_push_prepare_merchant_qa();rider_due:=private.pe_push_prepare_rider_qa();
 if merchant_due+rider_due=0 and not exists(select from private.pe_due_notices) then return null;end if;
 return private.pe_push_request_qa('dispatch_merchant');
end;$function$
;
commit;

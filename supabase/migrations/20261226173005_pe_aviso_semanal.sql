begin;
create or replace function public.pe_notice_claim() returns jsonb language sql security definer set search_path='' as $$
 with picked as (select j.id,v.token from private.pe_notice_jobs j join private.pe_due_notices v using(id) order by j.due limit 8 for update of j skip locked),
 leased as (update private.pe_notice_jobs j set due=now()+interval '2 minutes',attempts=attempts+1,lease=gen_random_uuid() from picked p where j.id=p.id returning j.id,j.lease,j.event_id,j.kind,j.role,p.token)
 select coalesce(jsonb_agg(to_jsonb(leased)||case when leased.kind='payment_recorded' then jsonb_build_object('week',to_char(w.monday,'IYYY-"S"IW'),'net_cents',w.net::text) else '{}'::jsonb end),'[]') from leased left join private.pe_weekly w on leased.kind='payment_recorded' and w.id=leased.event_id
$$;
commit;

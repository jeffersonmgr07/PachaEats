create or replace function public.pe_push_status_qa() returns boolean language sql stable security definer set search_path='' as $$select coalesce(exists(select 1 from private.pe_push_devices_qa d where d.user_id=auth.uid() and d.session_id=nullif(auth.jwt()->>'session_id','')::uuid and d.enabled and d.app_role=public.pe_my_role()),false)$$;
revoke all on function public.pe_push_status_qa() from public,anon;
grant execute on function public.pe_push_status_qa() to authenticated;
CREATE OR REPLACE FUNCTION public.pe_push_claim_rider_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 with picked as (select j.id from private.pe_rider_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and j.attempts<32 and j.sent_count<24 and (j.lease_until is null or j.lease_until<now()) and exists(select 1 from private.pe_rider_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id) order by j.next_at,j.id limit 5 for update of j skip locked),
 leased as (update private.pe_rider_push_jobs_qa j set lease_id=gen_random_uuid(),lease_until=now()+interval '2 minutes',attempts=j.attempts+1 from picked p where j.id=p.id returning j.id,j.order_id,j.device_id,j.lease_id)
 select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'lease',l.lease_id,'order',l.order_id,'token',e.token)),'[]'::jsonb) into result from leased l join private.pe_rider_push_eligible_qa e on e.order_id=l.order_id and e.device_id=l.device_id;
 return result;
end;$function$
;
CREATE OR REPLACE FUNCTION public.pe_push_finish_merchant_qa(p_id uuid, p_lease uuid, p_outcome text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if p_outcome is null or p_outcome not in ('sent','retry','permanent') then raise exception 'Invalid result';end if;
 update private.pe_merchant_push_jobs_qa set last_result=p_outcome,sent_count=sent_count+(case when p_outcome='sent' then 1 else 0 end),
 finished_at=case when p_outcome='permanent' or attempts>=32 or (p_outcome='sent' and sent_count>=23) then now() else null end,
 next_at=now()+case when p_outcome='sent' then interval '5 seconds' else interval '20 seconds' end,lease_id=null,lease_until=null
 where id=p_id and lease_id=p_lease and finished_at is null;
 return found;
end;$function$
;
CREATE OR REPLACE FUNCTION public.pe_push_finish_rider_qa(p_id uuid, p_lease uuid, p_outcome text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if p_outcome is null or p_outcome not in ('sent','retry','permanent') then raise exception 'Invalid result';end if;
 update private.pe_rider_push_jobs_qa set last_result=p_outcome,sent_count=sent_count+(case when p_outcome='sent' then 1 else 0 end),finished_at=case when p_outcome='permanent' or attempts>=32 or (p_outcome='sent' and sent_count>=23) then now() else null end,next_at=now()+case when p_outcome='sent' then interval '5 seconds' else interval '20 seconds' end,lease_id=null,lease_until=null where id=p_id and lease_id=p_lease and finished_at is null;return found;
end;$function$
;
CREATE OR REPLACE FUNCTION private.pe_push_prepare_merchant_qa()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare n integer;
begin
 insert into private.pe_merchant_push_jobs_qa(order_id,device_id)
 select distinct order_id,device_id from private.pe_merchant_push_eligible_qa on conflict(order_id,device_id) do nothing;
 update private.pe_merchant_push_jobs_qa j set finished_at=now(),last_result='expired',lease_id=null,lease_until=null
 where j.finished_at is null and (j.attempts>=32 or j.sent_count>=24 or not exists(select 1 from private.pe_merchant_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id))
 and (j.lease_until is null or j.lease_until<now());
 select count(*) into n from private.pe_merchant_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and (j.lease_until is null or j.lease_until<now());
 return n;
end;$function$
;
CREATE OR REPLACE FUNCTION public.pe_push_claim_merchant_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 with picked as (
 select j.id from private.pe_merchant_push_jobs_qa j
 where j.finished_at is null and j.next_at<=now() and j.attempts<32 and j.sent_count<24
 and (j.lease_until is null or j.lease_until<now())
 and exists(select 1 from private.pe_merchant_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id)
 order by j.next_at,j.id limit 5 for update of j skip locked
 ), leased as (
 update private.pe_merchant_push_jobs_qa j set lease_id=gen_random_uuid(),lease_until=now()+interval '2 minutes',attempts=j.attempts+1
 from picked p where j.id=p.id returning j.id,j.order_id,j.device_id,j.lease_id
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'lease',l.lease_id,'order',l.order_id,'token',e.token)),'[]'::jsonb) into result
 from leased l join private.pe_merchant_push_eligible_qa e on e.order_id=l.order_id and e.device_id=l.device_id;
 return result;
end;$function$
;
CREATE OR REPLACE FUNCTION private.pe_push_prepare_rider_qa()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare n integer;
begin
 insert into private.pe_rider_push_jobs_qa(order_id,device_id) select distinct order_id,device_id from private.pe_rider_push_eligible_qa on conflict(order_id,device_id) do nothing;
 update private.pe_rider_push_jobs_qa j set finished_at=now(),last_result='expired',lease_id=null,lease_until=null
 where j.finished_at is null and (j.attempts>=32 or j.sent_count>=24 or not exists(select 1 from private.pe_rider_push_eligible_qa e where e.order_id=j.order_id and e.device_id=j.device_id)) and (j.lease_until is null or j.lease_until<now());
 select count(*) into n from private.pe_rider_push_jobs_qa j where j.finished_at is null and j.next_at<=now() and (j.lease_until is null or j.lease_until<now());return n;
end;$function$
;
select cron.schedule('pe-merchant-push-qa','5 seconds','select private.pe_push_tick_qa();');
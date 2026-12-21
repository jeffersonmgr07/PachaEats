CREATE OR REPLACE FUNCTION public.pe_push_finish_merchant_qa(p_id uuid, p_lease uuid, p_outcome text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if p_outcome='unregistered' then
  update private.pe_push_devices_qa d set enabled=false from private.pe_merchant_push_jobs_qa j
  where j.id=p_id and j.lease_id=p_lease and j.finished_at is null and d.id=j.device_id
    and d.app_role='merchant' and d.updated_at<j.created_at;
  p_outcome:='permanent';
 end if;
 if p_outcome is null or p_outcome not in ('sent','retry','permanent') then raise exception 'Invalid result';end if;
 update private.pe_merchant_push_jobs_qa set last_result=p_outcome,sent_count=sent_count+(case when p_outcome='sent' then 1 else 0 end),
 finished_at=case when p_outcome='permanent' or attempts>=32 or (p_outcome='sent' and sent_count>=23) then now() else null end,
 next_at=now()+case when p_outcome='sent' then interval '5 seconds' else interval '20 seconds' end,lease_id=null,lease_until=null
 where id=p_id and lease_id=p_lease and finished_at is null;
 return found;
end;$function$
; 
create or replace function private.pe_merchant_retry_new_token() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.app_role='merchant' and new.enabled and new.token is distinct from old.token then
  update private.pe_merchant_push_jobs_qa j set next_at=now(),finished_at=null,last_result=null
  where j.device_id=new.id and j.last_result='permanent' and j.sent_count=0 and j.attempts<32
    and exists(select from private.pe_merchant_push_eligible_qa e where e.device_id=new.id and e.order_id=j.order_id);
 end if;
 return new;
end $$;
revoke all on function private.pe_merchant_retry_new_token() from public,anon,authenticated;
create trigger pe_retry_if_token_changes after update of token on private.pe_push_devices_qa for each row execute function private.pe_merchant_retry_new_token();
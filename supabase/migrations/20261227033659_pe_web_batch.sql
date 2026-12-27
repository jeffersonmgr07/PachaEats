create or replace function public.pe_web_work(p_secret text,p_keys jsonb default null,p_results jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare k jsonb;res jsonb;batch jsonb;
begin
 select keys into k from private.pe_web_state where id=true and secret::text=p_secret limit 1 for update;
 if not found then raise insufficient_privilege;end if;
 if p_results is not null then
 for res in select * from jsonb_array_elements(p_results) loop
 update private.pe_web_sent set done=(res->>'ok')::boolean where device=(res->>'device_id')::uuid and event=res->>'event';
 if (res->>'gone')::boolean then delete from private.pe_web_devices where id=(res->>'device_id')::uuid;end if;
 end loop;return '{}'::jsonb;end if;
 if k is null then update private.pe_web_state set keys=p_keys where id=true;k:=p_keys;end if;
 with jobs as materialized (select distinct on (device_id,event) * from private.pe_web_pending limit 20), claimed as (
 insert into private.pe_web_sent(device,event) select device_id,event from jobs on conflict(device,event) do update set tries=private.pe_web_sent.tries+1,at_time=now() returning device)
 select jsonb_agg(j) into batch from jobs j;
 return jsonb_build_object('keys',k,'jobs',coalesce(batch,'[]'::jsonb));
end $$;

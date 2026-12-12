create table private.pe_push_internal_requests_qa(
 nonce_hash bytea primary key, purpose text not null check(purpose in ('validate_only','dispatch_merchant')), expires_at timestamptz not null
);
alter table private.pe_push_internal_requests_qa enable row level security;
revoke all on private.pe_push_internal_requests_qa from public,anon,authenticated;
create or replace function public.pe_fcm_consume_qa(p_secret text,p_mode text) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_secret is null or p_secret !~ '^[a-f0-9]{64}$' or p_mode is null or p_mode not in ('validate_only','dispatch_merchant') then return false;end if;
 delete from private.pe_push_internal_requests_qa where nonce_hash=extensions.digest(p_secret,'sha256') and purpose=p_mode and expires_at>now();
 return found;
end;$$;
revoke all on function public.pe_fcm_consume_qa(text,text) from public,anon,authenticated;
grant execute on function public.pe_fcm_consume_qa(text,text) to service_role;
revoke execute on function public.pe_fcm_probe_authorize_qa(text) from service_role;
create or replace function private.pe_push_request_qa(p_mode text) returns bigint language plpgsql set search_path='' as $$
declare nonce text:=encode(extensions.gen_random_bytes(32),'hex'); req bigint;
begin
 if p_mode is null or p_mode not in ('validate_only','dispatch_merchant') then raise exception 'Invalid mode';end if;
 delete from private.pe_push_internal_requests_qa where expires_at<=now();
 insert into private.pe_push_internal_requests_qa(nonce_hash,purpose,expires_at) values(extensions.digest(nonce,'sha256'),p_mode,now()+interval '60 seconds');
 select net.http_post(url:='https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/pe-fcm-qa',headers:=jsonb_build_object('Content-Type','application/json','x-pe-probe',nonce),body:=jsonb_build_object('mode',p_mode),timeout_milliseconds:=60000) into req;
 return req;
end;$$;
revoke all on function private.pe_push_request_qa(text) from public,anon,authenticated;
create or replace function private.pe_push_tick_qa() returns bigint language plpgsql set search_path='' as $$
begin
 if private.pe_push_prepare_merchant_qa()=0 then return null;end if;
 return private.pe_push_request_qa('dispatch_merchant');
end;$$;
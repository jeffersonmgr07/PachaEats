begin;
do $$
declare u uuid; old_s uuid; new_s uuid; role_name text;
begin
 for u,role_name in select distinct a.user_id,a.role from private.pe_user_roles a where a.role in ('merchant','rider') and (select count(*) from auth.sessions s where s.user_id=a.user_id)>1 loop
 select id into new_s from auth.sessions where user_id=u order by created_at desc,id desc limit 1;
 select id into old_s from auth.sessions where user_id=u order by created_at asc,id asc limit 1;
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',old_s,'role','authenticated')::text,true);
 if public.pe_operational_session_qa() then raise exception 'Old device still authorized';end if;
 if public.pe_my_role() is not null then raise exception 'Old device retains operational role';end if;
 if role_name='merchant' and exists(select 1 from private.pe_managed_business_ids()) then raise exception 'Old device retains business access';end if;
 if public.pe_push_status_qa() then raise exception 'Old device push still enabled';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',new_s,'role','authenticated')::text,true);
 if not public.pe_operational_session_qa() or public.pe_my_role() is distinct from role_name then raise exception 'Latest device rejected';end if;
 end loop;
end;$$;
rollback;
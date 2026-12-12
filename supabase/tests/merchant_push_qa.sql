begin;
do $$
declare merchant uuid; sid uuid; source private.pe_orders_qa%rowtype; oid uuid:=gen_random_uuid(); claim jsonb; j jsonb; fake text:='QA-only-fake-token-'||repeat('x',90);
begin
 select o.* into source from private.pe_orders_qa o where exists(select 1 from private.pe_business_members m join private.pe_user_roles rr on rr.user_id=m.user_id and rr.role='merchant' join public.pe_businesses b on b.id=m.business_id and b.status='active' where m.business_id=o.business_id and m.role in ('owner','manager')) limit 1;
 if source.id is null then raise exception 'Missing QA order fixture';end if;
 select m.user_id,s.id into merchant,sid from private.pe_business_members m join private.pe_user_roles rr on rr.user_id=m.user_id and rr.role='merchant' join auth.sessions s on s.user_id=m.user_id where m.business_id=source.business_id and m.role in ('owner','manager') and (s.not_after is null or s.not_after>now()) limit 1;
 if merchant is null then raise exception 'Missing QA merchant session';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',merchant,'role','authenticated','session_id',sid)::text,true);
 perform set_config('request.jwt.claim.sub',merchant::text,true);
 if not public.pe_push_device_qa(fake,'merchant',false) then raise exception 'Registration failed';end if;
 begin perform public.pe_push_device_qa(fake,'superadmin',false);raise exception 'Role escalation permitted';exception when insufficient_privilege then null;end;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,status,delivery_mode,fulfillment,delivery_pin,created_at,updated_at)
 values(oid,source.customer_id,source.business_id,gen_random_uuid(),source.business_name,source.address_snapshot,source.items,source.subtotal_cents,source.delivery_cents,'pending_restaurant',source.delivery_mode,source.fulfillment,'123456',now(),now());
 perform private.pe_push_prepare_merchant_qa();
 if (select count(*) from private.pe_merchant_push_jobs_qa where order_id=oid)<>1 then raise exception 'Expected one scoped outbox job';end if;
 claim:=public.pe_push_claim_merchant_qa();
 select value into j from jsonb_array_elements(claim) where value->>'order'=oid::text;
 if j is null or j->>'token'<>fake then raise exception 'Claim incorrect';end if;
 if exists(select 1 from jsonb_array_elements(public.pe_push_claim_merchant_qa()) where value->>'id'=j->>'id') then raise exception 'Double claim';end if;
 if not public.pe_push_finish_merchant_qa((j->>'id')::uuid,(j->>'lease')::uuid,'sent') then raise exception 'Ack failed';end if;
 update private.pe_orders_qa set status='accepted',accepted_at=now() where id=oid;
 perform private.pe_push_prepare_merchant_qa();
 if not exists(select 1 from private.pe_merchant_push_jobs_qa where order_id=oid and finished_at is not null and sent_count=1) then raise exception 'Pending reminder not stopped';end if;
 if not public.pe_push_device_qa(null,null,true) then raise exception 'Disable failed';end if;
 if public.pe_push_reserve_test_qa() is not null then raise exception 'Disabled device eligible';end if;
end;$$;
rollback;
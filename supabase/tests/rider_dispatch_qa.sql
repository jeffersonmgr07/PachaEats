begin;
do $$
declare u uuid; sid uuid; source private.pe_orders_qa%rowtype; b public.pe_businesses%rowtype; oid uuid:=gen_random_uuid(); d uuid; j jsonb; fake text:='QA-rider-fake-'||repeat('x',90);
begin
 select r.user_id,s.id into u,sid from private.pe_riders_qa r join auth.sessions s on s.user_id=r.user_id where r.status='approved' and r.vehicle<>'quad' and (r.vehicle not in ('motorcycle','car') or r.vehicle_plate is not null) and (s.not_after is null or s.not_after>now()) limit 1;
 if u is null then raise exception 'Missing approved rider fixture';end if;
 select o.* into source from private.pe_orders_qa o join public.pe_businesses biz on biz.id=o.business_id and biz.status='active' where o.fulfillment='platform' and o.customer_id<>u limit 1;
 if source.id is null then raise exception 'Missing platform order fixture';end if;
 select * into b from public.pe_businesses where id=source.business_id;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','session_id',sid)::text,true);
 perform set_config('request.jwt.claim.sub',u::text,true);
 if not public.pe_push_device_qa(fake,'rider',false) then raise exception 'Registration failed';end if;
 select id into d from private.pe_push_devices_qa where token=fake;
 insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,status,delivery_mode,fulfillment,delivery_pin,created_at,updated_at,accepted_at)
 values(oid,source.customer_id,source.business_id,gen_random_uuid(),source.business_name,source.address_snapshot,source.items,source.subtotal_cents,source.delivery_cents,'accepted',source.delivery_mode,'platform','123456',now(),now(),now());
 perform private.pe_rider_presence_qa(false);
 if exists(select 1 from private.pe_rider_push_eligible_qa where order_id=oid and device_id=d) then raise exception 'Offline rider eligible';end if;
 perform private.pe_rider_presence_qa(true,b.pickup_lat,b.pickup_lng);
 if not exists(select 1 from private.pe_rider_push_eligible_qa where order_id=oid and device_id=d) then raise exception 'Near rider not eligible';end if;
 if not exists(select 1 from jsonb_array_elements(private.pe_rider_feed_qa()->'offers') e where e->>'id'=oid::text) then raise exception 'Feed missing offer';end if;
 update private.pe_riders_qa set last_seen=now()-interval '3 minutes' where user_id=u;
 if exists(select 1 from private.pe_rider_push_eligible_qa where order_id=oid and device_id=d) then raise exception 'Stale rider eligible';end if;
 perform private.pe_rider_presence_qa(true,b.pickup_lat,b.pickup_lng+0.1);
 if exists(select 1 from private.pe_rider_push_eligible_qa where order_id=oid and device_id=d) then raise exception 'Distant rider eligible';end if;
 begin perform private.pe_rider_action_qa(oid,'accept',null);raise exception 'Out-of-range accepted' using errcode='XX000';exception when raise_exception then null;end;
 perform private.pe_rider_presence_qa(true,b.pickup_lat,b.pickup_lng);
 perform private.pe_push_prepare_rider_qa();
 select value into j from jsonb_array_elements(public.pe_push_claim_rider_qa()) where value->>'order'=oid::text and value->>'token'=fake;
 if j is null then raise exception 'Missing outbox claim';end if;
 if exists(select 1 from jsonb_array_elements(public.pe_push_claim_rider_qa()) where value->>'id'=j->>'id') then raise exception 'Duplicate lease';end if;
 if not public.pe_push_finish_rider_qa((j->>'id')::uuid,(j->>'lease')::uuid,'sent') then raise exception 'Ack failed';end if;
 perform private.pe_rider_action_qa(oid,'accept',null);
 if not exists(select 1 from private.pe_orders_qa where id=oid and rider_id=u) then raise exception 'Assign failed';end if;
 begin perform private.pe_rider_action_qa(oid,'accept',null);raise exception 'Double acceptance' using errcode='XX000';exception when raise_exception then null;end;
 if exists(select 1 from private.pe_rider_push_eligible_qa where order_id=oid) then raise exception 'Assigned order still eligible';end if;
end;$$;
rollback;
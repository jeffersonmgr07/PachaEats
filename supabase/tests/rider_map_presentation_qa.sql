-- QA-only verification; no real order remains.
begin;
do $$
declare o private.pe_orders_qa%rowtype; b public.pe_businesses%rowtype; rider uuid; rider_session uuid; feed jsonb; item jsonb; other_user uuid;
begin
 select x.* into o from private.pe_orders_qa x join private.pe_riders_qa r on r.user_id=x.rider_id join public.pe_businesses shop on shop.id=x.business_id
 where x.fulfillment='platform' and x.status='delivered' and r.status='approved' and shop.status='active' and shop.pickup_lat is not null and shop.pickup_lng is not null and not exists(select 1 from private.pe_orders_qa a where a.rider_id=x.rider_id and a.status not in ('delivered','rejected','cancelled')) limit 1;
 if not found then raise exception 'QA fixture unavailable';end if;
 rider=o.rider_id;
 select id into rider_session from auth.sessions where user_id=rider and (not_after is null or not_after>now()) order by created_at desc,id desc limit 1;
 if rider_session is null then raise exception 'QA session unavailable';end if;
 select * into b from public.pe_businesses where id=o.business_id;
 o.id=gen_random_uuid();o.request_id=gen_random_uuid();o.status='ready';o.rider_id=null;o.pickup_pin=null;o.pickup_pin_attempts=0;o.pickup_pin_reset_at=null;o.pin_attempts=0;o.history='[]';o.created_at=now();o.updated_at=now();o.accepted_at=now();o.dispatch_restarted_at=now();o.rider_requested_at=now();
 insert into private.pe_orders_qa select (o).*;
 update private.pe_riders_qa set online=true,latitude=b.pickup_lat,longitude=b.pickup_lng,last_seen=now() where user_id=rider;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',rider,'session_id',rider_session,'role','authenticated')::text,true);
 feed=public.pe_rider_feed_qa();
 select j into item from jsonb_array_elements(feed->'offers') j where j->>'id'=o.id::text;
 if item is null or (item->'pickup'->>'latitude')::double precision is distinct from b.pickup_lat or (item->'pickup'->>'longitude')::double precision is distinct from b.pickup_lng then raise exception 'Offer pickup coordinates missing';end if;
 if item?'destination' or item?'address_snapshot' or item?'pin' or item?'pickup_pin' then raise exception 'Premature customer or PIN disclosure';end if;
 if (feed->'rider_position'->>'latitude')::double precision is distinct from b.pickup_lat then raise exception 'Own rider point missing';end if;
 -- Existing assigned-service privacy gate and no changes to the order lifecycle.
 update private.pe_orders_qa set rider_id=rider,pickup_pin=private.pe_unique_pickup_pin_qa(o.business_id,o.id) where id=o.id;
 feed=public.pe_rider_feed_qa();item=feed->'assigned';
 if item->>'id'<>o.id::text or item->'destination'?'latitude' or item->'destination'?'address' then raise exception 'Uncollected customer address leaked';end if;
 update private.pe_orders_qa set status='picked_up' where id=o.id;
 feed=public.pe_rider_feed_qa();item=feed->'assigned';
 if item->>'status'<>'picked_up' or item->'destination'->>'latitude' is distinct from o.address_snapshot->>'latitude' or item->'destination'->>'address' is distinct from o.address_snapshot->>'address' then raise exception 'Collected destination missing';end if;
 update private.pe_riders_qa set last_seen=now()-interval '3 minutes' where user_id=rider;
 if public.pe_rider_feed_qa()->'rider_position'<>'null'::jsonb then raise exception 'Stale rider point exposed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',o.customer_id,'role','authenticated')::text,true);
 begin perform public.pe_rider_feed_qa();raise exception 'Customer must not read feed';exception when insufficient_privilege then null;end;
 if has_function_privilege('anon','public.pe_rider_feed_qa()','execute') then raise exception 'Anonymous execute granted';end if;
end $$;
select 'Mapa de recojo, ubicación propia, privacidad, destino tras recojo y acceso comprobados (rollback)' as result;
rollback;

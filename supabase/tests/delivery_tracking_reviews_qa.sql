-- Run only against QA. All changes are rolled back.
begin;
do $$
declare o private.pe_orders_qa%rowtype; merchant uuid; merchant_session uuid; rider_session uuid; answer jsonb; exposed int; wrong_customer uuid; administrator uuid;
begin
 select x.* into o from private.pe_orders_qa x join private.pe_riders_qa r on r.user_id=x.rider_id where x.fulfillment='platform' and x.status='delivered' and r.status='approved' and not exists(select 1 from private.pe_orders_qa a where a.rider_id=x.rider_id and a.status not in ('delivered','rejected','cancelled')) and exists(select 1 from private.pe_business_members m join private.pe_user_roles ur on ur.user_id=m.user_id join auth.sessions ses on ses.user_id=m.user_id where m.business_id=x.business_id and ur.role='merchant' and m.role in ('owner','manager') and (ses.not_after is null or ses.not_after>now())) limit 1;
 if not found then raise exception 'QA fixture unavailable: requires completed platform order and free rider';end if;
 select m.user_id,s.id into merchant,merchant_session from private.pe_business_members m join private.pe_user_roles ur on ur.user_id=m.user_id join auth.sessions s on s.user_id=m.user_id where m.business_id=o.business_id and ur.role='merchant' and m.role in ('owner','manager') and (s.not_after is null or s.not_after>now()) order by s.created_at desc limit 1;
 select s.id into rider_session from auth.sessions s where s.user_id=o.rider_id and (s.not_after is null or s.not_after>now()) order by s.created_at desc,s.id desc limit 1;
 if rider_session is null then raise exception 'QA rider has no valid session';end if;
 select user_id into wrong_customer from private.pe_user_roles where role='customer' and user_id<>o.customer_id limit 1;
 o.id=gen_random_uuid();o.request_id=gen_random_uuid();o.status='ready';o.pickup_verified_by_merchant=true;o.pickup_pin=private.pe_unique_pickup_pin_qa(o.business_id,o.id);o.pickup_pin_attempts=0;o.pin_attempts=0;o.pickup_pin_reset_at=null;o.history='[]';o.created_at=now();o.updated_at=now();
 insert into private.pe_orders_qa select (o).*;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',o.rider_id,'session_id',rider_session,'role','authenticated')::text,true);
 begin perform private.pe_rider_action_qa(o.id,'pickup',o.pickup_pin);raise exception 'Direct pickup should fail';exception when others then if sqlerrm not like '%restaurante debe confirmar%' then raise;end if;end;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',merchant,'session_id',merchant_session,'role','authenticated')::text,true);
 answer=private.pe_advance_order_qa(o.id,'confirm_pickup',case when o.pickup_pin='0000' then '1111' else '0000' end);if answer->>'ok'<>'false' then raise exception 'Wrong code accepted';end if;
 answer=private.pe_advance_order_qa(o.id,'confirm_pickup',o.pickup_pin);if answer->>'status'<>'picked_up' then raise exception 'Valid PIN rejected';end if;
 -- Make a transaction-local GPS report and check realtime snapshot.
 update private.pe_riders_qa set online=true,latitude=-12.2,longitude=-76.9,last_seen=now() where user_id=o.rider_id;
 select count(*) into exposed from public.pe_delivery_live_qa where order_id=o.id;if exposed<>1 then raise exception 'Tracking snapshot not created';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',o.customer_id,'role','authenticated')::text,true);
 execute 'set local role authenticated';select count(*) into exposed from public.pe_delivery_live_qa where order_id=o.id;execute 'reset role';if exposed<>1 then raise exception 'Customer cannot see own tracking';end if;
 if wrong_customer is not null then perform set_config('request.jwt.claims',jsonb_build_object('sub',wrong_customer,'role','authenticated')::text,true);execute 'set local role authenticated';select count(*) into exposed from public.pe_delivery_live_qa where order_id=o.id;execute 'reset role';if exposed<>0 then raise exception 'Tracking leaked';end if;end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',o.rider_id,'session_id',rider_session,'role','authenticated')::text,true);
 answer=private.pe_rider_action_qa(o.id,'dispatch',null);if answer->>'status'<>'on_the_way' then raise exception 'Dispatch failed';end if;
 answer=private.pe_rider_action_qa(o.id,'deliver',o.delivery_pin);if answer->>'status'<>'delivered' then raise exception 'Delivery failed';end if;
 if exists(select 1 from public.pe_delivery_live_qa where order_id=o.id) then raise exception 'Tracking not removed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',o.customer_id,'role','authenticated')::text,true);
 answer=private.pe_customer_review_qa(o.id,3,5,'Comentario de prueba','No guardar');if answer->>'ok'<>'true' then raise exception 'Rating failed';end if;
 perform private.pe_customer_review_qa(o.id,5,1,null,'No duplicar');
 if not exists(select 1 from private.pe_restaurant_ratings_qa where order_id=o.id and stars=3 and comment='Comentario de prueba') or not exists(select 1 from private.pe_rider_ratings_qa where order_id=o.id and stars=5 and comment is null) then raise exception 'Rating comment/duplicate rules failed';end if;
 select user_id into administrator from private.pe_user_roles where role='superadmin' limit 1;
 if administrator is not null then
 perform set_config('request.jwt.claims',jsonb_build_object('sub',administrator,'role','authenticated','aal','aal2')::text,true);
 answer=private.pe_admin_insights_qa('ratings',o.business_id,'all','merchant',0,100);
 if not exists(select 1 from jsonb_array_elements(answer->'rows') j where j->>'order_id'=o.id::text and j->>'comment'='Comentario de prueba') then raise exception 'Admin feedback unavailable';end if;
 end if;
end $$;
select 'PIN, GPS, RLS, entrega, valoración y consulta administrativa comprobados (rollback)' as result;
rollback;

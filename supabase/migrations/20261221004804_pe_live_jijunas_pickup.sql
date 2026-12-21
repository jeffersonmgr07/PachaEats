-- Isolate a single pickup product from normal menus and ordinary order minimum.
create function private.pe_fries_visible() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from private.pe_live_pickup_offers where customer_id=auth.uid() and product_id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and expires_at>now())
 or exists(select from private.pe_managed_business_ids() x where x='eaf03000-0000-4000-8000-000000000001'::uuid);
$$;
revoke all on function private.pe_fries_visible() from public;
grant execute on function private.pe_fries_visible() to anon,authenticated;
create policy pe_fries_visibility on public.pe_products as restrictive for select to anon,authenticated
 using (id<>'1d59cce1-5fb7-415d-ad92-adaa81aa5326' or private.pe_fries_visible());

create function public.pe_yape_pickup(p_user uuid,p_request uuid,p_action text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 bid constant uuid:='eaf03000-0000-4000-8000-000000000001'; pid constant uuid:='1d59cce1-5fb7-415d-ad92-adaa81aa5326';
 r private.pe_live_attempts%rowtype; b public.pe_businesses%rowtype;
 item jsonb; v jsonb;
begin
 if p_user is null then raise exception 'Missing user';end if;
 if p_action='status' then
  select * into r from private.pe_live_attempts where customer_id=p_user and request_id=p_request and method='yape';
  if not found then return jsonb_build_object('state','absent');end if;
  return jsonb_build_object('state',r.state,'order',r.order_id,'provider',r.provider_id);
 end if;
 if p_action not in ('config','claim') or p_action is null then raise exception 'Invalid operation';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,0));
 if not exists(select from private.pe_live_pickup_offers where customer_id=p_user and business_id=bid and product_id=pid and expires_at>now())
 or not exists(select from auth.users where id=p_user and email_confirmed_at is not null)
 or exists(select from private.pe_live_attempts where customer_id=p_user and business_id=bid and state='confirmed' and snapshot#>>'{items,0,id}'=pid::text)
 then return jsonb_build_object('state','unavailable');end if;
 select * into b from public.pe_businesses where id=bid and status='active' for share;
 if not found or (public.pe_services_pilot()->bid::text->>'pickup')::boolean is not true
 or not exists(select from public.pe_business_open_state where id=bid and is_open_now)
 then return jsonb_build_object('state','unavailable');end if;
 item:=private.pe_price_line_qa(bid,jsonb_build_object('id',pid,'qty',1,'extraIds','[]'::jsonb));
 if (item->>'line_cents')::int is distinct from 300 then raise exception 'Price changed';end if;
 select * into r from private.pe_live_attempts where customer_id=p_user and state in ('claimed','pending','credited','review');
 if found then return jsonb_build_object('state',r.state,'request',r.request_id,'start',false);end if;
 if p_action='config' then return jsonb_build_object('state','ready');end if;
 if p_request is null or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=5 then return jsonb_build_object('state','unavailable');end if;
 v:=public.pe_live_claim(p_user,bid,p_request,'yape',300,jsonb_build_object('items',jsonb_build_array(item),'subtotal',300,'mode','own',
 'address',jsonb_build_object('service','pickup','label','Recojo en local','address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng)));
 return v||jsonb_build_object('request',p_request);
end $$;
revoke all on function public.pe_yape_pickup(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.pe_yape_pickup(uuid,uuid,text) to service_role;

create function public.pe_yape_result(p_attempt uuid,p_provider text,p_rejected boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
 update private.pe_live_attempts set provider_id=coalesce(provider_id,p_provider),
 state=case when p_rejected then 'declined' else 'pending' end
 where id=p_attempt and method='yape' and state='claimed' and (provider_id is null or provider_id=p_provider);
end $$;
revoke all on function public.pe_yape_result(uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.pe_yape_result(uuid,text,boolean) to service_role;

alter table private.pe_orders_qa add constraint pe_order_minimum_with_pickup check (subtotal_cents>=2000 or
 (subtotal_cents=300 and delivery_cents=0 and business_id='eaf03000-0000-4000-8000-000000000001' and address_snapshot->>'service'='pickup'
 and jsonb_array_length(items)=1 and items#>>'{0,id}'='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and items#>>'{0,qty}'='1') is true);
alter table private.pe_orders_qa drop constraint pe_orders_qa_subtotal_cents_check;
CREATE OR REPLACE FUNCTION private.pe_checkout_qa_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text||new.request_id::text,0));
 if exists(select from private.pe_checkout_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id)
 then raise exception 'Reserved for payment' using errcode='42501'; end if;
 if exists(select from private.pe_izipay_cart_qa_reservations r where customer_id=new.customer_id and request_id=new.request_id and r.order_id is distinct from new.id) then raise exception 'Reserved for Izipay' using errcode='42501';end if;
 if exists(select from private.pe_live_attempts a join private.pe_live_mp_events e on e.external_ref=a.id and e.provider_id=a.provider_id
 where a.customer_id=new.customer_id and a.request_id=new.request_id and a.business_id=new.business_id and a.order_id=new.id
 and a.method='yape' and a.state='confirmed' and e.credited and not e.needs_review and a.cents=e.amount_cents
 and a.cents=new.subtotal_cents and new.delivery_cents=0 and new.items=a.snapshot->'items' and new.address_snapshot=a.snapshot->'address'
 and a.payment_ref='mercadopago:'||e.payment_id) then return new;end if;
 if new.subtotal_cents<2000 then raise exception 'Live payment required';end if;
 if not exists(select from private.pe_checkout_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) and not exists(select from private.pe_izipay_cart_qa_reservations r where r.order_id=new.id and r.customer_id=new.customer_id and r.request_id=new.request_id and r.paid_at is not null and r.business_id=new.business_id and r.total_cents=new.subtotal_cents+new.delivery_cents) then raise exception 'Paga desde el checkout autorizado' using errcode='42501';end if;
 return new;
end $function$
; 
create function private.pe_sync_live_pickup() returns trigger language plpgsql security definer set search_path='' as $$
declare r private.pe_live_attempts%rowtype; oid uuid:=gen_random_uuid(); shop text;
begin
 select * into r from private.pe_live_attempts where id=new.external_ref and method='yape' for update;
 if not found or r.order_id is not null then return new;end if;
 if r.business_id<>'eaf03000-0000-4000-8000-000000000001' or r.cents<>300 or r.snapshot#>>'{items,0,id}' is distinct from '1d59cce1-5fb7-415d-ad92-adaa81aa5326' or new.needs_review
 or new.amount_cents<>r.cents or (r.provider_id is not null and r.provider_id<>new.provider_id) or r.state='review'
 or (r.state='declined' and new.credited) then
 update private.pe_live_attempts set state='review' where id=r.id;return new;end if;
 if not new.credited then
  update private.pe_live_attempts set provider_id=new.provider_id,state=case when new.provider_state in ('failed','canceled','cancelled','expired') then 'declined' else 'pending' end where id=r.id;
  return new;
 end if;
 begin
  select name into strict shop from public.pe_businesses where id=r.business_id and status='active';
  if r.created_at<now()-interval '30 minutes' then raise exception 'Late payment';end if;
  update private.pe_live_attempts set provider_id=new.provider_id,state='confirmed',payment_ref='mercadopago:'||new.payment_id,order_id=oid where id=r.id;
  insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
  values(oid,r.customer_id,r.business_id,r.request_id,shop,r.snapshot->'address',r.snapshot->'items',300,0,'own','own',private.pe_generate_pin_qa(),
  jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now(),'source','yape_live')));
 exception when others then
  update private.pe_live_attempts set state='review',provider_id=new.provider_id where id=r.id;
  raise warning 'Review paid order % (%)',r.id,sqlstate;
 end;
 return new;
end $$;
revoke all on function private.pe_sync_live_pickup() from public,anon,authenticated;
create trigger pe_sync_live_pickup after insert or update on private.pe_live_mp_events for each row execute function private.pe_sync_live_pickup();
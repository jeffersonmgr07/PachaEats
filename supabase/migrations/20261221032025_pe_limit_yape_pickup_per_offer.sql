alter table private.pe_live_pickup_offers add column allowed_purchases smallint not null default 1 check (allowed_purchases between 1 and 2);
CREATE OR REPLACE FUNCTION public.pe_yape_pickup(p_user uuid, p_request uuid, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 or (select count(*) from private.pe_live_attempts where customer_id=p_user and business_id=bid and state='confirmed' and snapshot#>>'{items,0,id}'=pid::text)
 >= (select allowed_purchases from private.pe_live_pickup_offers where customer_id=p_user and business_id=bid and product_id=pid)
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
end $function$;

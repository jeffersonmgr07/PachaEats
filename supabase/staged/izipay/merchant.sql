-- Migración candidata. Ejecutar primero en base aislada. Sin endpoint público.
begin;
create schema pe_cards;
revoke all on schema pe_cards from public;
create table pe_cards.settings (
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 shop text check(shop ~ '^[0-9]{8}$'),
 check(not enabled or shop is not null)
);
insert into pe_cards.settings default values;
create table pe_cards.reservation (
 id uuid primary key default gen_random_uuid(), customer_id uuid not null,
 request_id uuid not null, business_id uuid not null, shop text not null,
 cents bigint not null check(cents between 2000 and 1000000),
 snapshot jsonb not null, expires_at timestamptz not null,
 state text not null default 'pending' check(state in ('pending','review','credited','declined','ordered')),
 tx text unique,order_id uuid unique, unique(customer_id,request_id)
);
create unique index one_open_card on pe_cards.reservation(customer_id) where state in ('pending','review','credited');
create table pe_cards.events(
 reservation uuid references pe_cards.reservation,kind text,ref text,created_at timestamptz default now(),
 primary key(reservation,kind,ref)
);
-- Only trusted server code can consume a nonce from public.pe_cart_quote.
-- Derive buyer from the authenticated session. Never accept totals from the browser.
create function pe_cards.reserve(buyer uuid,request uuid,nonce_id uuid) returns uuid
language plpgsql set search_path='' as $$
declare q private.pe_cart_quotes; c pe_cards.settings; rid uuid;
begin
 perform pg_advisory_xact_lock(hashtextextended(buyer::text||request::text,0));
 select id into rid from pe_cards.reservation where customer_id=buyer and request_id=request;
 if found then return rid; end if;
 select * into strict c from pe_cards.settings where enabled for share;
 select * into strict q from private.pe_cart_quotes where customer_id=buyer and request_id=request
 and nonce=nonce_id and expires_at>clock_timestamp() for update;
 if not exists(select from public.pe_businesses b join private.pe_merchant_applications_qa m on b.id=m.business_id
 where b.id=q.business_id and b.status='active' and m.review_status='approved'
 and not exists(select from private.pe_test_shops t where t.business_id=b.id) for share of b,m)
 then raise exception 'Comercio no habilitado';end if;
 if (q.snapshot->>'subtotal')::bigint<2000 or (q.snapshot->>'fee')::bigint<0
 or q.cents is distinct from (q.snapshot->>'subtotal')::bigint+(q.snapshot->>'fee')::bigint
 or jsonb_typeof(q.snapshot->'items') is distinct from 'array' or jsonb_array_length(q.snapshot->'items')<1
 then raise exception 'Recotizar';end if;
 if exists(select from private.pe_live_attempts where customer_id=buyer and request_id=request)
 or exists(select from private.pe_orders_qa where customer_id=buyer and request_id=request)
 or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=buyer and request_id=request)
 or exists(select from private.pe_checkout_qa_reservations where customer_id=buyer and request_id=request)
 then raise exception 'Operación existente'; end if;
 insert into pe_cards.reservation(customer_id,request_id,business_id,shop,cents,snapshot,expires_at)
 values(buyer,request,q.business_id,c.shop,q.cents,q.snapshot,clock_timestamp()+interval '15 minutes') returning id into rid;
 delete from private.pe_cart_quotes where nonce=nonce_id and customer_id=buyer;
 return rid;
end $$;
-- Bloqueo recíproco del mismo intento en Mercado Pago.
create function pe_cards.guard_mp() returns trigger language plpgsql security definer set search_path='' as $$
begin
 perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text||new.request_id::text,0));
 if exists(select from pe_cards.reservation where customer_id=new.customer_id and request_id=new.request_id)
 then raise exception 'Operación reservada para tarjeta'; end if;
 return new;
end $$;
create trigger pe_cards_guard before insert or update of customer_id,request_id on private.pe_live_attempts
 for each row execute function pe_cards.guard_mp();
-- Solo tras verificar la notificación en servidor. No invocar con datos del navegador.
create function pe_cards.record_credit(rid uuid,shop_id text,amount bigint,currency text,method text,environment text,transaction_ref text)
returns text language plpgsql set search_path='' as $$
declare r pe_cards.reservation;
begin
 select * into strict r from pe_cards.reservation where id=rid for update;
 if row(shop_id,amount,currency,method,environment) is distinct from row(r.shop,r.cents,'PEN'::text,'CARD'::text,'PRODUCTION'::text)
 or nullif(trim(transaction_ref),'') is null or (r.tx is not null and r.tx<>transaction_ref)
 then raise exception 'Discrepancia de pago';end if;
 if r.tx=transaction_ref then return r.state;end if;
 if r.expires_at<=clock_timestamp() or r.state<>'pending' then raise exception 'Revisión manual';end if;
 update pe_cards.reservation set tx=transaction_ref,state='credited' where id=rid;
 insert into pe_cards.events values(rid,'create_order',transaction_ref);
 return 'credited';
exception when raise_exception or unique_violation then
 update pe_cards.reservation set state='review' where id=rid and state='pending';
 insert into pe_cards.events values(rid,'review',coalesce(transaction_ref,'')) on conflict do nothing;
 return 'review';
end $$;
revoke execute on all functions in schema pe_cards from public;
commit;

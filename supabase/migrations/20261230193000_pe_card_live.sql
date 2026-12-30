-- Isolated from TEST. The buyer is pinned once to the sole existing verified test operator.
set local lock_timeout='3s';
create table private.pe_card_gate(
 singleton boolean primary key default true check(singleton), buyer uuid not null,
 enabled boolean not null default false
);
insert into private.pe_card_gate(buyer)
select distinct t.user_id from private.pe_checkout_qa_testers t
join public.pe_izipay_qa_attempts a on t.user_id=a.owner_id and a.status='paid'
where exists(select from private.pe_live_attempts l where l.customer_id=t.user_id and l.state='confirmed');
create table private.pe_card_live(
 id uuid primary key default gen_random_uuid(),buyer uuid not null,request uuid not null,
 business uuid not null,shop text not null, cents bigint not null check(cents between 300 and 1000000),
 snapshot jsonb not null,internal boolean not null, created_at timestamptz not null default now(),
 state text not null default 'pending' check(state in ('pending','review','confirmed','declined')),
 tx text unique,order_id uuid unique,paid_at timestamptz,unique(buyer,request)
);
create unique index pe_card_open on private.pe_card_live(buyer) where state in ('pending','review');
create table private.pe_card_log(rid uuid references private.pe_card_live,kind text,ref text,at_time timestamptz default now(),primary key(rid,kind,ref));
revoke all on private.pe_card_gate,private.pe_card_live,private.pe_card_log from public,anon,authenticated;
alter table private.pe_card_gate enable row level security;
alter table private.pe_card_live enable row level security;
alter table private.pe_card_log enable row level security;
create function private.pe_card_block_cross() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from private.pe_card_gate where buyer=new.customer_id) then
  perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text,0));
  if exists(select from private.pe_card_live where buyer=new.customer_id and
   (request=new.request_id or state in ('pending','review'))) then raise exception 'Consultar pago anterior';end if;
 end if;
 return new;
end $$;
revoke all on function private.pe_card_block_cross() from public,anon,authenticated;
create trigger pe_card_block_cross before insert on private.pe_live_attempts for each row execute function private.pe_card_block_cross();
-- Keep all existing authorizations and guard against concurrent schema changes.
do $migration$
declare original text:=pg_get_functiondef('private.pe_checkout_qa_guard()'::regprocedure);
 marker text:='if new.subtotal_cents<2000 then';
begin
 if position(marker in original)=0 or position('pe_card_live' in original)>0 then raise exception 'Guard changed'; end if;
 execute replace(original,marker,$extra$
 if exists(select from private.pe_card_live c where c.buyer=new.customer_id and c.request=new.request_id
 and c.business=new.business_id and c.order_id=new.id and c.state='confirmed' and c.tx is not null
 and c.paid_at is not null and c.cents=new.subtotal_cents+new.delivery_cents
 and (c.snapshot->>'subtotal')::bigint=new.subtotal_cents and (c.snapshot->>'fee')::int=new.delivery_cents
 and c.snapshot->>'mode'=new.delivery_mode and c.snapshot->'items'=new.items
 and c.snapshot->'address'=new.address_snapshot) then return new;end if;
 $extra$||marker);
end $migration$;
create function public.pe_card_server(op text,v jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=(v->>'buyer')::uuid; req uuid:=(v->>'request')::uuid; rid uuid:=(v->>'id')::uuid;
 a private.pe_card_live; q private.pe_cart_quotes; internal boolean; shop_name text;
 tid text:=v->>'tx'; oid uuid:=gen_random_uuid(); code text;
begin
 if op in ('config','reserve','status') then
  if not exists(select from private.pe_card_gate where buyer=u) then return '{"enabled":false}'::jsonb;end if;
  if op='config' then return jsonb_build_object('enabled',(select enabled from private.pe_card_gate where buyer=u),
   'open',(select request from private.pe_card_live where buyer=u and state in ('pending','review'))); end if;
  if op='status' then
   select * into a from private.pe_card_live where buyer=u and request=req;
   return jsonb_build_object('state',coalesce(a.state,'not_found'),'order',a.order_id,'request',req);
  end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,0));
  perform pg_advisory_xact_lock(hashtextextended(u::text||req::text,0));
  select * into a from private.pe_card_live where buyer=u and (request=req or state in ('pending','review')) order by (request=req) desc limit 1;
  if found then return jsonb_build_object('state',a.state,'request',a.request,'order',a.order_id);end if;
  if not exists(select from private.pe_card_gate where buyer=u and enabled for share)
   or exists(select from private.pe_live_attempts where customer_id=u and (request_id=req or state in ('claimed','pending','credited','review')))
   or exists(select from private.pe_orders_qa where customer_id=u and request_id=req)
   or exists(select from private.pe_checkout_qa_reservations where customer_id=u and request_id=req)
   or exists(select from private.pe_izipay_cart_qa_reservations where customer_id=u and request_id=req)
   then return '{"state":"blocked"}'::jsonb; end if;
  delete from private.pe_cart_quotes where customer_id=u and request_id=req and nonce=(v->>'nonce')::uuid and expires_at>clock_timestamp() returning * into strict q;
  internal:=exists(select from private.pe_test_shops where business_id=q.business_id);
  if not exists(select from public.pe_businesses where id=q.business_id and status='active')
   or (internal and (private.pe_inner_valid(u,q.business_id,q.snapshot) is not true or q.cents not in (300,490)))
   or (not internal and ((q.snapshot->>'subtotal')::bigint<2000 or not exists(select from private.pe_merchant_applications_qa where business_id=q.business_id and review_status='approved')))
   or q.cents is distinct from (q.snapshot->>'subtotal')::bigint+(q.snapshot->>'fee')::int
   or (v->>'shop') !~ '^[0-9]{8}$' then raise exception 'Recotizar';end if;
  insert into private.pe_card_live(buyer,request,business,shop,cents,snapshot,internal)
   values(u,req,q.business_id,v->>'shop',q.cents,q.snapshot,internal) returning * into a;
  if q.phone is not null then insert into private.pe_delivery_contact_pilot(customer_id,request_id,phone) values(u,req,q.phone);end if;
  return jsonb_build_object('start',true,'id',a.id,'amount',a.cents);
 end if;
 if op='lookup' then select * into a from private.pe_card_live where id=rid;
  if not found then return null;end if;
  return jsonb_build_object('id',a.id,'shop',a.shop,'cents',a.cents);end if;
 if op not in ('credit','review') or op is null then raise exception 'Invalid action';end if;
 select * into strict a from private.pe_card_live where id=rid for update;
 if op='review' or row(v->>'shop',(v->>'amount')::bigint,v->>'method',v->>'currency',v->>'env')
   is distinct from row(a.shop,a.cents,'CARD'::text,'PEN'::text,'PRODUCTION'::text)
   or (tid ~ '^[a-f0-9]{32}$') is not true or (a.tx is not null and a.tx<>tid) then
  insert into private.pe_card_log values(rid,'review',coalesce(tid,'')) on conflict do nothing;
  update private.pe_card_live set state='review' where id=rid and state='pending';
  return '{"state":"review"}'::jsonb;
 end if;
 if a.state='confirmed' then return '{"state":"confirmed"}'::jsonb;end if;
 perform pg_advisory_xact_lock(hashtextextended(a.buyer::text||a.request::text,0));
 insert into private.pe_card_log values(rid,'paid',tid) on conflict do nothing;
 begin
  if a.state<>'pending' or a.created_at<clock_timestamp()-interval '30 minutes' then raise exception 'reconcile';end if;
  select name into strict shop_name from public.pe_businesses where id=a.business and status='active'
    and (a.snapshot#>>'{address,service}'='pickup' or delivery_mode=a.snapshot->>'mode') for share;
  if a.internal and private.pe_inner_valid(a.buyer,a.business,a.snapshot) is not true then raise exception 'review';end if;
  update private.pe_card_live set state='confirmed',tx=tid,paid_at=now(),order_id=oid where id=rid;
  insert into private.pe_orders_qa(id,customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
  values(oid,a.buyer,a.business,a.request,shop_name,a.snapshot->'address',a.snapshot->'items',(a.snapshot->>'subtotal')::bigint,(a.snapshot->>'fee')::int,a.snapshot->>'mode',
   case when a.snapshot->>'mode'='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),
   jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now(),'source','izipay_live')));
 exception when others then
  code:=sqlstate;
  update private.pe_card_live set state='review' where id=rid;
  insert into private.pe_card_log values(rid,'review_'||code,tid) on conflict do nothing;
  return '{"state":"review"}'::jsonb;
 end;
 return '{"state":"confirmed"}'::jsonb;
end $$;
revoke all on function public.pe_card_server(text,jsonb) from public,anon,authenticated;
grant execute on function public.pe_card_server(text,jsonb) to service_role;

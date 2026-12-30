set local lock_timeout='3s';
create table private.pe_fries_window(singleton boolean primary key default true check(singleton), ends_at timestamptz);
insert into private.pe_fries_window default values;
alter table private.pe_fries_window enable row level security;
revoke all on private.pe_fries_window from public,anon,authenticated;
create function private.pe_fries_open() returns boolean language sql stable security definer set search_path='' as $$
select exists(select from private.pe_fries_window w where w.ends_at>statement_timestamp())
$$;
create function private.pe_fries_item(b uuid,lines jsonb,total integer,fee integer,service text) returns boolean language sql immutable set search_path='' as $$
select (b='eaf03000-0000-4000-8000-000000000001' and total=200 and fee=0 and service='pickup' and jsonb_array_length(lines)=1
 and lines#>>'{0,id}'='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and lines#>>'{0,qty}'='1' and lines#>>'{0,unit_cents}'='200'
 and lines#>>'{0,line_cents}'='200' and lines#>'{0,options}'='[]'::jsonb) is true
$$;
create function private.pe_fries_snapshot(b uuid,s jsonb) returns boolean language sql immutable set search_path='' as $$
select private.pe_fries_item(b,s->'items',(s->>'subtotal')::int,(s->>'fee')::int,s#>>'{address,service}')
$$;
revoke all on function private.pe_fries_open(),private.pe_fries_item(uuid,jsonb,integer,integer,text),private.pe_fries_snapshot(uuid,jsonb) from public,anon,authenticated;
alter table private.pe_card_live drop constraint pe_card_live_cents_check,
 add constraint pe_card_live_cents_check check(cents between 300 and 1000000 or (cents=200 and private.pe_fries_snapshot(business,snapshot)));
alter table private.pe_live_attempts drop constraint pe_live_attempts_cents_check,
 add constraint pe_live_attempts_cents_check check(cents between 300 and 1000000 or (cents=200 and private.pe_fries_snapshot(business_id,snapshot)));
do $patch$ declare src text:=pg_get_functiondef('private.pe_fries_visible'::regproc); begin
 if position($old$select exists(select from private.pe_live_pickup_offers$old$ in src)=0 then raise exception 'Unexpected pe_fries_visible'; end if;
 src:=replace(src,$old$select exists(select from private.pe_live_pickup_offers$old$,$new$select private.pe_fries_open() or exists(select from private.pe_live_pickup_offers$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('private.pe_service_catalog'::regproc); begin
 if position($old$case when t.business_id$old$ in src)=0 then raise exception 'Unexpected pe_service_catalog'; end if;
 src:=replace(src,$old$case when t.business_id$old$,$new$case when b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() then s.value||jsonb_build_object('offer_id','1d59cce1-5fb7-415d-ad92-adaa81aa5326','delivery',false,'offer_cents',200) when t.business_id$new$);
 if position($old$and ((t.business_id$old$ in src)=0 then raise exception 'Unexpected pe_service_catalog'; end if;
 src:=replace(src,$old$and ((t.business_id$old$,$new$and ((b.id='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() and exists(select from public.pe_products p where p.id='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and p.available and p.price_cents=200)) or (t.business_id$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('private.pe_inner_item'::regproc); begin
 if position($old$select (jsonb_array_length$old$ in src)=0 then raise exception 'Unexpected pe_inner_item'; end if;
 src:=replace(src,$old$select (jsonb_array_length$old$,$new$select private.pe_fries_item(b,lines,total,fee,service) or (jsonb_array_length$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('private.pe_inner_valid'::regproc); begin
 if position($old$select private.pe_inner_available$old$ in src)=0 then raise exception 'Unexpected pe_inner_valid'; end if;
 src:=replace(src,$old$select private.pe_inner_available$old$,$new$select case when private.pe_fries_snapshot(b,s) then private.pe_fries_open() else private.pe_inner_available$new$);
 if position($old$s#>>'{address,service}')$old$ in src)=0 then raise exception 'Unexpected pe_inner_valid'; end if;
 src:=replace(src,$old$s#>>'{address,service}')$old$,$new$s#>>'{address,service}') end$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('public.pe_cart_quote'::regproc); begin
 if position($old$declare internal boolean:=private.pe_inner_available(auth.uid(),p_business);$old$ in src)=0 then raise exception 'Unexpected pe_cart_quote'; end if;
 src:=replace(src,$old$declare internal boolean:=private.pe_inner_available(auth.uid(),p_business);$old$,$new$declare fries boolean:=coalesce(p_business='eaf03000-0000-4000-8000-000000000001' and private.pe_fries_open() and p_expected=200 and p_address='00000000-0000-4000-8000-000000000000',false); internal boolean:=fries or private.pe_inner_available(auth.uid(),p_business);$new$);
 if position($old$p_expected not between 300 and 1000000$old$ in src)=0 then raise exception 'Unexpected pe_cart_quote'; end if;
 src:=replace(src,$old$p_expected not between 300 and 1000000$old$,$new$(not fries and p_expected not between 300 and 1000000)$new$);
 if position($old$if internal and not private.pe_inner_item$old$ in src)=0 then raise exception 'Unexpected pe_cart_quote'; end if;
 src:=replace(src,$old$if internal and not private.pe_inner_item$old$,$new$if (total=200 or fries) and not (fries and private.pe_fries_item(p_business,items,total::int,(q->>'fee_cents')::int,'pickup')) then raise exception 'Oferta no disponible';end if;
 if internal and not private.pe_inner_item$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('private.pe_live_minimum_guard'::regproc); begin
 if position($old$if subtotal is null$old$ in src)=0 then raise exception 'Unexpected pe_live_minimum_guard'; end if;
 src:=replace(src,$old$if subtotal is null$old$,$new$if new.method='yape' and new.cents=200 and private.pe_fries_open() and private.pe_fries_snapshot(new.business_id,new.snapshot) then return new;end if;
 if subtotal is null$new$);
 execute src;end $patch$;
do $patch$ declare src text:=pg_get_functiondef('public.pe_card_server'::regproc); begin
 if position($old$if not exists(select from private.pe_card_gate where buyer=u) then$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$if not exists(select from private.pe_card_gate where buyer=u) then$old$,$new$if not exists(select from private.pe_card_gate where buyer=u)
 and not (private.pe_fries_open() and coalesce(v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326',false))
 and not exists(select from private.pe_card_live where buyer=u and cents=200 and business='eaf03000-0000-4000-8000-000000000001' and (request=req or state in ('pending','review'))) then$new$);
 if position($old$(select enabled from private.pe_card_gate where buyer=u)$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$(select enabled from private.pe_card_gate where buyer=u)$old$,$new$exists(select from private.pe_card_gate where enabled and (buyer=u or (private.pe_fries_open() and v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326')))$new$);
 if position($old$where buyer=u and enabled for share$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$where buyer=u and enabled for share$old$,$new$where enabled and (buyer=u or (v->>'product'='1d59cce1-5fb7-415d-ad92-adaa81aa5326' and private.pe_fries_open())) for share$new$);
 if position($old$internal:=exists$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$internal:=exists$old$,$new$if not exists(select from private.pe_card_gate where buyer=u) and not (private.pe_fries_open() and private.pe_fries_snapshot(q.business_id,q.snapshot)) then return '{"state":"blocked"}'::jsonb;end if;
  internal:=exists$new$);
 if position($old$not in (300,490)$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$not in (300,490)$old$,$new$not in (300,490) and not (q.cents=200 and private.pe_fries_snapshot(q.business_id,q.snapshot) and private.pe_fries_open())$new$);
 if position($old$if a.internal and private.pe_inner_valid$old$ in src)=0 then raise exception 'Unexpected pe_card_server'; end if;
 src:=replace(src,$old$if a.internal and private.pe_inner_valid$old$,$new$if a.internal and not private.pe_fries_snapshot(a.business,a.snapshot) and private.pe_inner_valid$new$);
 execute src;end $patch$;
-- Only this SKU requires a second check for concurrent card payment. The existing global trigger is unchanged.
do $patch$ declare src text:=pg_get_functiondef('public.pe_claim_yape_cart'::regproc); begin
 if position('v:=public.pe_live_claim' in src)=0 then raise exception 'Unknown checkout';end if;
 execute replace(src,'v:=public.pe_live_claim',$new$
 if q.cents=200 and private.pe_fries_snapshot(q.business_id,q.snapshot) and exists(
 select from private.pe_card_live c where c.buyer=p_user and c.business=q.business_id and c.cents=200 and (c.request=p_request or c.state in ('pending','review'))
 ) then return '{"state":"unavailable"}'::jsonb;end if;
 v:=public.pe_live_claim$new$);
end $patch$;

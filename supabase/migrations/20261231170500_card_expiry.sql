-- Only the server may request/check a reconciliation. No payment rows are deleted.
set local lock_timeout='3s';
alter table private.pe_card_live
 add column checked_at timestamptz,
 add column check_ticket uuid,
 add column check_until timestamptz;

create function public.pe_card_recheck(p_user uuid, p_request uuid, p_ticket uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a private.pe_card_live;
begin
 if p_ticket is not null then
  update private.pe_card_live set check_ticket=null,check_until=null
   where check_ticket=p_ticket and check_until>clock_timestamp() and state='pending'
   returning * into a;
  if not found then return null; end if;
 else
  select * into a from private.pe_card_live where buyer=p_user and request=p_request for update;
  if not found then return null; end if;
 end if;
 if a.state<>'pending' or a.tx is not null or a.order_id is not null or a.paid_at is not null
  or a.created_at>clock_timestamp()-interval '20 minutes'
  or a.checked_at>clock_timestamp()-interval '75 seconds'
  or exists(select from private.pe_card_log where rid=a.id and kind<>'check_failed')
  or exists(select from private.pe_orders_qa where customer_id=a.buyer and request_id=a.request)
 then return null; end if;
 update private.pe_card_live set checked_at=clock_timestamp() where id=a.id;
 return jsonb_build_object('id',a.id,'shop',a.shop,'checked', (select checked_at from private.pe_card_live where id=a.id));
end $$;
create function public.pe_card_checked(p_id uuid,p_checked timestamptz,p_result text)
returns boolean language plpgsql security definer set search_path='' as $$
declare a private.pe_card_live;
begin
 select * into a from private.pe_card_live where id=p_id and checked_at=p_checked and state='pending'
  and checked_at>clock_timestamp()-interval '60 seconds' and created_at<=clock_timestamp()-interval '20 minutes'
  and tx is null and order_id is null and paid_at is null for update;
 if not found or exists(select from private.pe_card_log where rid=a.id and kind<>'check_failed')
    or exists(select from private.pe_orders_qa where customer_id=a.buyer and request_id=a.request)
 then return false; end if;
 if p_result='empty' then
  update private.pe_card_live set state='declined' where id=a.id;
  insert into private.pe_card_log(rid,kind,ref) values(a.id,'expired_no_transactions','Order/Get');
  return true;
 end if;
 insert into private.pe_card_log(rid,kind,ref) values(a.id,'check_failed',left(coalesce(p_result,'unknown'),50)) on conflict do nothing;
 return false;
end $$;
revoke all on function public.pe_card_recheck(uuid,uuid,uuid),public.pe_card_checked(uuid,timestamptz,text) from public,anon,authenticated;
grant execute on function public.pe_card_recheck(uuid,uuid,uuid),public.pe_card_checked(uuid,timestamptz,text) to service_role;

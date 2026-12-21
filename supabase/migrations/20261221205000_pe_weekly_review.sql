-- This report does not create a debt or mark a settlement as paid.
begin;
create function public.pe_admin_weekly_review(p_before date default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then
  raise exception 'Verificación en dos pasos requerida' using errcode='42501';
 end if;
 with payments as (
  select order_id,count(*) as credits,min(cents) as cents
  from private.pe_live_attempts where state='confirmed' and order_id is not null group by order_id
 ), ledger as (
  select f.kind,f.recipient,f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,
   date_trunc('week',f.delivered_at at time zone 'America/Lima')::date as monday,
   case when f.kind='merchant' then o.business_name else r.display_name end as beneficiary,
   case
    when f.paid_simulated_at is not null or s.status='paid_simulated' then 'legacy'
    when f.settlement_id is not null then 'linked'
    when p.credits<>1 or p.cents is distinct from o.subtotal_cents+o.delivery_cents then 'payment'
    when f.recipient is distinct from (case when f.kind='merchant' then o.business_id else o.rider_id end)
      or (f.kind='rider' and (o.fulfillment is distinct from 'platform' or o.address_snapshot->>'service'='pickup')) then 'recipient'
    when f.week_start is distinct from date_trunc('week',f.delivered_at at time zone 'America/Lima')::date
      or f.gross_cents is distinct from (case when f.kind='merchant' then o.subtotal_cents else o.delivery_cents end)
      or f.net_cents is null or least(f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents)<0
      or f.net_cents is distinct from f.gross_cents-f.commission_cents-f.igv_cents then 'amount'
    else null end as reason
  from private.pe_finance_qa f
  join private.pe_orders_qa o on o.id=f.order_id and o.status='delivered'
  join payments p on p.order_id=f.order_id
  left join private.pe_settlements_qa s on s.id=f.settlement_id
  left join private.pe_riders_qa r on f.kind='rider' and r.user_id=f.recipient
  where f.kind in ('merchant','rider') and f.delivered_at is not null
 ), weeks as (
  select distinct monday from ledger where p_before is null or monday<p_before order by monday desc limit 12
 ), grouped as (
  select monday,kind,recipient,max(beneficiary) as name,
   count(*) as services,sum(gross_cents) as gross_cents,sum(commission_cents) as commission_cents,
   sum(igv_cents) as igv_cents,sum(net_cents) as net_cents,
   case when bool_or(reason is not null) then 'review'
    when now() at time zone 'America/Lima'<monday+7+time '01:00' then 'open' else 'closed' end as state,
   jsonb_agg(jsonb_build_object('code','PE-'||upper(left(order_id::text,8)),'reason',reason,
    'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,'net_cents',net_cents)
    order by order_id) as detail
  from ledger join weeks using(monday) group by monday,kind,recipient
 )
 select coalesce(jsonb_agg(jsonb_build_object('week',to_char(monday,'IYYY-"S"IW'),
  'start',monday,'end',monday+6,'scheduled',monday+8,'name',name,'kind',kind,'state',state,
  'services',services,'gross_cents',gross_cents,'commission_cents',commission_cents,'igv_cents',igv_cents,
  'net_cents',net_cents,'detail',detail) order by monday desc,kind,name,recipient),'[]'::jsonb)
 into result from grouped;
 return result;
end $$;
revoke all on function public.pe_admin_weekly_review(date) from public,anon;
grant execute on function public.pe_admin_weekly_review(date) to authenticated;
commit;

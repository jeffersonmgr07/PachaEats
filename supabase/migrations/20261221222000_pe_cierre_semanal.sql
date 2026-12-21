begin;
-- Keep historical simulations outside the payable ledger.
create table private.pe_weekly (
 id uuid primary key default gen_random_uuid(), kind text not null check(kind in ('merchant','rider')),
 recipient uuid not null, monday date not null, net bigint not null check(net>0),
 created_at timestamptz not null default now(), unique(kind,recipient,monday)
);
create table private.pe_weekly_line (
 batch uuid not null references private.pe_weekly(id), order_id uuid not null,
 kind text not null, snapshot jsonb not null, primary key(order_id,kind)
);
create table private.pe_transfer (
 batch uuid primary key references private.pe_weekly(id), recorded_by uuid not null,
 recorded_at timestamptz not null default clock_timestamp(), operation text unique not null,
 proof bytea not null, fingerprint bytea generated always as (sha256(proof)) stored unique
);
revoke all on private.pe_weekly, private.pe_weekly_line, private.pe_transfer from public,anon,authenticated;
create view private.pe_verified_lines as
select f.kind,f.recipient,f.week_start monday,f.order_id,f.net_cents,
 jsonb_build_object('gross_cents',f.gross_cents,'commission_cents',f.commission_cents,
 'igv_cents',f.igv_cents,'net_cents',f.net_cents,'delivered_at',f.delivered_at,
 'attempt',a.id,'provider',a.provider_id,'payment',e.payment_id) snapshot
from private.pe_finance_qa f join private.pe_orders_qa o on o.id=f.order_id
join private.pe_live_attempts a on a.order_id=o.id and a.state='confirmed' and a.business_id=o.business_id and a.customer_id=o.customer_id
join private.pe_live_mp_events e on e.external_ref=a.id and e.provider_id=a.provider_id
where a.method='yape' and e.credited and not e.needs_review and e.provider_state='processed'
 and length(e.seller)>0 and length(e.payment_id)>0 and a.payment_ref='mercadopago:'||e.payment_id
 and e.amount_cents=a.cents and a.cents=o.subtotal_cents+o.delivery_cents
 and (select count(*) from private.pe_live_attempts x where x.order_id=o.id and x.state='confirmed')=1
 and (select count(*) from private.pe_live_mp_events x where x.credited and (x.external_ref=a.id or x.payment_id=e.payment_id))=1
 and o.status='delivered' and f.paid_simulated_at is null and f.settlement_id is null
 and f.week_start=date_trunc('week',f.delivered_at at time zone 'America/Lima')::date
 and f.net_cents=f.gross_cents-f.commission_cents-f.igv_cents and f.net_cents>0
 and f.commission_cents>=0 and f.igv_cents=round(f.commission_cents*0.18)
 and ((f.kind='merchant' and f.recipient=o.business_id and f.gross_cents=o.subtotal_cents+
 case when o.fulfillment='own' then o.delivery_cents else 0 end
 and f.commission_cents=round(o.subtotal_cents::numeric*o.commission_bps/10000))
 or (f.kind='rider' and f.recipient=o.rider_id and o.fulfillment='platform'
 and o.address_snapshot->>'service' is distinct from 'pickup' and f.gross_cents=o.delivery_cents and f.commission_cents=50));
revoke all on private.pe_verified_lines from public,anon,authenticated;

create function private.pe_weekly_close() returns integer language plpgsql security definer set search_path='' as $$
declare n int;
begin
 perform pg_advisory_xact_lock(hashtextextended('pe_weekly_close',0));
 with eligible as materialized (
 select v.* from private.pe_verified_lines v where (now() at time zone 'America/Lima')>=v.monday+7+time '01:00'
 ), batches as (
 insert into private.pe_weekly(kind,recipient,monday,net)
 select kind,recipient,monday,sum(net_cents) from eligible group by kind,recipient,monday
 on conflict(kind,recipient,monday) do nothing returning *
 )
 insert into private.pe_weekly_line(batch,order_id,kind,snapshot)
 select b.id,v.order_id,v.kind,v.snapshot from batches b join eligible v using(kind,recipient,monday);
 get diagnostics n=row_count;
 return n;
end $$;
revoke all on function private.pe_weekly_close() from public,anon,authenticated;

create function private.pe_batch_valid(b private.pe_weekly) returns boolean language sql stable set search_path='' as $$
 select coalesce((select jsonb_object_agg(order_id,snapshot) from private.pe_weekly_line where batch=b.id)
 = (select jsonb_object_agg(order_id,snapshot) from private.pe_verified_lines
 where kind=b.kind and recipient=b.recipient and monday=b.monday),false)
 and b.net=(select sum(net_cents) from private.pe_verified_lines where kind=b.kind and recipient=b.recipient and monday=b.monday)
$$;
revoke all on function private.pe_batch_valid(private.pe_weekly) from public,anon,authenticated;

create function public.pe_transfer_record(p_batch uuid,p_net bigint,p_operation text,p_proof text)
returns uuid language plpgsql security definer set search_path='' as $$
declare b private.pe_weekly; raw bytea; op text:=upper(btrim(p_operation));
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or auth.jwt()->>'aal' is distinct from 'aal2' then raise insufficient_privilege;end if;
 if op is null or op !~ '^[A-Z0-9-]{5,64}$' or p_proof is null or length(p_proof)>1400000 then raise exception 'Datos inválidos';end if;
 raw:=decode(p_proof,'base64');
 if length(raw) not between 100 and 1048576 or not (
 (left(encode(substring(raw from 1 for 3),'hex'),6)='ffd8ff' and substring(raw from length(raw)-1)=decode('ffd9','hex'))
 or (substring(raw from 1 for 8)=decode('89504e470d0a1a0a','hex') and substring(raw from length(raw)-7)=decode('49454e44ae426082','hex')))
 then raise exception 'Imagen inválida';end if;
 select * into strict b from private.pe_weekly where id=p_batch for update;
 if p_net is distinct from b.net then raise exception 'Verifica el importe';end if;
 if exists(select 1 from private.pe_transfer where batch=b.id and operation=op and fingerprint=sha256(raw) and recorded_by=auth.uid()) then return b.id;end if;
 perform 1 from private.pe_finance_qa f join private.pe_weekly_line l using(order_id,kind) where l.batch=b.id for update of f;
 perform 1 from private.pe_live_mp_events e join private.pe_live_attempts a on a.id=e.external_ref join private.pe_weekly_line l on l.order_id=a.order_id where l.batch=b.id for update of e,a;
 if not private.pe_batch_valid(b) then raise exception 'Requiere revisión';end if;
 insert into private.pe_transfer(batch,recorded_by,operation,proof) values(b.id,auth.uid(),op,raw);
 return b.id;
exception when unique_violation then raise exception 'Pago o comprobante ya registrado';
end $$;

create function public.pe_transfer_receipt(p_batch uuid) returns text language plpgsql stable security definer set search_path='' as $$
declare b private.pe_weekly;
begin
 select * into b from private.pe_weekly where id=p_batch;
 if auth.uid() is null then raise insufficient_privilege; end if;
 if not coalesce((b.kind='merchant' and public.pe_my_role()='merchant' and exists(select 1 from public.pe_businesses where id=b.recipient and owner_id=auth.uid()))
 or (b.kind='rider' and public.pe_my_role()='rider' and b.recipient=auth.uid()),false) then
 perform private.pe_require_admin_qa();
 if auth.jwt()->>'aal' is distinct from 'aal2' then raise insufficient_privilege;end if;
 end if;
 return (select replace(encode(proof,'base64'),chr(10),'') from private.pe_transfer where batch=p_batch);
end $$;
revoke all on function public.pe_transfer_record(uuid,bigint,text,text),public.pe_transfer_receipt(uuid) from public,anon;
grant execute on function public.pe_transfer_record(uuid,bigint,text,text),public.pe_transfer_receipt(uuid) to authenticated;
create function public.pe_my_batches(p_admin boolean default false) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or p_admin is null then raise insufficient_privilege; end if;
 if p_admin then
 perform private.pe_require_admin_qa();
 if auth.jwt()->>'aal' is distinct from 'aal2' then raise insufficient_privilege;end if;
 end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'week',to_char(b.monday,'IYYY-"S"IW'),
 'start',b.monday,'end',b.monday+6,'scheduled',b.monday+8,'kind',b.kind,'net_cents',b.net,
 'paid_at',t.recorded_at,'state',case when not private.pe_batch_valid(b) then 'review' when t.batch is null then 'pending' else 'paid' end,
 'name',case when b.kind='merchant' then x.shop else r.display_name end,'services',x.services,'detail',x.detail,
 'gross_cents',x.gross,'commission_cents',x.commission,'igv_cents',x.igv)
 order by b.monday desc,b.id),'[]'::jsonb)
 from private.pe_weekly b left join private.pe_transfer t on t.batch=b.id
 left join private.pe_riders_qa r on b.kind='rider' and r.user_id=b.recipient
 cross join lateral (select max(o.business_name) shop,count(*) services,
 sum((l.snapshot->>'gross_cents')::bigint) gross,sum((l.snapshot->>'commission_cents')::bigint) commission,
 sum((l.snapshot->>'igv_cents')::bigint) igv,
 jsonb_agg((l.snapshot-'provider'-'payment'-'attempt')||jsonb_build_object('code','PE-'||upper(left(l.order_id::text,8))) order by l.order_id) detail
 from private.pe_weekly_line l join private.pe_orders_qa o on o.id=l.order_id where l.batch=b.id) x
 where p_admin or (b.kind='merchant' and public.pe_my_role()='merchant' and exists(select 1 from public.pe_businesses where id=b.recipient and owner_id=auth.uid()))
 or (b.kind='rider' and public.pe_my_role()='rider' and b.recipient=auth.uid()));
end $$;
revoke all on function public.pe_my_batches(boolean) from public,anon;
grant execute on function public.pe_my_batches(boolean) to authenticated;
-- Require a fresh administrative session for each disclosure.
create function public.pe_transfer_destination(p_batch uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare b private.pe_weekly;
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or auth.jwt()->>'aal' is distinct from 'aal2' then raise insufficient_privilege;end if;
 select * into strict b from private.pe_weekly where id=p_batch;
 if not private.pe_batch_valid(b) or exists(select 1 from private.pe_transfer where batch=p_batch) then raise exception 'Revisar liquidación';end if;
 if b.kind='merchant' then return (select jsonb_build_object('bank',bank_name,'holder',bank_holder,'cci',cci,'yape',yape_number,'plin',plin_number) from public.pe_payout_accounts where business_id=b.recipient);
 else return (select jsonb_build_object('bank',bank_name,'holder',bank_holder,'cci',cci,'yape',yape,'plin',plin) from private.pe_rider_payout_qa where user_id=b.recipient);end if;
end $$;
revoke all on function public.pe_transfer_destination(uuid) from public,anon;
grant execute on function public.pe_transfer_destination(uuid) to authenticated;
-- Legacy tools cannot reserve a credited order for a simulated settlement.
create function private.pe_protect_live_line() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if (new.settlement_id is distinct from old.settlement_id or new.paid_simulated_at is distinct from old.paid_simulated_at)
 and exists(select 1 from private.pe_live_attempts where order_id=old.order_id and state='confirmed')
 then raise exception 'Cobro real fuera del circuito de pruebas';end if;
 return new;
end $$;
revoke all on function private.pe_protect_live_line() from public,anon,authenticated;
create trigger pe_protect_live_line before update of settlement_id,paid_simulated_at on private.pe_finance_qa for each row execute function private.pe_protect_live_line();
create or replace function public.pe_admin_weekly_review(p_before date default null)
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
      or f.gross_cents is distinct from (case when f.kind='merchant' then o.subtotal_cents+case when o.fulfillment='own' then o.delivery_cents else 0 end else o.delivery_cents end)
      or f.net_cents is null or least(f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents)<0
      or f.net_cents is distinct from f.gross_cents-f.commission_cents-f.igv_cents then 'amount'
    else null end as reason
  from private.pe_finance_qa f
  join private.pe_orders_qa o on o.id=f.order_id and o.status='delivered'
  join payments p on p.order_id=f.order_id
  left join private.pe_settlements_qa s on s.id=f.settlement_id
  left join private.pe_riders_qa r on f.kind='rider' and r.user_id=f.recipient
  where f.kind in ('merchant','rider') and f.delivered_at is not null
   and not exists(select 1 from private.pe_weekly_line wl where wl.order_id=f.order_id and wl.kind=f.kind)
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
select cron.schedule('pe_weekly_close','0 * * * *','select private.pe_weekly_close()');
commit;

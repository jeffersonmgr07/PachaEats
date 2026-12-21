-- Read-only, additive report. Existing apps retain their original endpoints.
begin;
create function public.pe_admin_period_qa(
 p_start date default null, p_end date default null, p_filter text default 'all',
 p_offset integer default 0, p_summary boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
 result jsonb;
 lower_bound timestamptz := p_start::timestamp at time zone 'America/Lima';
 upper_bound timestamptz := (p_end+1)::timestamp at time zone 'America/Lima';
begin
 perform private.pe_require_admin_qa();
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then
  raise exception 'Verificación en dos pasos requerida' using errcode='42501';
 end if;
 if (p_start is null)<>(p_end is null) or p_start>p_end or p_offset is null or p_offset<0
 or p_filter is null or p_filter not in ('all','active','pending_restaurant','preparing','ready','on_the_way','delivered','rejected','cancelled','platform','review')
 then raise exception 'Periodo o filtro inválido'; end if;
 if p_summary then
  select jsonb_build_object(
   'delivered',count(*) filter(where status='delivered'),
   'active',count(*) filter(where status not in ('delivered','rejected','cancelled')),
   'gross_sales_cents',coalesce(sum(subtotal_cents) filter(where status='delivered'),0),
   'gross_delivery_cents',coalesce(sum(delivery_cents) filter(where status='delivered'),0),
   'online',(select count(*) from private.pe_riders_qa where status='approved' and online and last_seen>now()-interval '2 minutes')
  ) into result from private.pe_orders_qa
  where lower_bound is null or (created_at>=lower_bound and created_at<upper_bound);
  return result;
 end if;
 with candidates as (
  select o.id,o.created_at,o.status,
    coalesce(o.address_snapshot->>'service'='pickup',false) as local_pickup,
    o.pin_attempts>=5 as locked,
    mr.stars as merchant_stars,rr.stars as rider_stars,
    pay.method,pay.state,pay.cents,
    coalesce(pay.state<>'confirmed' or pay.cents<>o.subtotal_cents+o.delivery_cents,false) as inconsistent
  from private.pe_orders_qa o
  left join private.pe_restaurant_ratings_qa mr on mr.order_id=o.id
  left join private.pe_rider_ratings_qa rr on rr.order_id=o.id
  left join lateral (
   select a.method,a.state,a.cents from private.pe_live_attempts a where a.order_id=o.id
   order by (a.state='confirmed') desc,a.created_at desc,a.id desc limit 1
  ) pay on true
  where (lower_bound is null or (o.created_at>=lower_bound and o.created_at<upper_bound))
  and (p_filter in ('all','review') or o.status=p_filter
   or (p_filter='active' and o.status not in ('delivered','rejected','cancelled'))
   or (p_filter='preparing' and o.status='accepted')
   or (p_filter='on_the_way' and o.status='picked_up')
   or (p_filter='platform' and o.status='delivered' and o.fulfillment='platform'))
 ), matched as (
  select * from candidates where p_filter<>'review' or locked or inconsistent or merchant_stars<=2 or rider_stars<=2
 ), page as (
  select * from matched order by created_at desc,id desc limit 50 offset p_offset
 )
 select jsonb_build_object('total',(select count(*) from matched),'rows',coalesce(jsonb_agg(
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,
 'status',o.status,'created_at',o.created_at,'accepted_at',o.accepted_at,'subtotal_cents',o.subtotal_cents,
 'delivery_cents',o.delivery_cents,'fulfillment',o.fulfillment,'pickup_local',p.local_pickup,
 'rider_assigned',o.rider_id is not null,'rider_name',r.display_name,
 'customer_name',coalesce(nullif(c.display_name,''),'Cliente'),'pin_locked',p.locked,
 'district',o.address_snapshot->>'district','items',o.items,
 'payment_method',p.method,'payment_state',p.state,'payment_cents',p.cents,'payment_review',p.inconsistent,
 'merchant_stars',p.merchant_stars,'merchant_comment',mr.comment,
 'rider_stars',p.rider_stars,'rider_comment',rr.comment,
 'commission_cents',f.commission_cents,'igv_cents',f.igv_cents,
 'timeline',(select jsonb_agg(jsonb_build_object('status',h->>'status','at',h->>'at') order by ord)
  from jsonb_array_elements(case when jsonb_typeof(o.history)='array' then o.history else '[]'::jsonb end) with ordinality e(h,ord))
 ) order by o.created_at desc,o.id desc),'[]'::jsonb)) into result
 from page p join private.pe_orders_qa o on o.id=p.id
 left join private.pe_riders_qa r on r.user_id=o.rider_id
 left join public.pe_profiles c on c.id=o.customer_id
 left join private.pe_restaurant_ratings_qa mr on mr.order_id=o.id
 left join private.pe_rider_ratings_qa rr on rr.order_id=o.id
 left join private.pe_finance_qa f on f.order_id=o.id and f.kind='merchant' and f.recipient=o.business_id;
 return result;
end $$;
revoke all on function public.pe_admin_period_qa(date,date,text,integer,boolean) from public,anon;
grant execute on function public.pe_admin_period_qa(date,date,text,integer,boolean) to authenticated;
commit;

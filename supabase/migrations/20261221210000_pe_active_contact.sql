begin;
create function public.pe_active_contact(p_order uuid,p_target text,p_reveal boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); actor text:=public.pe_my_role(); o private.pe_orders_qa%rowtype;
 pickup boolean; tel text; profile jsonb:='{}'; ready_at timestamptz; recipient text;
begin
 if u is null or actor is null then return null; end if;
 select * into o from private.pe_orders_qa where id=p_order;
 if not found or o.status is null or o.status not in ('accepted','preparing','ready','on_the_way') then return null; end if;
 pickup:=coalesce(o.address_snapshot->>'service'='pickup',false);
 if actor='customer' and o.customer_id=u then
  if pickup and o.status in ('accepted','preparing','ready') then recipient:='merchant';
  elsif not pickup and o.status='on_the_way' and o.fulfillment='platform' and o.rider_id is not null then recipient:='rider'; end if;
 elsif actor='merchant' and o.status='ready' and o.business_id in (select private.pe_managed_business_ids()) then
  if pickup then
   select max((e->>'at')::timestamptz) into ready_at from jsonb_array_elements(o.history) e where e->>'status'='ready';
   if ready_at<=now()-interval '1 minute' then recipient:='customer'; end if;
  elsif o.fulfillment='platform' and o.rider_id is not null then recipient:='rider'; end if;
 elsif actor='rider' and not pickup and o.fulfillment='platform' and o.rider_id=u and
  exists(select from private.pe_riders_qa where user_id=u and status='approved') and
  private.pe_operational_session_ok_qa(u,nullif(auth.jwt()->>'session_id','')::uuid) then
  recipient:=case when o.status='on_the_way' then 'customer' else 'merchant' end;
 end if;
 if recipient is null or recipient is distinct from p_target then return null; end if;
 if recipient='merchant' then
  select a.phone,jsonb_build_object('name',o.business_name) into tel,profile
   from private.pe_merchant_applications_qa a where a.business_id=o.business_id and a.review_status='approved'
   order by a.reviewed_at desc nulls last limit 1;
 elsif recipient='customer' then
  select coalesce(nullif(d.phone,''),nullif(c.whatsapp,''),c.phone),jsonb_build_object('name',p.display_name)
  into tel,profile from public.pe_profiles p left join private.pe_customer_details_qa c on c.user_id=p.id
  left join private.pe_delivery_contact_pilot d on d.customer_id=p.id and d.request_id=o.request_id
  where p.id=o.customer_id;
 else
  select r.whatsapp,jsonb_build_object('name',r.display_name,'vehicle',r.vehicle,'brand',r.vehicle_brand,
   'color',r.vehicle_color,'plate',case when r.vehicle in ('motorcycle','car') then r.vehicle_plate end)
  into tel,profile from private.pe_riders_qa r where r.user_id=o.rider_id and r.status='approved';
 end if;
 tel:=regexp_replace(tel,'[ ()-]','','g');
 if tel is null or tel !~ '^[+][1-9][0-9]{6,14}$' or (left(tel,3)='+51' and tel !~ '^[+]519[0-9]{8}$') then return null;end if;
 return profile||jsonb_build_object('code','PE-'||upper(left(o.id::text,8)),'phone',case when p_reveal then tel end);
end $$;
revoke all on function public.pe_active_contact(uuid,text,boolean) from public,anon;
grant execute on function public.pe_active_contact(uuid,text,boolean) to authenticated;
commit;

-- Only after two negative order lookups. Validate the same live API against a
-- known successful reference. Never return these fields to the browser.
set local lock_timeout='3s';
create function public.pe_card_control(p_id uuid, p_checked timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a private.pe_card_live; c private.pe_card_live;
begin
 select * into a from private.pe_card_live where id=p_id and checked_at=p_checked
  and state='pending' and checked_at>clock_timestamp()-interval '60 seconds';
 if not found or not exists(select from private.pe_card_log
   where rid=a.id and kind='check_failed' and ref='PSP_010' and at_time<clock_timestamp()-interval '60 seconds')
 then return null; end if;
 perform pg_advisory_xact_lock(hashtextextended('control:'||a.shop,0));
 select * into c from private.pe_card_live where shop=a.shop and state='confirmed'
  and tx is not null and order_id is not null and paid_at>now()-interval '60 days'
  and (checked_at is null or checked_at<now()-interval '75 seconds')
  order by paid_at desc limit 1;
 if not found then return null; end if;
 update private.pe_card_live set checked_at=clock_timestamp() where id=c.id;
 return jsonb_build_object('id',c.id,'tx',c.tx,'cents',c.cents);
end $$;
revoke all on function public.pe_card_control(uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.pe_card_control(uuid,timestamptz) to service_role;

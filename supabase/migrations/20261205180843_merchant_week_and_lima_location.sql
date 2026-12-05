-- Lima rollout; legacy schedule kept read-only for compatibility.
create function private.pe_valid_week_v2(w jsonb) returns boolean language plpgsql immutable security invoker set search_path='' as $$
declare d jsonb; s text; t text; seen text[];
begin
 if w is null then return true;end if;
 if jsonb_typeof(w)<>'array' then return false;end if;
 if jsonb_array_length(w)<>7 then return false;end if;
 for d in select value from jsonb_array_elements(w) loop
  if jsonb_typeof(d)<>'array' then return false;end if;
  if jsonb_array_length(d)>8 then return false;end if;
  if d @> '["24h"]'::jsonb and d<>'["24h"]'::jsonb then return false;end if;
  seen='{}';
  for s in select value from jsonb_array_elements_text(d) loop
   if s is null or (s<>'24h' and (s !~ '^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$' or left(s,5)=right(s,5))) or s=any(seen) then return false;end if;
   seen=array_append(seen,s);
  end loop;
 end loop;
 return true;
end $$;
revoke all on function private.pe_valid_week_v2(jsonb) from public,anon,authenticated;
grant execute on function private.pe_valid_week_v2(jsonb) to authenticated;
alter table public.pe_businesses add column department text not null default 'Lima' check(department='Lima'),
 add column province text not null default 'Lima' check(province='Lima'),
 add column service_week jsonb check(private.pe_valid_week_v2(service_week));
alter table public.pe_businesses add constraint pe_lima_district_check check(district in ('Ancón','Ate','Barranco','Breña','Carabayllo','Chaclacayo','Chorrillos','Cieneguilla','Comas','El Agustino','Independencia','Jesús María','La Molina','La Victoria','Lima','Lince','Los Olivos','Lurigancho','Lurín','Magdalena del Mar','Miraflores','Pachacámac','Pucusana','Pueblo Libre','Puente Piedra','Punta Hermosa','Punta Negra','Rímac','San Bartolo','San Borja','San Isidro','San Juan de Lurigancho','San Juan de Miraflores','San Luis','San Martín de Porres','San Miguel','Santa Anita','Santa María del Mar','Santa Rosa','Santiago de Surco','Surquillo','Villa El Salvador','Villa María del Triunfo')) not valid;
update public.pe_businesses b set service_week=(select jsonb_agg(case when x='' then '[]'::jsonb else jsonb_build_array(x) end order by n) from unnest(b.service_hours) with ordinality as u(x,n)) where service_hours is not null;
update public.pe_businesses set mixed_request_minutes=5 where mixed_request_minutes<>5;
alter table public.pe_businesses add constraint pe_mixed_fixed_five check(mixed_request_minutes=5);
revoke update(service_hours,mixed_request_minutes) on public.pe_businesses from authenticated;
grant update(service_week,department,province) on public.pe_businesses to authenticated;
-- Pure helper for deterministic schedule tests, used in security-invoker view.
create function private.pe_week_is_open(w jsonb,local_now timestamp without time zone) returns boolean
language sql immutable security invoker set search_path='' as $$
select w is null or exists(
 select 1 from jsonb_array_elements_text(coalesce(w->(extract(isodow from local_now)::int-1),'[]'::jsonb)) s
 where s='24h' or (left(s,5)<right(s,5) and to_char(local_now,'HH24:MI')>=left(s,5) and to_char(local_now,'HH24:MI')<right(s,5)) or (left(s,5)>right(s,5) and to_char(local_now,'HH24:MI')>=left(s,5))
) or exists(
 select 1 from jsonb_array_elements_text(coalesce(w->((extract(isodow from local_now)::int+5)%7),'[]'::jsonb)) s
 where s<>'24h' and left(s,5)>right(s,5) and to_char(local_now,'HH24:MI')<right(s,5)
);
$$;
revoke all on function private.pe_week_is_open(jsonb,timestamp without time zone) from public,anon,authenticated;
grant execute on function private.pe_week_is_open(jsonb,timestamp without time zone) to anon,authenticated;
create or replace view public.pe_business_open_state with (security_invoker=true) as
select id,is_open and private.pe_week_is_open(service_week,now() at time zone 'America/Lima') as is_open_now from public.pe_businesses where status='active';

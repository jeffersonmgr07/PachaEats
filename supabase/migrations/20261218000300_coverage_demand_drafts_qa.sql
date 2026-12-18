-- Coverage planning only. No existing radius, address, quote, or order is changed.
-- PostGIS is available on the target Supabase but is not yet installed.
create extension if not exists postgis with schema extensions;
create table private.pe_coverage_zones_qa (
 id text primary key check(id ~ '^[a-z0-9-]{3,64}$'),
 name text not null,
 boundary extensions.geometry(Polygon,4326),
 excluded boolean not null default false,
 updated_at timestamptz not null default now(),
 check(boundary is null or (extensions.st_isvalid(boundary) and not extensions.st_isempty(boundary)))
);
alter table private.pe_coverage_zones_qa enable row level security;
revoke all on private.pe_coverage_zones_qa from public,anon,authenticated;
insert into private.pe_coverage_zones_qa(id,name,excluded) values
 ('pachacamac-cercado','Pachacámac Cercado',false),('picapiedra','Picapiedra',false),
 ('quebrada-verde','Quebrada Verde',false),('guayabo','Guayabo',false),
 ('lurin','Lurín (sectores por confirmar)',false),('manchay','Manchay (sin cobertura)',true);
create function private.pe_coverage_planning_qa(p_zone text default null,p_boundary jsonb default null,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare z private.pe_coverage_zones_qa%rowtype; g extensions.geometry;
begin
 perform private.pe_require_admin_qa();
 if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida' using errcode='42501';end if;
 if p_zone is not null then
  if p_boundary is null or jsonb_typeof(p_boundary)<>'object' or p_boundary->>'type' is distinct from 'Polygon' or coalesce(length(p_boundary::text),0)>30000 or coalesce(length(btrim(p_reason)),0) not between 5 and 300 then raise exception 'Polígono y motivo válidos requeridos';end if;
  if jsonb_typeof(p_boundary->'coordinates') is distinct from 'array' or jsonb_array_length(p_boundary->'coordinates')<>1 then raise exception 'Dibuja un único contorno sin huecos';end if;
  g:=extensions.st_setsrid(extensions.st_geomfromgeojson(p_boundary::text),4326);
  if extensions.st_geometrytype(g)<>'ST_Polygon' or extensions.st_ndims(g)<>2 or not extensions.st_isvalid(g) or extensions.st_isempty(g) or extensions.st_npoints(g) not between 4 and 201 or extensions.st_xmin(g)<-180 or extensions.st_xmax(g)>180 or extensions.st_ymin(g)<-90 or extensions.st_ymax(g)>90 then raise exception 'Contorno no válido';end if;
  select * into z from private.pe_coverage_zones_qa where id=p_zone for update;
  if not found or z.excluded then raise exception 'Zona no editable o actualmente excluida';end if;
  update private.pe_coverage_zones_qa set boundary=g,updated_at=now() where id=p_zone;
  insert into private.pe_admin_audit_qa(actor_id,action,reason,details) values(auth.uid(),'coverage_draft',btrim(p_reason),jsonb_build_object('zone',p_zone));
 end if;
 -- Aggregate demand; no coordinates or customer IDs are returned. Suppress cells with fewer than 5 customers.
 return (select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'name',q.name,'excluded',q.excluded,'boundary',case when q.boundary is not null then extensions.st_asgeojson(q.boundary)::jsonb end,
 'orders_30d',case when d.customers>=5 then d.orders_count end,'updated_at',q.updated_at) order by q.name),'[]'::jsonb)
 from private.pe_coverage_zones_qa q
 left join lateral (select count(*) as orders_count,count(distinct o.customer_id) as customers from private.pe_orders_qa o
 where q.boundary is not null and o.created_at>=now()-interval '30 days' and o.status not in ('cancelled','rejected')
 and jsonb_typeof(o.address_snapshot->'latitude')='number' and jsonb_typeof(o.address_snapshot->'longitude')='number'
 and extensions.st_covers(q.boundary,extensions.st_setsrid(extensions.st_makepoint((o.address_snapshot->>'longitude')::double precision,(o.address_snapshot->>'latitude')::double precision),4326))) d on true);
end $$;
revoke all on function private.pe_coverage_planning_qa(text,jsonb,text) from public,anon,authenticated;
grant execute on function private.pe_coverage_planning_qa(text,jsonb,text) to authenticated;
create function public.pe_coverage_planning_qa(p_zone text default null,p_boundary jsonb default null,p_reason text default null) returns jsonb
language sql security invoker set search_path='' as $$ select private.pe_coverage_planning_qa(p_zone,p_boundary,p_reason) $$;
revoke all on function public.pe_coverage_planning_qa(text,jsonb,text) from public,anon,authenticated;
grant execute on function public.pe_coverage_planning_qa(text,jsonb,text) to authenticated;

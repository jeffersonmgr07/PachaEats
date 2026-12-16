-- Pacha Eats polished QA: non-destructive, preserve historic ledger and authorization.
create table private.pe_merchant_applications_qa(
 user_id uuid primary key references auth.users(id) on delete cascade,
 business_id uuid not null unique references public.pe_businesses(id) on delete cascade,
 contact_name text not null, ruc text not null, phone text not null,
 submitted_at timestamptz not null default now()
);
alter table private.pe_merchant_applications_qa enable row level security;
revoke all on private.pe_merchant_applications_qa from public,anon,authenticated;
create table private.pe_merchant_commission_qa(
 business_id uuid primary key references public.pe_businesses(id) on delete cascade,
 minimum_bps integer not null default 1000 check(minimum_bps between 0 and 8000),
 rate_bps integer not null default 1000 check(rate_bps between minimum_bps and 8000),
 changed_at timestamptz
);
alter table private.pe_merchant_commission_qa enable row level security;
revoke all on private.pe_merchant_commission_qa from public,anon,authenticated;
create table private.pe_rider_declined_qa(order_id uuid references private.pe_orders_qa(id) on delete cascade,rider_id uuid references private.pe_riders_qa(user_id) on delete cascade,created_at timestamptz not null default now(),primary key(order_id,rider_id));
alter table private.pe_rider_declined_qa enable row level security;
revoke all on private.pe_rider_declined_qa from public,anon,authenticated;
create table private.pe_profile_photos_qa(user_id uuid primary key references auth.users(id) on delete cascade, object_path text not null, updated_at timestamptz not null default now());
alter table private.pe_profile_photos_qa enable row level security;
revoke all on private.pe_profile_photos_qa from public,anon,authenticated;
create table private.pe_vehicle_requests_qa(user_id uuid primary key references private.pe_riders_qa(user_id) on delete cascade, vehicle text not null, plate text, brand text not null, color text, status text not null default 'pending' check(status in ('pending','approved','rejected')),created_at timestamptz not null default now(), reviewed_at timestamptz, reason text);
alter table private.pe_vehicle_requests_qa enable row level security;
revoke all on private.pe_vehicle_requests_qa from public,anon,authenticated;
-- Existing orders keep the previous 7.5% rate. A trigger sets the new rate on creation.
alter table private.pe_orders_qa add column commission_bps integer not null default 750 check(commission_bps between 0 and 8000), add column pickup_snapshot jsonb;
create function private.pe_order_snapshot_qa() returns trigger language plpgsql security definer set search_path='' as $f$
begin
 select coalesce((select rate_bps from private.pe_merchant_commission_qa where business_id=new.business_id),1000),
 jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng)
 into new.commission_bps,new.pickup_snapshot from public.pe_businesses b where b.id=new.business_id;
 return new;
end $f$;
revoke all on function private.pe_order_snapshot_qa() from public,anon,authenticated;
create trigger pe_order_snapshot_qa before insert on private.pe_orders_qa for each row execute function private.pe_order_snapshot_qa();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('pe-profile-images','pe-profile-images',false,2097152,array['image/webp','image/jpeg','image/png']);
create policy pe_profile_image_upload on storage.objects for insert to authenticated with check(bucket_id='pe-profile-images' and cardinality(storage.foldername(name))=1 and (storage.foldername(name))[1]=(select auth.uid())::text and storage.extension(name) in ('jpg','jpeg','png','webp'));
create policy pe_profile_image_read on storage.objects for select to authenticated using(bucket_id='pe-profile-images' and ((storage.foldername(name))[1]=(select auth.uid())::text or (public.pe_my_role()='superadmin' and auth.jwt()->>'aal'='aal2')));

create or replace function private.pe_merchant_application_qa(p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $fn$

declare u uuid:=auth.uid(); a private.pe_merchant_applications_qa%rowtype; b uuid; n text; contact text; ruc text; phone text; ad text; district text;
begin
 if u is null then raise exception 'Inicia sesión';end if;
 select * into a from private.pe_merchant_applications_qa where user_id=u;
 if found then return (select jsonb_build_object('status',x.status,'name',x.name,'business_id',x.id) from public.pe_businesses x where x.id=a.business_id);end if;
 if p_data is null then return jsonb_build_object('status','not_registered');end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1612));
 if public.pe_my_role() is distinct from 'customer' or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null) or exists(select 1 from private.pe_riders_qa where user_id=u) or exists(select 1 from private.pe_orders_qa where customer_id=u) then raise exception 'Usa una cuenta exclusiva del restaurante con correo confirmado';end if;
 n=btrim(coalesce(p_data->>'name',''));contact=btrim(coalesce(p_data->>'contact',''));ruc=btrim(coalesce(p_data->>'ruc',''));phone=btrim(coalesce(p_data->>'phone',''));ad=btrim(coalesce(p_data->>'address',''));district=btrim(coalesce(p_data->>'district',''));
 if length(n) not between 2 and 120 or length(contact) not between 2 and 120 or ruc !~ '^[0-9]{11}$' or phone !~ '^[0-9+ -]{7,20}$' or length(ad) not between 5 and 250 or length(district) not between 2 and 60 then raise exception 'Completa los datos del establecimiento y RUC';end if;
 insert into public.pe_businesses(slug,name,business_type,category,public_address,district,status,is_open) values('local-'||replace(gen_random_uuid()::text,'-',''),n,'restaurant','Restaurante',ad,district,'pending',false) returning id into b;
 insert into private.pe_business_members(business_id,user_id,role) values(b,u,'owner');
 insert into private.pe_merchant_applications_qa(user_id,business_id,contact_name,ruc,phone) values(u,b,contact,ruc,phone);
 update private.pe_user_roles set role='merchant' where user_id=u;
 return jsonb_build_object('status','pending','name',n,'business_id',b);
end;

$fn$;
revoke all on function private.pe_merchant_application_qa(jsonb) from public, anon, authenticated;
grant execute on function private.pe_merchant_application_qa(jsonb) to authenticated;

create or replace function public.pe_merchant_application_qa(p_data jsonb default null) returns jsonb language sql security invoker set search_path='' as $fn$ select private.pe_merchant_application_qa(p_data) $fn$;
revoke all on function public.pe_merchant_application_qa(jsonb) from public, anon, authenticated;
grant execute on function public.pe_merchant_application_qa(jsonb) to authenticated;

create or replace function private.pe_admin_merchant_application_qa(p_business uuid) returns jsonb language plpgsql stable security definer set search_path='' as $fn$

begin perform private.pe_require_admin_qa(); if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida';end if;
 return (select jsonb_build_object('contact',a.contact_name,'ruc',a.ruc,'phone',a.phone,'submitted_at',a.submitted_at,'email',u.email) from private.pe_merchant_applications_qa a join auth.users u on u.id=a.user_id where a.business_id=p_business);
end;

$fn$;
revoke all on function private.pe_admin_merchant_application_qa(uuid) from public, anon, authenticated;
grant execute on function private.pe_admin_merchant_application_qa(uuid) to authenticated;

create or replace function public.pe_admin_merchant_application_qa(p_business uuid) returns jsonb language sql stable security invoker set search_path='' as $fn$ select private.pe_admin_merchant_application_qa(p_business) $fn$;
revoke all on function public.pe_admin_merchant_application_qa(uuid) from public, anon, authenticated;
grant execute on function public.pe_admin_merchant_application_qa(uuid) to authenticated;

create or replace function private.pe_commission_config_qa(p_business uuid, p_rate integer default null, p_min integer default null) returns jsonb language plpgsql security definer set search_path='' as $fn$

declare c private.pe_merchant_commission_qa%rowtype; adm boolean:=public.pe_my_role()='superadmin'; u uuid:=auth.uid();
begin
 if u is null or not (coalesce(adm,false) or exists(select 1 from private.pe_owned_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 if not exists(select 1 from public.pe_businesses where id=p_business) then raise exception 'Establecimiento no disponible';end if;
 insert into private.pe_merchant_commission_qa(business_id) values(p_business) on conflict do nothing;
 select * into c from private.pe_merchant_commission_qa where business_id=p_business for update;
 if p_min is not null then
  if not coalesce(adm,false) or coalesce(auth.jwt()->>'aal','')<>'aal2' or p_rate is not null or p_min not between 0 and 8000 then raise exception 'Solo administración puede definir el mínimo (0–80%%)';end if;
  update private.pe_merchant_commission_qa set minimum_bps=p_min,rate_bps=greatest(rate_bps,p_min) where business_id=p_business;
  insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason,details) values(u,'commission_minimum',p_business,'Mínimo de comisión',jsonb_build_object('before',c.minimum_bps,'after',p_min));
 elsif p_rate is not null then
  if coalesce(adm,false) or p_rate not between c.minimum_bps and 8000 then raise exception 'Respeta el mínimo y máximo de comisión';end if;
  if p_rate<>c.rate_bps then
   if c.changed_at is not null and c.changed_at+interval '7 days'>now() then raise exception 'Puedes modificar la comisión después de 7 días';end if;
   update private.pe_merchant_commission_qa set rate_bps=p_rate,changed_at=now() where business_id=p_business;
  end if;
 end if;
 select * into c from private.pe_merchant_commission_qa where business_id=p_business;
 return jsonb_build_object('minimum_bps',c.minimum_bps,'rate_bps',c.rate_bps,'next_change_at',c.changed_at+interval '7 days','locked',coalesce(c.changed_at+interval '7 days'>now(),false));
end;

$fn$;
revoke all on function private.pe_commission_config_qa(uuid,integer,integer) from public, anon, authenticated;
grant execute on function private.pe_commission_config_qa(uuid,integer,integer) to authenticated;

create or replace function public.pe_commission_config_qa(p_business uuid, p_rate integer default null, p_min integer default null) returns jsonb language sql security invoker set search_path='' as $fn$ select private.pe_commission_config_qa(p_business, p_rate, p_min) $fn$;
revoke all on function public.pe_commission_config_qa(uuid,integer,integer) from public, anon, authenticated;
grant execute on function public.pe_commission_config_qa(uuid,integer,integer) to authenticated;

create or replace function private.pe_ranked_businesses_qa() returns jsonb language plpgsql stable security definer set search_path='' as $fn$

begin return (select coalesce(jsonb_agg(b.id order by coalesce(c.rate_bps,1000) desc,b.name,b.id),'[]'::jsonb) from public.pe_businesses b left join private.pe_merchant_commission_qa c on c.business_id=b.id where b.status='active');end;

$fn$;
revoke all on function private.pe_ranked_businesses_qa() from public, anon, authenticated;
grant execute on function private.pe_ranked_businesses_qa() to authenticated;

create or replace function public.pe_ranked_businesses_qa() returns jsonb language sql stable security definer set search_path='' as $fn$ select private.pe_ranked_businesses_qa() $fn$;
revoke all on function public.pe_ranked_businesses_qa() from public, anon, authenticated;
grant execute on function public.pe_ranked_businesses_qa() to anon, authenticated;

create or replace function private.pe_customer_cashback_qa() returns jsonb language plpgsql stable security definer set search_path='' as $fn$

begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso requerido';end if;
 return (select jsonb_build_object('earned_cents',coalesce(sum(round(subtotal_cents*0.01)),0),'completed',count(*)) from private.pe_orders_qa where customer_id=auth.uid() and status='delivered');
end;

$fn$;
revoke all on function private.pe_customer_cashback_qa() from public, anon, authenticated;
grant execute on function private.pe_customer_cashback_qa() to authenticated;

create or replace function public.pe_customer_cashback_qa() returns jsonb language sql stable security invoker set search_path='' as $fn$ select private.pe_customer_cashback_qa() $fn$;
revoke all on function public.pe_customer_cashback_qa() from public, anon, authenticated;
grant execute on function public.pe_customer_cashback_qa() to authenticated;

create or replace function private.pe_business_brand_qa(p_business uuid, p_kind text, p_path text) returns text language plpgsql security definer set search_path='' as $fn$

declare url text;
begin
 if auth.uid() is null or not exists(select 1 from private.pe_owned_business_ids() x where x=p_business) or p_kind not in ('logo','cover') or not exists(select 1 from storage.objects o where o.bucket_id='pe-product-images' and o.name=p_path and (storage.foldername(o.name))[1]=p_business::text and cardinality(storage.foldername(o.name))=1) then raise exception 'Imagen o establecimiento no autorizado';end if;
 url='https://wxuovtlutdxudjztxqog.supabase.co/storage/v1/object/public/pe-product-images/'||p_path;
 if p_kind='logo' then update public.pe_businesses set logo_url=url where id=p_business;else update public.pe_businesses set cover_url=url where id=p_business;end if;
 return url;
end;

$fn$;
revoke all on function private.pe_business_brand_qa(uuid,text,text) from public, anon, authenticated;
grant execute on function private.pe_business_brand_qa(uuid,text,text) to authenticated;

create or replace function public.pe_business_brand_qa(p_business uuid, p_kind text, p_path text) returns text language sql security invoker set search_path='' as $fn$ select private.pe_business_brand_qa(p_business, p_kind, p_path) $fn$;
revoke all on function public.pe_business_brand_qa(uuid,text,text) from public, anon, authenticated;
grant execute on function public.pe_business_brand_qa(uuid,text,text) to authenticated;

create or replace function private.pe_profile_photo_qa(p_path text default null) returns text language plpgsql security definer set search_path='' as $fn$

declare u uuid:=auth.uid(); v text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso requerido';end if;
 if p_path is not null then
  if not exists(select 1 from storage.objects o where o.bucket_id='pe-profile-images' and o.name=p_path and cardinality(storage.foldername(o.name))=1 and (storage.foldername(o.name))[1]=u::text) then raise exception 'Imagen no autorizada';end if;
  insert into private.pe_profile_photos_qa(user_id,object_path) values(u,p_path) on conflict(user_id) do update set object_path=excluded.object_path,updated_at=now();
 end if;
 select object_path into v from private.pe_profile_photos_qa where user_id=u;return v;
end;

$fn$;
revoke all on function private.pe_profile_photo_qa(text) from public, anon, authenticated;
grant execute on function private.pe_profile_photo_qa(text) to authenticated;

create or replace function public.pe_profile_photo_qa(p_path text default null) returns text language sql security invoker set search_path='' as $fn$ select private.pe_profile_photo_qa(p_path) $fn$;
revoke all on function public.pe_profile_photo_qa(text) from public, anon, authenticated;
grant execute on function public.pe_profile_photo_qa(text) to authenticated;

create or replace function private.pe_rider_vehicle_request_qa(p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $fn$

declare u uuid:=auth.uid(); v text; p text; b text; c text;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' or not exists(select 1 from private.pe_riders_qa where user_id=u and status='approved') then raise exception 'Acceso de repartidor aprobado requerido';end if;
 if p_data is not null then
  v=p_data->>'vehicle';p=case when v in ('car','motorcycle') then upper(regexp_replace(coalesce(p_data->>'plate',''),'[ -]','','g')) else null end;b=btrim(coalesce(p_data->>'brand',''));c=nullif(btrim(p_data->>'color'),'');
  if v not in ('motorcycle','car','bike','walk') or (v in ('motorcycle','car') and p !~ '^[A-Z0-9]{5,8}$') or length(b) not between 1 and 60 or length(c)>40 then raise exception 'Revisa los datos del nuevo vehículo';end if;
  insert into private.pe_vehicle_requests_qa(user_id,vehicle,plate,brand,color) values(u,v,p,b,c)
  on conflict(user_id) do update set vehicle=excluded.vehicle,plate=excluded.plate,brand=excluded.brand,color=excluded.color,status='pending',created_at=now(),reviewed_at=null,reason=null where pe_vehicle_requests_qa.status<>'pending';
  if not found then raise exception 'Ya tienes una solicitud pendiente';end if;
 end if;
 return (select to_jsonb(x)-'user_id' from private.pe_vehicle_requests_qa x where user_id=u);
end;

$fn$;
revoke all on function private.pe_rider_vehicle_request_qa(jsonb) from public, anon, authenticated;
grant execute on function private.pe_rider_vehicle_request_qa(jsonb) to authenticated;

create or replace function public.pe_rider_vehicle_request_qa(p_data jsonb default null) returns jsonb language sql security invoker set search_path='' as $fn$ select private.pe_rider_vehicle_request_qa(p_data) $fn$;
revoke all on function public.pe_rider_vehicle_request_qa(jsonb) from public, anon, authenticated;
grant execute on function public.pe_rider_vehicle_request_qa(jsonb) to authenticated;

create or replace function private.pe_admin_vehicle_requests_qa(p_user uuid default null, p_approve boolean default null, p_reason text default null) returns jsonb language plpgsql security definer set search_path='' as $fn$

declare r private.pe_vehicle_requests_qa%rowtype;
begin perform private.pe_require_admin_qa(); if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida';end if;
 if p_user is not null then
  if p_approve is null or length(btrim(coalesce(p_reason,'')))<5 then raise exception 'Decisión y motivo requeridos';end if;
  select * into r from private.pe_vehicle_requests_qa where user_id=p_user and status='pending' for update;if not found then raise exception 'Solicitud no disponible';end if;
  if p_approve then
   perform 1 from private.pe_riders_qa where user_id=p_user and status='approved' for update;if not found then raise exception 'Repartidor no aprobado';end if;
   if exists(select 1 from private.pe_orders_qa where rider_id=p_user and status not in ('delivered','cancelled','rejected')) then raise exception 'El repartidor debe finalizar su servicio';end if;
   update private.pe_riders_qa set vehicle=r.vehicle,vehicle_plate=r.plate,vehicle_brand=r.brand,vehicle_color=r.color,status='pending',online=false,latitude=null,longitude=null,review_checks='{}',review_started_at=null,reviewed_at=null,observation=null where user_id=p_user;
   delete from private.pe_rider_location_sessions_qa where user_id=p_user;
   update private.pe_user_roles set role='customer' where user_id=p_user;
  end if;
  update private.pe_vehicle_requests_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),reason=btrim(p_reason) where user_id=p_user;
  insert into private.pe_admin_audit_qa(actor_id,action,target_id,reason) values(auth.uid(),'vehicle_request',p_user,btrim(p_reason));
 end if;
 return (select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('name',r.display_name) order by x.created_at),'[]') from private.pe_vehicle_requests_qa x join private.pe_riders_qa r on r.user_id=x.user_id where x.status='pending');
end;

$fn$;
revoke all on function private.pe_admin_vehicle_requests_qa(uuid,boolean,text) from public, anon, authenticated;
grant execute on function private.pe_admin_vehicle_requests_qa(uuid,boolean,text) to authenticated;

create or replace function public.pe_admin_vehicle_requests_qa(p_user uuid default null, p_approve boolean default null, p_reason text default null) returns jsonb language sql security invoker set search_path='' as $fn$ select private.pe_admin_vehicle_requests_qa(p_user, p_approve, p_reason) $fn$;
revoke all on function public.pe_admin_vehicle_requests_qa(uuid,boolean,text) from public, anon, authenticated;
grant execute on function public.pe_admin_vehicle_requests_qa(uuid,boolean,text) to authenticated;

create or replace function private.pe_admin_rider_photo_qa(p_user uuid) returns text language plpgsql stable security definer set search_path='' as $fn$

begin perform private.pe_require_admin_qa(); if coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'Verificación en dos pasos requerida';end if;return (select object_path from private.pe_profile_photos_qa where user_id=p_user and exists(select 1 from private.pe_riders_qa where user_id=p_user));end;

$fn$;
revoke all on function private.pe_admin_rider_photo_qa(uuid) from public, anon, authenticated;
grant execute on function private.pe_admin_rider_photo_qa(uuid) to authenticated;

create or replace function public.pe_admin_rider_photo_qa(p_user uuid) returns text language sql stable security invoker set search_path='' as $fn$ select private.pe_admin_rider_photo_qa(p_user) $fn$;
revoke all on function public.pe_admin_rider_photo_qa(uuid) from public, anon, authenticated;
grant execute on function public.pe_admin_rider_photo_qa(uuid) to authenticated;

CREATE OR REPLACE FUNCTION private.pe_operational_session_ok_qa(p_user uuid, p_session uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
select coalesce(exists(select 1 from auth.sessions s where s.user_id=p_user and s.id=p_session and (s.not_after is null or s.not_after>now())
and (exists(select 1 from private.pe_user_roles r where r.user_id=p_user and r.role='merchant') or (not exists(select 1 from auth.sessions n where n.user_id=s.user_id and (n.created_at,n.id)>(s.created_at,s.id))
and not exists(select 1 from private.pe_operational_sessions_qa w where w.user_id=s.user_id and (w.session_created_at,w.session_id)>(s.created_at,s.id))))),false)
$function$;

CREATE OR REPLACE FUNCTION public.pe_operational_session_qa()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); s uuid:=nullif(auth.jwt()->>'session_id','')::uuid; role_name text; created timestamptz;
begin
 select role into role_name from private.pe_user_roles where user_id=u;
 if role_name='merchant' then return private.pe_operational_session_ok_qa(u,s);end if;
 if role_name is distinct from 'rider' then return u is not null;end if;
 if not private.pe_operational_session_ok_qa(u,s) then return false;end if;
 select created_at into created from auth.sessions where id=s and user_id=u;
 insert into private.pe_operational_sessions_qa values(u,s,created) on conflict(user_id) do update set session_id=excluded.session_id,session_created_at=excluded.session_created_at where (pe_operational_sessions_qa.session_created_at,pe_operational_sessions_qa.session_id)<(excluded.session_created_at,excluded.session_id);
 if not private.pe_operational_session_ok_qa(u,s) then return false;end if;
 update private.pe_push_devices_qa set enabled=false where user_id=u and session_id<>s and enabled;
 if role_name='rider' then
  perform 1 from private.pe_riders_qa where user_id=u for update;
  if exists(select 1 from private.pe_rider_location_sessions_qa where user_id=u and session_id<>s) then
   delete from private.pe_rider_location_sessions_qa where user_id=u and session_id<>s;
   update private.pe_riders_qa set online=false,latitude=null,longitude=null,last_seen=now() where user_id=u;
  end if;
 end if;
 return true;
end;$function$;

CREATE OR REPLACE FUNCTION private.pe_rider_vehicle_qa(p_name text, p_vehicle text, p_plate text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; plate text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 if p_vehicle is null or p_vehicle not in ('bike','motorcycle','car','walk','quad') or coalesce(char_length(btrim(p_name)),0) not between 2 and 80 then raise exception 'Revisa el nombre y medio de transporte';end if;
 if p_vehicle in ('motorcycle','car') then
 plate=upper(regexp_replace(coalesce(p_plate,''),'[ -]','','g'));
 if plate !~ '^[A-Z0-9]{5,8}$' then raise exception 'Ingresa una placa válida de 5 a 8 caracteres alfanuméricos';end if;
 end if;
 select * into r from private.pe_riders_qa where user_id=u for update;
 if not found then
 if public.pe_my_role() is distinct from 'customer' then raise exception 'Cuenta no autorizada' using errcode='42501';end if;
 insert into private.pe_riders_qa(user_id,display_name,vehicle,vehicle_plate) values(u,btrim(p_name),p_vehicle,plate);
 elsif r.status='pending' and public.pe_my_role()='customer' then
 update private.pe_riders_qa set display_name=btrim(p_name),vehicle=p_vehicle,vehicle_plate=plate,observation=null,review_checks='{}'::jsonb where user_id=u;
 elsif r.status='approved' and public.pe_my_role()='rider' then
 if r.vehicle is distinct from p_vehicle or r.vehicle_plate is distinct from plate then raise exception 'Vehículo aprobado: solicita un cambio a administración';
 else update private.pe_riders_qa set display_name=btrim(p_name) where user_id=u;end if;
 else raise exception 'Los datos aprobados o rechazados requieren revisión administrativa';end if;
 return jsonb_build_object('ok',true);
end $function$;

CREATE OR REPLACE FUNCTION private.pe_rider_details_qa(p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid();r private.pe_riders_qa%rowtype;fn text;ln text;wa text;pc text;ad text;br text;co text;
begin
 if u is null or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u for update;if not found then raise exception 'Registra primero tu solicitud';end if;
 if p_data is not null then
 if r.status not in ('pending','approved') then raise exception 'Perfil no editable';end if;
 if p_data->>'section'='profile' then
 fn=btrim(coalesce(p_data->>'first_names',''));ln=btrim(coalesce(p_data->>'last_names',''));wa=nullif(btrim(p_data->>'whatsapp'),'');pc=nullif(upper(btrim(p_data->>'phone_country')),'');ad=nullif(btrim(p_data->>'contact_address'),'');
 if length(fn)<1 or length(ln)<1 or length(fn||' '||ln)>80 or length(ad)>250 or (wa is not null and (wa !~ '^\+[1-9][0-9]{6,14}$' or pc is null or pc !~ '^[A-Z]{2}$')) then raise exception 'Revisa nombres, apellidos, WhatsApp y dirección';end if;
 update private.pe_riders_qa set first_names=fn,last_names=ln,display_name=fn||' '||ln,whatsapp=wa,phone_country=case when wa is null then null else pc end,contact_address=ad where user_id=u;
 elsif p_data->>'section'='vehicle' then
 if r.status='approved' then raise exception 'Vehículo aprobado: solicita un cambio a administración';end if;
 br=nullif(btrim(p_data->>'vehicle_brand'),'');co=nullif(btrim(p_data->>'vehicle_color'),'');if length(br)>60 or length(co)>40 then raise exception 'Revisa marca y color';end if;
 perform private.pe_rider_vehicle_qa(r.display_name,p_data->>'vehicle',p_data->>'plate');
 update private.pe_riders_qa set vehicle_brand=br,vehicle_color=co where user_id=u;
 else raise exception 'Sección no válida';end if;
 end if;
 return (select jsonb_build_object('first_names',first_names,'last_names',last_names,'name',display_name,'whatsapp',whatsapp,'phone_country',phone_country,'contact_address',contact_address,'vehicle',vehicle,'plate',vehicle_plate,'vehicle_brand',vehicle_brand,'vehicle_color',vehicle_color,'status',status,'email',(select email from auth.users where id=u)) from private.pe_riders_qa where user_id=u);
end $function$;

CREATE OR REPLACE FUNCTION private.pe_rider_review_qa(p_user uuid, p_approve boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r private.pe_riders_qa%rowtype;
begin
 if auth.uid() is null or public.pe_my_role() is distinct from 'superadmin' then raise exception 'Acceso de administrador requerido' using errcode='42501';end if;
 if p_approve is null then raise exception 'Decisión requerida';end if;
 select * into r from private.pe_riders_qa where user_id=p_user for update;
 if not found or r.status<>'pending' then raise exception 'Solicitud no pendiente';end if;
 if not exists(select 1 from private.pe_user_roles where user_id=p_user and role='customer') then raise exception 'La cuenta ya tiene otro rol';end if;
 if p_approve and not exists(select 1 from private.pe_profile_photos_qa where user_id=p_user) then raise exception 'El repartidor debe cargar su foto de perfil';end if;
 if p_approve and r.vehicle='quad' then raise exception 'Cuatrimoto recreativa: no habilitada para reparto por vía pública';end if;
 if p_approve and (not (r.review_checks @> '{"identity":true,"background":true,"safety":true}'::jsonb) or (r.vehicle in ('motorcycle','car') and not (r.review_checks @> '{"licence":true,"soat":true,"ownership":true,"circulation":true,"plate":true}'::jsonb))) then raise exception 'Completa el checklist aplicable antes de aprobar';end if;
 if p_approve and r.observation is not null then raise exception 'El repartidor debe subsanar la observación';end if;
 if p_approve and r.vehicle in ('motorcycle','car') and r.vehicle_plate is null then raise exception 'El repartidor debe completar la placa antes de aprobar';end if;
 if p_approve then update private.pe_user_roles set role='rider' where user_id=p_user;end if;
 update private.pe_riders_qa set status=case when p_approve then 'approved' else 'rejected' end,reviewed_at=now(),review_started_at=coalesce(review_started_at,now()) where user_id=p_user;
 return jsonb_build_object('ok',true);
end $function$;

CREATE OR REPLACE FUNCTION private.pe_rider_action_qa(p_order uuid, p_action text, p_pin text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; o private.pe_orders_qa%rowtype; b public.pe_businesses%rowtype; next_status text; t timestamptz:=clock_timestamp();
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved' for update;if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 select * into o from private.pe_orders_qa where id=p_order for update;
 if not found or o.fulfillment<>'platform' then raise exception 'Pedido no disponible' using errcode='42501';end if;
 if p_action='decline' then
  if o.rider_id is not null or o.status not in ('accepted','preparing','ready') then return jsonb_build_object('ok',false,'message','El pedido ya fue tomado o no está disponible.');end if;
  if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' or o.customer_id=u then raise exception 'Oferta no disponible';end if;
  select * into b from public.pe_businesses where id=o.business_id and status='active';
  if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),t),true) then raise exception 'Oferta no disponible';end if;
  insert into private.pe_rider_declined_qa(order_id,rider_id) values(p_order,u) on conflict do nothing;
  update private.pe_rider_push_jobs_qa set finished_at=t,last_result='declined' where order_id=p_order and device_id in (select id from private.pe_push_devices_qa where user_id=u);
  return jsonb_build_object('ok',true);
 end if;
 if p_action='accept' then
 if o.rider_id is not null and o.rider_id<>u then return jsonb_build_object('ok',false,'message','Otro repartidor tomó el pedido antes que tú.');end if;
 if o.rider_id=u then return jsonb_build_object('ok',true);end if;
 if exists(select 1 from private.pe_rider_declined_qa where order_id=p_order and rider_id=u) then return jsonb_build_object('ok',false,'message','Ya rechazaste esta solicitud.');end if;
 if not r.online or r.last_seen is null or r.last_seen<=t-interval '2 minutes' then raise exception 'Actualiza tu ubicación y disponibilidad';end if;
 if o.rider_id is not null or o.status not in ('accepted','preparing','ready') or o.customer_id=u then raise exception 'Pedido no disponible';end if;
 if exists(select 1 from private.pe_orders_qa where rider_id=u and status not in ('delivered','rejected','cancelled')) then raise exception 'Ya tienes un pedido activo';end if;
 select * into b from public.pe_businesses where id=o.business_id and status='active';
 if not found or coalesce(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)>private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),t),true) then raise exception 'Fuera del radio de recojo';end if;
 update private.pe_orders_qa set rider_id=u,rider_assigned_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_assigned','at',t)) where id=p_order;
 return jsonb_build_object('ok',true);
 end if;
 if o.rider_id is distinct from u then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 if p_action='release' then
  if o.status not in ('accepted','preparing','ready') then raise exception 'Después del recojo contacta a administración';end if;
  update private.pe_orders_qa set rider_id=null,rider_assigned_at=null,dispatch_restarted_at=t,pickup_pin=private.pe_generate_pin_qa(),pickup_pin_attempts=0,pickup_pin_reset_at=t,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status','rider_released','at',t)) where id=p_order;
  update private.pe_rider_push_jobs_qa j set finished_at=null,next_at=t,attempts=0,sent_count=0,last_result=null,lease_id=null,lease_until=null where j.order_id=p_order and j.device_id in (select d.id from private.pe_push_devices_qa d where d.user_id<>u) and (j.lease_until is null or j.lease_until<t);
  return jsonb_build_object('ok',true);
 end if;
 if p_action='pickup' and o.status='ready' and o.pickup_pin is not null then
  if o.pickup_pin_attempts>=5 then return jsonb_build_object('ok',false,'message','Código de recojo bloqueado. Solicita uno nuevo al restaurante.');end if;
  if p_pin is distinct from o.pickup_pin then update private.pe_orders_qa set pickup_pin_attempts=pickup_pin_attempts+1 where id=p_order;return jsonb_build_object('ok',false,'message','Código de recojo incorrecto.');end if;
 end if;
 next_status=case when o.status='ready' and p_action='pickup' then 'picked_up' when o.status='picked_up' and p_action='dispatch' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_order;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,updated_at=t,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',t)) where id=p_order;
 return jsonb_build_object('ok',true,'status',next_status);
end $function$;

CREATE OR REPLACE FUNCTION private.pe_rider_feed_qa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r private.pe_riders_qa%rowtype; assigned jsonb; offers jsonb:='[]'; fresh boolean; completed int; revenue bigint;
begin
 if u is null or public.pe_my_role() is distinct from 'rider' then raise exception 'Acceso de repartidor requerido' using errcode='42501';end if;
 select * into r from private.pe_riders_qa where user_id=u and status='approved';if not found then raise exception 'Repartidor no aprobado' using errcode='42501';end if;
 fresh=r.online and coalesce(r.last_seen>now()-interval '2 minutes',false);
 select jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'pickup',jsonb_build_object('address',b.public_address,'district',b.district,'latitude',b.pickup_lat,'longitude',b.pickup_lng),'items',o.items,'pin_locked',o.pin_attempts>=5,'pickup_pin_required',o.pickup_pin is not null,'pickup_pin_locked',o.pickup_pin_attempts>=5,'destination',case when o.status in ('picked_up','on_the_way') then o.address_snapshot else jsonb_build_object('district',o.address_snapshot->>'district') end)
 into assigned from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id where o.rider_id=u and o.status not in ('delivered','rejected','cancelled');
 if fresh and assigned is null then
 select coalesce(jsonb_agg(data order by distance_m),'[]'::jsonb) into offers from (
 select private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng) as distance_m,
 jsonb_build_object('id',o.id,'code','PE-'||upper(left(o.id::text,8)),'business_name',o.business_name,'status',o.status,'fee_cents',o.delivery_cents,'district',o.address_snapshot->>'district','search_radius_m',private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now()),'distance_m',round(private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng))::int) as data
 from private.pe_orders_qa o join public.pe_businesses b on b.id=o.business_id
 where o.fulfillment='platform' and o.rider_id is null and o.status in ('accepted','preparing','ready') and o.customer_id<>u and not exists(select 1 from private.pe_rider_declined_qa x where x.order_id=o.id and x.rider_id=u) and b.status='active' and private.pe_distance_m(r.latitude,r.longitude,b.pickup_lat,b.pickup_lng)<=private.pe_rider_radius_qa(coalesce(o.dispatch_restarted_at,o.rider_requested_at,o.accepted_at),now())
 order by distance_m,o.created_at limit 30) q;
 end if;
 select count(*)::int,coalesce(sum(delivery_cents),0) into completed,revenue from private.pe_orders_qa where rider_id=u and status='delivered';
 return jsonb_build_object('rider_radius_m',7000,'online',fresh,'assigned',assigned,'offers',offers,'completed',completed,'gross_cents',revenue);
end $function$;

create or replace view private.pe_rider_push_eligible_qa as  SELECT e.order_id,
    e.device_id,
    e.token
   FROM (( SELECT o.id AS order_id,
            d.id AS device_id,
            d.token
           FROM (((((private.pe_orders_qa o
             JOIN pe_businesses b ON (((b.id = o.business_id) AND (b.status = 'active'::text))))
             JOIN private.pe_riders_qa r ON (((r.status = 'approved'::text) AND r.online AND (r.last_seen > (now() - '00:02:00'::interval)) AND (r.vehicle <> 'quad'::text) AND ((r.vehicle <> ALL (ARRAY['motorcycle'::text, 'car'::text])) OR (r.vehicle_plate IS NOT NULL)))))
             JOIN private.pe_user_roles rr ON (((rr.user_id = r.user_id) AND (rr.role = 'rider'::text))))
             JOIN private.pe_push_devices_qa d ON (((d.user_id = r.user_id) AND (d.app_role = 'rider'::text) AND d.enabled)))
             JOIN auth.sessions s ON (((s.id = d.session_id) AND (s.user_id = d.user_id))))
          WHERE ((o.fulfillment = 'platform'::text) AND (o.rider_id IS NULL) AND (o.status = ANY (ARRAY['accepted'::text, 'preparing'::text, 'ready'::text])) AND (o.customer_id <> r.user_id) AND (COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at) > (now() - '00:10:00'::interval)) AND (d.updated_at > (now() - '30 days'::interval)) AND ((s.not_after IS NULL) OR (s.not_after > now())) AND (private.pe_distance_m(r.latitude, r.longitude, b.pickup_lat, b.pickup_lng) <= (private.pe_rider_radius_qa(COALESCE(o.dispatch_restarted_at, o.rider_requested_at, o.accepted_at), now()))::double precision) AND (NOT (EXISTS ( SELECT 1
                   FROM private.pe_orders_qa a
                  WHERE ((a.rider_id = r.user_id) AND (a.status <> ALL (ARRAY['delivered'::text, 'rejected'::text, 'cancelled'::text])))))))) e
     JOIN private.pe_push_devices_qa dev ON ((dev.id = e.device_id)))
  WHERE private.pe_operational_session_ok_qa(dev.user_id, dev.session_id) AND NOT EXISTS (select 1 from private.pe_rider_declined_qa r where r.order_id=e.order_id and r.rider_id=dev.user_id);

CREATE OR REPLACE FUNCTION private.pe_finance_capture_qa()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare w date; c bigint; tax bigint; g bigint;
begin if new.status='delivered' and old.status<>'delivered' then
w=date_trunc('week',new.updated_at at time zone 'America/Lima')::date;
g=new.subtotal_cents+case when new.fulfillment='own' then new.delivery_cents else 0 end;c=round(new.subtotal_cents*new.commission_bps/10000.0);tax=round(c*0.18);
insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start) values(new.id,'merchant',new.business_id,g,c,tax,g-c-tax,new.updated_at,w) on conflict do nothing;
if new.fulfillment='platform' and new.rider_id is not null then g=new.delivery_cents;c=50;tax=9;insert into private.pe_finance_qa(order_id,kind,recipient,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,week_start) values(new.id,'rider',new.rider_id,g,c,tax,g-c-tax,new.updated_at,w) on conflict do nothing;end if;
end if;return new;end $function$;

CREATE OR REPLACE FUNCTION private.pe_list_orders_qa(p_business uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); customer boolean; result jsonb;
begin
 if u is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 customer=p_business is null and public.pe_my_role()='customer';
 if not customer and (p_business is null or not exists(select 1 from private.pe_managed_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 select coalesce(jsonb_agg(data order by created_at desc),'[]'::jsonb) into result from (
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'items',items,'subtotal_cents',subtotal_cents,'commission_bps',case when not customer then commission_bps else null end,'commission_cents',case when not customer then coalesce((select f.commission_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(subtotal_cents*commission_bps/10000.0)) else null end,'commission_igv_cents',case when not customer then coalesce((select f.igv_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(round(subtotal_cents*commission_bps/10000.0)*0.18)) else null end,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'rating',case when customer then (select stars from private.pe_rider_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'restaurant_rating',case when customer then (select stars from private.pe_restaurant_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 (case when not customer and fulfillment='platform' and rider_id is not null and status='ready' then jsonb_build_object('pickup_pin',pickup_pin,'pickup_pin_locked',pickup_pin_attempts>=5) else '{}'::jsonb end)||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$;

CREATE OR REPLACE FUNCTION private.pe_rider_finance_qa(p_period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); start_at date;end_at date; today date:=(now() at time zone 'America/Lima')::date; w date:=date_trunc('week',now() at time zone 'America/Lima')::date; n int; avg_stars numeric; ratings int; tier text;
begin if u is null or not exists(select 1 from private.pe_riders_qa where user_id=u and status in ('pending','approved','suspended')) or coalesce(public.pe_my_role(),'') not in ('customer','rider') then raise exception 'Acceso no autorizado' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'yesterday' then today-1 when 'last_week' then date_trunc('week',today)::date-7 when 'last_month' then (date_trunc('month',today)-interval '1 month')::date when 'week' then w when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;end_at=case p_period when 'yesterday' then today when 'last_week' then date_trunc('week',today)::date when 'last_month' then date_trunc('month',today)::date else today+1 end;if start_at is null then raise exception 'Periodo no válido';end if;
select count(*) into n from private.pe_finance_qa where kind='rider' and recipient=u and week_start=w;
select round(avg(stars),2),count(*) into avg_stars,ratings from private.pe_rider_ratings_qa where rider_id=u;
tier=case when n>=60 and ratings>=5 and avg_stars>=4.8 then 'Platinum' when n>=35 and ratings>=3 and avg_stars>=4.5 then 'Gold' when n>=15 then 'Silver' else 'Bronze' end;
return jsonb_build_object('week_count',n,'rating',avg_stars,'rating_count',ratings,'tier',tier,'week_start',w,
'paid_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is not null),
'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and paid_simulated_at is null),
'period_count',(select count(*) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),
'period_net',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='rider' and recipient=u and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),
'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select f.order_id,f.gross_cents,f.commission_cents,f.igv_cents,f.net_cents,f.delivered_at,f.paid_simulated_at,o.business_name, o.items, o.pickup_snapshot, (select e->>'at' from jsonb_array_elements(o.history) e where e->>'status'='picked_up' order by e->>'at' desc limit 1) picked_up_at from private.pe_finance_qa f join private.pe_orders_qa o on o.id=f.order_id where f.kind='rider' and f.recipient=u and (f.delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at order by f.delivered_at desc limit 100) x));end $function$;

CREATE OR REPLACE FUNCTION private.pe_merchant_finance_qa(p_business uuid, p_period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare start_at date;end_at date;today date:=(now() at time zone 'America/Lima')::date;
begin
if auth.uid() is null or not exists(select 1 from private.pe_owned_business_ids() x where x=p_business) then raise exception 'Solo el propietario autorizado puede ver las liquidaciones' using errcode='42501';end if;
start_at=case p_period when 'day' then today when 'yesterday' then today-1 when 'last_week' then date_trunc('week',today)::date-7 when 'last_month' then (date_trunc('month',today)-interval '1 month')::date when 'week' then date_trunc('week',today)::date when 'month' then date_trunc('month',today)::date when 'all' then date '2000-01-01' else null end;end_at=case p_period when 'yesterday' then today when 'last_week' then date_trunc('week',today)::date when 'last_month' then date_trunc('month',today)::date else today+1 end;if start_at is null then raise exception 'Periodo inválido';end if;
return jsonb_build_object('paid_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and paid_simulated_at is not null),'pending_cents',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and paid_simulated_at is null),'period_count',(select count(*) from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),'period_net',(select coalesce(sum(net_cents),0) from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at),'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by delivered_at desc),'[]') from (select order_id,gross_cents,commission_cents,igv_cents,net_cents,delivered_at,paid_simulated_at from private.pe_finance_qa where kind='merchant' and recipient=p_business and (delivered_at at time zone 'America/Lima')::date>=start_at and (delivered_at at time zone 'America/Lima')::date<end_at order by delivered_at desc limit 100)x));end $function$;


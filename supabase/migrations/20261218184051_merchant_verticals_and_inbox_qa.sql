-- Additive rollout: existing application RPC signature, role and fiscal validation preserved.
CREATE OR REPLACE FUNCTION private.pe_merchant_application_qa(p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid(); a private.pe_merchant_applications_qa%rowtype; b uuid;
 n text; contact text; legal text; typ text; doc_type text; doc_number text;
 phone text; national text; phone_iso text; dial text; country text;
 fiscal_address text; department text; province text; district text; geo text; category text;
 loc private.pe_geo_districts_qa%rowtype; legacy boolean;
begin
 if u is null then raise exception 'Inicia sesión' using errcode='42501'; end if;
 if p_data is not null then perform pg_advisory_xact_lock(hashtextextended(u::text,1612)); end if;
 select * into a from private.pe_merchant_applications_qa where user_id=u;
 if found then return (select jsonb_build_object('status',x.status,'review_status',a.review_status,'name',x.name,'business_id',x.id) from public.pe_businesses x where x.id=a.business_id); end if;
 if p_data is null then return jsonb_build_object('status','not_registered'); end if;
 if jsonb_typeof(p_data)<>'object' then raise exception 'Completa el formulario'; end if;
 if public.pe_my_role() is distinct from 'customer' or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null) or exists(select 1 from private.pe_riders_qa where user_id=u) or exists(select 1 from private.pe_orders_qa where customer_id=u) then raise exception 'Usa una cuenta exclusiva del restaurante con correo confirmado';end if;
 legacy:=not (p_data ? 'registration_type') and (p_data ? 'ruc');
 n:=btrim(coalesce(p_data->>'name',''));contact:=btrim(coalesce(p_data->>'contact',''));
 typ:=case when legacy then case when p_data->>'ruc' like '10%' then 'natural' else 'company' end else coalesce(p_data->>'registration_type','') end;
 doc_type:=case when legacy then 'RUC' else coalesce(p_data->>'document_type','') end;
 doc_number:=btrim(coalesce(case when legacy then p_data->>'ruc' else p_data->>'document_number' end,''));
 legal:=case when typ='natural' then contact else btrim(coalesce(case when legacy then n else p_data->>'legal_name' end,'')) end;
 category:=case when legacy then 'Restaurante' else btrim(coalesce(p_data->>'category','')) end;
 if length(n) not between 2 and 120 or length(contact) not between 2 and 120 or length(legal) not between 2 and 160 then raise exception 'Completa el nombre comercial, titular o representante y razón social cuando corresponda';end if;
 if typ not in ('natural','company') or not ((doc_type='DNI' and typ='natural' and doc_number ~ '^[0-9]{8}$') or (doc_type='RUC' and doc_number ~ '^[0-9]{11}$')) then raise exception 'Selecciona DNI de 8 dígitos o RUC de 11 dígitos; las empresas requieren RUC';end if;
 if category not in ('Restaurante','Comida rápida','Alitas','Hamburguesas','Pizzas','Chifa','Pollería','Cevichería','Comida criolla','Parrillas','Comida internacional','Cafetería y postres','Panadería y pastelería','Comida saludable','Mercado','Minimarket','Bodega','Farmacia','Botica','Otro') then raise exception 'Selecciona el rubro del comercio';end if;
 if legacy then
   phone:=regexp_replace(coalesce(p_data->>'phone',''),'[[:space:]()-]','','g');
   if phone not like '+%' then phone:='+51'||phone;end if;
   phone_iso:=null;
 else
   phone_iso:=coalesce(p_data->>'phone_country','');
   select dial_code into dial from private.pe_registration_countries_qa where code=phone_iso;
   national:=regexp_replace(coalesce(p_data->>'phone',''),'[[:space:]()-]','','g');
   if dial is null or national !~ '^[0-9]{5,14}$' then raise exception 'Selecciona el código de país e ingresa tu número de WhatsApp sin prefijo';end if;
   phone:='+'||dial||national;
 end if;
 if phone !~ '^\+[1-9][0-9]{6,14}$' then raise exception 'Ingresa un número de WhatsApp internacional válido';end if;
 country:=case when legacy then 'PE' else coalesce(p_data->>'fiscal_country','') end;
 if not exists(select 1 from private.pe_registration_countries_qa where code=country) then raise exception 'Selecciona el país del domicilio fiscal';end if;
 fiscal_address:=btrim(coalesce(case when legacy then p_data->>'address' else p_data->>'fiscal_address' end,''));
 if length(fiscal_address) not between 5 and 250 then raise exception 'Ingresa la dirección fiscal o de registro';end if;
 if country='PE' then
   geo:=coalesce(p_data->>'fiscal_ubigeo','');
   if legacy then
     select * into loc from private.pe_geo_districts_qa x where x.department='Lima' and x.province='Lima'
       and translate(lower(x.district),'áéíóúüñ','aeiouun')=translate(lower(btrim(coalesce(p_data->>'district',''))),'áéíóúüñ','aeiouun');
   else
     select * into loc from private.pe_geo_districts_qa where code=geo;
   end if;
   if loc.code is null then raise exception 'Selecciona el departamento, provincia y distrito de tu domicilio fiscal';end if;
   geo:=loc.code;department:=loc.department;province:=loc.province;district:=loc.district;
 else
   geo:=null;department:=btrim(coalesce(p_data->>'foreign_region',''));province:=btrim(coalesce(p_data->>'foreign_city',''));district:=btrim(coalesce(p_data->>'foreign_district',''));
   if length(department) not between 1 and 100 or length(province) not between 1 and 100 or length(district)>100 then raise exception 'Completa la región y ciudad de tu domicilio en el exterior';end if;
 end if;
 -- The fiscal address is PRIVATE, never the public pickup address. Initial local is paused and has no pickup point.
 insert into public.pe_businesses(slug,name,business_type,category,status,is_open)
 values('local-'||replace(gen_random_uuid()::text,'-',''),n,case when category in ('Mercado','Minimarket','Bodega') then 'market' when category in ('Farmacia','Botica') then 'store' else 'restaurant' end,category,'pending',false) returning id into b;
 insert into private.pe_business_members(business_id,user_id,role) values(b,u,'owner');
 insert into private.pe_merchant_applications_qa(user_id,business_id,contact_name,ruc,phone,registration_type,document_type,document_number,legal_name,fiscal_country,fiscal_ubigeo,fiscal_department,fiscal_province,fiscal_district,fiscal_address,phone_country)
 values(u,b,contact,case when doc_type='RUC' then doc_number else '' end,phone,typ,doc_type,doc_number,legal,country,geo,department,province,district,fiscal_address,phone_iso);
 update private.pe_user_roles set role='merchant' where user_id=u;
 return jsonb_build_object('status','pending','review_status','pending','name',n,'business_id',b);
end $function$
;

-- Pharmacy enrollment may be reviewed but cannot be activated until the regulated-product scope and authorization workflow is approved.
create function private.pe_guard_pharmacy_activation_qa() returns trigger language plpgsql set search_path='' as $$
begin
 if new.status='active' and new.category in ('Farmacia','Botica') and (tg_op='INSERT' or old.status is distinct from new.status or old.category is distinct from new.category) then
  raise exception 'Farmacia/botica: falta habilitar la revisión de autorización y catálogo permitido';
 end if;
 return new;
end $$;
revoke all on function private.pe_guard_pharmacy_activation_qa() from public,anon,authenticated;
create trigger pe_guard_pharmacy_activation_qa before insert or update of status,category on public.pe_businesses for each row execute function private.pe_guard_pharmacy_activation_qa();

-- Merchant application status notices use the existing private inbox. No change to operational ringing.
create function private.pe_notify_merchant_application_qa() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.review_status is distinct from old.review_status then
  insert into private.pe_notifications_qa(user_id,message) values(new.user_id,case new.review_status when 'approved' then 'Tu solicitud de comercio fue aprobada.' when 'rejected' then 'Tu solicitud de comercio no fue aprobada. Contacta a administración.' when 'review' then 'Tu solicitud de comercio está en revisión.' else 'Tu solicitud de comercio cambió de estado.' end);
 end if;
 return new;
end $$;
revoke all on function private.pe_notify_merchant_application_qa() from public,anon,authenticated;
create trigger pe_notify_merchant_application_qa after update of review_status on private.pe_merchant_applications_qa for each row execute function private.pe_notify_merchant_application_qa();

-- Isolated, synthetic fixtures. No user, merchant, request or audit record persists.
begin;
do $$
declare
 u1 uuid:=gen_random_uuid(); u2 uuid:=gen_random_uuid(); u3 uuid:=gen_random_uuid();
 s1 uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); admin uuid; b1 uuid; b2 uuid; answer jsonb; d jsonb; cnt integer;
 base jsonb:='{"name":"QA restaurante sintético","contact":"Titular de prueba","registration_type":"natural","document_type":"DNI","document_number":"00000001","phone_country":"VE","phone":"4120000000","category":"Chifa","fiscal_country":"PE","fiscal_ubigeo":"080101","fiscal_address":"Dirección fiscal ficticia"}';
begin
 if (select count(*) from private.pe_geo_districts_qa)<>1893 then raise exception 'Catálogo incompleto';end if;
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (u1,u1::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"google","providers":["google"]}','{}'),
 (u2,u2::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (u3,u3::text||'@example.invalid','authenticated','authenticated',null,'{"provider":"email","providers":["email"]}','{}');
 insert into auth.sessions(id,user_id,created_at,updated_at) values(s1,u1,now(),now()),(s2,u2,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u1,'session_id',s1,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 if public.pe_merchant_application_qa()->>'status'<>'not_registered' then raise exception 'No se muestra formulario';end if;
 begin perform public.pe_merchant_application_qa(base||'{"registration_type":"company","legal_name":"Sociedad de prueba"}');raise exception 'DNI de empresa aceptado';exception when others then if sqlerrm not like '%empresas requieren RUC%' then raise;end if;end;
 begin perform public.pe_merchant_application_qa(base||'{"fiscal_ubigeo":"999999"}');raise exception 'UBIGEO inválido aceptado';exception when others then if sqlerrm not like '%departamento, provincia y distrito%' then raise;end if;end;
 answer:=public.pe_merchant_application_qa(base);b1:=(answer->>'business_id')::uuid;
 if answer->>'status'<>'pending' or public.pe_merchant_application_qa(base)->>'business_id'<>b1::text then raise exception 'No se generó solicitud idempotente';end if;
 if exists(select 1 from public.pe_my_businesses()) then raise exception 'Pendiente accede al portal operativo';end if;
 begin perform public.pe_admin_merchant_application_qa(b1);raise exception 'Privacidad fiscal vulnerada';exception when others then if sqlerrm not like '%admin%' and sqlerrm not like '%Acceso%' and sqlerrm not like '%Permiso%' then raise;end if;end;
 execute 'reset role';
 if not exists(select 1 from private.pe_merchant_applications_qa where business_id=b1 and document_type='DNI' and fiscal_department='Cusco' and fiscal_address='Dirección fiscal ficticia' and phone='+584120000000') then raise exception 'Datos fiscales o WhatsApp incorrectos';end if;
 if not exists(select 1 from public.pe_businesses where id=b1 and public_address='' and pickup_lat is null and not is_open and status='pending') then raise exception 'Domicilio privado usado para el recojo';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u2,'session_id',s2,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 answer:=public.pe_merchant_application_qa(base||'{"registration_type":"company","legal_name":"Sociedad de prueba","document_type":"RUC","document_number":"20000000001","fiscal_country":"PE","fiscal_ubigeo":"150123","phone_country":"PE","phone":"900000001"}');b2:=(answer->>'business_id')::uuid;
 if answer->>'status'<>'pending' then raise exception 'Registro con correo fallido';end if;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u3,'role','authenticated')::text,true);execute 'set local role authenticated';
 begin perform public.pe_merchant_application_qa(base);raise exception 'Correo sin confirmar aceptado';exception when others then if sqlerrm not like '%correo confirmado%' then raise;end if;end;
 execute 'reset role';
 perform set_config('request.jwt.claims','{}',true);execute 'set local role anon';
 select count(*) into cnt from public.pe_businesses where id in (b1,b2);
 if cnt<>0 then raise exception 'Restaurante pendiente visible al público';end if;execute 'reset role';
 select user_id into admin from private.pe_user_roles where role='superadmin' limit 1;if admin is null then raise exception 'Admin QA no disponible';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 answer:=public.pe_admin_insights_qa('applications',null,'open','merchant',0,100);
 if not exists(select 1 from jsonb_array_elements(answer->'rows') j where j->>'id'=b1::text and j->>'status'='pending') or not exists(select 1 from jsonb_array_elements(answer->'rows') j where j->>'id'=b2::text) then raise exception 'Solicitudes no aparecen en admin';end if;
 d:=public.pe_admin_merchant_application_qa(b1);if d->>'document_type'<>'DNI' or d->>'fiscal_department'<>'Cusco' then raise exception 'Ficha fiscal incorrecta';end if;
 perform public.pe_admin_merchant_review_qa(b1,'review','Revisión QA');
 perform public.pe_admin_merchant_review_qa(b1,'approve','Aprobación QA');
 perform public.pe_admin_merchant_review_qa(b2,'reject','Rechazo QA');
 execute 'reset role';
 if not exists(select 1 from private.pe_merchant_applications_qa where business_id=b1 and review_status='approved') or not exists(select 1 from private.pe_merchant_applications_qa where business_id=b2 and review_status='rejected') then raise exception 'Decisiones no sincronizadas';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u1,'session_id',s1,'role','authenticated')::text,true);execute 'set local role authenticated';
 if not exists(select 1 from public.pe_my_businesses() where business_id=b1) then raise exception 'Aprobado no accede al portal';end if;
 update public.pe_businesses set public_address='Otro local de recojo',department='Cusco',province='Cusco',district='Cusco' where id=b1;
 if not found then raise exception 'No se pudo configurar el recojo';end if;
 begin update public.pe_businesses set province='Lima' where id=b1;raise exception 'Ubicación incoherente aceptada';exception when foreign_key_violation then null;end;
 execute 'reset role';
 if not exists(select 1 from private.pe_merchant_applications_qa where business_id=b1 and fiscal_address='Dirección fiscal ficticia') then raise exception 'Recojo modificó domicilio fiscal';end if;
end $$;
select 'Registro Google y correo (sesiones sintéticas), documentos, UBIGEO, privacidad y aprobación comprobados; rollback' as result;
rollback;

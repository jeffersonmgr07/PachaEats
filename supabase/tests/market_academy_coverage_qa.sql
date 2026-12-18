-- Run after all three candidate migrations inside a transaction; use only synthetic accounts.
do $$
declare market_user uuid:=gen_random_uuid(); pharmacy_user uuid:=gen_random_uuid(); market_session uuid:=gen_random_uuid(); pharmacy_session uuid:=gen_random_uuid(); admin uuid; admin_session uuid; market_id uuid; pharmacy_id uuid; a jsonb; result jsonb; p jsonb;
 base jsonb:='{"name":"QA comercio sintético","contact":"Titular de prueba","registration_type":"natural","document_type":"DNI","document_number":"00000001","phone_country":"PE","phone":"900000001","fiscal_country":"PE","fiscal_ubigeo":"150123","fiscal_address":"Dirección fiscal ficticia"}';
begin
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (market_user,market_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (pharmacy_user,pharmacy_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 insert into auth.sessions(id,user_id,created_at,updated_at) values(market_session,market_user,now(),now()),(pharmacy_session,pharmacy_user,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 a:=public.pe_merchant_application_qa(base||'{"category":"Mercado"}');market_id:=(a->>'business_id')::uuid;
 if a->>'status'<>'pending' then raise exception 'Alta mercado incorrecta';end if;
 result:=public.pe_academy_qa('merchant');if jsonb_array_length(result)<>5 then raise exception 'Academia no disponible';end if;
 begin perform public.pe_academy_qa('rider');raise exception 'Acceso cruzado indebido';exception when insufficient_privilege then null;end;
 begin perform public.pe_academy_qa('merchant','save','merchant-start','aBcdEFgh_12',true);raise exception 'Edición administrativa indebida';exception when insufficient_privilege then null;end;
 begin perform public.pe_coverage_planning_qa();raise exception 'Cobertura administrativa expuesta';exception when insufficient_privilege then null;end;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',pharmacy_user,'session_id',pharmacy_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 a:=public.pe_merchant_application_qa(base||'{"category":"Farmacia"}');pharmacy_id:=(a->>'business_id')::uuid;
 execute 'reset role';
 if not exists(select 1 from public.pe_businesses where id=market_id and business_type='market' and status='pending') or not exists(select 1 from public.pe_businesses where id=pharmacy_id and business_type='store' and status='pending') then raise exception 'Clasificación incorrecta';end if;
 select user_id into admin from private.pe_user_roles where role='superadmin' limit 1;if admin is null then raise exception 'Admin QA no disponible';end if;
 admin_session:=gen_random_uuid();insert into auth.sessions(id,user_id,created_at,updated_at) values(admin_session,admin,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 perform public.pe_admin_merchant_review_qa(market_id,'approve','Aprobación sintética');
 begin perform public.pe_admin_merchant_review_qa(pharmacy_id,'approve','Aprobación sintética');raise exception 'Farmacia activada sin revisión';exception when others then if sqlerrm not like 'Farmacia/botica:%' then raise;end if;end;
 perform public.pe_academy_qa('merchant','save','merchant-start','aBcdEFgh_12',true);
 p:='{"type":"Polygon","coordinates":[[[-76,-12],[-76.01,-12],[-76.01,-12.01],[-76,-12]]]}';
 result:=public.pe_coverage_planning_qa('pachacamac-cercado',p,'Contorno sintético para prueba');
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'id'='pachacamac-cercado' and x->'boundary' is not null and x->>'orders_30d' is null) then raise exception 'Cobertura sintética no guardada o conteo privado expuesto';end if;
 begin perform public.pe_coverage_planning_qa('manchay',p,'Contorno sintético');raise exception 'Se permitió editar Manchay';exception when others then if sqlerrm not like 'Zona no editable%' then raise;end if;end;
 execute 'reset role';
 if not exists(select 1 from private.pe_notifications_qa where user_id=market_user and message='Tu solicitud de comercio fue aprobada.') then raise exception 'No se creó aviso';end if;
 if exists(select 1 from private.pe_notifications_qa where user_id=pharmacy_user and message='Tu solicitud de comercio fue aprobada.') then raise exception 'Aviso de aprobación incorrecto';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 result:=public.pe_academy_qa('merchant','complete','merchant-start');
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'id'='merchant-start' and (x->>'completed')::boolean) then raise exception 'Progreso no registrado';end if;
 execute 'reset role';
end $$;
select 'Mercados, bloqueo farmacia, avisos, academia por rol, polígonos y privacidad comprobados' as result;

-- Run after all five candidate migrations inside a transaction; use only synthetic accounts.
do $$
declare market_user uuid:=gen_random_uuid(); pharmacy_user uuid:=gen_random_uuid(); rider_user uuid:=gen_random_uuid(); market_session uuid:=gen_random_uuid(); pharmacy_session uuid:=gen_random_uuid(); admin uuid; admin_session uuid; market_id uuid; pharmacy_id uuid; a jsonb; result jsonb; p jsonb;
 base jsonb:='{"name":"QA comercio sintético","contact":"Titular de prueba","registration_type":"natural","document_type":"DNI","document_number":"00000001","phone_country":"PE","phone":"900000001","fiscal_country":"PE","fiscal_ubigeo":"150123","fiscal_address":"Dirección fiscal ficticia"}';
begin
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (market_user,market_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (pharmacy_user,pharmacy_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (rider_user,rider_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 insert into private.pe_riders_qa(user_id,display_name,vehicle) values(rider_user,'Repartidor sintético','bike');
 insert into auth.sessions(id,user_id,created_at,updated_at) values(market_session,market_user,now(),now()),(pharmacy_session,pharmacy_user,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 a:=public.pe_merchant_application_qa(base||'{"category":"Mercado"}');market_id:=(a->>'business_id')::uuid;
 if a->>'status'<>'pending' then raise exception 'Alta mercado incorrecta';end if;
 if not public.pe_application_push_device_qa('merchant','QA-application-'||repeat('x',60)) then raise exception 'Solicitante pendiente no pudo vincular avisos';end if;
 begin perform public.pe_application_push_device_qa('rider','QA-application-'||repeat('y',60));raise exception 'Registro cruzado indebido';exception when insufficient_privilege then null;end;
 result:=public.pe_academy_qa('merchant');if jsonb_array_length(result)<>5 then raise exception 'Academia no disponible';end if;
 begin perform public.pe_academy_qa('rider');raise exception 'Acceso cruzado indebido';exception when insufficient_privilege then null;end;
 begin perform public.pe_academy_qa('merchant','save','merchant-start','aBcdEFgh_12',true);raise exception 'Edición administrativa indebida';exception when insufficient_privilege then null;end;
 begin perform public.pe_coverage_planning_qa();raise exception 'Cobertura administrativa expuesta';exception when insufficient_privilege then null;end;
 begin perform public.pe_approve_with_followup_qa('merchant',market_id,'material_complementario','Aprobación indebida');raise exception 'Autorización administrativa expuesta';exception when insufficient_privilege then null;end;
 begin perform public.pe_review_followup_qa('merchant',market_id);raise exception 'Seguimiento administrativo expuesto';exception when insufficient_privilege then null;end;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',pharmacy_user,'session_id',pharmacy_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 a:=public.pe_merchant_application_qa(base||'{"category":"Farmacia"}');pharmacy_id:=(a->>'business_id')::uuid;
 execute 'reset role';
 if not exists(select 1 from public.pe_businesses where id=market_id and business_type='market' and status='pending') or not exists(select 1 from public.pe_businesses where id=pharmacy_id and business_type='store' and status='pending') then raise exception 'Clasificación incorrecta';end if;
 select user_id into admin from private.pe_user_roles where role='superadmin' limit 1;if admin is null then raise exception 'Admin QA no disponible';end if;
 admin_session:=gen_random_uuid();insert into auth.sessions(id,user_id,created_at,updated_at) values(admin_session,admin,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 begin perform public.pe_approve_with_followup_qa('merchant',market_id,'documento_critico','No debe poder omitirse');raise exception 'Seguimiento de documento crítico permitido';exception when others then if sqlerrm not like 'Indica una observación complementaria válida%' then raise;end if;end;
 perform public.pe_approve_with_followup_qa('merchant',market_id,'material_complementario','Enviar imagen complementaria de presentación');
 if public.pe_review_followup_qa('merchant',market_id)->>'topic'<>'material_complementario' then raise exception 'Seguimiento no registrado';end if;
 perform public.pe_review_followup_qa('merchant',market_id,true,'Material verificado');
 begin perform public.pe_review_followup_qa('merchant',market_id,true,'Repetición inválida');raise exception 'Resolución repetida sin control';exception when others then if sqlerrm not like 'La observación ya fue resuelta%' then raise;end if;end;
 begin perform public.pe_approve_with_followup_qa('rider',rider_user,'material_complementario','No debe omitir foto o checklist');raise exception 'Aprobación de repartidor sin requisitos';exception when others then if sqlerrm not like '%foto de perfil%' then raise;end if;end;
 begin perform public.pe_approve_with_followup_qa('merchant',pharmacy_id,'material_complementario','No puede eximir autorizaciones');raise exception 'Farmacia activada con seguimiento';exception when others then if sqlerrm not like 'Farmacia/botica:%' then raise;end if;end;
 begin perform public.pe_admin_merchant_review_qa(pharmacy_id,'approve','Aprobación sintética');raise exception 'Farmacia activada sin revisión';exception when others then if sqlerrm not like 'Farmacia/botica:%' then raise;end if;end;
 perform public.pe_academy_qa('merchant','save','merchant-start','aBcdEFgh_12',true);
 p:='{"type":"Polygon","coordinates":[[[-76,-12],[-76.01,-12],[-76.01,-12.01],[-76,-12]]]}';
 result:=public.pe_coverage_planning_qa('pachacamac-cercado',p,'Contorno sintético para prueba');
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'id'='pachacamac-cercado' and x->'boundary' is not null and x->>'orders_30d' is null) then raise exception 'Cobertura sintética no guardada o conteo privado expuesto';end if;
 begin perform public.pe_coverage_planning_qa('manchay',p,'Contorno sintético');raise exception 'Se permitió editar Manchay';exception when others then if sqlerrm not like 'Zona no editable%' then raise;end if;end;
 execute 'reset role';
 if private.pe_application_push_tick_qa() is not null then raise exception 'Despacho activado indebidamente';end if;
 perform private.pe_application_push_prepare_qa();
 select value into p from jsonb_array_elements(public.pe_application_push_claim_qa()) where value->>'token'='QA-application-'||repeat('x',60);
 if p is null or p->>'event'<>'merchant_approved' then raise exception 'Aviso aprobado no en cola';end if;
 if not public.pe_application_push_finish_qa((p->>'id')::uuid,(p->>'lease')::uuid,'sent') then raise exception 'Confirmación aviso fallida';end if;
 perform private.pe_application_push_prepare_qa();
 if exists(select 1 from jsonb_array_elements(public.pe_application_push_claim_qa()) where value->>'token'='QA-application-'||repeat('x',60)) then raise exception 'Aviso informativo repetido';end if;
 if not exists(select 1 from private.pe_notifications_qa where user_id=market_user and message='Tu solicitud de comercio fue aprobada.') then raise exception 'No se creó aviso';end if;
 if not exists(select 1 from private.pe_application_followups_qa where target_id=market_id and resolved_at is not null) then raise exception 'Seguimiento sin resolución';end if;
 if exists(select 1 from private.pe_application_followups_qa where target_id=rider_user) then raise exception 'Seguimiento de aprobación fallida persistido';end if;
 if exists(select 1 from private.pe_notifications_qa where user_id=pharmacy_user and message='Tu solicitud de comercio fue aprobada.') then raise exception 'Aviso de aprobación incorrecto';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 result:=public.pe_academy_qa('merchant','complete','merchant-start');
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'id'='merchant-start' and (x->>'completed')::boolean) then raise exception 'Progreso no registrado';end if;
 execute 'reset role';
end $$;
select 'Mercados, bloqueo farmacia, avisos, seguimiento no crítico, academia, cobertura y cola push comprobados' as result;

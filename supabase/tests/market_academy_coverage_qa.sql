-- Standalone QA regression. Never persist test users, role changes, or test evidence.
begin;
set local lock_timeout='3s';
set local statement_timeout='30s';
do $$begin
 if exists(select 1 from private.pe_application_push_devices_qa) or exists(select 1 from private.pe_application_push_control_qa where enabled) then
  raise exception 'Usa una base aislada sin dispositivos para esta prueba de cola';
 end if;
end $$;
do $$
declare market_user uuid:=gen_random_uuid(); pharmacy_user uuid:=gen_random_uuid(); rider_user uuid:=gen_random_uuid(); market_session uuid:=gen_random_uuid(); pharmacy_session uuid:=gen_random_uuid(); rider_session uuid:=gen_random_uuid(); admin uuid:=gen_random_uuid(); admin_session uuid; market_id uuid; pharmacy_id uuid; a jsonb; result jsonb; p jsonb;
 base jsonb:='{"name":"QA comercio sintético","contact":"Titular de prueba","registration_type":"natural","document_type":"DNI","document_number":"00000001","phone_country":"PE","phone":"900000001","fiscal_country":"PE","fiscal_ubigeo":"150123","fiscal_address":"Dirección fiscal ficticia"}';
begin
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (admin,admin::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (market_user,market_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (pharmacy_user,pharmacy_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}'),
 (rider_user,rider_user::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 insert into private.pe_riders_qa(user_id,display_name,vehicle) values(rider_user,'Repartidor sintético','bike');
 insert into auth.sessions(id,user_id,created_at,updated_at) values(rider_session,rider_user,now(),now()),(market_session,market_user,now(),now()),(pharmacy_session,pharmacy_user,now(),now());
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
 update private.pe_user_roles set role='superadmin' where user_id=admin; if not found then raise exception 'Falta usuario sintético';end if;
 admin_session:=gen_random_uuid();insert into auth.sessions(id,user_id,created_at,updated_at) values(admin_session,admin,now(),now());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 begin perform public.pe_evidence_qa('rider',rider_user,'request','SOAT',null,'Prueba de bicicleta');raise exception 'SOAT para bicicleta';exception when others then if sqlerrm not like 'Documento no aplicable%' then raise;end if;end;
 perform public.pe_evidence_qa('rider',rider_user,'request','Identidad',null,'Imagen sintética');
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',rider_user,'session_id',rider_session,'role','authenticated')::text,true);execute 'set local role authenticated';
 result:=public.pe_evidence_qa('rider');
 if result->'items'->0->>'subject' is distinct from 'Identidad' then raise exception 'Falta solicitud de repartidor';end if;
 begin perform public.pe_evidence_qa('rider',null,'upload','Identidad',1,null,'archivo inválido');raise exception 'Archivo inválido permitido';exception when others then if sqlerrm not like 'Imagen JPEG inválida%' then raise;end if;end;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal1')::text,true);execute 'set local role authenticated';
 begin perform public.pe_evidence_qa('rider',rider_user);raise exception 'Revisión sin segundo factor';exception when insufficient_privilege then null;end;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 perform public.pe_evidence_qa('merchant',market_id,'request','Identidad',null,'Enviar anverso de prueba');
 begin perform public.pe_approve_with_followup_qa('merchant',market_id,'material_complementario','Prueba documental');raise exception 'Se omitió un documento';exception when others then if sqlerrm not like 'Hay documentos pendientes%' then raise;end if;end;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',pharmacy_user,'session_id',pharmacy_session,'role','authenticated','aal','aal1')::text,true);execute 'set local role authenticated';
 begin perform public.pe_evidence_qa('merchant',market_id);raise exception 'Lectura de otro comercio';exception when insufficient_privilege then null;end;
 if jsonb_array_length(public.pe_evidence_qa('merchant')->'items')<>0 then raise exception 'Fuga de documentos';end if;
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated','aal','aal1')::text,true);execute 'set local role authenticated';
 begin perform public.pe_evidence_qa('merchant',null,'accept','Identidad',1);raise exception 'Autoaprobación';exception when insufficient_privilege then null;end;
 perform public.pe_evidence_qa('merchant',null,'upload','Identidad',1,null,'/9j/'||repeat('A',100)||'/9k=');
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 result:=public.pe_evidence_qa('merchant',market_id,'view','Identidad',2);
 if result->>'image' is distinct from '/9j/'||repeat('A',100)||'/9k=' then raise exception 'Imagen incorrecta';end if;
 perform public.pe_evidence_qa('merchant',market_id,'observe','Identidad',2,'Debe verse completo');
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',market_user,'session_id',market_session,'role','authenticated','aal','aal1')::text,true);execute 'set local role authenticated';
 perform public.pe_evidence_qa('merchant',null,'upload','Identidad',3,null,'/9j/'||repeat('B',100)||'/9k=');
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);execute 'set local role authenticated';
 begin perform public.pe_evidence_qa('merchant',market_id,'accept','Identidad',2);raise exception 'Revisión antigua aceptada';exception when others then if sqlerrm not like 'El documento cambió%' then raise;end if;end;
 perform public.pe_evidence_qa('merchant',market_id,'accept','Identidad',4);
 execute 'reset role';
 if exists(select 1 from private.pe_evidence_qa where target=market_id and photo is not null) then raise exception 'Se conservó una foto revisada';end if;
 execute 'set local role authenticated';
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
select 'Documentos de comercio y repartidor, control MFA, mercados, bloqueo farmacia, avisos, seguimiento no crítico, academia, cobertura y cola push comprobados' as result;

rollback;

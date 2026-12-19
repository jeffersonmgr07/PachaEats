begin;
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
 execute 'reset role';
 update private.pe_user_roles set role='superadmin' where user_id=admin;
 admin_session=gen_random_uuid();
 insert into auth.sessions(id,user_id,created_at,updated_at) values(admin_session,admin,now(),now());
 insert into private.pe_profile_photos_qa(user_id,object_path) values(rider_user,rider_user::text||'/test.jpg');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',rider_user,'session_id',rider_session,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 begin
  perform public.pe_apply_pilot('Moto QA','motorcycle','ABC123','900000001','qa@example.invalid','{}');
  raise exception 'Registro incompleto';
 exception when others then if sqlerrm not like 'Adjunta %' then raise; end if;end;
 p=to_jsonb('/9j/'||repeat('A',100)||'/9k=');
 perform public.pe_apply_pilot('Moto QA','motorcycle','ABC123','900000001','qa@example.invalid',jsonb_build_object('Identidad',p,'SOAT',p,'Licencia de conducir',p));
 execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',admin,'session_id',admin_session,'role','authenticated','aal','aal2')::text,true);
 execute 'set local role authenticated';
 if public.pe_review_pilot('rider',rider_user)->>'email' is distinct from rider_user::text||'@example.invalid' then raise exception 'correo duplicado';end if;
 perform public.pe_rider_review_check_qa(rider_user,'{"safety":true,"plate":true}');
 begin perform public.pe_rider_review_qa(rider_user,true);raise exception 'Aprobado sin verificar fotos';
 exception when others then if sqlerrm not like 'Pendiente:%' and sqlerrm not like 'Hay documentos%' then raise;end if;end;
 perform public.pe_evidence_qa('rider',rider_user,'accept','Identidad',2);
 perform public.pe_evidence_qa('rider',rider_user,'accept','SOAT',2);
 perform public.pe_evidence_qa('rider',rider_user,'accept','Licencia de conducir',2);
 perform public.pe_evidence_qa('rider',rider_user,'request','Tarjeta de propiedad',null,'Adjunta una imagen');
 perform public.pe_rider_review_qa(rider_user,true);
 perform public.pe_evidence_qa('rider',rider_user,'request','Antecedentes',null,'Adjunta el archivo');
 begin perform public.pe_admin_merchant_review_qa(market_id,'approve','Revisión parcial');raise exception 'Aprobación incompleta';
 exception when others then if sqlerrm not like 'Completa la revisión%' then raise;end if;end;
 perform public.pe_review_pilot('merchant',market_id,'{"municipal":true,"identity":true,"health":true,"location":true}');
 perform public.pe_admin_merchant_review_qa(market_id,'approve','Revisión completa');
 execute 'reset role';
 if not exists(select from private.pe_riders_qa where user_id=rider_user and status='approved') or not exists(select from public.pe_businesses where id=market_id and status='active') then raise exception 'No aprobado';end if;
end $$;
select 'passed' as review;
rollback;

begin;
do $$
declare u uuid:=gen_random_uuid(); data jsonb; bad text;
begin
 insert into auth.users(id,email,aud,role,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 (u,u::text||'@example.invalid','authenticated','authenticated',now(),'{"provider":"email","providers":["email"]}','{}');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 data='{"first_names":"Cliente","last_names":"Piloto","whatsapp_country":"PE","phone":"+51900000001","promotions":true}';
 foreach bad in array array[null,'','+5190000000','+51100000000','+519000000000','+1234567891'] loop
  begin
   perform public.pe_customer_details_qa(data||jsonb_build_object('whatsapp',bad));
   raise exception 'Accepted invalid WhatsApp';
  exception when invalid_parameter_value then null;end;
 end loop;
 perform public.pe_customer_details_qa(data||'{"whatsapp":"+51987654321"}');
 begin perform public.pe_customer_details_qa(data);raise exception 'Removed WhatsApp';exception when invalid_parameter_value then null;end;
 if not(public.pe_customer_details_qa() @> '{"phone":"+51900000001","whatsapp":"+51987654321","promotions":true}') then raise exception 'Profile mismatch';end if;
 execute 'reset role';
end $$;
select 'passed' as whatsapp;
rollback;

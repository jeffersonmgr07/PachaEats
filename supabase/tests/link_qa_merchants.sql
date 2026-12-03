-- Ejecutar SOLO después de que el operador cree y confirme ambas cuentas en Auth.
begin;
do $$
declare j uuid; w uuid; bj uuid; bw uuid;
begin
 select id into j from auth.users where lower(email)='jijunas.qa@example.com' and email_confirmed_at is not null;
 select id into w from auth.users where lower(email)='pachawok.qa@example.com' and email_confirmed_at is not null;
 select id into bj from public.pe_businesses where slug='jijunas' and name='Jijunas (prueba)';
 select id into bw from public.pe_businesses where slug='pacha-wok' and name='Pacha Wok (prueba)';
 if j is null or w is null or bj is null or bw is null or j=w then raise exception 'Faltan cuentas confirmadas o comercios QA'; end if;
 if exists(select 1 from private.pe_user_roles where user_id in (j,w) and role not in ('customer','merchant')) then raise exception 'Rol previo incompatible'; end if;
 if exists(select 1 from private.pe_business_members where (user_id=j and business_id<>bj) or (user_id=w and business_id<>bw)) then raise exception 'Membresia previa incompatible'; end if;
 update private.pe_user_roles set role='merchant' where user_id in (j,w);
 insert into private.pe_business_members(business_id,user_id,role) values(bj,j,'owner'),(bw,w,'owner') on conflict(business_id,user_id) do nothing;
end $$;
commit;
select b.name,r.role,m.role as membership from private.pe_business_members m join public.pe_businesses b on b.id=m.business_id join private.pe_user_roles r on r.user_id=m.user_id join auth.users u on u.id=m.user_id where lower(u.email) in ('jijunas.qa@example.com','pachawok.qa@example.com') order by b.name;

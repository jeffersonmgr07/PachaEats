-- Prueba de aislamiento de los propietarios QA existentes. No persiste cambios.
begin;
select set_config('pe.qa.jijunas',(select id::text from auth.users where email='jijunas.qa@example.com'),true);
select set_config('pe.qa.wok',(select id::text from auth.users where email='pachawok.qa@example.com'),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('pe.qa.jijunas'),true);
do $$ declare n int; begin
if (select count(*) from public.pe_my_businesses())<>1 then raise exception 'Jijunas membership failed'; end if;
if not exists(select 1 from public.pe_my_businesses() m join public.pe_businesses b on b.id=m.business_id where b.slug='jijunas') then raise exception 'Jijunas incorrect store'; end if;
update public.pe_products set available=available where business_id in(select id from public.pe_businesses where slug='jijunas');get diagnostics n=row_count;if n<1 then raise exception 'own write failed';end if;
update public.pe_products set available=available where business_id in(select id from public.pe_businesses where slug='pacha-wok');get diagnostics n=row_count;if n<>0 then raise exception 'cross write allowed';end if;
end $$;
select set_config('request.jwt.claim.sub',current_setting('pe.qa.wok'),true);
do $$ declare n int; begin
if (select count(*) from public.pe_my_businesses())<>1 then raise exception 'Wok membership failed';end if;
if not exists(select 1 from public.pe_my_businesses() m join public.pe_businesses b on b.id=m.business_id where b.slug='pacha-wok') then raise exception 'Wok incorrect store'; end if;
update public.pe_products set available=available where business_id in(select id from public.pe_businesses where slug='pacha-wok');get diagnostics n=row_count;if n<1 then raise exception 'own write failed';end if;
update public.pe_products set available=available where business_id in(select id from public.pe_businesses where slug='jijunas');get diagnostics n=row_count;if n<>0 then raise exception 'cross write allowed';end if;
end $$;
select 'two permanent accounts: own write allowed, cross write blocked; rollback' as result;
rollback;

-- OPCIONAL: solo en proyecto de pruebas. Crea un comercio explícitamente de prueba.
-- No representa un restaurante afiliado. Ejecutar una vez; se puede repetir sin duplicados.
begin;
insert into public.pe_businesses(slug,name,category,status,is_open)
values('prueba-pacha','Pacha Eats — LOCAL DE PRUEBA','Prueba','active',true)
on conflict(slug) do nothing;
insert into public.pe_categories(slug,name,active)
values('prueba-pacha','Categoría de prueba',true) on conflict(slug) do nothing;
insert into public.pe_products(id,business_id,category_id,name,description,price_cents,available)
select '00000000-0000-4000-8000-000000000001'::uuid,b.id,c.id,'Producto de prueba','No disponible para compras reales',1990,true
from public.pe_businesses b cross join public.pe_categories c where b.slug='prueba-pacha' and c.slug='prueba-pacha'
on conflict(id) do nothing;
commit;
-- Para quitarlo del catálogo sin borrar: update public.pe_businesses set status='suspended' where slug='prueba-pacha';

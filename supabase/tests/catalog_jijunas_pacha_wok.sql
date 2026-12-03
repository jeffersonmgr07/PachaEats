-- Catálogo de QA. Ejecutar SOLO en el proyecto de pruebas, nunca en producción.
-- Los precios provienen de Jijunas.html y PachaWok.html (cartas históricas),
-- no se consideran tarifas actuales confirmadas. Sin cobros ni pedidos reales.
-- Transacción; no sobrescribe registros existentes. Repetible sin duplicados.
begin;
insert into public.pe_businesses(id,slug,name,business_type,category,description,district,logo_url,cover_url,status,is_open)
values
('eaf03000-0000-4000-8000-000000000001','jijunas','Jijunas (prueba)','restaurant','Alitas y hamburguesas','Catálogo QA, precios históricos sin confirmar.','Pachacámac','assets/img/logos/restaurantes/Jijunas.png','assets/img/banners/Banner3.png','active',true),
('eaf03000-0000-4000-8000-000000000002','pacha-wok','Pacha Wok (prueba)','restaurant','Comida chifa','Catálogo QA, precios históricos sin confirmar.','Pachacámac','assets/img/logos/restaurantes/Pacha Wok.png','assets/img/banners/Banner2.png','active',true)
on conflict do nothing;

-- Si el slug ya pertenece a un comercio real, abortar sin tocarlo.
do $$
begin
  if not exists (select 1 from public.pe_businesses where id='eaf03000-0000-4000-8000-000000000001' and slug='jijunas' and name='Jijunas (prueba)')
    or not exists (select 1 from public.pe_businesses where id='eaf03000-0000-4000-8000-000000000002' and slug='pacha-wok' and name='Pacha Wok (prueba)')
  then raise exception 'Colisión de comercio: revisar datos antes de importar'; end if;
end $$;

insert into public.pe_categories(slug,name,image_url,sort_order,active)
values
('alitas','Alitas','assets/img/categorias/Alitas.png',10,true),
('hamburguesas','Hamburguesas','assets/img/categorias/Hamburguesas.png',20,true),
('chifa','Chifa','assets/img/productos/pacha-wok/Chijaukay.jpg',30,true),
('combos','Combos','assets/img/categorias/Duos.png',40,true),
('sopas','Sopas',null,50,true)
on conflict(slug) do nothing;

with fixture(id,business_slug,category_slug,name,price_cents,image_url) as (
 values
('eaf03000-0000-4000-8001-000000000001','jijunas','alitas','Alitas Broaster',2390,'assets/img/productos/jijunas/Alitas Broaster.jpg'),
('eaf03000-0000-4000-8001-000000000002','jijunas','alitas','Alitas BBQ',2490,'assets/img/productos/jijunas/Alitas BBQ.jpg'),
('eaf03000-0000-4000-8001-000000000003','jijunas','alitas','Alitas Hot BBQ',2490,'assets/img/productos/jijunas/Alitas Hot BBQ.jpg'),
('eaf03000-0000-4000-8001-000000000004','jijunas','alitas','Alitas Buffalo',2490,'assets/img/productos/jijunas/Alitas Buffalo.jpg'),
('eaf03000-0000-4000-8001-000000000005','jijunas','alitas','Alitas Acevichadas',2590,'assets/img/productos/jijunas/Alitas Acevichadas.jpg'),
('eaf03000-0000-4000-8001-000000000006','jijunas','alitas','Alitas Orientales',2490,'assets/img/productos/jijunas/Alitas Orientales.jpg'),
('eaf03000-0000-4000-8001-000000000007','jijunas','hamburguesas','Hamburguesa clásica',1190,null),
('eaf03000-0000-4000-8001-000000000008','jijunas','hamburguesas','Cheese Burger',1290,null),
('eaf03000-0000-4000-8001-000000000009','jijunas','hamburguesas','Bacon Burger',1390,null),
('eaf03000-0000-4000-8001-000000000010','jijunas','hamburguesas','Royal',1490,null),
('eaf03000-0000-4000-8001-000000000011','pacha-wok','chifa','Arroz Chaufa',1800,null),
('eaf03000-0000-4000-8001-000000000012','pacha-wok','chifa','Aeropuerto',2000,null),
('eaf03000-0000-4000-8001-000000000013','pacha-wok','chifa','Tallarín saltado',1800,null),
('eaf03000-0000-4000-8001-000000000014','pacha-wok','chifa','Chijaukay',2000,'assets/img/productos/pacha-wok/Chijaukay.jpg'),
('eaf03000-0000-4000-8001-000000000015','pacha-wok','chifa','Tipakay',2000,null),
('eaf03000-0000-4000-8001-000000000016','pacha-wok','combos','Combo personal Clásico',1490,null),
('eaf03000-0000-4000-8001-000000000017','pacha-wok','combos','Combo para 2',4490,null),
('eaf03000-0000-4000-8001-000000000018','pacha-wok','sopas','Sopa Wantán',1500,null)
)
insert into public.pe_products(id,business_id,category_id,name,description,price_cents,image_url,available)
select f.id::uuid,b.id,c.id,f.name,'Producto de prueba. Precio histórico no confirmado.',f.price_cents,f.image_url,true
from fixture f join public.pe_businesses b on b.slug=f.business_slug
join public.pe_categories c on c.slug=f.category_slug
where b.id in ('eaf03000-0000-4000-8000-000000000001'::uuid,'eaf03000-0000-4000-8000-000000000002'::uuid)
on conflict(id) do nothing;

-- Verificar que todos los identificadores de fixture correspondan a su comercio.
do $$
begin
 if (select count(*) from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000001' and id in ('eaf03000-0000-4000-8001-000000000001','eaf03000-0000-4000-8001-000000000002','eaf03000-0000-4000-8001-000000000003','eaf03000-0000-4000-8001-000000000004','eaf03000-0000-4000-8001-000000000005','eaf03000-0000-4000-8001-000000000006','eaf03000-0000-4000-8001-000000000007','eaf03000-0000-4000-8001-000000000008','eaf03000-0000-4000-8001-000000000009','eaf03000-0000-4000-8001-000000000010')) <> 10
 or (select count(*) from public.pe_products where business_id='eaf03000-0000-4000-8000-000000000002' and id in ('eaf03000-0000-4000-8001-000000000011','eaf03000-0000-4000-8001-000000000012','eaf03000-0000-4000-8001-000000000013','eaf03000-0000-4000-8001-000000000014','eaf03000-0000-4000-8001-000000000015','eaf03000-0000-4000-8001-000000000016','eaf03000-0000-4000-8001-000000000017','eaf03000-0000-4000-8001-000000000018')) <> 8
 then raise exception 'Fixture incompleto o colisión de producto'; end if;
end $$;
commit;
select b.name,count(p.id) as productos_de_prueba
from public.pe_businesses b join public.pe_products p on p.business_id=b.id
where b.id in ('eaf03000-0000-4000-8000-000000000001'::uuid,'eaf03000-0000-4000-8000-000000000002'::uuid)
and p.id in ('eaf03000-0000-4000-8001-000000000001','eaf03000-0000-4000-8001-000000000002','eaf03000-0000-4000-8001-000000000003','eaf03000-0000-4000-8001-000000000004','eaf03000-0000-4000-8001-000000000005','eaf03000-0000-4000-8001-000000000006','eaf03000-0000-4000-8001-000000000007','eaf03000-0000-4000-8001-000000000008','eaf03000-0000-4000-8001-000000000009','eaf03000-0000-4000-8001-000000000010','eaf03000-0000-4000-8001-000000000011','eaf03000-0000-4000-8001-000000000012','eaf03000-0000-4000-8001-000000000013','eaf03000-0000-4000-8001-000000000014','eaf03000-0000-4000-8001-000000000015','eaf03000-0000-4000-8001-000000000016','eaf03000-0000-4000-8001-000000000017','eaf03000-0000-4000-8001-000000000018')
group by b.name order by b.name;
-- Para retirar de catálogo sin borrar, en QA:
-- update public.pe_businesses set status='suspended',is_open=false
-- where id in ('eaf03000-0000-4000-8000-000000000001','eaf03000-0000-4000-8000-000000000002');

-- Solo QA: precios históricos, no activar compras.
insert into public.pe_product_extras(product_id,label,price_cents)
select p.id,x.label,x.price_cents from public.pe_products p join public.pe_businesses b on b.id=p.business_id
cross join lateral (values ('Papas fritas regular',490),('Inca Kola 600 ml',400),('Limonada 900 ml',490)) x(label,price_cents)
where b.slug='jijunas' and b.name='Jijunas (prueba)' and p.name in ('Alitas BBQ','Alitas Buffalo','Alitas Acevichadas','Hamburguesa clásica','Cheese Burger')
on conflict(product_id,label) do nothing;
insert into public.pe_product_extras(product_id,label,price_cents)
select p.id,x.label,x.price_cents from public.pe_products p join public.pe_businesses b on b.id=p.business_id
cross join lateral (values ('Inca Kola 600 ml',400),('Limonada 900 ml',490)) x(label,price_cents)
where b.slug='pacha-wok' and b.name='Pacha Wok (prueba)' and p.name in ('Arroz Chaufa','Chijaukay','Aeropuerto')
on conflict(product_id,label) do nothing;

"""Genera una prueba SQL aislada de las tablas y sesiones reales."""
from pathlib import Path
sql=next(Path('supabase/migrations').glob('*_pe_catalog_by_store.sql')).read_text()
body=sql[sql.index('create function'):sql.index('revoke all on function')]
body=body.replace('private.pe_managed_business_ids()', 'pg_temp.allowed_businesses()').replace('auth.uid()',"'11111111-1111-1111-1111-111111111111'::uuid").replace('public.pe_', 'pg_temp.pe_').replace('private.pe_', 'pg_temp.pe_').replace('security definer','security invoker')
print("""
begin;
create temporary table pe_categories(id uuid primary key default gen_random_uuid(),business_id uuid,name text,slug text unique,active boolean,sort_order int);
create temporary table pe_products(id uuid default gen_random_uuid(),business_id uuid,category_id uuid references pe_categories on delete set null);
create temporary table pe_category_initialization(business_id uuid primary key);
create function pg_temp.allowed_businesses() returns setof uuid language sql as $$select 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid$$;
""",body,"""
do $test$
declare
 a uuid:='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
 b uuid:=gen_random_uuid();
 x uuid; y uuid; z uuid;
begin
 if pg_temp.pe_catalog_manage(a,'initialize',p_names=>array['Pan','pan','Fruta'])<>2 then raise exception 'duplicación';end if;
 select id into strict x from pg_temp.pe_categories where name='Pan';
 select id into strict y from pg_temp.pe_categories where name='Fruta';
 insert into pg_temp.pe_categories(business_id,name,active) values(b,'Otro',true) returning id into z;
 insert into pg_temp.pe_products(business_id,category_id) values(a,x),(b,z);
 begin
  perform pg_temp.pe_catalog_manage(b,'delete',z);
  raise exception 'sin aislamiento';
 exception when insufficient_privilege then null;end;
 begin
  perform pg_temp.pe_catalog_manage(a,'delete',x,z);
  raise exception 'destino incorrecto';
 exception when raise_exception then if sqlerrm<>'Destino inválido' then raise;end if;end;
 begin
  perform pg_temp.pe_catalog_manage(a,'delete',x);
  raise exception 'sin reasignación';
 exception when raise_exception then if sqlerrm<>'Reasigna los productos antes de eliminar' then raise;end if;end;
 perform pg_temp.pe_catalog_manage(a,'up',y);
 if not exists(select 1 from pg_temp.pe_categories where id=y and sort_order=1) then raise exception 'orden';end if;
 if pg_temp.pe_catalog_manage(a,'delete',x,y)<>1 then raise exception 'traslado';end if;
 if pg_temp.pe_catalog_manage(a,'initialize',p_names=>array['Pan','Fruta'])<>0 then raise exception 'resurrección';end if;
 if (select count(*) from pg_temp.pe_products where (category_id=y and business_id=a) or (category_id=z and business_id=b))<>2 then raise exception 'pérdida';end if;
end $test$;
select 'OK' as controles, count(*) as productos_preservados from pg_temp.pe_products;
rollback;
""")

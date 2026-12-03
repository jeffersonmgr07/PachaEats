-- Ejecutar después de la migración en desarrollo, desde SQL Editor.
-- Comprobación de estructura y privilegios; no sustituye pruebas RLS con sesiones reales.
do $$
declare t text;
begin
  foreach t in array array['pe_profiles','pe_addresses','pe_businesses','pe_categories','pe_products'] loop
    if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=t and c.relrowsecurity) then
      raise exception 'Falta tabla o RLS: %',t;
    end if;
  end loop;
  if has_table_privilege('anon','public.pe_addresses','SELECT') then raise exception 'Direcciones expuestas'; end if;
  if has_table_privilege('anon','public.pe_profiles','SELECT') then raise exception 'Perfiles expuestos'; end if;
  if has_table_privilege('authenticated','private.pe_user_roles','UPDATE') then raise exception 'Elevación de roles'; end if;
  if has_column_privilege('authenticated','public.pe_addresses','user_id','INSERT') then raise exception 'Inserción con propietario arbitrario'; end if;
  if has_column_privilege('authenticated','public.pe_profiles','id','UPDATE') then raise exception 'Cambio de identidad'; end if;
  if has_table_privilege('authenticated','public.pe_products','INSERT') then raise exception 'Escritura de catálogo no autorizada'; end if;
  if not has_table_privilege('anon','public.pe_products','SELECT') then raise exception 'Catálogo sin lectura pública'; end if;
  if has_function_privilege('anon','public.pe_my_role()','EXECUTE') then raise exception 'RPC de rol expuesta a anon'; end if;
end $$;
select 'foundation smoke: OK' as result;

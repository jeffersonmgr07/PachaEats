CREATE OR REPLACE FUNCTION private.pe_price_line_qa(p_business uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare p public.pe_products%rowtype; g jsonb; o jsonb; x text; ids text[]; opts jsonb:='[]'; n int; qty int; extra bigint:=0; e public.pe_shared_extras%rowtype; found_ids text[]:='{}';
begin
 if jsonb_typeof(p_line) is distinct from 'object' or coalesce(p_line->>'qty','') !~ '^[1-9][0-9]?$' or jsonb_typeof(p_line->'extraIds') is distinct from 'array' then raise exception 'Cantidad u opciones inválidas';end if;
 qty=(p_line->>'qty')::int;
 if jsonb_array_length(p_line->'extraIds')>100 then raise exception 'Demasiadas opciones';end if;
 select coalesce(array_agg(value),'{}') into ids from jsonb_array_elements_text(p_line->'extraIds');
 if (select count(distinct v) from unnest(ids) v)<>cardinality(ids) then raise exception 'Opciones duplicadas';end if;
 select * into p from public.pe_products where id=(p_line->>'id')::uuid and business_id=p_business and available and (category_id is null or exists(select 1 from public.pe_categories c where c.id=category_id and c.active));
 if not found then raise exception 'Plato no disponible';end if;
 for g in select value from jsonb_array_elements(p.option_groups) loop
 n=0;
 for o in select value from jsonb_array_elements(g->'options') loop
 if (o->>'id')=any(ids) then n=n+1;extra=extra+(o->>'price_cents')::int;found_ids=array_append(found_ids,o->>'id');opts=opts||jsonb_build_array(jsonb_build_object('label',(g->>'label')||': '||(o->>'label'),'price_cents',(o->>'price_cents')::int));end if;
 end loop;
 if n<(g->>'min')::int or n>(g->>'max')::int then raise exception 'Completa las opciones obligatorias';end if;
 end loop;
 foreach x in array ids loop
 if x=any(found_ids) then continue;end if;
 if x !~ '^[0-9a-fA-F-]{36}$' then raise exception 'Opción no disponible';end if;
 select * into e from public.pe_shared_extras where id=x::uuid and business_id=p_business and available and (scope='all' or (scope='selected' and p.id=any(product_ids)));
 if not found then raise exception 'Complemento no disponible';end if;
 extra=extra+e.price_cents;opts=opts||jsonb_build_array(jsonb_build_object('label',e.label,'price_cents',e.price_cents));
 end loop;
 return jsonb_build_object('id',p.id,'name',p.name,'qty',qty,'unit_cents',p.price_cents+extra,'line_cents',(p.price_cents+extra)*qty,'options',opts);
end $function$

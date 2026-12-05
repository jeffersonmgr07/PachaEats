-- Flexible product modifier groups; monetary values in cents, ids stable across edits.
create function private.pe_valid_option_groups(v jsonb) returns boolean language plpgsql immutable security invoker set search_path='' as $$
declare g jsonb;o jsonb;ids text[]='{}'; gids text[]='{}'; mn integer; mx integer; n integer; oid text; gid text; pr integer;
begin
 if jsonb_typeof(v) is distinct from 'array' then return false;end if;
 if jsonb_array_length(v)>12 then return false;end if;
 for g in select value from jsonb_array_elements(v) loop
  gid=g->>'id';
  if gid is null or gid !~ '^[a-zA-Z0-9_-]{1,80}$' or gid=any(gids) or coalesce(char_length(btrim(g->>'label')),0) not between 1 and 100 or jsonb_typeof(g->'options') is distinct from 'array' then return false;end if;
  gids=array_append(gids,gid);n=jsonb_array_length(g->'options');
  if n not between 1 and 30 or coalesce(g->>'min','') !~ '^[0-9]{1,2}$' or coalesce(g->>'max','') !~ '^[0-9]{1,2}$' then return false;end if;
  mn=(g->>'min')::integer;mx=(g->>'max')::integer;
  if mn>mx or mx<1 or mx>n then return false;end if;
  for o in select value from jsonb_array_elements(g->'options') loop
   oid=o->>'id';
   if oid is null or oid !~ '^v:[a-zA-Z0-9_-]{1,80}$' or oid=any(ids) or coalesce(char_length(btrim(o->>'label')),0) not between 1 and 100 or coalesce(o->>'price_cents','') !~ '^[0-9]{1,6}$' then return false;end if;
   pr=(o->>'price_cents')::integer;if pr>100000 then return false;end if;ids=array_append(ids,oid);
  end loop;
 end loop;
 return true;
end $$;
revoke all on function private.pe_valid_option_groups(jsonb) from public,anon,authenticated;
grant execute on function private.pe_valid_option_groups(jsonb) to authenticated;
alter table public.pe_products add column option_groups jsonb not null default '[]'::jsonb check(private.pe_valid_option_groups(option_groups));
grant update(option_groups) on public.pe_products to authenticated;
CREATE OR REPLACE FUNCTION public.pe_save_product_with_extras(p_business uuid, p_id uuid, p_product jsonb, p_attach uuid[], p_new jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare pid uuid; eid uuid; item jsonb; title text; n integer;
begin
 if p_business not in(select private.pe_managed_business_ids()) then raise exception 'Restaurante no autorizado' using errcode='42501';end if;
 if coalesce(cardinality(p_attach),0)>200 or jsonb_typeof(p_new) is distinct from 'array' or jsonb_array_length(p_new)>20 then raise exception 'Demasiados complementos';end if;
 if p_id is null then
 insert into public.pe_products(business_id,name,description,price_cents,category_id,image_url,available)
 values(p_business,btrim(p_product->>'name'),coalesce(p_product->>'description',''),(p_product->>'price_cents')::int,(p_product->>'category_id')::uuid,p_product->>'image_url',(p_product->>'available')::boolean) returning id into pid;
 else
 update public.pe_products set name=btrim(p_product->>'name'),description=coalesce(p_product->>'description',''),price_cents=(p_product->>'price_cents')::int,category_id=(p_product->>'category_id')::uuid,image_url=p_product->>'image_url',available=(p_product->>'available')::boolean where id=p_id and business_id=p_business returning id into pid;
 if pid is null then raise exception 'Producto no autorizado' using errcode='42501';end if;
 end if;
 foreach eid in array coalesce(p_attach,'{}'::uuid[]) loop
 update public.pe_shared_extras set product_ids=case when pid=any(product_ids) then product_ids else array_append(product_ids,pid) end
 where id=eid and business_id=p_business and scope='selected';
 get diagnostics n=row_count;if n<>1 then raise exception 'Complemento no autorizado' using errcode='42501';end if;
 end loop;
 for item in select value from jsonb_array_elements(p_new) loop
 title=btrim(item->>'label');
 if exists(select 1 from public.pe_shared_extras where business_id=p_business and lower(label)=lower(title)) then raise exception 'El complemento ya existe: selecciónalo en la lista';end if;
 insert into public.pe_shared_extras(business_id,label,price_cents,available,scope,product_ids)
 values(p_business,title,(item->>'price_cents')::int,true,'selected',array[pid]);
 end loop;
 if p_product ? 'option_groups' then update public.pe_products set option_groups=p_product->'option_groups' where id=pid and business_id=p_business;end if;
 return pid;
end $function$
;
-- Bucket contains ONLY public product images, never personal documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('pe-product-images','pe-product-images',true,2097152,array['image/webp','image/jpeg','image/png']);
create policy pe_catalog_image_insert on storage.objects for insert to authenticated
with check(bucket_id='pe-product-images' and cardinality(storage.foldername(name))=1 and (storage.foldername(name))[1] in(select x::text from private.pe_managed_business_ids() x) and storage.extension(name) in ('webp','jpg','jpeg','png'));

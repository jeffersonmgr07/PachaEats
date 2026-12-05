-- Persisted QA orders only; no payment or actual dispatch.
create table private.pe_orders_qa(
 id uuid primary key default gen_random_uuid(), customer_id uuid not null references public.pe_profiles(id), business_id uuid not null references public.pe_businesses(id),
 request_id uuid not null, business_name text not null, address_snapshot jsonb not null, items jsonb not null,
 subtotal_cents bigint not null check(subtotal_cents>=2000), delivery_cents integer not null check(delivery_cents=600),
 status text not null default 'pending_restaurant' check(status in ('pending_restaurant','accepted','preparing','ready','on_the_way','delivered','rejected')),
 delivery_mode text not null check(delivery_mode in ('own','platform','mixed')), fulfillment text not null check(fulfillment in ('own','platform')),
 delivery_pin text not null check(delivery_pin ~ '^[0-9]{6}$'), pin_attempts integer not null default 0 check(pin_attempts between 0 and 5),
 accepted_at timestamptz, rider_requested_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 history jsonb not null default '[]'::jsonb, unique(customer_id,request_id)
);
alter table private.pe_orders_qa enable row level security;
revoke all on private.pe_orders_qa from public,anon,authenticated;
create index pe_orders_qa_merchant_idx on private.pe_orders_qa(business_id,created_at desc);
create index pe_orders_qa_customer_idx on private.pe_orders_qa(customer_id,created_at desc);
-- Authoritative pricing for a single cart line. Only called by the order creation routine.
create function private.pe_price_line_qa(p_business uuid,p_line jsonb) returns jsonb language plpgsql stable security invoker set search_path='' as $$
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
 if (o->>'id')=any(ids) then n=n+1;extra=extra+(o->>'price_cents')::int;found_ids=array_append(found_ids,o->>'id');opts=opts||jsonb_build_array(jsonb_build_object('label',g->>'label'||': '||o->>'label','price_cents',(o->>'price_cents')::int));end if;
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
end $$;
revoke all on function private.pe_price_line_qa(uuid,jsonb) from public,anon,authenticated;
create function private.pe_create_order_qa(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint) returns uuid language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a public.pe_addresses%rowtype; b public.pe_businesses%rowtype; q jsonb; l jsonb; item jsonb; items jsonb:='[]'; total bigint:=0; oid uuid;
begin
 if u is null or public.pe_my_role() is distinct from 'customer' then raise exception 'Acceso de cliente requerido' using errcode='42501';end if;
 if p_request is null then raise exception 'Identificador requerido';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text||p_request::text,0));
 select id into oid from private.pe_orders_qa where customer_id=u and request_id=p_request;if found then return oid;end if;
 if jsonb_typeof(p_lines) is distinct from 'array' then raise exception 'Carrito inválido';end if;
 if jsonb_array_length(p_lines) not between 1 and 50 then raise exception 'Carrito inválido';end if;
 q=public.pe_quote_delivery_qa(p_business,p_address);
 if q->>'status'<>'estimated' or not coalesce((q->>'is_open')::boolean,false) or not coalesce((q->>'delivery_configured')::boolean,false) then raise exception 'Local, cobertura o delivery no disponible';end if;
 select * into a from public.pe_addresses where id=p_address and user_id=u;if not found then raise exception 'Dirección no disponible';end if;
 select * into b from public.pe_businesses where id=p_business and status='active';if not found then raise exception 'Restaurante no disponible';end if;
 for l in select value from jsonb_array_elements(p_lines) loop item=private.pe_price_line_qa(p_business,l);total=total+(item->>'line_cents')::bigint;items=items||jsonb_build_array(item);end loop;
 if total<2000 then raise exception 'Compra mínima S/20';end if;
 if total>1000000 then raise exception 'Importe fuera del rango de prueba';end if;
 if p_expected is distinct from total+600 then raise exception 'El precio cambió. Actualiza el carrito antes de confirmar';end if;
 insert into private.pe_orders_qa(customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(u,b.id,p_request,b.name,jsonb_build_object('label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude),items,total,600,b.delivery_mode,case when b.delivery_mode='platform' then 'platform' else 'own' end,lpad(floor(random()*1000000)::int::text,6,'0'),jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now()))) returning id into oid;
 return oid;
end $$;
create function private.pe_list_orders_qa(p_business uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); customer boolean; result jsonb;
begin
 if u is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 customer=p_business is null and public.pe_my_role()='customer';
 if not customer and (p_business is null or not exists(select 1 from private.pe_managed_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 select coalesce(jsonb_agg(data order by created_at desc),'[]'::jsonb) into result from (
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'status',status,'items',items,'subtotal_cents',subtotal_cents,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $$;
create function private.pe_advance_order_qa(p_id uuid,p_action text,p_pin text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.pe_orders_qa%rowtype; next_status text; now_at timestamptz:=clock_timestamp();
begin
 if auth.uid() is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 select * into o from private.pe_orders_qa where id=p_id for update;
 if not found or not exists(select 1 from private.pe_managed_business_ids() x where x=o.business_id) then raise exception 'Pedido no autorizado' using errcode='42501';end if;
 if p_action='request_rider' then
 if o.delivery_mode<>'mixed' or o.fulfillment<>'own' or o.status not in ('accepted','preparing','ready') or o.accepted_at is null or now_at>=o.accepted_at+interval '5 minutes' then raise exception 'Ventana de solicitud vencida o no disponible';end if;
 update private.pe_orders_qa set fulfillment='platform',rider_requested_at=now_at,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status','rider_requested','at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true);
 end if;
 next_status=case when o.status='pending_restaurant' and p_action='accept' then 'accepted' when o.status='pending_restaurant' and p_action='reject' then 'rejected' when o.status='accepted' and p_action='prepare' then 'preparing' when o.status='preparing' and p_action='ready' then 'ready' when o.status='ready' and p_action='dispatch' and o.fulfillment='own' then 'on_the_way' when o.status='on_the_way' and p_action='deliver' and o.fulfillment='own' then 'delivered' else null end;
 if next_status is null then raise exception 'Transición no permitida';end if;
 if next_status='delivered' then
 if o.pin_attempts>=5 then return jsonb_build_object('ok',false,'message','PIN bloqueado. Contacta administración.');end if;
 if p_pin is distinct from o.delivery_pin then update private.pe_orders_qa set pin_attempts=pin_attempts+1 where id=p_id;return jsonb_build_object('ok',false,'message','PIN incorrecto.');end if;
 end if;
 update private.pe_orders_qa set status=next_status,accepted_at=case when next_status='accepted' then now_at else accepted_at end,updated_at=now_at,history=history||jsonb_build_array(jsonb_build_object('status',next_status,'at',now_at)) where id=p_id;
 return jsonb_build_object('ok',true,'status',next_status);
end $$;
revoke all on function private.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated;
grant execute on function private.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint) to authenticated;
create function public.pe_create_order_qa(p_business uuid,p_address uuid,p_lines jsonb,p_request uuid,p_expected bigint) returns uuid language sql security invoker set search_path='' as $$ select private.pe_create_order_qa(p_business,p_address,p_lines,p_request,p_expected) $$;
revoke all on function public.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint) from public,anon,authenticated;
grant execute on function public.pe_create_order_qa(uuid,uuid,jsonb,uuid,bigint) to authenticated;
revoke all on function private.pe_list_orders_qa(uuid) from public,anon,authenticated;
grant execute on function private.pe_list_orders_qa(uuid) to authenticated;
create function public.pe_list_orders_qa(p_business uuid default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_list_orders_qa(p_business) $$;
revoke all on function public.pe_list_orders_qa(uuid) from public,anon,authenticated;
grant execute on function public.pe_list_orders_qa(uuid) to authenticated;
revoke all on function private.pe_advance_order_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function private.pe_advance_order_qa(uuid,text,text) to authenticated;
create function public.pe_advance_order_qa(p_id uuid,p_action text,p_pin text default null) returns jsonb language sql security invoker set search_path='' as $$ select private.pe_advance_order_qa(p_id,p_action,p_pin) $$;
revoke all on function public.pe_advance_order_qa(uuid,text,text) from public,anon,authenticated;
grant execute on function public.pe_advance_order_qa(uuid,text,text) to authenticated;

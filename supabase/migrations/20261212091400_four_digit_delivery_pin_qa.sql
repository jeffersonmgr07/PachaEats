alter table private.pe_orders_qa drop constraint pe_orders_qa_delivery_pin_check;
alter table private.pe_orders_qa add constraint pe_orders_qa_delivery_pin_check check(delivery_pin ~ '^([0-9]{4}|[0-9]{6})$');
create or replace function private.pe_generate_pin_qa() returns text language plpgsql volatile set search_path='' as $$
declare b bytea; n int;
begin
 loop b:=extensions.gen_random_bytes(2);n:=get_byte(b,0)*256+get_byte(b,1);exit when n<60000;end loop;
 return lpad((n%10000)::text,4,'0');
end;$$;
revoke all on function private.pe_generate_pin_qa() from public,anon,authenticated;
CREATE OR REPLACE FUNCTION private.pe_create_order_qa(p_business uuid, p_address uuid, p_lines jsonb, p_request uuid, p_expected bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 if p_expected is distinct from total+(q->>'fee_cents')::int then raise exception 'El precio cambió. Actualiza el carrito antes de confirmar';end if;
 insert into private.pe_orders_qa(customer_id,business_id,request_id,business_name,address_snapshot,items,subtotal_cents,delivery_cents,delivery_mode,fulfillment,delivery_pin,history)
 values(u,b.id,p_request,b.name,jsonb_build_object('label',a.label,'address',a.address,'reference',a.reference,'district',a.district,'latitude',a.latitude,'longitude',a.longitude),items,total,(q->>'fee_cents')::int,b.delivery_mode,case when b.delivery_mode='platform' then 'platform' else 'own' end,private.pe_generate_pin_qa(),jsonb_build_array(jsonb_build_object('status','pending_restaurant','at',now()))) returning id into oid;
 return oid;
end $function$
;

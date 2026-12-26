-- Pausa reversible. Se conservan el historial, los abonos y los avisos anteriores.
begin;
alter table private.pe_orders_qa disable trigger pe_notice_pickup;
alter table private.pe_transfer disable trigger pe_notice_paid;
alter table private.pe_incidents disable trigger pe_notice_incident;
create or replace function private.pe_watch_orders() returns void language plpgsql security definer set search_path='' as $$begin return;end$$;
CREATE OR REPLACE FUNCTION private.pe_push_tick_qa()
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare merchant_due integer; rider_due integer;
begin
 merchant_due:=private.pe_push_prepare_merchant_qa();rider_due:=private.pe_push_prepare_rider_qa();
 if merchant_due+rider_due=0 then return null;end if;
 return private.pe_push_request_qa('dispatch_merchant');
end;$function$
;
revoke execute on function public.pe_notice_claim() from service_role;
commit;

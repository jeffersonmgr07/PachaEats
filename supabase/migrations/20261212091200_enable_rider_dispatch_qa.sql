create or replace function private.pe_push_tick_qa() returns bigint language plpgsql set search_path='' as $$
declare merchant_due integer; rider_due integer;
begin
 merchant_due:=private.pe_push_prepare_merchant_qa();rider_due:=private.pe_push_prepare_rider_qa();
 if merchant_due+rider_due=0 then return null;end if;
 return private.pe_push_request_qa('dispatch_merchant');
end;$$;
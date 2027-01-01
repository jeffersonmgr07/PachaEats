do $rev$ declare s text; begin select pg_get_functiondef(oid) into strict s from pg_proc where proname='pe_card_block_cross';
s:=replace(s,$a$ if exists(select 1 from private.pe_card_gate where buyer=new.customer_id) then$a$,$a$ if exists(select 1 from private.pe_card_gate where buyer=new.customer_id) or private.pe_direct_live(new.business_id) then$a$);
execute s;end $rev$;
do $rev$ declare s text; begin select pg_get_functiondef(oid) into strict s from pg_proc where proname='pe_cart_quote';
s:=replace(s,$a$ and (internal or (exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')$a$,$a$ and (internal or private.pe_direct_live(p_business) or (exists(select 1 from private.pe_merchant_applications_qa m where m.business_id=p_business and m.review_status='approved')$a$);
execute s;end $rev$;
do $rev$ declare s text; begin select pg_get_functiondef(oid) into strict s from pg_proc where proname='pe_claim_yape_cart';
s:=replace(s,$a$ if (exists(select from private.pe_test_shops t where t.business_id=q.business_id) and not private.pe_inner_valid(p_user,q.business_id,q.snapshot)) or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=10$a$,$a$ if (exists(select from private.pe_test_shops t where t.business_id=q.business_id and t.commercial_since is null) and not private.pe_inner_valid(p_user,q.business_id,q.snapshot)) or (select count(*) from private.pe_live_attempts where customer_id=p_user and created_at>now()-interval '1 hour')>=10$a$);
execute s;end $rev$;

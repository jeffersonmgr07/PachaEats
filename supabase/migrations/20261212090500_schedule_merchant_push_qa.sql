create extension if not exists pg_cron;
select cron.schedule('pe-merchant-push-qa','15 seconds','select private.pe_push_tick_qa();');
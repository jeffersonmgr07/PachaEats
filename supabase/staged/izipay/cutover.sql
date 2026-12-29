-- Solo lectura. $1 es el comienzo comercial en hora de Lima con zona explícita.
-- Esta proyección no modifica los saldos históricos.
prepare pe_sales_since(timestamptz) as
select count(*) as pedidos,coalesce(sum(o.subtotal_cents),0) as productos,
 coalesce(sum(o.delivery_cents),0) as envio
from private.pe_orders_qa o
where o.created_at >= $1 and o.status='delivered' and
 (exists(select from private.pe_live_attempts a
 join private.pe_live_mp_events e on e.provider_id=a.provider_id
 where a.order_id=o.id and a.state='confirmed' and e.credited and not e.needs_review
 and e.amount_cents=a.cents and a.cents=o.subtotal_cents+o.delivery_cents)
 or exists(select from pe_cards.reservation r where r.order_id=o.id and r.state='ordered'
 and r.cents=o.subtotal_cents+o.delivery_cents));

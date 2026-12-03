# API
Contrato inicial SQL: RPC pe_my_role() para sesión autenticada; tablas pe_businesses, pe_categories y pe_products con lectura pública condicionada por RLS; pe_profiles y pe_addresses con permisos del propietario.
No hay integración frontend ni endpoint de pedidos/pagos operativo. Los contratos de Apps Script conservados son históricos. Próxima fase: Supabase Auth y cliente del catálogo; validar entradas y no exponer secretos.

## Integración frontend
pe-backend.js lee pe_businesses, pe_categories y pe_products con paginación y mapea precios en céntimos. Auth cliente usa signInWithPassword, signUp, getUser y RPC pe_my_role. Perfil select/update de pe_profiles. Sin pedidos ni pagos.

La vista `index.html?local=<id o slug>` resuelve el comercio en el catálogo ya autorizado por RLS y limita productos al ID del comercio. No crea endpoints adicionales ni expone datos privados.

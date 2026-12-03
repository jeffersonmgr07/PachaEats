# FT-001 — Autenticación y roles
Objetivo: identidad central en Supabase Auth y autorización en BD. Archivos: migración inicial y prueba smoke. Tablas: auth.users, pe_profiles, private.pe_user_roles. RPC: pe_my_role().
Alta siempre customer; el usuario no puede autoasignarse roles. Perfil propio legible; nombre editable. Estados de onboarding y sesiones frontend pendientes.
Criterios: alta crea perfil/rol, dos usuarios no acceden a datos ajenos, anon no accede a perfiles, rol no modificable por el cliente. Pruebas reales pendientes.

## Frontend conectado (pendiente prueba real)
clientes/login.html, registro.html, perfil.html, assets/js/customer-auth.js, pe-backend.js. Autenticación vía SDK oficial, autorización cliente por RPC de rol, perfil por RLS, sin login demo silencioso. Confirmación por correo y redirect URL según configuración de Supabase. Otros roles pendientes.

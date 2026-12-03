# FT-001 — Autenticación y roles
Objetivo: identidad central en Supabase Auth y autorización en BD. Archivos: migración inicial y prueba smoke. Tablas: auth.users, pe_profiles, private.pe_user_roles. RPC: pe_my_role().
Alta siempre customer; el usuario no puede autoasignarse roles. Perfil propio legible; nombre editable. Estados de onboarding y sesiones frontend pendientes.
Criterios: alta crea perfil/rol, dos usuarios no acceden a datos ajenos, anon no accede a perfiles, rol no modificable por el cliente. Pruebas reales pendientes.

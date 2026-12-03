# Instalación Supabase — desarrollo
1. Crear un proyecto Supabase de desarrollo, preferiblemente vacío. No ejecutar sobre una base existente sin revisar tablas y respaldos.
2. En SQL Editor, ejecutar el contenido de supabase/migrations/202612020001_foundation.sql una sola vez. La migración está envuelta en una transacción; no incluye borrados de tablas.
3. Ejecutar supabase/tests/foundation_smoke.sql; debe retornar foundation smoke: OK. No sustituye pruebas de autorización con dos cuentas.
4. En Authentication, crear dos usuarios de prueba y comprobar creación de perfiles y rol customer. No usar datos reales. Verificar que una sesión no pueda leer ni modificar direcciones de otra y que anon no lea perfiles.
5. Conservar URL y clave publishable para la siguiente fase; nunca enviar ni publicar service_role, contraseña de base de datos o claves privadas. pe-config.js todavía no está conectado al sitio.
6. No publicar ni cambiar main hasta probar Auth y RLS. Para ver demo estático ejecutar python3 -m http.server 8000 desde raíz.

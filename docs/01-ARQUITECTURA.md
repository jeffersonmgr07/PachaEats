# Arquitectura oficial — reconstrucción
Fecha: 2026-12-02. Repositorio canónico: PachaEats; rama de trabajo develop, publicación main.
- Frontend actual: HTML/CSS/JS vanilla, sin build, GitHub Pages.
- Backend elegido: Supabase (PostgreSQL/Auth/RLS; Storage, Realtime y PostGIS pendientes). Apps Script es legado, no activar.
- La fundación SQL está en supabase/migrations; configuración reservada en assets/js/pe-config.js. El frontend sigue en demo y no consume Supabase todavía.
- Modo demo y modo productivo serán explícitos; ante error productivo no se utilizarán datos demo silenciosamente.
- Evolución: PWA, luego evaluar Capacitor; seguimiento en segundo plano requiere solución nativa.
- Componentes compartidos para cliente, comercio, repartidor y administración; sin migración a React.

## Actualización 2026-12-03
Develop usa configuración pública Supabase y adaptador supabase-js 2.95.0; home lee catálogo real sin fallback. Auth cliente con roles verificados, perfil propio. Checkout bloqueado; resto de portales aún demo. Main intacta.

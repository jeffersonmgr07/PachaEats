# Estado real — 2026-12-02
## Completado
Diagnóstico de main: catálogo JSON y carrito básico local; pantallas de los cuatro módulos. No se ha reproducido la validación previa de Claude.
## En desarrollo
Fundación Supabase reconstruida en SQL; ejecución y verificación en proyecto de desarrollo pendientes. Frontend no conectado.
## Siguiente
Desplegar fundación en desarrollo y probar RLS; luego Auth y catálogo con separación estricta de demo/producción.
## Backlog
Ciclo persistente de pedidos y PIN, paneles reales, ubicación/cobertura, pagos, PWA, capacitación.
## Errores conocidos
Crítico para producción: login y checkout simulados; backend Apps Script antiguo acepta datos monetarios no confiables y tiene credenciales demo; no activar. Alto: carrito mezcla comercios, tracking estático, datos simulados y falta de aislamiento de modos.
## Deuda técnica
Cartas HTML independientes y duplicación de imágenes; conservar hasta consolidar. Documentos históricos de Apps Script no son arquitectura vigente.
## Validación
Migración y script smoke escritos, no ejecutados contra PostgreSQL/Supabase; sin pruebas de navegador en este avance.

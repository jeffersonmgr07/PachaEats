# Pacha Eats · Plan de mejoras — primer bloque (18/12/2026)

Rama base: develop `ccbed03d4372e934f555e9dd87113a6e6359c509`. Versión pública conservada: main `9c40f82dfb6dc9ae840519794a79ae17c3e75399`. Este bloque no modifica pedidos, carrito, PIN, GPS operativo, alertas de pedido, identidad gráfica, firmas, ID de paquetes, ni pagos.

## Implementación candidata
- Registro de mercados, minimarkets y bodegas, conservando la solicitud pendiente y aprobación manual vigente. Farmacias/boticas se pueden registrar, quedan bloqueadas para activación hasta habilitar revisión de autorización y catálogo permitido. Filtrado de cliente por rubro real del local. Ruta y app Restaurantes conservan su identidad.
- Centro de aprendizaje: cinco lecciones por perfil operativo, contenidos iniciales sin video, editor de enlaces YouTube y publicación administrativa con MFA, progreso individual, RLS y acceso por perfil/sesión. Pendiente agregar videos por administración.
- Avisos privados de cambios de estado del comercio, bandeja para el solicitante y repartidor. Sin cambios de FCM ni alarmas operativas todavía. Avisos push y tono corto requieren registro separado de dispositivos pendientes y canal Android no operativo.
- Cobertura: mapa administrativo con contornos editables en borrador para Pachacámac Cercado, Picapiedra, Quebrada Verde, Guayabo y sectores de Lurín por confirmar. Manchay excluido del editor. PostGIS previsto en migración, no activado en la base vigente. Los polígonos no alteran las reglas de cotización existentes hasta aprobar límites reales, probar bordes y migrar en una segunda fase. Conteo real por zona durante 30 días, sin domicilios, suprimido cuando hay menos de cinco clientes. Sin cifras ni límites inventados.
- Programa de ventas: simulador de 10% base y 15% en ventas elegibles si la venta total llega a 3 veces la base. No cambia comisiones, crea campañas ni aplica cobros. Atribución, periodos comparables, devoluciones, IGV, contrato y aceptación pendientes.

## Evidencia
- Nodo: 92 pruebas exitosas (86 previas y 6 nuevas); cuatro bundles web Android preparados localmente, conservando identidad por rol. No equivale a APK compilada.
- Supabase: migraciones 20261218000100, 20261218000200 y 20261218000300 ejecutadas juntas en transacción de prueba con usuarios sintéticos y rollback. Se probaron clasificación, aprobación y aviso de mercado, bloqueo farmacia, acceso cruzado denegado, progreso, contornos, exclusión Manchay y supresión de demanda. Verificación posterior confirmó que tablas/función nuevas no permanecen.
- Prueba de navegador agregada para CI; entorno local carece de binario Chromium utilizable, por lo tanto no está aún verificada.
- Pendientes: revisión estática de seguridad y CI, completar onboarding documental y alta condicionada con documentos críticos no eximibles, FCM para pendientes y canal normal, aprobación y aplicación de cobertura, farmacia catálogo autorizado, mejoras restantes del plan maestro, validación física de las cuatro apps.

## Publicación segura
No usar marca de publicación previa ni sobreescribir la release anterior. Completar validaciones y aplicar migraciones aprobadas antes de publicar un tag QA nuevo con cuatro APK, verificación de firma/paquete y SHA256SUMS. Portal público selecciona la publicación más reciente que incluya las cuatro APK; actualizar enlaces fallback de main solamente después de verificar la release nueva. Confirmar el dominio exacto (en código se utiliza pachaeats.com; el titular también solicitó descargas.pachay.com). El siguiente bloque de pagos se mantiene fuera de alcance.

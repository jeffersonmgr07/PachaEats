# Roadmap canónico
1. Fundación Supabase y documentación (código escrito, sin despliegue).
2. Configuración de proyecto de desarrollo, ejecutar migración, smoke y pruebas RLS con usuarios independientes.
3. Auth real, catálogo seguro y separación demo/producción; interfaz mobile first y selector de ubicación.
4. Pedidos transaccionales, historial, PIN, flujo comercio/repartidor/admin, Realtime.
5. Onboarding, aprobaciones y Storage; cobertura, PostGIS y asignación por distancia.
6. Pagos, webhooks verificados, comisiones configurables y conciliación.
7. PWA, notificaciones, pruebas y capacitación; piloto antes de producción; evaluar Capacitor.

## Corte de avance 2026-12-05
1. Fundación: implementada y smoke estructural superado.
2. Configuración y RLS: conexión operativa; aislamiento de escritura de los dos propietarios QA verificado. Pruebas integrales y revisión de seguridad pendientes.
3. Auth, catálogo, cliente: parcial; catálogo y complementos reales de QA, home, menú, carrito, portal comercial y cuentas activados. Login en navegador, variantes, fotos desde dispositivo y direcciones persistentes pendientes.
4. Pedidos transaccionales: pendiente; checkout bloqueado, sin flujo operativo real.
5. Onboarding, aprobaciones, Storage, cobertura y PostGIS: pendiente salvo GPS local y asignación manual de propietarios QA.
6. Pagos y liquidaciones: pendiente.
7. PWA, notificaciones, capacitación y piloto: documentación parcial; ejecución pendiente.

## 2026-12-05 — Direcciones y cotización QA
Direcciones persistentes en pe_addresses con RLS existente: alta, edición, eliminación, selección privada por sesión, mapa Leaflet editable y GPS. RPC invoker pe_quote_delivery_qa exige rol customer, dirección propia, restaurante activo, distrito Pachacámac y radio 3 km Haversine; tarifa plana provisional S/6 y mínimo S/20. No es ruta vial ni perímetro oficial, ni tarifa comercial; falta validar distrito por polígono, rutas, tarifas y modalidad de reparto. Pacha Wok sin coordenadas; ambos locales sin modalidad definida al verificar. Carrito muestra subtotal, envío y total estimados; compra y cobro siguen deshabilitados. Prueba SQL de CRUD, aislamiento, radio y falta de coordenadas revertida; prueba navegador pendiente. No se modificaron cuentas ni ubicaciones reales.

## 2026-12-05 — Ciclo transaccional QA (cliente y restaurante)
Pedido persistente exclusivamente de prueba; se crea por RPC con rol cliente, dirección propia, cobertura estimada, apertura, modalidad configurada, mínimo S/20, recálculo de opciones/extras y comparación del total. Identificador idempotente por cliente y solicitud. Tabla private.pe_orders_qa sin acceso directo; RPC invoker público delega a funciones privadas con autorización explícita. Historial y estados pendientes/aceptado/preparando/listo/en camino/entregado/rechazado. Entrega propia validada con PIN de seis dígitos, cinco intentos; PIN visible solo cliente. Mixto solicita repartidor en cinco minutos desde aceptación, registra solicitud, sin asignación ni notificación todavía. Plataforma queda pendiente en listo. Portal de pedidos con refresco cada diez segundos, sin Realtime/push. Prueba SQL revertida del ciclo, precios, idempotencia, permisos y PIN; navegador pendiente. Requiere cuenta cliente, dirección, local abierto y modalidad configurada. No pagos, transferencias ni despacho real. Pacha Wok sin GPS. Próxima fase: alta/aprobación de repartidores, ofertas/aceptación exclusiva y despacho; administración de incidencias y desbloqueo PIN.

## 2026-12-05 — Repartidores y asignación QA
Alta por cuenta independiente (rol cliente inicial), solicitud pendiente, aprobación/rechazo por superadmin; al aprobar se cambia rol a rider. Portal móvil con acceso real, GPS explícito, disponibilidad caduca en 2 min, ofertas de pedidos plataforma o mixtos solicitados dentro de 3 km al recojo (línea recta), consulta cada 10 s en primer plano. Ofertas sin dirección exacta del cliente; dirección se revela solo al repartidor asignado tras recojo. Bloqueos de fila y restricción única impiden dos repartidores por pedido y más de un pedido activo por repartidor. Recojo solo cuando listo, luego en camino y entrega con PIN, cinco intentos. Historial visible a cliente/comercio; resumen bruto simulado S/6 por entrega, sin comisión, liquidación ni cobro real. Panel administrativo inicial de aprobaciones, exige rol superadmin; no se concedió ese rol a ninguna cuenta real. Pruebas SQL revertidas con identidades temporales de cliente, comercio, dos repartidores y admin; no quedan cuentas ni pedidos de prueba de esas pruebas. Aún no push, ruta vial, mapa de seguimiento del cliente, cancelación/reasignación de repartidor ni gestión de incidencias; GPS en primer plano, no background. Pendiente validación navegador y aprobación de una cuenta de prueba.

## 2026-12-05 — Administración QA y sesiones separadas
Panel general con métricas de pedidos, ventas y delivery brutos simulados, locales activos y repartidores, pedidos recientes, aprobación/activación/suspensión de comercios (bloqueo con pedido activo), solicitudes de repartidores, cancelación y liberación antes de recojo, desbloqueo PIN, motivo obligatorio y auditoría. Configuración: pausa de nuevos pedidos, tarifa S/6–30, radio cliente/repartidor 0.5–10 km, Pachacámac declarado; mínimo fijo S/20. Tarifa guardada por pedido, sin pagos ni comisión. Roles y sesiones aislados por módulo. RPC autorizados y auditoría privada. No se creó superadmin ni nuevas cuentas reales; deben crearse por Auth y vincularse por ID exacto. Validaciones SQL revertidas; navegador pendiente. Faltan alta pública de restaurantes, incidencias posteriores al recojo, liquidaciones, rutas reales, push y seguimiento GPS del cliente.

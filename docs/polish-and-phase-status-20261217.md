# Pacha Eats — afinación QA y cierre por fases (17/12/2026)
## Cambios
- La compilación previa de seguimiento (commit 54717f5, ejecución 50011082207) terminó con las cuatro APK y publicación exitosas; main conservaba enlaces estáticos anteriores. Se actualizó main a la revisión verificada.
- Admin: saludo Lima, métricas compactas con acción Ver, menú Solicitudes separado por restaurantes/repartidores, icono negro nativo conservado y PWA propia, sin enlaces de instalación en menú.
- Selectores de un solo valor: control Pacha Eats compartido, teclado, búsqueda de listas largas, opciones dependientes, valor/validación nativos conservados. Las excepciones deliberadas son selectores múltiples nativos, inputs de archivo/fecha y controles del sistema operativo.
- Restaurantes: etiqueta Tipo doc., disposición alineada, aprobación consulta acceso cada 5 s mientras visible y pendiente, oculta alta al acceder al negocio. Disponibilidad de nuevo plato marcada por defecto, info compacta. No cambia reglas de autorización.
- Cliente: valoración con logotipo actual del establecimiento (inicial si no existe), fecha y hora Lima sin año, estrellas amarillas llenas y comentario opcional <=3; saldo cashback destacado. Editores circulares 34 a 27 px (~20%).
- Políticas: seis borradores (general, privacidad, compras/pagos/devoluciones, reservas futuras, comercios, repartidores) registrados en BD. Publicación independiente por público y título, con aprobación administrativa y auditoría. No publicadas como textos definitivos. Completar identidad, RUC, domicilio, contactos, condiciones comerciales, retención/transferencias y validación profesional; no habilitar reservas ni pagos reales aquí.
- Referencias legales: Ley 29571, Libro de Reclamaciones (https://consumidor.gob.pe/libro-de-reclamaciones/), Ley 29733 y Reglamento DS 016-2024-JUS (https://www.gob.pe/institucion/anpd/normas-legales/6554453-n-016-2024-jus).
- Pruebas DB con rollback: documentos simultáneos, reemplazo por título, borradores no disponibles al cliente, logo en pedidos del titular. Sin pedidos ni publicaciones de prueba persistidos.
## Seguimiento de fases (estimación, no métrica de cobertura)
- 100% QA: login y altas probados por el titular (Google producción/OAuth externo aparte); ciclo de pedido extremo a extremo probado por el titular; infraestructura base y ciclo de notificaciones verificados para piloto.
- 95% clientes catálogo/carrito/favoritos/perfil/cashback simulado; 90% restaurantes catálogo/ajustes/pedidos/registro; 90% repartidores registro GPS/PIN/ofertas/servicios; 85% administración, auditoría/solicitudes y liquidaciones simuladas; 80% seguimiento GPS y valoraciones (prueba física pendiente).
- 65% legal/soporte: Libro y soporte implementados en QA, documentos en borrador pendientes de confirmar datos y revisar.
- 35% pagos/liquidaciones reales: diseño y simulación, pasarela a seleccionar/testear, conciliación y transferencias pendientes.
- 85% distribución Android QA y web; falta firma de lanzamiento, instalación/actualización y pruebas de regresión en dispositivos. iOS PWA por ahora.
- 60% lanzamiento: validación con ventas reales controladas no realizada, Google OAuth sigue en pruebas, seguridad de producción, observabilidad, términos y pagos por cerrar.

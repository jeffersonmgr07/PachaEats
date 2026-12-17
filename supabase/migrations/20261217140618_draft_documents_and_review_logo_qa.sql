-- The drafts are reviewable, not customer-facing or legally approved.
do $seed$
declare t record;
begin
perform pg_advisory_xact_lock(7202606);
for t in select * from (values
('general','Términos y condiciones generales',$body$BORRADOR · pendiente de revisión y aprobación legal.
1. Identidad y alcance. Pacha Eats facilita la comunicación y el pedido de productos de establecimientos, así como la coordinación del reparto. Antes del lanzamiento se consignará razón social, RUC, domicilio, contacto oficial y las funciones de cada proveedor.
2. Cuenta. El usuario debe suministrar datos veraces, proteger su contraseña y comunicar accesos no autorizados. No debe suplantar identidades, compartir credenciales operativas ni manipular pedidos, valoraciones o descuentos.
3. Información y condiciones. Los productos, precios, cargos y disponibilidad se informan antes de confirmar; un pedido requiere aceptación del establecimiento. En pruebas no se efectúan cobros ni entregas monetarias reales. No se aplican cargos no informados.
4. Servicio y soporte. Las incidencias se podrán comunicar mediante el soporte y el Libro de Reclamaciones. No se limitan los derechos irrenunciables de consumidores ni se excluye responsabilidad por ley.
5. Cambios. Las condiciones vigentes se identificarán por versión y fecha; los cambios no se aplicarán retroactivamente en perjuicio del usuario. Se informarán cambios sustanciales y se solicitará consentimiento cuando proceda.
6. Legislación: Perú. Revisar Ley 29571 y normativa vigente. Completar canales oficiales y condiciones comerciales antes de publicar.$body$),
('general','Política de privacidad y datos personales',$body$BORRADOR · pendiente de revisión y aprobación legal.
1. Responsable: completar razón social, RUC, dirección y canal para el ejercicio de derechos. Identificar bancos de datos y registros que correspondan.
2. Datos: identificación y contacto, correo y autenticación, direcciones, historial y datos de soporte; para operadores, documentación necesaria para validar la solicitud y, en reparto, ubicación durante los servicios. No solicitar información innecesaria.
3. Finalidades: gestionar cuentas y pedidos, coordinar entrega, seguridad y prevención de fraude, notificaciones operativas, resolver reclamos y cumplir obligaciones. Las comunicaciones promocionales requerirán la base legal correspondiente y opción de retiro.
4. Ubicación: para entrega o reparto, conforme a permisos del dispositivo. La ubicación del repartidor se comparte con el cliente únicamente durante la entrega pertinente. Los permisos pueden gestionarse en Android; la revocación puede limitar funciones.
5. Encargados y destinatarios: proveedores de infraestructura, autenticación y notificaciones; restaurantes y repartidores reciben solo los datos pertinentes al servicio. Documentar transferencias internacionales, garantías y subencargados antes de publicar.
6. Conservación: definir plazos por finalidad, obligaciones legales y seguridad; eliminar o anonimizar cuando corresponda. Aplicar controles de acceso, auditoría y medidas de seguridad proporcionales.
7. Derechos de información, acceso, rectificación, cancelación y oposición, y demás derechos aplicables; establecer canal, procedimiento y plazos conforme a Ley 29733 y Reglamento aprobado por DS 016-2024-JUS. El titular puede acudir a la Autoridad Nacional de Protección de Datos Personales.
8. No se comercializa información personal por defecto. Revisar cookies, consentimiento, incidentes y registro de bancos de datos antes de entrada en vigor.$body$),
('customer','Política de compras, pagos y devoluciones',$body$BORRADOR · pendiente de revisión y aprobación legal.
1. Confirmación: mostrar restaurante, productos, personalizaciones, cargos, tarifas y total antes del pedido. El cliente elige una dirección y verifica detalles; si el local rechaza el pedido, se informa el estado.
2. Pagos: durante QA no hay cobros reales. Antes de habilitarlos, informar medios disponibles, proveedor de pago y confirmación, incidencias, cargos y comprobantes aplicables. Evitar cobros duplicados y procesar devoluciones conforme al caso y a ley.
3. Cancelaciones: se analizarán según estado del pedido, preparación, causa y derechos del consumidor. No imponer penalidades no informadas ni limitar la devolución por productos no entregados, defectuosos o distintos a lo contratado.
4. Entrega: el PIN acredita la entrega; compartirlo con el repartidor solo al recibir el pedido. Los tiempos mostrados son estimados cuando corresponda; si el pedido no llega, contactar soporte para investigar y resolver.
5. Reclamos: habilitar el Libro de Reclamaciones visible; responder reclamos y quejas por escrito dentro del plazo legal de quince días hábiles improrrogables. Mantener constancia del registro y permitir acudir a Indecopi.
6. Cashback: sujeto a saldo confirmado y reglas informadas; durante QA es simulado. Su uso podrá cubrir el total de un pedido si el saldo es suficiente, no pagos parciales; informar vigencia, reversiones, campañas y restricciones antes de activar dinero real.$body$),
('customer','Política de reservas y pedidos programados',$body$BORRADOR · funcionalidad futura no habilitada.
Si se habilitan reservas o pedidos programados, la disponibilidad, fecha y franja horaria serán informadas antes de confirmar. Una solicitud no equivale a reserva confirmada. Indicar plazos de confirmación, cancelación, cambios, ausencia y reembolsos, con consentimiento previo. No cobrar penalidades no informadas. Avisar cambios del establecimiento y ofrecer alternativas o devolución cuando corresponda según ley. Hasta la activación expresa, no se reciben reservas, anticipos ni pagos de reserva.$body$),
('merchant','Política para restaurantes y comercios aliados',$body$BORRADOR · pendiente de revisión contractual y legal.
1. Alta: identificar titular, documento y contacto veraces; conservar registro, habilitaciones y permisos que correspondan. Separar domicilio fiscal de punto de recojo. La aprobación administrativa no acredita cumplimiento automático de todas las obligaciones.
2. Catálogo: precios, fotos, disponibilidad, ingredientes relevantes y alérgenos veraces; cumplir normas de higiene, inocuidad, conservación, envasado y manipulación. Informar cambios y evitar productos prohibidos.
3. Operación: mantener horario, estado del local, dirección y disponibilidad correctos; confirmar o rechazar pedidos oportunamente y preparar lo solicitado. Identificar el pedido y validar el PIN de recojo conforme al flujo. No marcar como entregado sin confirmación.
4. Datos: acceder solo a pedidos propios; utilizar datos de clientes únicamente para gestionarlos; no realizar publicidad no autorizada ni compartirlos indebidamente.
5. Comisiones y liquidaciones: pactar mínimos, impuestos, periodos, método y plazos de pago por escrito; cambios sólo con información previa y sin alterar operaciones anteriores. En QA todos los importes son simulados. Revisar discrepancias mediante soporte.
6. Calidad, reclamos y suspensiones: preservar evidencias, colaborar en soluciones y respetar derechos del consumidor. Incidencias graves pueden requerir pausa preventiva con motivo, registro y revisión. Comunicar condiciones de terminación en acuerdo definitivo.$body$),
('rider','Política para repartidores aliados',$body$BORRADOR · pendiente de revisión contractual y legal.
1. Registro: identidad, licencia, placa, SOAT y documentación exigible según vehículo; actualizar mediante solicitud aprobada. La cuenta es personal. No compartir credenciales ni prestar servicios desde un vehículo no autorizado.
2. Seguridad: respetar normas de tránsito, utilizar protección adecuada, no manipular el teléfono en movimiento y suspender conexión cuando no sea seguro continuar.
3. Servicio: revisar oferta y decidir aceptación o rechazo; respetar el pedido asignado, validar recojo con el restaurante y solicitar PIN de entrega solo al entregar efectivamente. Comunicar incidencias a soporte.
4. Ubicación: activar permisos necesarios al conectarse y durante la entrega; consultar información de destino únicamente al habilitarse por etapa. No usar datos del cliente para fines ajenos al reparto.
5. Ingresos: informar importes, comisiones, liquidaciones y criterios antes de aceptar. Los importes QA son simulados; las condiciones definitivas requieren acuerdo y revisión de normativa laboral, tributaria y de seguridad aplicable.
6. Soporte y evaluación: registrar incidencias, permitir revisión de calificaciones y decisiones de suspensión motivadas. Prohibir fraude, acoso y suplantación. No restringir derechos reconocidos por ley.$body$)
) as s(audience,title,body) loop
 if not exists(select 1 from private.pe_policies_qa p where p.audience=t.audience and lower(btrim(p.title))=lower(btrim(t.title))) then
 insert into private.pe_policies_qa(title,body,audience,status) values(t.title,t.body,t.audience,'draft');
 end if;
end loop;
end $seed$;

CREATE OR REPLACE FUNCTION private.pe_list_orders_qa(p_business uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); customer boolean; result jsonb;
begin
 if u is null then raise exception 'Acceso requerido' using errcode='42501';end if;
 customer=p_business is null and public.pe_my_role()='customer';
 if not customer and (p_business is null or not exists(select 1 from private.pe_managed_business_ids() x where x=p_business)) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 select coalesce(jsonb_agg(data order by created_at desc),'[]'::jsonb) into result from (
 select created_at,jsonb_build_object('id',id,'code','PE-'||upper(left(id::text,8)),'business_name',business_name,'business_logo',case when customer then (select b.logo_url from public.pe_businesses b where b.id=pe_orders_qa.business_id) else null end,'status',status,'items',items,'subtotal_cents',subtotal_cents,'commission_bps',case when not customer then commission_bps else null end,'commission_cents',case when not customer then coalesce((select f.commission_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(subtotal_cents*commission_bps/10000.0)) else null end,'commission_igv_cents',case when not customer then coalesce((select f.igv_cents from private.pe_finance_qa f where f.order_id=pe_orders_qa.id and f.kind='merchant'),round(round(subtotal_cents*commission_bps/10000.0)*0.18)) else null end,'delivery_cents',delivery_cents,'total_cents',subtotal_cents+delivery_cents,'created_at',created_at,'updated_at',updated_at,'history',history,'delivery_mode',delivery_mode,'fulfillment',fulfillment,'accepted_at',accepted_at,'rider_requested_at',rider_requested_at,'rider_assigned',rider_id is not null,'rating',case when customer then (select stars from private.pe_rider_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'restaurant_rating',case when customer then (select stars from private.pe_restaurant_ratings_qa rr where rr.order_id=pe_orders_qa.id) else null end,'pin_locked',pin_attempts>=5,'can_request_rider',delivery_mode='mixed' and fulfillment='own' and status in ('accepted','preparing','ready') and accepted_at+interval '5 minutes'>now())||
 (case when not customer and fulfillment='platform' and rider_id is not null and status='ready' then jsonb_build_object('pickup_verified_by_merchant',pickup_verified_by_merchant,'pickup_pin',case when not pickup_verified_by_merchant then pickup_pin else null end,'pickup_pin_locked',pickup_pin_attempts>=5) else '{}'::jsonb end)||
 case when customer then jsonb_build_object('address',address_snapshot,'pin',case when status not in ('delivered','rejected','cancelled') then delivery_pin else null end)
 when fulfillment='own' and status in ('accepted','preparing','ready','on_the_way') then jsonb_build_object('address',address_snapshot-'latitude'-'longitude')
 else jsonb_build_object('address',jsonb_build_object('district',address_snapshot->>'district')) end as data
 from private.pe_orders_qa where (customer and customer_id=u) or (not customer and business_id=p_business) order by created_at desc limit 100) s;
 return result;
end $function$
;

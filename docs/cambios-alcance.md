# Cambios de alcance

Cambios de producto que pidió el equipo después de probar la app y que modifican lo que dicen los RF. Cada RF afectado tiene una nota en su sección **Adaptación a Firebase**, que prevalece sobre el texto original.

| # | Cambio | RF afectados | Estado |
|---|---|---|---|
| 1 | Nombre del dueño en las notificaciones y en toda la app | RF-01, RF-03, RF-13, RF-14 | ✅ |
| 2 | Disponibilidad automática según el horario de la clínica | RF-04, RF-06, RF-14 | ✅ |
| 3 | Accesibilidad (WCAG 2.1 AA) y modo oscuro | Todos | ✅ |
| 4 | Mapa con todas las veterinarias y "Aliados Mascoti" | RF-09, RF-10 | ✅ |
| 5 | Pagos de la tienda: por ahora pagos simulados (Wompi Sandbox queda listo), reserva de stock, estados del pedido y reembolsos fuera de alcance | RF-07, RF-12 | 🟨 |
| 6 | Asistente virtual (RF-11) fuera de la versión 1.0 | RF-11 | ✅ |
| 7 | Certificado de viaje (RF-18) fuera de alcance: solo carnet de vacunas | RF-18 | ✅ |

---

## Cambio 1 — Nombre del dueño

**Qué decía el RF.** RF-01 registraba al dueño solo con su cuenta de Google: el sistema guardaba el `displayName` de Google y no pedía más datos. Las notificaciones (RF-13) y las citas (RF-14) mostraban ese nombre, que muchas veces es un apodo o el usuario del correo.

**Qué cambia.**
- En el registro, el **dueño** escribe su **nombre completo** (obligatorio, 3–60 caracteres, prellenado con el nombre de Google y editable) y su **teléfono** (10 dígitos). Se guardan en `users/{uid}.nombre` y `users/{uid}.telefono`, y la Edge Function `completar-registro` los valida igual que la app.
- **Una sola fuente del nombre visible:** `AppUser.nombreVisible` (`nombre` → nombre de Google → "Usuario"; nunca el correo) y `displayNameProvider`. Para una **clínica** el nombre visible es siempre el comercial (`clinics/{id}.nombre`). En el servidor, `nombreVisible()` en `supabase/functions/_shared/nombres.ts`, con las mismas reglas.
- Las citas copian `ownerNombre` con ese nombre, y las notificaciones lo heredan de la cita. La vinculación de pacientes (`vincular-mascota`) devuelve `duenoNombre` con ese nombre.
- El dueño edita su nombre y teléfono en **Perfil → Editar perfil**.
- **Usuarios registrados antes del cambio:** al iniciar sesión, un dueño sin `nombre` va a la pantalla obligatoria **"Completa tu perfil"** (nombre y teléfono, ambos obligatorios) antes de cualquier otra pantalla. No hace falta un script de migración.
- **Copias históricas:** si el dueño cambia su nombre, las citas y los pacientes ya creados conservan el nombre de cuando se crearon (decisión del equipo).

**Por qué.** Las clínicas recibían solicitudes y notificaciones con nombres de cuentas de Google o correos, y no sabían quién era el cliente.

**Compatibilidad.** Un APK anterior al cambio ya no puede registrar dueños: la Edge Function responde "Actualiza la app para completar tu registro".

---

## Cambio 2 — Disponibilidad automática según el horario

**Qué decía el RF.** RF-06 pedía que la clínica marcara franja por franja, día por día, cuáles estaban disponibles y para qué servicio. Sin ese trabajo diario, la clínica no recibía citas. RF-04 tenía un solo horario (`horarioBase`) para todos los días.

**Qué cambia.**
- **Horario semanal** en el perfil de atención (RF-04): por día, abierto o cerrado, apertura, cierre y descanso opcional. Además, duración de la franja (15/30/60 min), hasta cuántos días antes se puede reservar (30 por defecto) y la anticipación mínima (2 horas por defecto). `clinics.horarioSemanal` y `clinics.reservas` reemplazan a `horarioBase`.
- **Disponible por defecto:** cualquier franja dentro del horario sirve para cualquier servicio activo, salvo que tenga una cita pendiente o confirmada, la clínica la haya bloqueado, o el servicio no alcance a terminar antes del cierre o del descanso. Un servicio de 60 min con franjas de 30 aparta 2 franjas.
- **La agenda (RF-06) es para excepciones:** bloquear una franja, un rango o el día completo (con motivo opcional) y abrir horario extra. Muestra los **festivos de Colombia** de los próximos 90 días para bloquearlos con un toque. Se calculan en la app (fechas fijas, Ley Emiliani y Pascua) sin depender de una API.
- **Una sola lógica de disponibilidad** en hora de Colombia: `Availability` (`lib/core/domain/availability.dart`) en la app y `disponibilidad.ts` en la Edge Function `citas`. Las dos pasan los mismos casos de `test/fixtures/disponibilidad.json`.
- **Franjas creadas solo al reservar:** `slots/{fecha}_{hora}` es el candado de la transacción de `solicitar`, que crea o actualiza todas las franjas que ocupa el servicio en un solo commit. Se descartó generar franjas por adelantado con una tarea programada: crearía cientos de documentos por clínica, habría que regenerarlos con cada cambio de horario y quedarían ventanas desactualizadas.
- **Cambio de horario con citas existentes:** la app lista las citas que quedan por fuera y permite guardar igual. Las citas se mantienen y el horario nuevo solo aplica a reservas nuevas (decisión del equipo).
- **Migración:** `npm run migrar-horario -- --aplicar` (en `functions/`) convierte `horarioBase` en `horarioSemanal` con todos los días abiertos con el mismo horario (decisión del equipo), así nada cambia para las clínicas existentes. Mientras no se ejecute, la app y el servidor leen `horarioBase` de la misma forma.

**Por qué.** Marcar franjas a diario era demasiado trabajo para las clínicas, y una clínica que no lo hacía quedaba sin citas.

**Límite técnico.** Las reglas de Firestore solo validan la **estructura** de `horarioSemanal`: comparar las 28 horas de la semana supera el máximo de 1000 expresiones por evaluación. El formato y la coherencia de las horas los validan la app (`WeeklySchedule.validate`) y el servidor, que trata como cerrado un día con horas inválidas.

---

## Cambio 3 — Accesibilidad y modo oscuro

**Qué decían los RF.** Nada sobre accesibilidad: solo los colores de los mockups, algunos por debajo del contraste mínimo (por ejemplo el texto gris claro sobre el fondo morado claro: 3.95:1).

**Qué cambia.** Guía completa en [accesibilidad.md](accesibilidad.md).
- Se mantiene el diseño de los mockups como **tema claro**, con los colores que no cumplían oscurecidos lo justo para llegar a 4.5:1.
- **Modo oscuro** y **alto contraste** (claro u oscuro) en Perfil → Accesibilidad, junto con el tamaño de texto (100–150 %, combinado con el del sistema hasta 200 %) y "Reducir animaciones". Se guardan en el teléfono. "Sistema" sigue al tema de Android.
- `AppColors` lee la **paleta activa** (antes eran constantes): así el modo oscuro cubre toda la app, también los widgets de los plugins. Por eso `AppColors` ya no se puede usar dentro de `const`.
- Lector de pantalla: etiquetas en botones de ícono, fotos ("Foto de Luna"), flechas del calendario, estados anunciados ("9:30 a. m., disponible", "Estado: Confirmada"); el SOS se anuncia primero en el encabezado.
- Áreas táctiles de 48 dp, estados con ícono y texto (no solo color), pantallas que se desplazan con texto grande.
- Pruebas automáticas en las pantallas principales: `androidTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline` y texto al 200 % sin desbordes; contraste de las 4 paletas.

**Por qué.** El equipo quiere que la app sea usable con TalkBack, texto grande, baja visión o daltonismo, y que ofrezca modo oscuro sin perder el diseño.

**Límites.** El encabezado morado crece solo hasta 130 % con el texto grande (logo e íconos); el resto de la app llega a 200 %. table_calendar no etiqueta sus flechas ni los huecos de otros meses: se reemplazaron por botones propios y celdas vacías con nombre.

## Cambio 4 — Mapa con todas las veterinarias y "Aliados Mascoti"

**Qué decían los RF.** RF-09 mostraba solo las clínicas registradas en Mascoti, en un radio fijo alrededor del usuario, con Google Maps y Google Places.

**Qué cambia.**
- El mapa muestra también las **veterinarias que aún no usan Mascoti**, tomadas de **OpenStreetMap** (`amenity=veterinary`) por la Edge Function `veterinarias-cercanas`, que consulta la API Overpass. Es gratis y no necesita cuenta de Google Cloud (el equipo no tiene).
- **Aliados Mascoti:** círculo morado con huella (rojo SOS si atiende emergencias) y el distintivo "Aliado Mascoti" en la lista, la tarjeta y el perfil. **Otras veterinarias:** círculo gris más pequeño con cruz médica. Se distinguen por forma y tamaño, no solo por color. Hay una leyenda bajo el mapa y el lector de pantalla dice "Aliado Mascoti: …" o "Veterinaria sin Mascoti: …".
- La tarjeta de una veterinaria no aliada muestra nombre, dirección, distancia, horario (traducido de OSM: "Lu-Vi 8:00 a. m.–6:00 p. m."), teléfono, "Cómo llegar" y "Llamar" (solo si OSM tiene el teléfono), y el aviso "Esta veterinaria aún no usa Mascoti: no tiene citas ni servicios en la app." **No tiene "Agendar"** ni servicios.
- **Recarga automática al mover el mapa** (decisión del equipo): 0,7 s después de mover o hacer zoom se buscan aliados y otras veterinarias en el área visible. El chip de distancia fija el zoom inicial.
- Chip **"Solo aliados"**. Los filtros de especie, servicio y "24 horas" solo existen para los aliados: con ellos activos las otras veterinarias se ocultan y se explica con un aviso.
- **Sin duplicados:** una clínica aliada que también está en OSM aparece una sola vez, como aliada. Son la misma si la clínica tiene ese `osmId` (lo pone `npm run vincular-osm`) o, sin él, si están a menos de 50 m y el nombre se parece (≥ 0,5 de palabras en común, sin contar "clínica", "veterinaria", etc.). Dos veterinarias vecinas con nombres distintos no se unen.
- "Abierto/Cerrado" del directorio usa ahora el horario semanal del Cambio 2 en hora de Colombia (antes, `horarioBase` en la hora del teléfono).

**Cuidado del servicio gratuito.** Los resultados se guardan en Postgres de Supabase por cuadros de ~5 km. Los servidores públicos de Overpass a veces tardan más de 40 s (lo comprobamos al probar), así que:
- **Precarga** (tarea `veterinarias-osm` de `tareas-programadas`, cada 2 h, en segundo plano): renueva los cuadros de más de 20 h, los "pendientes" y los alrededores (~10 km) de las clínicas activas y de las 15 ciudades principales, con una consulta por bloque de ~20 km y hasta 110 s por vuelta; lo que no alcanza sigue en la siguiente.
- **Al abrir el mapa** se sirve la caché aunque esté vieja. Solo los cuadros que nunca se han cargado van a Overpass (hasta ~50 s; la app espera 65 s). Si Overpass falla, quedan "pendientes" para la precarga y se responde con lo que haya; si no hay nada, "No se pudieron cargar otras veterinarias." con "Reintentar".
- **Respaldo con Photon** (el buscador de direcciones, mismos datos de OSM, sin llave): si Overpass falla, se busca "veterinaria", "veterinario", "vet", "pet" y "mascotas" con el filtro `amenity=veterinary`. Trae menos (en Medellín, 27 de 51, y sin teléfono ni horario), así que se guarda como vencido y la precarga lo reemplaza con Overpass cuando vuelva. En la precarga solo llena cuadros sin datos, uno por uno.
- Límite de 60 consultas por usuario por hora y áreas de máximo 30 km de lado ("Acerca el mapa para ver otras veterinarias."). Servidores de Overpass: `overpass-api.de` y `maps.mail.ru` (`overpass.kumi.systems` se quitó: cuando falla no responde y se come el plazo).

**Por qué.** El dueño quiere ver todas las veterinarias de su zona, sobre todo en una urgencia, aunque no usen Mascoti; y la distinción "Aliado Mascoti" muestra a las clínicas el valor de registrarse.

**Límites.** Los datos de OSM los mantiene la comunidad: pueden faltar veterinarias o tener datos viejos (la tarjeta dice "Datos de OpenStreetMap"). El SOS (RF-10) usa `nearbyVetPlacesProvider`, `VetMatching` y `ExternalLinks` del core para mostrar también las no aliadas.

---

## Cambio 5 — Pagos de la tienda con Wompi Sandbox

> **Actualización (23/11/2026): por ahora no hay pasarela.** El equipo decidió manejar **pagos ficticios** dentro de la app y dejar la integración con Wompi lista para activarla después. `crear-pedido` usa la pasarela del secreto `PASARELA_PAGO` (vacío = `simulada`): con la simulada no devuelve enlace de pago y la app abre la pantalla "Pagar pedido" (`/tienda/pedidos/:id/pagar`), con el aviso "Pago de prueba: no se cobra dinero real" y los botones **Pagar** y **Simular pago rechazado**. La Edge Function `pagar-pedido-simulado` (solo el dueño, pedido `pendiente_pago` sin vencer y creado con la simulada) registra el resultado con la MISMA lógica que el webhook (`registrarPago`): stock, `agotado`, carrito y avisos. Todo lo de abajo sobre Wompi sigue implementado y probado; para activarlo: `supabase secrets set PASARELA_PAGO=wompi` más sus llaves (ver `configuracion-inicial.md`, C5). Otra pasarela futura implementa la interfaz `Pasarela` de `supabase/functions/_shared/pasarela.ts`.

**Qué decían los RF.** RF-12: el dueño paga (tarjeta guardada o nueva), y "al recibir confirmación de pago exitoso" se crea `orders` con `estado: 'confirmado'` y se descuenta el stock; pago rechazado → "Tu pago no pudo ser procesado". RF-07: un trigger pone `agotado` cuando el stock llega a 0. No decían qué pasa con el stock mientras el dueño paga, ni cómo cancela la clínica un pedido pagado.

**Qué cambia.**
- **Wompi Web Checkout en sandbox, sin tarjetas guardadas.** La app nunca ve la tarjeta: abre el checkout de Wompi en un WebView. La firma de integridad (SHA-256) la calcula la Edge Function `crear-pedido`; el secreto nunca está en la app.
- **El pedido se crea ANTES de pagar**, como `pendiente_pago`, con el total calculado en el servidor con los precios de Firestore, y **aparta el stock 15 minutos** (`products.stockReservado`). El checkout expira a la misma hora (`expiration-time`). Así dos personas no pagan la última unidad: de dos compras simultáneas, solo una logra apartarla (la otra recibe "Collar ya no tiene unidades disponibles" o "Solo quedan 2 unidades de X").
- **El webhook de Wompi (`webhook-wompi`) es la única fuente de verdad del pago.** Verifica la firma del evento, la referencia y el monto; es idempotente. Aprobado → `pagado`, stock descontado (y `agotado` si llega a 0, en lugar del trigger), carrito vaciado, avisos "Pago aprobado" (dueño) y "Nuevo pedido" (clínica). Rechazado, anulado o con error → `pago_rechazado`, se libera la reserva, el carrito se mantiene.
- **Estados del pedido** (reemplazan `confirmado/preparando/entregado/cancelado`): `pendiente_pago → pagado | pago_rechazado | expirado`; `pagado → preparando → listo` (recoger) `o enviado` (domicilio) `→ entregado`; la clínica cancela `pagado` o `preparando` con motivo. La tarea programada expira cada 10 min los pendientes de más de 15 min.
- **Un carrito, una clínica.** Cada pedido es de una sola clínica (cada una prepara y entrega lo suyo). Al agregar un producto de otra clínica la app pregunta "Tu carrito tiene productos de otra clínica. ¿Vaciarlo?".
- **Límite:** 3 pedidos pendientes de pago por dueño; volver a "Confirmar compra" con el mismo carrito reutiliza el pedido pendiente.

**Reembolsos: fuera de alcance.** Si la clínica cancela un pedido pagado, el stock vuelve y el dueño recibe "Tu pedido fue cancelado: <motivo>. La clínica se comunicará contigo para el reembolso". Lo mismo si Wompi aprueba un pago de un pedido que ya no estaba pendiente — expirado, reemplazado o con un intento rechazado antes en el mismo checkout (`pagoTardio`): el pedido no revive (el stock ya se liberó) y se avisa al dueño. **La app no devuelve el dinero**: no hay anulaciones ni reembolsos con la API de Wompi (en sandbox no mueve dinero real). Si el producto sale a producción, hay que definir quién recibe el dinero (cuenta de Wompi de Mascoti o de cada clínica) y agregar el reembolso.

**Por qué.** Sin reserva, dos dueños podían pagar la misma última unidad y uno quedaba sin producto pero con el cobro hecho. Calcular el total y confirmar el pago en el servidor evita que una app modificada pague menos o marque un pedido como pagado.

**Límites.** Los datos de prueba de Wompi solo funcionan en sandbox. Si Wompi tarda en avisar (reintenta a los 30 min, 3 h y 24 h), el pedido puede expirar antes: queda como pago tardío.

---

## RF-10 — Decisiones del SOS

Decisiones de la semana 7 al construir el SOS (no son un cambio de alcance numerado; ajustan el RF-10).

- **Sin confirmación de 3 segundos.** El RF pedía un diálogo con cuenta regresiva antes de buscar. Abrir la pantalla no llama a nadie (la llamada exige tocar "Llamar"), así que un toque accidental no tiene costo, y la espera retrasaría a alguien con prisa.
- **Favoritas = "Tus clínicas".** La app no tiene clínicas favoritas: se usan las de las citas anteriores del dueño (como en reservas y tienda). Se guardan en el teléfono cada vez que se abre el SOS con conexión, junto con las últimas veterinarias mostradas en el mapa o en el SOS (`SavedClinicsStore`, `shared_preferences`).
- **Sin ubicación:** se muestran esas clínicas guardadas con "Activar ubicación" (el RF pedía un listado por la ciudad del perfil, pero el perfil no tiene ciudad). Si no hay nada guardado, se explica cómo verlas; la pantalla nunca queda vacía.
- **Orden:** aliadas con `atencionEmergencias`, luego veterinarias de OpenStreetMap con horario "24/7", luego las demás cercanas; cada grupo por distancia, hasta 15. Las aliadas se buscan de 10 en 10 km hasta tener 3 o llegar a 50 km; las de OpenStreetMap en un cuadro de 20 km.
- **Auditoría** con ubicación aproximada (~1 km), sin bloquear la pantalla.
- **Lector de pantalla:** el botón del encabezado se anuncia "Emergencia, botón" (antes "SOS: emergencia veterinaria") y la primera acción de la pantalla es "Llamar a" la clínica más cercana.
## Cambio 6 — Asistente virtual (RF-11) fuera de la versión 1.0

**Qué decía el RF.** RF-11 pedía un asistente virtual (chatbot) que respondiera preguntas frecuentes y orientara al dueño, con Dialogflow como opción.

**Qué cambia.** RF-11 **no entra en la versión 1.0** (entrega del 27 de noviembre de 2026). No hay plugin, pantalla, botón ni ruta del asistente en la app; el plan ya lo tenía como primer candidato a recorte si faltaba tiempo (`docs/plan.md`, "Si hay retraso").

**Por qué.** Por tiempo: la última semana se dedicó a cerrar la tienda (RF-07, RF-12), la placa QR (RF-17) y el carnet (RF-18), y a estabilizar la app. Un asistente a medias daría respuestas pobres en temas de salud de las mascotas.

**Cómo agregarlo después, sin tocar el núcleo.** Por la arquitectura microkernel basta con:
1. Crear `lib/plugins/chatbot/` con un `ChatbotPlugin` que implemente `MascotiPlugin` (rutas bajo `/chatbot`, pestaña o enlace de perfil para el rol `dueno`).
2. Registrarlo con una línea en `lib/core/kernel/plugin_manifest.dart`.
3. Empezar con preguntas frecuentes locales (árbol de decisión en Dart); si se usa Dialogflow, sus llaves van en una Edge Function como secretos, nunca en la app.

## Cambio 7 — Certificado de viaje (RF-18) fuera de alcance

**Qué decía el RF.** RF-18 pedía dos documentos: el carnet de vacunación y un certificado de viaje que bloqueara la generación si faltaba un requisito ("No se puede emitir el certificado: falta vacuna antirrábica vigente"), con QR de verificación, firma o sello de la clínica y vista previa con "Descargar", "Compartir" e "Imprimir".

**Qué cambia.** En la versión 1.0 solo se genera el **carnet de vacunas**:
- La Edge Function `generar-carnet` (solo el dueño) arma un PDF de 1 a 2 páginas con `pdf-lib`: nombre Mascoti en morado, datos de la mascota, tabla de **todas** las vacunas de su historial (de la más antigua a la más reciente, con lote, próxima dosis y clínica), fecha de emisión en hora de Colombia y el aviso "Documento informativo generado por Mascoti".
- Si no hay vacunas, el PDF lo dice (no se bloquea). Si no caben en 2 páginas, van las más recientes y una fila "y N vacunas anteriores más en el historial de Mascoti".
- Se guarda en el bucket privado `documentos` y se entrega un enlace firmado de 15 minutos. La app lo abre en el visor de PDF del teléfono (que permite descargarlo e imprimirlo) y lo comparte con `share_plus`.

**Fuera de alcance:** certificado de viaje, validación de requisitos regulatorios, QR de verificación de autenticidad y firma o sello digital de la clínica. El carnet es **informativo**, no un documento oficial.

**Por qué.** Los requisitos de viaje cambian según el destino y la aerolínea, y un certificado oficial requiere la firma de un médico veterinario: Mascoti no puede emitirlo de forma responsable en la última semana. El carnet cubre lo que el dueño más necesita (llevar el historial de vacunas a otra clínica o compartirlo).

**Cómo agregarlo después.** Otra Edge Function (p. ej. `generar-certificado`) que reutilice `_shared/carnet.ts` (lectura de vacunas y dibujo con `pdf-lib`), y una tarjeta más en la pestaña "Documentos".

## Cambio 8 — El dueño registra las vacunas de su mascota

**Qué decía el RF.** RF-08 y RF-18: las vacunas solo las registra una clínica en el historial médico, y el recordatorio de la próxima dosis (RF-13) sale de esos registros.

**Qué cambia.** El dueño también puede registrar vacunas (pedido del equipo en la prueba de humo del 29 de noviembre): personas que llegan a Mascoti con mascotas ya vacunadas, o que vacunan fuera de una clínica aliada, usan la app como control y recordatorio sin depender de una veterinaria.
- Nueva pestaña **"Vacunas"** en la ficha de la mascota: junta las vacunas del dueño (agregar, corregir, eliminar) con las que aplicaron las clínicas (solo lectura, "Aplicada en …"). Cada una muestra la fecha, la próxima dosis y el estado con ícono y texto: "Al día", "Próxima dosis pronto" (30 días o menos), "Dosis vencida" o "Sin refuerzo".
- Formulario: nombre (2–80), fecha de aplicación (no futura), "¿Cada cuánto se repite?" (no se repite, cada 1, 2, 3 o 6 meses, cada año, cada 2 o 3 años) y notas (≤ 200). La app calcula la próxima dosis (fecha + meses, sin pasarse del último día del mes).
- Datos: `pets/{petId}/vacunasDueno/{id}` y, si se repite, `vacunasProgramadas/dueno_{id}` en el mismo lote. La tarea diaria `recordatorios-diarios` ya avisa con esos documentos: **no cambió**.
- El carnet PDF (`generar-carnet`) incluye estas vacunas con lote "—" y "Registrada por el dueño" en la columna Clínica.

**Seguridad.** Solo el dueño de la mascota lee y escribe `vacunasDueno` (las clínicas no). El recordatorio del dueño debe coincidir con su vacuna después del lote (nombre y próxima dosis), y el dueño no puede tocar los recordatorios que creó una clínica. Pruebas: `functions/test/vacunas_dueno.rules.test.ts`.

**Desplegar:** reglas de Firestore y la Edge Function `generar-carnet`.

## Cambio 9 — Ciudad en el perfil del dueño para el mapa sin ubicación

**Qué decía el RF.** RF-09 centra el mapa en la ubicación del teléfono; sin permiso, el dueño busca una dirección o ciudad a mano cada vez.

**Qué cambia.** En "Editar perfil" el dueño puede guardar su **ciudad** (opcional, con el buscador de direcciones de OpenStreetMap; se puede quitar). Sin la ubicación del teléfono (permiso negado o GPS apagado):
- El **mapa** busca alrededor de la ciudad y lo dice ("Cerca de: Medellín, …"), con el botón "Usar mi ubicación". Con ubicación, manda el GPS.
- La **tienda**, al elegir clínica, muestra "En tu ciudad": las aliadas a 10 km del centro de la ciudad, sin pedir la ubicación.
- "Cómo llegar" sigue disponible: abre la app de mapas del teléfono, que calcula la ruta por su cuenta.

**Datos.** `users/{uid}.ciudad = {nombre, lat, lng}` (antes el campo estaba permitido pero sin uso ni validación). Las reglas validan nombre de 2–160 caracteres y coordenadas en rango, o que no exista.

**Desplegar:** reglas de Firestore.


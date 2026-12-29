# Pagos, payouts y disputas en sistemas abiertos al público

Carga desde Fases 5-6 cuando el flujo mueve dinero: cobros, billeteras, créditos, reembolsos, contracargos, payouts a vendedores o conciliación. No es asesoría legal ni contable; valida contratos, país y PSP con especialistas.

**Principio:** cobrar, entregar y retirar son decisiones independientes. Una compra legítima no valida un destino bancario nuevo; verificar al vendedor no autentica al comprador. Una captura exitosa no elimina el riesgo posterior de contracargo o devolución.

**Fuentes:** los enlaces a proveedores son ejemplos consultados el 2026-12-28, no obligaciones universales; capacidades, plazos y contratos varían por país, plan y cuenta. Confirma el contrato vigente antes de aplicarlos y trata los umbrales/plazos como hipótesis a calibrar.

## 1. Mapa de exposición

| Superficie | Escenario y señal | Decisión de diseño |
|---|---|---|
| Tarjeta única / alta | Pruebas masivas, rechazos por BIN, tarjetas robadas | Limitar altas y microcargos antes del PSP; revisar entrega de bienes revendibles; no vetar todo un BIN |
| Wallet | Cuenta tomada o cargo disputado | Verificar con PSP y política del medio subyacente; desbloqueo no prueba titularidad bancaria |
| Transferencia / pago móvil local | Imagen reutilizada, referencia ambigua, tercero | Cotejar receptor, ID bancario, importe, moneda y fecha valor; si hay duda, revisión humana; nunca acreditar por OCR/SMS |
| Pago asíncrono | Éxito tras expiración o segundo pago | Consultar; registrar excedente sin repetir entrega; resolver por canal original |
| Trial / recurrencia | Granjas, conversión inesperada, cobro tras baja | Limitar bonos vinculados; registrar consentimiento, precio, cadencia y baja; avisar antes de convertir; separar alta y facturas |
| Marketplace | Autocompra, triangulación pagador-destinatario-vendedor, mula | Revisar primeras ventas y retiro, entrega, concentración de destinos y circularidad; pagar solo lo devengado |
| Propinas/regalos | Muchos emisores → un receptor → retiro rápido | Limitar por emisor, receptor y pareja; diferir redención riesgosa; excluir autorregalos de bonos |
| Reembolso/disputa | Doble crédito o desconocimiento familiar | Serializar por cargo; mostrar descriptor, recibo y uso; no presumir mala fe |
| Créditos internos | Doble gasto o conversión de bonos | Rastrear lotes y consumo; sin transferencia ni retiro por defecto; revertir remanente; registrar exposición consumida |
| Cripto (opcional) | Red errónea, reorganización, dirección sustituida | Solo con PSP/proveedor habilitado: validar red, activo, destino, transacción, índice, finalidad y política de reorganizaciones con el proveedor; sin claves propias, confirmaciones universales ni devoluciones por chat |

## 2. Ciclo de vida: estados independientes

No fuerces todas las fases ni ordenes por llegada de eventos; una disputa puede preceder al payout. Guarda fecha efectiva, recepción, fuente y versión.

| Eje | Transiciones orientativas | Autoridad / condición |
|---|---|---|
| Intención / declaración | creada → declarada o expirada | Servidor congela lo esperado; el usuario solo informa lo declarado. La observación bancaria existe aunque nadie declare |
| Intento de cobro | iniciado → requiere acción / procesando → autorizado → capturado; alternativas: fallido, cancelado, expirado | PSP confirma. Autorizar reserva capacidad de cobro, no acredita saldo. Capturar solo el remanente autorizado antes del vencimiento |
| Movimiento externo | observado → liquidado; ajustes posteriores | Informe del PSP/banco identifica el movimiento financiero. Para abonos directos, confirmación bancaria sin inventar captura |
| Conciliación | sin cotejar → parcial / diferencia / conciliado | Proceso independiente compara esperado, observado y libro; un ajuste abre otra partida |
| Entrega | pendiente → retenida / liberada → ejecutada | Política del producto + pago suficiente + ausencia de bloqueo; revalidar al ejecutar; deduplicar por prestación |
| Derecho del vendedor | pendiente → disponible / retenido / reserva → comprometido → pagado | Verificar disponibilidad real en PSP, conciliación, entrega, identidad y exposición; cada fracción ocupa un solo saldo |
| Payout | solicitado → aprobado → en envío → enviado → confirmado; ramas: rechazado, incierto, devuelto | Confirmar por fuente externa; un débito inicial no prueba recepción; registrar devolución posterior aparte |
| Posventa | reembolso pendiente → exitoso/fallido; disputa abierta → aceptada/defendida → ganada/perdida | Registrar débitos y restituciones cuando ocurran; no reescribir la captura |

Fuentes primarias: Stripe documenta captura diferida y confirmación asíncrona ([place a hold](https://docs.stripe.com/payments/place-a-hold-on-a-payment-method), [fulfillment](https://docs.stripe.com/checkout/fulfillment?ui=full-page)); Adyen distingue débito de devolución posterior del banco receptor ([payout lifecycle](https://docs.adyen.com/payouts/payout-service/payout-lifecycle/)). Verifica siempre el contrato vigente del proveedor.

**Evidencia por efecto (no confundir):**
- **Captura verificada:** puede habilitar acceso digital revocable con exposición acotada; no acredita fondos disponibles ni autoriza retiro.
- **Conciliación:** evidencia independiente de que el movimiento corresponde al cargo/obligación; exigirla antes de bienes o servicios irreversibles.
- **Disponibilidad contable:** saldo liberado tras plazos, reservas o reglas contractuales; no equivale todavía a permiso de pago.
- **Autorización de retiro:** permiso efectivo para enviar fondos a un beneficiario versionado; requiere identidad/destino vigentes, ausencia de holds y doble control si aplica.

Ante duda, muestra próxima consulta; no pidas otro pago. Registra todo débito externo real aunque exceda el saldo: la restricción impide nuevas salidas voluntarias, no oculta el déficit sobrevenido.

## 3. Idempotencia y recuperación de errores

1. **Antes de enviar:** autoriza actor/recurso; persiste comando, clave, huella canónica y orden atómicamente. Misma clave + mismos datos → resultado; otros datos → conflicto. Bloquea obligación y descuenta intentos en vuelo aunque cambien las claves.
2. **Al enviar:** usa la misma clave externa para el mismo efecto. Si hay timeout o caída tras enviar, marca **INCIERTO** y mantén el compromiso; consulta por ID/referencia, busca evento e informe. Solo repite si el contrato garantiza deduplicación vigente o confirmaste no ejecución. Sin certeza, escala al PSP; nunca pruebes otro proveedor a ciegas. La ventana de idempotencia del PSP no es tu historial local ([Stripe idempotency](https://docs.stripe.com/api/idempotent_requests)).
3. **Al recibir:** verifica firma sobre los bytes requeridos antes de transformar, entorno, cuenta, vigencia y replay; rota secretos en gestor externo. Persiste evento mínimo en bandeja duradera antes de responder 2xx; si falla la persistencia, devuelve error reintentable. Un duplicado ya guardado se reconoce sin repetir efecto. Stripe exige cuerpo original y contempla duplicados/desorden ([webhooks](https://docs.stripe.com/webhooks)).
4. **Al procesar:** valida titular, moneda, importe y transición. Si hay contradicción, consulta estado/movimientos. No degrades por evento viejo ni ignores reversos. Deduplica, asienta, actualiza proyección y escribe salida atómicamente; consumidor idempotente, backoff con jitter y cola de fallos con dueño/alerta.
5. **Sin firma:** confirma por canal autenticado antes de mutar; recupera omisiones con cursor solapado; repara con guardas de API, sin editar saldo.

## 4. Controles de riesgo y confianza

- **Velocidad:** cuenta intentos, fallos, importes y cardinalidades en ventanas cortas/largas por cuenta, token/huella del PSP, dispositivo, IP, BIN y receptor. Combina señales globales y por comercio con contadores atómicos. Incluye registro de tarjetas, trials y donaciones. Aplica espera, desafío o bloqueo acotado sin revelar validación de tarjeta ([Stripe card testing](https://docs.stripe.com/risk/fraud/card-testing)).
- **3DS/SCA:** respeta autenticación reforzada aplicable antes de optimizar conversión; solicita 3DS adicional según riesgo (puede ser silencioso o interactivo). Registra resultado; no asumas traslado universal de responsabilidad ni prueba de entrega ([Stripe authentication](https://docs.stripe.com/payments/3d-secure/authentication-flow)). Mide abandono, aprobación y pérdida por cohorte.
- **Política explicable:** primero guardas duras (firma, permiso, saldo, mandato); luego señales versionadas con razón/contribución y resultado posterior. Las listas de permiso/bloqueo llevan alcance, evidencia, dueño, caducidad, revisión y apelación; ninguna excepción anula guardas duras.
- **Hipótesis inicial:** simular desafío con ≥5 instrumentos por dispositivo en 10 min; calibrar en sombra por segmento. Una IP, BIN o domicilio compartido no prueba fraude.
- **Salida e identidad:** navegación sin documentos innecesarios; compra con verificación proporcional; antes de habilitar ventas/retiros comprueba requisitos vigentes de persona (KYC), empresa (KYB), representantes, beneficiarios y cuenta destino mediante PSP. Niveles internos nunca aplazan requisitos obligatorios; varían por país/perfil ([Stripe Connect verification](https://docs.stripe.com/connect/identity-verification)).
- **Colusión y mulas:** si vendedores nuevos comparten destino y se compran entre sí, verifica entrega independiente y relación económica; suspende incentivos dudosos y escala a cumplimiento; descarta tiendas del mismo grupo legítimo.
- **Retención:** separa entrega, retiro, reserva contractual y hold de riesgo. Comunica motivo, importe afectado, inicio, revisión, vencimiento y apelación; libera automáticamente solo la reserva contractual; el hold de riesgo nunca se convierte en aprobación al vencer: revisa al vencer y escala antes con justificación y nueva comunicación, sin renovar en silencio. Las reservas de vendedor solo mediante función autorizada del PSP y contrato; su disponibilidad varía por país/plan y puede requerir habilitación previa: no asumas automatización universal ([Stripe reserves](https://docs.stripe.com/connect/connected-account-reserves)). Registra lotes con vencimiento y liberación automática; evita descontar dos veces.
- **Cambio de banco/credenciales:** exige autenticación reciente con factor previamente vinculado, verifica titularidad por proveedor y notifica solo por un canal anterior que siga siendo seguro y esté bajo control del titular; si hay duda (comprometido/reciclado/perdido), usa recuperación independiente y verificación adicional. Tras recuperación/reset MFA, revoca sesiones de riesgo, invalida aprobaciones y activa enfriamiento visible (la duración es hipótesis a calibrar; consultar saldo no se bloquea).
- **Doble control:** cambios bancarios y payouts manuales, excepcionales o de riesgo separan solicitante y aprobador; aprobación ligada a vendedor, importe, moneda, versión de destino y caducidad. En automatización ordinaria separa creación y autorización por política independiente, con doble aprobación de cambios. Si el contrato exige dos personas por retiro, no las sustituyas por software.
- **Carrera cambio vs envío:** serializa por vendedor; al despachar revalida versión y bloqueos, fija destino y comprueba compromiso único. Cambio primero → invalida orden; envío primero → no redirigir. Si el PSP usa destino mutable, impide cambios en tránsito o desactiva automatización.

## 5. Soporte, recuperación y controversias

1. **Contener:** si alegan pérdida del teléfono para cambiar banco y retirar, abre caso, pausa salidas y avisa solo si existe un canal previo seguro y bajo control del titular; si no, aplica recuperación independiente. Nunca pidas claves, OTP ni tarjeta. Usa factor previo o verificación con PSP y revisión separada; soporte no puede recuperar identidad y liberar fondos. Notificar no autoriza.
2. **Reembolsar:** verifica derecho, cargo y saldo reembolsable bajo bloqueo; cuenta parciales en curso y exitosas; excluye importes en disputa de la vía automática. Si coincide un reclamo, comprueba ambos movimientos antes de compensar. Stripe devuelve al instrumento original y advierte del doble crédito ([refunds](https://docs.stripe.com/refunds)); si falla, sigue el procedimiento documentado del PSP, nunca una cuenta dictada por chat.
3. **Defender/aceptar disputa:** captura motivo, importe, fase, plazo externo y dueño; fija alerta previa. Acepta si procede; para representment presenta evidencia pertinente y legible: autenticación (desconocimiento), entrega/uso (no recepción), términos y cronología de baja (recurrencia), ID de devolución (crédito omitido). Revisa y guarda acuse antes del plazo ([Stripe disputes](https://docs.stripe.com/disputes/responding)). No fabriques evidencia ni interpretes una disputa perdida como fraude confirmado.
4. **Cerrar:** concilia principal y gastos, libera sobrantes, comunica motivo/acción/apelación independiente; corrige etiquetas/restricciones sin borrar hechos.

## 6. Libro, dinero exacto y conciliación

**Invariantes:** asientos publicados inmutables; debe = haber por moneda y entidad; corrige con asiento compensatorio enlazado; ninguna aplicación supera el movimiento ni la deuda pendiente; ninguna salida excede el disponible. Restricciones sobre sumas requieren bloqueo transaccional o actualización condicional, no solo índice único.

**Importes:** enteros en la unidad mínima configurada por moneda, operación y PSP; no asumas dos decimales ([Stripe currencies](https://docs.stripe.com/currencies)). Congela precio, descuentos, comisiones, impuestos, base, tipo de cambio, fuente, vigencia y regla de redondeo. Calcula con decimal exacto, asigna residuos por mayor resto con desempate estable; reembolsa contra la distribución original. Para cambio de divisa, dos piernas balanceadas con cuenta puente y diferencias explícitas.

### Sublibro operativo de ejemplo (unidades mínimas, sin impuestos)

| Hecho confirmado | Debe | Haber |
|---|---|---|
| Captura | Por cobrar al PSP 10 000 | Vendedor pendiente 9 000 + comisión diferida 1 000 |
| Liquidación en PSP | Saldo PSP 10 000 | Por cobrar al PSP 10 000 |
| Liberación parcial | Vendedor pendiente 9 000 | Disponible 8 000 + reserva 1 000 |
| Orden de retiro | Disponible 8 000 | Comprometido 8 000 |
| Débito externo del payout | Comprometido 8 000 | Saldo PSP 8 000 |
| Devolución bancaria confirmada | Saldo PSP 8 000 | Vendedor retenido 8 000 |

Fallo confirmado antes del débito: deshaz el compromiso una vez. Contracargo tras retiro: D disputa en investigación / H saldo PSP al débito; invierte al recuperar. Si se pierde, cancela investigación contra pérdida/garantía/derecho de cobro válido, sin segundo débito. Separa gastos.

### Cierre diario y diferencias

1. Corta por entidad, cuenta, moneda, zona horaria y fecha valor; importa informe con ID de lote, versión y control de integridad. Compara apertura + entradas − salidas ± ajustes con cierre por cuenta; distingue pendientes en tránsito.
2. Enlaza libro ↔ movimientos PSP ↔ lote neto ↔ extracto de la cuenta que corresponda. Desglosa bruto, tasas, impuestos, devoluciones, disputas, conversión y reservas. Para destinos de terceros sin extracto, usa confirmación disponible del PSP y explicita el límite; el reporte de payout automático de Stripe no equivale a fecha de recepción bancaria ([payout reconciliation](https://docs.stripe.com/reports/payout-reconciliation)).
3. Resuelve faltantes, duplicados, cortes y huérfanos por caso, importe, edad, dueño y plazo. Aísla lo dudoso, aprueba corrección y repite cotejo sin ajustes genéricos. Escala diferencias materiales y suspende la ruta afectada.

## 7. Registros y contratos mínimos

`scope` = entidad, comercio, entorno, PSP y cuenta derivados de configuración autenticada. Incluye ID, estado, versión, fechas, actor y correlación.

| Registros | Restricciones e índices esenciales |
|---|---|
| obligación, intento, mandato | U(comercio, factura, período); para compra única usar ID de compra no nulo. U(scope, intento externo) si existe. FK a condiciones congeladas y consentimiento |
| comando, bandeja de entrada, salida | U(ámbito, actor, operación, clave) + huella/resultado. U(scope, evento externo); U(agregado, versión, tipo, secuencia). Índice por estado y próximo intento |
| movimiento, aplicación, entrega | U(scope, ID movimiento financiero); U(movimiento, obligación) con importe; U(obligación, prestación, tramo). Si no hay división, U(movimiento) en aplicación |
| asiento, línea, saldo proyectado | U(ámbito, efecto económico, fase); FK al origen y compensado; líneas positivas con lado D/H; índice por titular, moneda, cuenta y fecha. Reconstruir proyección desde líneas |
| beneficiario, destino, aprobación, payout | U(vendedor, versión destino); token inmutable. U(orden, aprobador); impedir autoaprobación. U(scope, payout externo); índice por vendedor/estado |
| retención, reserva, riesgo, caso, evidencia | Motivo, política, dueño, importe, vencimiento y referencia protegida. U(scope, disputa externa); U(scope, reembolso externo); índices por estado/plazo y vencimiento |
| lote, partida, cotejo | U(scope, informe, versión, línea); enlaces con importes para muchos-a-muchos; diferencias abiertas por antigüedad |

**API ilustrativa:** `POST /intents`, `/captures`, `/refunds`, `/destinations`, `/payouts`, `/approvals`, `/appeals`; `GET /operations/{id}`; `POST /hooks/{provider}`. Autorización por objeto, clave idempotente en comandos, versión esperada en cambios sensibles; recalcula precios/pagos en servidor; devuelve ID, estado, siguiente acción y fecha de revisión; `202` para incierto con consulta, `409` para conflicto; no expongas motivos internos.

**Eventos:** `payment.observed`, `capture.confirmed`, `settlement.matched`, `hold.placed|released`, `destination.changed`, `payout.committed|returned`, `refund.confirmed`, `dispute.opened|closed`. Sobre mínimo: ID, tipo, versión de esquema, ámbito, agregado, versión local, origen, ID financiero si aplica, importe/moneda, fechas, correlación y causa. Dos eventos distintos pueden describir el mismo efecto: deduplica por movimiento, no por tipo de evento ni por cargo completo.

**Minimización:** checkout alojado o campos tokenizados; no almacenes PAN, CVV, secretos, OTP, documentos crudos ni cargas completas en libro, trazas, colas o tickets. PCI SSC prohíbe conservar CVV tras autorización incluso cifrado ([FAQ 1280](https://www.pcisecuritystandards.org/faqs/1280/)). Confirma alcance PCI con adquirente/especialista; no asumas exención por tokenizar ([Stripe security guide](https://docs.stripe.com/security/guide)).

## 8. Métricas, pruebas y lanzamiento

| Indicador | Definición operativa |
|---|---|
| Tasa de contracargo | Cargos distintos con contracargo / cargos capturados de la cohorte; medir también principal disputado / volumen capturado |
| Fraude confirmado | Importe validado como fraude / volumen capturado; documenta quién valida; separa sospecha, disputa comercial y ATO |
| Pérdida neta | Principal perdido una sola vez + gastos atribuibles − recuperaciones efectivas; muestra exposición abierta aparte y evita restar dos veces garantías |
| Retención y falsos positivos | Retiros retenidos / solicitados y por importe, duración p50/p95; FPR = legítimos restringidos / legítimos evaluados (muestra auditada, no solo apelantes) |
| Resolución y apelación | p50/p95 apertura→resolución, edad de abiertos, plazos vencidos; apelados/decisiones notificadas; revocaciones/apelaciones resueltas |
| Conciliación limpia | Lotes vencidos cuadrados sin ajuste manual / lotes esperados vencidos (incluye faltantes); diferencia absoluta por moneda y edad, no solo neto |
| Fricción | Compras completadas / iniciadas, abandono tras desafío, costo de revisión vs pérdida evitada estimada; sin causalidad sin comparación válida |

**Pruebas adversariales mínimas:** doble clic/claves distintas/timeout posterior a aceptar (una obligación, incierto no se reenvía; otra factura válida sí procede); firma falsa/replay/dos IDs para un movimiento (cero mutaciones por firma falsa, un efecto por movimiento; capturas parciales válidas se suman dentro del límite); éxito tardío/evento anterior/abono duplicado real (no degradar/duplicar entrega, aislar excedente); dos retiros simultáneos y cambio de banco durante aprobación (sin sobregiro ni redirección; aprobación obsoleta falla); devolución parcial concurrente con disputa y débito posterior al payout (sin doble crédito voluntario; registrar cada movimiento real); soporte intenta autoaprobar/cambiar comercio (denegar y auditar; segundo actor autorizado con datos intactos sí puede); red compartida/regalo legítimo/lote reimportado (no bloquear por IP o pagador distinto; reimportación idéntica no altera saldo).

**Etapas orientativas de adopción** (no redefinen las prioridades P0/P1/P2 ni el dictamen; eso se decide en Fase 2 y Fase 9 del skill):
- **Etapa 1 · Contener:** un medio con tokenización, confirmación externa, límites, permisos, idempotencia, libro, cierre diario y gestión de disputas. Antes de retirar: identidad, destino versionado, doble control, retenciones y pausa de emergencia. Inventaría rutas, reconstruye saldos contra extractos, aísla diferencias y exige pruebas críticas.
- **Etapa 2 · Operar:** automatizar cotejos, vencimientos, evidencia, alertas y apelaciones; comparar libros sin duplicar pagos; diferencias con dueño; evaluar reglas en sombra por pérdida y fricción.
- **Etapa 3 · Escalar:** vínculos, reservas por cohorte y modelos con etiquetas suficientes; ensayar caída del PSP y reversión a reglas seguras. No diferir controles críticos ya identificados.

**Decisiones que exigen abogado, contador y PSP** (no inventar): quién vende/recibe/debe fondos; licencias o prohibiciones; KYC/KYB, prevención de lavado, sanciones, privacidad, consentimiento recurrente, cancelación, retenciones, apelaciones, créditos redimibles y cripto. Contador: principal vs agente, reconocimiento, impuestos, comisiones, redondeo, moneda funcional, reservas, pérdidas, saldos negativos y créditos no usados. PSP/adquirente/banco: estados finales por medio, firma/reintentos, vigencia de idempotencia, IDs de conciliación, ventanas de captura/disputa, SCA/3DS, destino verificable, responsabilidad por déficit, reversos y capacidad contractual de reservar/pausar payouts. Sin garantía técnica, reduce alcance o exige revisión antes de mover valor.

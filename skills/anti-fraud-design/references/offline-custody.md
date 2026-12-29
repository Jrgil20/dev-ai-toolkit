# Operación desconectada, sincronización y custodia física

Carga desde Fase 7 solo cuando hay **captura local sin conexión** o **bienes físicos bajo custodia**. Un job puramente remoto, una cola asíncrona o una exportación diferida sin dispositivo desconectado se resuelven en Fases 3 y 8, no aquí. Si no aplica, marca N/A con motivo.

Los ejemplos de planta, recarga, seriales, plazos y comprobantes son ilustrativos, no requisitos de hardware ni obligaciones fiscales universales.

## 1. Frontera de confianza

| En el dispositivo / campo | Solo en servidor / planta |
|---|---|
| Consulta y captura local; verificación criptográfica con clave pública confiable | Autenticación/revocación vigente, asignación/ruta actual, versión, hold, conciliación del pago y estado del recurso |
| Cola local idempotente; estados «pendiente local» / «guardada aquí» | Confirmación (`SYNCED`/`ALREADY_SYNCED`), consumo único, cierre, inventario y evento fiscal/contable |
| Inspección visual, fotos/hashes, firmas o series declaradas | Prueba aceptada, transición terminal y efectos contables/físicos |
| Detección local de repetición (si hay copia confiable) | Consumo global del nonce/clave, detección de conflicto y reconciliación entre dispositivos |

**Regla:** una captura local es una **declaración pendiente**, no un acuse ni un permiso. Un indicador booleano, una firma de dispositivo o un estado local no sustituyen la validación del servidor. Un QR firmado autentica contenido, no la entrega física ni la intención de pago.

## 2. Captura y preparación

- Prepara la ruta/manifiesto con señal: incluye tenant, usuario/dispositivo, versión de asignación, elementos, claves públicas confiables, vencimiento orientativo y datos mínimos (sin PII innecesaria).
- Al abrir sin red, muestra explícitamente «ruta en caché» y última sincronización; si no hay caché, pide conexión y ofrece reintento (no prometas continuidad).
- Guarda en almacenamiento local particionado por tenant/sujeto; no guardes JWT/tokens, contraseñas, documentos ni QR completos que no hagan falta.
- No confíes en el reloj del dispositivo para vencimientos críticos; el servidor decide vigencia al sincronizar.
- Si el dispositivo se pierde o se revoca, la sesión y asignaciones se invalidan al reconectar; no prometas borrado remoto inmediato de lo que está offline.

## 3. Prueba de entrega / sincronización

Cada elemento de la cola debe tener una **clave idempotente estable** (generada una vez, no por reintento) y un payload canónico.

1. **Antes de confirmar localmente:** verifica que no estás reutilizando una clave ya consumida; si hay riesgo de doble captura, bloquea reentrada y conserva el borrador.
2. **Al sincronizar:** el servidor revalida sesión/rol, asignación vigente, versión, hold, estado, pago conciliado y prueba. Procesa cada elemento con savepoint/aislamiento: un elemento inválido no anula los válidos del lote.
3. **Replay idéntico** (misma clave, actor, recurso y contenido) devuelve el acuse previo sin repetir efectos; **clave nueva** sobre un hecho ya cerrado o **contenido distinto** es conflicto, no acuse automático.
4. **Rechazo estable** (no autorizado, hold, vencido, conflicto): saca el elemento de reintento automático, guarda motivo saneado y ofrece revisión; no reintentes en bucle.
5. **Incertidumbre** (timeout tras enviar): conserva la clave y reintenta con espera creciente + jitter; consulta estado antes de duplicar.
6. **Acuse:** solo marca confirmado cuando recibes `SYNCED`/`ALREADY_SYNCED` correspondiente a tu clave y recurso; un lote incompleto deja pendientes visibles.
7. **Conflicto offline:** si ya hubo entrega física y al sincronizar aparece un hold/revocación, **no borres ni reenvíes ni simules que no ocurrió**; registra la discrepancia y abre excepción supervisada.

## 4. Bienes físicos y custodia

- Libro de movimientos append-only por unidad/serial, con idempotency key (`offline_event_id`/equivalente) y estados explícitos (en planta, cargado, entregado, devuelto, mantenimiento, etc.).
- **Balance por custodio y período:** inventario inicial + entradas = entregas + devoluciones salientes + bajas justificadas + inventario final. Cualquier diferencia inexplicada abre caso y bloquea solo la reasignación afectada hasta arqueo independiente.
- Carga y entrega deben referenciar unidades/seriales válidos, capacidad y ruta; no aceptes cantidades negativas, seriales repetidos, unidades en mantenimiento ni devoluciones incompatibles con la operación (p. ej. venta nueva vs recarga).
- Alta de entrega y movimientos de inventario deben confirmarse en la misma transacción lógica (o con outbox/compensación); un cierre de entrega sin salida de inventario es una inconsistencia.
- **Muestreo independiente:** es una recomendación operativa a calibrar (no un porcentaje universal); verifica recepción/entrega en una muestra y en todas las disputas; registra resultado sin grabar conversaciones ni PII innecesaria.
- Para entregas o transferencias irreversibles de alto valor, exige autorización vigente en línea antes de transferir el bien; no apliques una excepción offline de piloto a esos casos. Si un alcance acotado admite desconexión para bajo valor, define límite, unidades, responsable y conciliación al retorno antes de recargar.

## 5. Conciliación y excepciones

- Cierra caja/ruta al final del día o turno; compara salidas, entregas, devoluciones y mermas; documenta diferencias con acta y responsable.
- Las diferencias no se “arreglan” ajustando stock o borrando movimientos: se registran como excepción y se corrigen con movimientos compensatorios autorizados.
- Si un elemento quedó pendiente >24 h sin acuse, alerta y escala; no lo descartes en silencio.
- Define qué hacer con pruebas tardías, asignaciones revocadas o dispositivos perdidos: revisión humana con evidencia, no reentrega automática.

## 6. Checklist y pruebas

- [ ] ¿La UI distingue «guardado en este teléfono» de «confirmado por el servidor»?
- [ ] ¿Hay una sola clave idempotente por intención/entrega y el replay no duplica cierre/fiscal/inventario?
- [ ] ¿El servidor revalida hold, versión, asignación y pago al sincronizar?
- [ ] ¿Un hold bloquea también la sincronización offline, y un conflicto no borra la evidencia?
- [ ] ¿El balance inicial + entradas = entregas + devoluciones + bajas + final?
- [ ] ¿Dos dispositivos desconectados no pueden cerrar dos veces la misma entrega? (el servidor acepta una y concilia la otra)
- [ ] ¿Un dispositivo perdido/revocado se bloquea al reconectar y la cola queda en cuarentena accesible solo tras reautenticación?
- [ ] ¿Los tests cubren lote mixto, replay, timeout incierto, doble captura y discrepancia física sin reentrega automática?

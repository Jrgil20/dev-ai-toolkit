# Barreras de datos, idempotencia y concurrencia

Carga desde Fase 3 cuando hay carreras, saldos, cupos, reintentos, eventos externos o más de una ruta hacia el mismo efecto. No prescribe un motor ni un esquema único.

## 1. Matriz de claves y ámbitos

| Concepto | Pregunta que responde | Ejemplo portable |
|---|---|---|
| Hecho de negocio | ¿Qué efecto ya ocurrió y no puede repetirse? | Un abono aplicado a un pedido; un cupón canjeado en una campaña; una entrega cerrada |
| Clave de idempotencia | ¿Esta solicitud ya se ejecutó? | `UNIQUE(ámbito, actor, operación, clave)` (el recurso y el digest canónico se guardan y comparan; misma clave con otro recurso debe dar `409 IDEMPOTENCY_CONFLICT`) |
| Unicidad de negocio | ¿Puede existir otro hecho igual aunque la clave cambie? | `UNIQUE(tenant, provider, external_id)`; `UNIQUE(tenant, campaign, account)` |
| Presupuesto / cupo | ¿Cuánto queda y quién lo consume? | Contador atómico por campaña/ventana/sujeto |
| Retención (hold) | ¿Qué efectos están bloqueados y hasta cuándo? | Fila de hold por objeto + estado/versión |
| Versión del objeto | ¿La decisión sigue vigente? | `version` esperada en aprobación/beneficiario |

**Regla:** la clave de reintento protege contra duplicados técnicos; la restricción de negocio protege contra abusos semánticos. Necesitas ambas. Un índice único de solicitud no impide dos solicitudes distintas que consiguen el mismo beneficio.

## 2. Idempotencia correcta

- Vincula la clave a **principal autorizado + ámbito + operación + recurso + digest canónico** del contenido normalizado (sin secretos). Guarda el recurso y el digest junto a la clave para poder compararlos; no busques solo por clave.
- Mismo ámbito/actor/operación/recurso/clave y mismo digest → devuelve el resultado previo autorizado, sin repetir efectos ni cargos; revalida permisos antes de responder (un replay no resucita permisos revocados).
- Misma clave pero cambia el recurso o el digest (contenido canónico) → `409 IDEMPOTENCY_CONFLICT`; no sobrescribas ni devuelvas el resultado de otro recurso.
- Conserva la garantía de negocio aunque expire el registro de respuestas; define TTL de respuesta y retención de claves críticas.
- No guardes en la respuesta en caché secretos ni documentos que no deban verse en un replay.
- En altas, cobros y reintentos con timeout: si el resultado es incierto, **consulta antes de repetir**; repetir a ciegas duplica cargos o entregas.

## 3. Reservas y consumo atómico

1. Bloquea en un orden determinista (por sujeto/tenant/recurso); el orden reduce el riesgo de deadlocks, pero no garantiza su ausencia: mide y maneja reintentos.
2. Revalida elegibilidad, cupo, saldo y holds dentro de la misma transacción.
3. **Operación inmediata:** reserva y consume en el mismo commit; nunca descuentes dos veces por reintento.
4. **Operación diferida (jobs, exportaciones, pagos asíncronos):** al aceptar, crea la reserva contra el presupuesto del período/cuota correspondiente (p. ej. día de aceptación). Al completar, convierte esa misma reserva en consumo **sin descontar de nuevo**. Ante fallo definitivo, libera exactamente esa reserva una sola vez. Ante resultado incierto/timeout, mantén el compromiso acotado y escala a conciliación; no recicies el cupo si el trabajo aún puede completarse. Un vencimiento local no acredita cancelación externa.
5. Si el recurso se comparte entre rutas (UI, API, lote, trabajo diferido, soporte), todas usan el mismo contador/registro de reservas y la misma guarda; una clave rotada no reinicia la cuota.
6. **Compensar no deshace lo irreversible:** una devolución/asiento compensatorio corrige el saldo, pero no desentrega un bien ni borra un efecto externo ya ejecutado; esos casos necesitan excepción y proceso humano.

**Prueba mínima:** con saldo 1 y dos solicitudes concurrentes con claves distintas, una gana y la otra recibe conflicto/agotado; con la misma clave y mismo contenido, ambas reciben el mismo resultado y hay un solo efecto. Para cuota diferida: aceptar dos trabajos con una plaza deja una reserva; completar convierte sin doble descuento; fallo definitivo libera una vez; timeout incierto no libera cupo hasta conciliar.

## 4. Estados, transiciones y terminales

- Escribe la máquina de estados como tabla: desde → hacia → autoridad → precondiciones → efectos.
- Usa `UPDATE ... WHERE id=? AND version=? AND status IN (...)` (o equivalente) y comprueba filas afectadas; no confíes en `SELECT` previo.
- Terminales (`DELIVERED`, `CANCELLED`, `REJECTED`, `CLOSED`) son inmutables salvo un adjunto permitido explícito (p. ej. número fiscal) y auditado.
- Separa **estado del recurso**, **estado de evidencia** (declarado/observado/conciliado) y **permiso de salida** (liberado/retenido); no los colapses en un solo enum.
- Cambios administrativos sensibles (destino, umbrales, roles, desbloqueos) exigen versión y, si aplica, doble control.

## 5. Retenciones (holds) transversales

- Un hold debe declarar: objeto, efectos bloqueados, motivo, dueño, plazo, versión y condición de liberación.
- Consulta holds activos en **todas** las rutas de salida (aprobación, asignación, carga, entrega, sincronización offline, job diferido, API, soporte). Ocultar el botón no es una barrera.
- El vencimiento del hold no autoriza por sí solo una operación que carece de evidencia; escala a revisión antes de vencer.
- Liberar exige evidencia nueva y, si es sensible, segunda persona sobre la versión vigente; si cambia el expediente, invalida aprobaciones anteriores.

## 6. Efectos externos e incertidumbre

No prometas atomicidad entre tu BD y un proveedor externo (PSP, banco, mensajería, blockchain):

1. Persiste intención + clave idempotente + estado `PENDING` antes de llamar.
2. Llama al proveedor con la misma clave externa si la admite; si el tiempo de espera vence, marca `INCIERTO`, no `FALLIDO`.
3. Consulta por ID/referencia o escucha eventos/webhooks firmados; si no hay certeza, escala a conciliación humana.
4. Registra la confirmación en transacción corta y encola la salida en outbox; el consumidor deduplica por evento/agregado y versión.
5. Reintentos con espera creciente y jitter; los eventos tardíos no degradan un estado confirmado; los reversos se registran como hechos nuevos vinculados.

## 7. Ledger de aplicación única

Cuando un movimiento externo puede financiar varios pedidos o beneficios:

- Tabla de **aplicaciones** con `UNIQUE(scope, external_movement_id)` si un movimiento solo puede aplicarse una vez; si el negocio admite división, `UNIQUE(scope, external_movement_id, target_id)` + control de suma ≤ importe del movimiento.
- Nunca borres movimientos; corrige con asientos compensatorios enlazados.
- Importes en enteros de la unidad mínima de la moneda; prohíbe floats; congela precio, comisión, impuesto y tasa.
- Un fallo posterior al commit de un archivo/lote no revierte pasos ya confirmados: cada efecto debe ser compensable y auditado.

## 8. Checklist rápido

- [ ] ¿Cada efecto tiene una restricción de negocio en BD, no solo un chequeo en aplicación?
- [ ] ¿La idempotencia cubre actor, recurso, contenido y revalidación de permisos?
- [ ] ¿Las operaciones inmediatas reservan y consumen atómicamente; las diferidas separan reserva, liquidación y liberación única, incluido el resultado incierto?
- [ ] ¿Los holds bloquean todas las rutas, incluidos jobs y offline?
- [ ] ¿Las llamadas externas inciertas se concilian antes de reintentar?
- [ ] ¿Los terminales son inmutables y las correcciones son compensaciones enlazadas?
- [ ] ¿Los tests incluyen concurrencia real con dos conexiones y control negativo al retirar la guarda?

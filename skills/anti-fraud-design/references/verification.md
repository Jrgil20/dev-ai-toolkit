# Verificación adversarial y evidencia de salida

Carga desde Fase 8 cuando hay invariantes P0, concurrencia, saldos, holds, evidencia externa o resultados contradictorios. No confundas el plan de pruebas con resultados ejecutados.

## 1. De invariante a prueba

Por cada `I` escribe un `T` con:

- **Preparación sintética:** datos mínimos, dos o más actores/tenants, estados previos; nunca PII real ni llamadas a personas/fondos reales.
- **Acción:** ruta concreta (UI/API/job/soporte/offline) y concurrencia si aplica.
- **Oráculo:** qué se observa (respuesta, estado en BD, conteo de efectos, asiento, evento, saldo) y qué valores son válidos.
- **Caso permitido comparable:** un usuario legítimo que se parece al abuso y debe poder completar la operación o recibir alternativa.
- **Control negativo:** en un modelo/fixture aislado con la garantía ausente, el mismo oráculo debe **detectar la infracción**; al restablecer la garantía, pasar.
- **Evidencia:** salida saneada, versión/commit/entorno, fecha y responsable; estados `PASA`, `FALLA` o `[NO VERIFICADO]`.

**Prueba no discriminante:** si pasa con la garantía y también sin ella, no prueba nada. Si falla en ambos, primero aísla el entorno/fixture. Exige un mutante/control negativo por cada P0; para el resto es opcional.

## 2. Candidatos de invariantes (ejemplos condicionales)

Estos candidatos no son requisitos universales ni asignan prioridad por sí solos: en Fase 2 se prioriza según el daño del alcance concreto. RLS, mutación fiscal, pool de conexiones o configuración de CI solo aplican si el sistema usa esas piezas. Adáptalos o descártalos con motivo.

| ID | Invariante | Prueba / oráculo |
|---|---|---|
| CAND-01 | Solo sesión vigente y autorizada para el recurso | Sesión revocada/usuario de otro tenant/objeto ajeno → sin datos privados ni efectos; permitido → 200 solo con su conjunto |
| CAND-02 | Aislamiento multi-tenant y RLS | Dos tenants con IDs/valores homónimos; sin contexto → 0 filas/escrituras; cross-tenant → denegado; contexto no se fuga tras commit/rollback en pool |
| CAND-03 | Aplicación única o suma acotada de un movimiento/abono | Dos solicitudes concurrentes con claves distintas y un solo cupo/movimiento → una aplicación, un efecto, una confirmación; la otra conflicto. Si el negocio admite reparto autorizado, la suma de aplicaciones nunca supera el movimiento y se serializa bajo lock |
| CAND-04 | Solo evidencia vigente habilita el efecto | Declaración sin observación, pendiente, discrepante, observación anterior a corrección o apelación → bloqueado; evidencia vigente válida → un efecto |
| CAND-05 | Presupuesto/cupo no superado | Saldo 1 y N solicitudes concurrentes (claves distintas) → una reserva/consumo; repetir misma clave → mismo resultado, sin doble consumo; reserva vencida no consume dos |
| CAND-06 | Límite de intentos/correcciones | Dos operaciones concurrentes sobre el último intento → solo una; replay autorizado no incrementa; tercero bloqueado; rechazo terminal no se revierte |
| CAND-07 | Hold bloquea todas las rutas | Objeto retenido; probar UI, API, job diferido, sync offline y soporte → rechazo y cero efectos; lectura/apelación siguen disponibles |
| CAND-08 | Doble control real y versión vigente | Propuesta + aprobación por la misma persona (o mismo sujeto con dos roles) → denegado; segunda persona autorizada sobre versión vieja → conflicto; sobre versión vigente → un efecto |
| CAND-09 | Una prueba/entrega y un consumo de nonce por hecho | Doble captura, replay, lote mixto, dos dispositivos → un cierre/consumo/evento; conflicto no borra válidos; entrega ya física no se reenvía |
| P0-10 | Custodia física exacta | Carga, entrega, devolución, falta/exceso, venta nueva vs recarga → balance inicial+entradas = entregas+devoluciones+bajas+final; diferencia abre caso y bloquea reasignación |
| P0-11 | Estados legales y terminales inmutables | Matriz de transiciones desde tabla de negocio independiente; `UPDATE` sobre terminal → error; única mutación fiscal permitida se conserva |
| P0-12 | Evidencia append-only y outbox idempotente | `UPDATE/DELETE` como rol de aplicación → error; reentrega del mismo evento → un consumo lógico; rollback de negocio no deja evento de éxito |
| P0-13 | Dinero exacto y sin sobregiro | Dos retiros simultáneos, cambio de beneficiario durante aprobación, reembolso parcial concurrente → sin sobregiro, sin redirección, sin doble crédito; movimientos reales se registran todos |
| P0-14 | Webhooks/eventos externos auténticos e idempotentes | Firma falsa/replay/evento desordenado/tardío/duplicado → cero mutaciones no autorizadas; un efecto por movimiento; éxito tardío no degrada; reverso se registra |
| P0-15 | Privacidad y minimización | Corpus sintético marcado (tokens, PII, secretos, selfies) no aparece en logs, respuestas, CSV, CacheStorage, IndexedDB ni telemetría; borrado/vencimiento funciona |
| P0-16 | Migraciones y configuración efectiva | Instalación limpia, upgrade desde versión previa, ejecución concurrente, checksum alterado o archivo faltante → fallo/skip correcto; `pool_mode`/config efectiva probada con control negativo |

Añade invariantes específicas del dominio (cupones, turnos, publicaciones, trials, API quotas, payouts) con el mismo formato.

## 3. Concurrencia, carreras e idempotencia

- Usa **dos o más conexiones/transacciones reales** (no un mock) y sincroniza con barreras/locks para forzar la carrera; repite con el motor representativo.
- Prueba: doble submit con misma y distinta clave; dos operaciones sobre el último cupo/intento; aprobador y cambio de versión simultáneos; hold concurrente con aprobación/salida; webhook duplicado y en orden inverso; sincronización offline de dos dispositivos.
- Verifica **efectos duraderos** (filas, asientos, eventos, movimientos) desde otra conexión después del commit; no solo códigos HTTP.
- Un rechazo correcto no debe dejar efectos parciales; un timeout incierto no debe reintentarse a ciegas.
- Para saldos y contadores, comprueba suma/resta exacta y ausencia de sobregiro bajo concurrencia; no confíes en un índice único cuando la regla es sobre una suma (requiere lock/transacción).

## 4. Propiedades y casos límite

- **Property-based testing (si aplica):** monotonía (agregar solicitudes no aumenta el cupo disponible), conservación (suma de asignaciones = monto aplicado), idempotencia (repetir comando no cambia estado/efectos), límites (nunca >N por ventana/ámbito).
- Prueba justo antes, en y después de cada umbral (p. ej. 4/5/6 altas; 999/1000/1001 exportaciones; 23:59/00:00 UTC con la regla de corte definida).
- Incluye casos legítimos que se parecen al abuso: hogar con IP/dispositivo compartido, usuario sin móvil, red universitaria, agencia con varias cuentas reales, comprador que paga con cuenta familiar, reintento por mala red.
- Prueba acceso/recuperación con tecnología asistiva y sin dispositivo persistente (cuando aplique al contrato).

## 5. Evidencia de producto vs eval del agente

| Evidencia de producto | Eval del agente/skill |
|---|---|
| Tests reales de la aplicación contra DB/cola/proveedor sandbox | Prueba de que el agente aplica el procedimiento y produce el reporte/dictamen correcto |
| Salida saneada, commit/versión, entorno, oráculo | Casos de activación (debe/no debe disparar) y trayectoria observable |
| Control negativo en fixture aislado | Golden con mocks permitido solo para routing/formato |
| Aprobación humana de residuos y responsables | Ablación con/sin skill en sesiones independientes, comparación ciega |

No uses el resultado de un eval de agente para certificar que un sistema de producción es seguro; ni un test unitario para afirmar que el agente “diseña bien”.

## 6. Dictamen y reapertura

La autoridad de prioridades, evidencia faltante y dictamen vive únicamente en la **Fase 9 de `SKILL.md`**. Esta referencia no agrega condiciones de gate: se limita a describir cómo producir evidencia y qué estados puede tener (`PASA`, `FALLA`, `[NO VERIFICADO]`). Un cambio de regla, incidente o evidencia nueva reabre la evaluación de los P0 afectados; conserva el historial de por qué se aprobó cada versión.

## 7. Checklist de revisión de tests

- [ ] ¿Cada P0 tiene test y control negativo/mutante (pasa con garantía, falla sin ella)?
- [ ] ¿Los tests usan DB/cola/proveedor real o sandbox representativo y datos sintéticos?
- [ ] ¿Se verifican efectos en persistencia/eventos, no solo el status HTTP?
- [ ] ¿Se cubren carreras, replay, timeout incierto, hold concurrente y cambio de versión?
- [ ] ¿Se cubren umbrales exactos y casos legítimos comparables?
- [ ] ¿Los secretos/PII sintéticos no aparecen en salidas/logs/cachés?
- [ ] ¿La evidencia está atribuida a versión, entorno y oráculo y es reproducible?

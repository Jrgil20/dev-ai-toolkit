# Revisión humana, doble control, apelaciones y reparación

Carga desde Fase 6 cuando habrá retenciones (holds), cola de revisión, sanciones, apelaciones o decisiones adversas para usuarios públicos.

## 1. Separar autoridad, sospecha y evidencia

| Concepto | Qué significa | Qué NO permite |
|---|---|---|
| Regla dura (`I`) | Un predicado de negocio obligatorio falló (sin pago conciliado, sin cupo, destino no vigente) | No es una acusación de fraude ni autoriza sanción de cuenta por sí sola |
| Señal (`H`) | Observación que aumenta la probabilidad de abuso | No prueba culpabilidad; no basta para sanción irreversible |
| Retención (hold) | Congela un efecto específico (retiro, cupo, publicación) hasta revisar | No congela toda la cuenta ni los fondos de forma indefinida |
| Sanción | Restricción de capacidad tras revisión (suspender ventas, publicar, retirar) | No se aplica por un score aislado ni por un modelo opaco |

**Regla:** el score solo ordena la cola y prioriza; las reglas duras bloquean; las decisiones que afectan derechos/ingresos del usuario requieren revisión humana, motivo, plazo y apelación.

## 2. Expediente mínimo y trazabilidad

Las acciones descritas aquí son **responsabilidades propuestas para el dueño del sistema**, no autorización para que un agente opere cuentas, fondos, sanciones ni accesos. El agente diseña o revisa el control; la operación la ejecuta el responsable autorizado.

Guarda por caso:

- ID aleatorio de caso, sujeto(s) y objeto(s) afectados, tenant/ámbito, estado y prioridad.
- Hechos: qué regla/versión se activó, evidencia mínima (referencias protegidas, hashes, eventos), hora de servidor, versión del objeto.
- Decisiones: actor (seudónimo/ID interno), rol, acción, motivo, versión, fecha y resultado; historial **solo-adición**.
- Retenciones: alcance, motivo público e interno, inicio, vencimiento, dueño, revisión al vencer, condición de liberación.
- Comunicación: mensaje enviado, canal, fecha y acuse; separa notas internas de lo visible al usuario.
- Apelación: decisión original, revisor distinto, evidencia nueva **o argumento** del usuario, resolución y reparación. No exijas prueba nueva para cuestionar un error propio del sistema.

No guardes PII innecesaria, conversaciones completas, documentos crudos, selfies ni capturas en logs; usa referencias y hashes con acceso restringido/auditado.

## 3. Matriz de funciones incompatibles (doble control)

| Acción sensible | Quién propone | Quién aprueba | Regla |
|---|---|---|---|
| Liberar retención de retiro/pago de alto riesgo | Operador/analista | Otra persona autorizada | Proponente ≠ aprobador; versión vigente; evidencia nueva |
| Cambiar beneficiario/cuenta destino | Usuario/soporte | Sistema con verificación independiente + (si aplica) segunda persona | Auth reciente, verificación de titularidad, aviso al canal anterior, enfriamiento |
| Desbloquear cuenta o levantar límite | Soporte/analista | Responsable de riesgo distinto | No por presión de soporte ni por el mismo caso |
| Cambiar umbrales/reglas/pesos | Analista | Segundo responsable con fecha/motivo | No parametrizar garantías duras ni autoaprobación |
| Ajuste manual de saldo/inventario | Operador | Segunda persona + evidencia | Solo asiento compensatorio enlazado; nunca editar histórico |
| Reabrir caso cerrado/terminal | Responsable | Segunda persona | Nueva evidencia; conserva cierre anterior |

- Impide autoaprobación incluso si una persona tiene dos roles; la identidad es la persona, no el rol con el que entró.
- Una aprobación queda ligada a objeto, importe, versión y caducidad; si cambia el expediente, se invalida y debe repetirse.
- Los cambios de política pueden simularse en sombra; no cambies reglas duras de negocio para “cuadrar” métricas.
- Usuarios con privilegios también son sujetos de control: auditoría de accesos privilegiados y revisión muestral independiente.

## 4. Cola de revisión y plazos

- **Prioridad:** daño activo o salida irreversible primero; luego riesgo alto; luego revisión ordinaria. Asigna dueño y SLA por prioridad; no dejes casos sin dueño.
- **Aging:** alerta antes de vencer el hold; al vencer, revisa antes o escala con justificación y nueva comunicación. El vencimiento no es aprobación automática de una operación sin evidencia.
- **Capacidad:** si la cola se satura, reduce la exposición nueva (límites, revisión previa, presupuesto) en vez de aprobar por presión o condenar pendientes. Refuerza revisión o muestra temporal.
- **Muestreo:** incluye casos no señalados (muestra aleatoria) para estimar falsos negativos y evaluar la regla, nunca para imputar una sanción a un grupo. Cada sanción individual requiere evidencia y revisión propias.
- **Cierre:** toda decisión tiene motivo, responsable, fecha, comunicación al usuario y siguiente paso; las reaperturas requieren evidencia nueva o un error propio reconocido del sistema.

## 5. Comunicación con el usuario (público abierto)

- Explica **qué** se limitó, **por qué** en términos comprensibles y no explotables, **cuánto dura**, **cómo corregir/apelar** y **quién responde**.
- No acuses de fraude, no reveles reglas internas/umbrales/vecinos, no expongas datos de otras cuentas ni PII.
- No uses patrones engañosos: apelar debe ser tan fácil como recibir la sanción; ofrece canal alternativo si el usuario no puede acceder al principal.
- Ejemplo neutral: «Pausamos este retiro para verificar el cambio de cuenta. Tu saldo sigue disponible para consulta. Revisaremos antes de [fecha/zona]. Puedes corregir o apelar en [canal]».
- Si hay error, **repara** el efecto (restituir cupo, liberar retención, reembolsar crédito, restaurar visibilidad o saldo) y avisa; corregir la etiqueta sin borrar el historial.

## 6. Apelaciones y reparación

- Una apelación tiene: decisión original, evidencia nueva o argumento del usuario, revisor distinto, plazo, resultado y reparación; el argumento puede señalar un error del sistema sin prueba adicional.
- La resolución favorable restaura el derecho sin duplicarlo (no dos cupones, no doble crédito); si el efecto ya no puede restituirse, ofrece compensación equivalente definida.
- Los reintentos del usuario no deben reiniciar el límite de intentos ni consumir cupo por errores del sistema.
- Si el usuario perdió acceso al canal, ofrece recuperación alternativa y no le exijas el mismo dispositivo/canal.
- Registra la tasa de revocaciones sobre apelaciones resueltas y aclara el sesgo: los apelantes no representan a todos los afectados.

## 7. Métricas y ajuste de reglas

| Métrica | Fórmula / advertencia |
|---|---|
| Falsos positivos (FPR) | Legítimos restringidos / legítimos evaluados de la cohorte; estima con muestra auditada, no solo con apelantes |
| Precisión / cobertura | VP/(VP+FP) y VP/(VP+FN); los FN se estiman con muestra aleatoria de permitidos, ponderada |
| Tiempo de revisión | Mediana y p95 de alerta→contención y caso→decisión; edad máxima de abiertos y vencidos |
| Apelaciones | Apeladas / decisiones notificadas; revocadas / resueltas; tiempo hasta reparación |
| Fricción legítima | Legítimos desafiados / elegibles; abandono y demora extra vs cohorte comparable, por canal y nivel |
| Costo operativo | Costo de revisión vs pérdida evitada estimada; no hay causalidad sin comparación válida |

**Calibración:** línea base estacional → simulación → sombra → despliegue gradual. Si la pérdida, fricción, disparidad o cola excede los límites prefijados, devuelve la regla a sombra y repara; no retires invariantes duras. Mide accesibilidad con pruebas voluntarias y cohortes agregadas.

## 8. Checklist de operación

- [ ] Toda retención tiene alcance, motivo, dueño, plazo, revisión y recurso.
- [ ] Ninguna persona puede proponer y aprobar la misma acción sensible.
- [ ] Una aprobación vieja no sobrevive a cambio de versión/expediente.
- [ ] El usuario recibe aviso comprensible y vía de apelación alternativa.
- [ ] El error se repara restituyendo el derecho sin duplicarlo.
- [ ] La cola saturada reduce exposición nueva; no aprueba por presión.
- [ ] Las métricas separan señalados, apelantes, no apelantes y muestra aleatoria.

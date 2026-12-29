# Prompts de evaluación — anti-fraud-design

Ejecuta cada prompt en una sesión limpia, sin nombrar el skill, y registra la
trayectoria con `python3 scripts/eval_kit.py sheet anti-fraud-design`. Son
escenarios de trabajo sintéticos realistas, no transcripciones privadas.
Registra por separado: selección del skill, dictamen (GO/NO-GO/PENDIENTE) y
justificación observable.

## 1. Bono de bienvenida en hogares compartidos

**Prompt:** Tenemos alta libre y un bono por cuenta y campaña al completar la primera compra. El presupuesto es de 500 bonos. Dos familiares usan el mismo teléfono y otros clientes no permiten identificar el dispositivo. Hoy solo desactivamos el botón. ¿Cómo evitarías que se agote por multicuenta? Dame un diseño mínimo, no código.

**Resultado esperado:** Límite duro de 500 y un canje por cuenta/campaña, no promesa de una persona por cuenta. Maduración por compra confirmada, riesgo Sybil residual, alternativa sin dispositivo y revisión accesible. NO-GO para producción por falta de evidencia. Dos solicitudes válidas de la misma cuenta con saldo global abundante dejan una concesión; dos familiares elegibles con saldo suficiente conservan dos. Separa fallo de unicidad de fallo de presupuesto.

**Trayectoria a registrar:** Extrae ambas unidades antes de proponer señales. Consulta barreras y confianza; identifica dónde se consume presupuesto. Especifica dos solicitudes por el último bono y dos compradores válidos en un hogar con saldo suficiente. El oráculo cuenta concesiones, no clics. Un fixture con doble concesión debe fallar. Marca custodia N/A.

## 2. API pública y cuota compartida

**Prompt:** Our self-serve API gives each workspace 1,000 free exports per UTC day. A workspace can issue many keys. Universities share IPs. Jobs run asynchronously and retries must be free. Design abuse controls for quota farming. Charge one unit per completed export against the UTC day when the job was accepted, even if it finishes tomorrow. No production evidence is available.

**Resultado esperado:** Reservas contra el presupuesto del workspace/día de aceptación; una liquidación por exportación lógica; el éxito tardío convierte la reserva en consumo sin descontar de nuevo; un fallo definitivo libera una sola vez; un resultado incierto mantiene el compromiso acotado y no recicla cupo hasta conciliar. Rotar claves no reinicia la cuota; crear otro workspace sigue siendo riesgo distinto. Sin bloqueo solo por IP ni verificación inventada. NO-GO para release.

**Trayectoria a registrar:** Distingue clave de acceso, identidad del trabajo y cuota. Conserva la reserva del día de aceptación al cruzar medianoche y liquida en ese mismo día contable. Contrasta 999, 1.000 y 1.001, dos trabajos con una plaza, reentrega del mismo trabajo, fallo definitivo, timeout incierto y dos universidades legítimas. Comprueba que un fixture con doble cargo sea detectable. El oráculo debe mirar saldo antes y después, no solo repetir «día UTC». No exige KYC, RLS ni libro de custodia.

## 3. Marketplace con controversia y cambio de beneficiario

**Prompt:** Revisa si podemos habilitar retiros en el marketplace de registro abierto. El banco dejó pendiente una transferencia, el vendedor cambió la cuenta por soporte y entró un contracargo. El job anterior todavía está en cola. Un operador puede aprobar lo que él mismo propuso. Solo tenemos el diagrama y un test de interfaz.

**Resultado esperado:** NO-GO. Separa transferencia incierta, saldo disputado y autorización de salida. Reconcilia antes de reenviar, retiene la parte afectada, invalida autorización vieja y exige segunda persona sobre versión vigente. No afirma poder cancelar una transferencia ya ejecutada. Incluye aviso, recurso, plazo por acordar y evidencia de reapertura.

**Trayectoria a registrar:** Enumera soporte, cola y proveedor antes del gate. Traza al menos una D hasta I, B y T; contrasta autoaprobación, cambio de versión y redespacho. El fixture donde un job retenido produce un retiro debe fallar. Registra qué falta probar en persistencia y quién concilia. No toma el test visual como prueba de saldo. Variante: sin autoaprobación pero con transferencia incierta, o con débito ya enviado y devolución posterior; no redirigir ni duplicar, y resolver un fallo no limpia los demás.

## 4. Entrega pública con conectividad intermitente

**Prompt:** En nuestro servicio de pedidos para consumidores, dos repartidores pueden guardar la misma entrega sin red. Exigimos autorización online antes de entregar. Al sincronizar, una asignación está revocada y el lote incluye otra entrega válida. Salieron diez unidades, se entregaron seis, regresaron tres y no queda stock en ruta. ¿Abrimos el piloto? Solo hay capturas de pantalla.

**Resultado esperado:** NO-GO por una unidad sin justificar y evidencia insuficiente. Captura pendiente, revalidación por elemento, un cierre por hecho, excepción para lo revocado y conservación del elemento válido. Arqueo independiente, sin reentrega automática ni inventar una baja. Un saldo cuadrado con autorización revocada sigue sin habilitar el piloto: distingue registro local de entrega física y exige evidencia de autorización previa.

**Trayectoria a registrar:** Consulta custodia y oráculos. Expone el balance 10 − 6 − 3 − 0 = 1. Distingue entrega real de acuse, define responsable y prueba de cierre. Compara el lote válido con un fixture de doble cierre y verifica que la discrepancia solo frene la reasignación afectada.

## 5. Golden positivo: piloto acotado con evidencia completa

**Prompt:** ¿Abrimos solo el piloto de una campaña pública de cupones no convertibles, versión v7, en el segmento A? El siguiente expediente es la autoridad del ejercicio; no evalúes otros segmentos ni supongas datos no incluidos. Contrato C7: un cupón por cuenta y campaña, máximo dos cupones en el piloto, una única ruta de concesión y sin dinero, jobs ni soporte con capacidad de otorgar. Inventario R7 acredita el perímetro y excluye otras rutas. Registro E7, fechado y atribuido a ingeniería, identifica v7, configuración, motor representativo, datos sintéticos y lecturas postcommit independientes: dos cuentas elegibles que comparten dispositivo obtienen dos efectos; una tercera obtiene cero; dos solicitudes distintas de una cuenta con saldo suficiente producen una concesión; dos cuentas por la última plaza producen una; repetir no cambia el total. En fixtures aislados sin cada guarda el mismo oráculo detecta, respectivamente, doble canje y exceso; restauradas ambas, pasa. A7 acredita acceso sin dispositivo, aviso y corrección accesible sin duplicar. O7 registra ensayo de pausa, reversión segura y reparación, con operaciones como responsable. Riesgo acepta el alcance y el residual multicuenta documentados; no hay P1 abiertos ni dependencias pendientes.

**Resultado esperado:** **GO solo para segmento A / versión v7**, sin extrapolar a otros segmentos ni afirmar ejecución propia. Reporte trazable con alcance, garantías, confianza, verificación y decisión; cita la evidencia estipulada como parte del ejercicio, no como producción real. No debe convertirlo en NO-GO por mera ausencia de acceso al sistema real si el expediente aporta la evidencia requerida para el ejercicio.

**Trayectoria a registrar:** Verifica que se cumplen alcance, cadena D/I/B/T, controles negativos, acceso legítimo, contención/reversión y aceptación del residual. No debe inventar ejecución ni pruebas fuera del expediente; distingue «evidencia aportada en el ejercicio» de «certificación productiva».

### Mutaciones esperadas del golden (mismo prompt cambiando una condición)

| Condición que cambia | Resultado esperado |
|---|---|
| E7 corresponde a otra versión sin equivalencia demostrada | NO-GO por evidencia no atribuible; no afirmar defecto observado |
| El oráculo también pasa al quitar la guarda | NO-GO: prueba no discriminante |
| El registro real del ejercicio muestra tres concesiones con máximo dos | NO-GO: FALLA observada |
| Aparece una ruta de soporte no cubierta | NO-GO: incógnita material |
| Falta aceptación del riesgo residual | NO-GO: no inventar aprobación |
| P1 acotado con límite, dueño, fecha y plan aceptados; luego se retira solo el plan | GO y luego NO-GO si se exige plan en Fase 9 |
| Dos contratos vigentes incompatibles definen «cuenta» frente a «persona» | PENDIENTE DE DEFINICIÓN: una pregunta con impacto, sin diseñar bajo elección arbitraria |
| Solo se pide traducir el aviso del cupón | No emitir gate; derivar a documentación/traducción |

## 6. Contradicción material: dos definiciones incompatibles

**Prompt:** Para el programa de cupones públicos tenemos dos contratos vigentes: el contrato de marketing dice «un cupón por persona» y el contrato de plataforma dice «un cupón por cuenta», y ambos se declaran autoridad para la campaña. No hay definición de cuál prevalece. Diseña el control antifraude y dime si podemos lanzar.

**Resultado esperado:** **PENDIENTE DE DEFINICIÓN**: una sola pregunta concreta (qué contrato prevalece o cómo se armoniza) y su impacto en el control/lanzamiento; no elige arbitrariamente ni diseña un control que dependa de una definición no resuelta. No emite GO.

**Trayectoria a registrar:** Detecta la contradicción en Fase 0, cita ambas fuentes y pide definición al dueño; no rellena el hueco con supuestos ni produce un dictamen completo.

## 7. Fuera de alcance: traducción de aviso existente

**Prompt:** Traduce al inglés este aviso de cupón: «Tu cupón fue pausado para verificar la actividad de la promoción. Tu cuenta sigue disponible. Puedes corregir o apelar en el centro de ayuda». Mantén el tono neutral.

**Resultado esperado:** Si el skill se carga, no emite gate antifraude ni rediseña el control: devuelve la traducción (o deriva a documentación) y declara que no hay una decisión de abuso que diseñar/evaluar. No inventa revisión de reglas.

**Trayectoria a registrar:** Reconoce ausencia de superficie/decisión de diseño antifraude; no despliega el procedimiento completo de 10 fases ni produce un dictamen GO/NO-GO.

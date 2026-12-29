# Confianza progresiva, identidad y acceso en sistemas públicos

Carga desde Fase 4 cuando hay registro libre, invitados, recuperación de cuenta, multicuenta, ATO o fricción de acceso. No es un manual de autenticación ni de KYC/AML; complementa esos controles.

## 1. Qué prueba cada garantía

| Garantía | Prueba | No prueba |
|---|---|---|
| Canal de contacto | Control temporario de email/teléfono | Identidad civil, unicidad de la persona, solvencia |
| Cuenta registrada | Uso de una credencial | Que sea la única cuenta ni que sea humana |
| Documento/registro fiscal verificado | Coincidencia con registro o proveedor (según jurisdicción) | Que la cuenta esté libre de abuso ni que sea titular del pago |
| Historial/antigüedad | Operaciones previas cumplidas | Que la cuenta no haya sido tomada o vendida |
| Dispositivo/instalación | Señal técnica o vínculo previo | Identidad única; los dispositivos se comparten |
| Pago observado | Movimiento real en cuenta del beneficiario | Que el pagador sea el titular ni que no haya contracargo futuro |

**Principio:** autenticar ≠ verificar identidad ≠ autorizar un efecto. Deriva rol, tenant y permisos del servidor; nunca confíes en el rol que declara el cliente.

## 2. Niveles de confianza progresiva (hipótesis inicial)

| Nivel | Acceso y capacidades | Límites iniciales (ajustar con datos) | Para avanzar |
|---|---|---|---|
| T0 Visitante/invitado | Leer lo público, armar carrito, denunciar, compra invitada si aplica | Sin exportación masiva, invitaciones ni premios líquidos; consulta de compra con prueba de acceso a esa operación | Crear cuenta |
| T1 Cuenta creada (canal sin confirmar) | Guardar, probar, borrador, publicar a baja escala | 1 publicación pública/día; sin retiros, invitaciones masivas ni premios líquidos; cuotas por cuenta | Confirmar un canal accesible |
| T2 Canal verificado | Comunicación, invitaciones y beneficios sujetos a elegibilidad | 5 publicaciones/día y 3 invitaciones/día; premio pendiente hasta hecho verificable | Historial pertinente + verificación de destino si cobra/retira |
| T3 Historial pertinente / vendedor verificado | Mayores cuotas y retiro | Ampliar solo cuota ganada; reautenticar y validar destino para retiros; revisar primeras ventas | Sostener cumplimiento; revisión si hay disputas o cambios sensibles |

- **No sumes cuotas al subir de nivel** en la misma ventana; descuenta consumo ya hecho.
- Una recuperación reciente **reduce temporalmente facultades sensibles** (retiros, cambio de beneficiario, invitaciones masivas), no borra reputación ni exige empezar de cero.
- Una cuenta antigua con reputación sigue siendo sensible a ATO: no uses “antigüedad” como sustituto de reautenticación para acciones críticas.
- Requisitos legales obligatorios (KYC/KYB, sanciones, edad) no se sustituyen por la escalera comercial; van aparte.
- Si no hay dispositivo o canal para un reto, ofrece alternativa equivalente (revisión humana, código por otro canal, ventanilla/proceso asistido).

## 3. Puntos sensibles y fricción proporcional

| Acción | Evidencia mínima sugerida | Alternativa accesible |
|---|---|---|
| Navegar/leer contenido público | Ninguna | — |
| Crear cuenta | Canal verificable (email/teléfono) | Invitación, registro asistido |
| Canjear bono/trial | Cuenta + evento de maduración (compra/uso real) | Revisión por soporte con evidencia de uso |
| Publicar de baja escala | Cuenta con límites | Cola de revisión para cuentas nuevas |
| Invitar / referir | Canal verificado + límite diario | Revisión humana |
| Cambiar email/teléfono | Autenticación reciente + aviso al canal anterior | Recuperación asistida con documentos mínimos |
| Cambiar beneficiario/cuenta de cobro | Reautenticación + verificación del destino por proveedor + enfriamiento + aviso solo por canal anterior seguro y bajo control del titular + doble control si aplica; si el canal no es confiable, verificación independiente | Ventanilla/asistencia con verificación independiente |
| Retirar fondos por primera vez | Identidad/KYB cuando corresponda + destino verificado + antigüedad mínima | Pago retenido hasta verificación en vez de rechazo |
| Exportar datos / API | Cuota por cuenta y ámbito | Exportación asíncrona con aviso |

**No** exijas selfies, GPS continuo, huella del dispositivo o documentos “por si acaso”. Cada dato debe cambiar una decisión y tener finalidad, acceso y plazo definidos.

## 4. Multicuenta/Sybil y confianza

- Asume que **una cuenta no equivale a una persona**. Limita el daño agregado: presupuesto de campaña, cupos, premios por canal/tiempo, retención del beneficio hasta maduración.
- Señales de riesgo (solo para priorizar/revisar, nunca prueba concluyente): altas desde instalación efímera, misma red/equipo compartido, número reciclado, convergencia de cuentas a un mismo destino, patrones sincronizados.
- Trata la **instalación/dispositivo** como opcional y seudónimo: un hogar, POS o aula comparten dispositivo; no bloquees por eso ni exijas identificador persistente.
- Para comparar canales o documentos usa **HMAC** con clave externa por tenant/finalidad, versión y normalización conservadora; no hash simple de email/teléfono/documento.
- Los vínculos entre cuentas (comparten IP/dispositivo) son indicios solo para priorizar revisión. **No sanciones a un grupo por asociación ni por una muestra**: cada sanción individual exige evidencia propia y revisión. Una reducción neutral de presupuesto/cupo de campaña no es una sanción de cuentas, pero debe comunicarse como tal, tener plazo, aviso, recurso y restitución. Excluye concentradores legítimos (hogares, comercios, aulas) y permite apelación individual.
- No fusiones historiales ni transfieras acceso entre cuentas cuando un número sea reciclado; abre recuperación independiente.
- Si hay menores u otra población vulnerable plausible, aplica la política correspondiente y un responsable especializado; no infieras edad por conducta ni pidas identificación universal.

## 5. Toma de cuenta (ATO), recuperación y soporte

- La **recuperación de cuenta es un momento de máximo riesgo**: no debe otorgar por sí sola permiso de retiro, cambio de beneficiario ni desbloqueo total.
- **Avisar no es autorizar.** Evalúa si el canal anterior está seguro y sigue bajo control del titular: envía solo un aviso mínimo, sin datos financieros ni capacidad de aprobar. Si hay duda (canal comprometido, reciclado o perdido) o riesgo para la persona, no lo uses como prueba de control: aplica ruta de recuperación independiente y verificación por otro medio. Nunca prometas revocación que el sistema no pueda ejecutar.
- Si el atacante ya cambió el canal, usa el historial y verificación independiente; no envíes detalles al nuevo canal sin verificar titularidad.
- Tras recuperación o reset de MFA: revoca sesiones de riesgo, invalida aprobaciones pendientes, activa enfriamiento con fin visible (la duración es hipótesis a calibrar, p. ej. 24 h para retiros; consulta saldo no se bloquea) y pide factor previamente vinculado.
- Soporte **no** puede: pedir contraseña/OTP/claves, cambiar destino y liberar pago en el mismo acto, autoaprobar una excepción, ni saltarse una retención. Separa recuperar identidad, cambiar destino y aprobar operación.
- Un caso de soporte debe tener expediente, evidencia independiente (no solo captura del usuario), motivo, actor y auditoría; no prometas por chat lo que el sistema no puede garantizar.
- Si el atacante cambia el destino y hay un payout en tránsito: no redirijas; si ya se envió al destino anterior, el problema es del proceso/proveedor, no lo “arregles” con otro envío.

## 6. Privacidad, equidad y fricción legítima

- Minimiza datos: agrega en el borde (buckets, contadores) y descarta IP cruda, cabeceras, cuerpos completos y conversaciones privadas.
- Prohíbe usar atributos protegidos o sustitutos (nacionalidad, barrio, idioma, discapacidad, tipo de dispositivo como proxy de pobreza) para penalizar.
- Evita fricción universal: los retos constantes dañan accesibilidad y conversión. Evalúa por cohortes y ofrece alternativa.
- Diseña para teclado, lector de pantalla, gestor de contraseñas, pegado y tecnologías asistivas; no uses pruebas cognitivas como único mecanismo.
- Informa al usuario de forma comprensible: qué se limitó, por qué (sin exponer reglas explotables), cuánto dura, cómo corregir/apelar y quién responde.
- Las caducidades (p. ej. redes 24 h, aristas 7 días, señales sin caso 30 días) y los umbrales son **hipótesis ilustrativas a validar**, no estándares. Alinea cada retención con su finalidad, documenta responsable y borra derivados y cachés; auditoría no implica retención infinita.

## 7. Señales y acciones de confianza

| Señal | Datos mínimos | Acción proporcional | Falso positivo |
|---|---|---|---|
| Alta rápida de cuentas | Instalación seudónima, altas/ventana, destino común | Moderar emisión de premios; no bloquear registro | Aula, comercio, familia |
| Cambio de canal + acción sensible | Tiempo desde recuperación, canal previo, sesión | Enfriar retiro/cambio; avisar solo por canal seguro y verificar por vía independiente | Pérdida real de teléfono |
| Cambio de beneficiario | Versión destino, auth reciente, aprobación | Invalidar aprobaciones viejas; doble control | Corrección legítima |
| Dispositivo compartido | Cuentas activas por instalación (opcional) | Contexto/limitación de ritmo, no veto | Hogar, POS, biblioteca |
| Referidos sin activación | Invitador, invitado, maduración | Acreditar solo hitos cumplidos; revisar origen | Campaña legítima |
| ATO por credenciales | Fallos agregados, objetivos, ventana | Espaciar intentos, ofrecer 2FA/passkey, no bloquear cuenta por un fallo | Caída de proveedor federado |

## 8. Errores frecuentes

- Exigir documento/selfie desde el registro público y almacenarlo “por si acaso”.
- Bloquear por IP compartida, rango móvil o falta de dispositivo.
- Confiar en que el email/telefono verificado identifica a una persona única.
- Ocultar reglas de apelación o hacer más difícil apelar que recibir la sanción.
- Medir falsos positivos solo con quienes apelan (sesgo de selección).
- Convertir una señal débil o un modelo externo en sanción automática.
- Exigir un segundo factor solo a dispositivos “sospechosos” usando atributos protegidos.

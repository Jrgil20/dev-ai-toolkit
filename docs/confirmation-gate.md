# Gate de confirmación antes de ejecutar

Contrato para agentes. Aplica a toda tarea que cumpla al menos una condición:

- interpreta una fuente ambigua o incompleta (PDF, imagen, correo, ticket, enunciado oral);
- produce un artefacto que el usuario va a entregar, enviar o presentar;
- ejecuta una acción costosa, irreversible o difícil de revertir (corridas largas, despliegues,
  correos, borrados, cambios de configuración);
- cambia la arquitectura, el alcance o el costo de una solución.

## Procedimiento

1. **Declarar el contrato.** Antes de ejecutar, escribir en 3–5 líneas: objetivo, fuente de verdad
   (ruta o enlace), supuestos, ambigüedades y cómo se verificará el resultado.
2. **Separar verificado de asumido.** Una suposición no se presenta como hecho ni se usa como base
   de una entrega.
3. **Primer turno solo lectura.** Si la tarea produce un entregable o ejecuta algo costoso, el primer
   turno se limita a leer la fuente y termina con el contrato de interpretación y una pregunta de
   confirmación. No se construye, corre, genera ni envía en ese turno.
4. **Detenerse ante ambigüedad estructural.** Si dos interpretaciones plausibles cambian la
   arquitectura, el resultado o el costo, preguntar con opciones concretas y esperar respuesta.
   No construir, correr, generar el entregable ni enviarlo hasta tener confirmación.
5. **Confirmación explícita de arquitectura.** Un «ok» o «dale» a otra cosa no confirma la
   arquitectura. La confirmación debe responder a la pregunta concreta (por ejemplo, «un solo
   `Server` con capacidad total `N`» frente a «estaciones dedicadas»).
6. **No re-preguntar lo ya decidido.** Si el usuario dio una orden explícita e inequívoca, avanzar;
   si la tarea es multi-paso, confirmar el plan una sola vez.
7. **Corregir antes de reenviar.** Si se descubre un error después de ejecutar, detener la cadena,
   corregir la interpretación y no seguir distribuyendo artefactos derivados del error.

## Frases que delatan una suposición

- «Asumo que…», «debería ser…», «lo más probable es…», «con esto alcanza…».
- «Ya está listo» sin una verificación ejecutada que lo respalde.

## Costo

Una pregunta cuesta un mensaje. Una entrega equivocada cuesta rehacerla, reenviarla y perder
credibilidad. El gate se aplica antes de la parte costosa, no después.

## Instalación

- **OpenCode:** incluir la regla en `~/.config/opencode/AGENTS.md` (global) o en el `AGENTS.md`
  del proyecto.
- **Claude Code:** incluirla en `~/.claude/CLAUDE.md` (global) o en el `CLAUDE.md` del proyecto.
- **Otros agentes:** usar el archivo de instrucciones persistentes que lea al inicio de cada sesión.

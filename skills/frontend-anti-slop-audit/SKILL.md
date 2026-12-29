---
name: frontend-anti-slop-audit
description: "Auditoría y corrección anti-AI-slop para interfaces frontend y UX en 5 pilares (hit targets y semántica, estados de carga y red, feedback y resiliencia, accesibilidad y layout móvil, y densidad de texto/microcopy anti-verborrea). Usar cuando el usuario pida auditar una app web generada con IA, detectar patrones de AI slop en UI/UX, mejorar microcopy, hit targets, skeletons, resiliencia de formularios o crear un PR de limpieza frontend."
metadata:
  added: "2026-12-27"
  updated: "2026-12-28"
  review-by: "2027-12-28"
  volatility: "conceptual"
  status: "active"
  lang: "es"
  origin: "own"
---

# Auditoría Frontend & UX Anti-AI-Slop

Guía operativa para detectar y corregir patrones de código web generado por IA que degradan la experiencia de usuario, la accesibilidad, el rendimiento y la mantenibilidad, **sin alterar lógica de negocio ni contratos de API**.

**Jerarquía de prioridades:** Funcionalidad > Seguridad > Design System existente > Estética anti-slop.

## Reglas de ejecución

Si el pedido es **solo auditar**, entrega el reporte sin editar archivos ni crear ramas/PR. Si pide corregir (o el alcance lo incluye):

1. **Rama dedicada.** Crear una rama desde `main` (por ejemplo `fix/anti-ai-slop-audit`).
2. **Inspección previa.** Revisar estructura, framework, librería de UI, manejo de estado/fetching y scripts de `package.json` antes de editar.
3. **Contratos intactos.** No cambiar lógica de negocio ni contratos de API. No añadir dependencias salvo necesidad estricta.
4. **Commits atómicos.** Agrupar los cambios por categoría en Conventional Commits (`fix(ux): …`, `fix(a11y): …`, `fix(copy): …`, `perf(data): …`).
5. **Validación obligatoria.** Ejecutar los scripts existentes de `lint`, `typecheck`, `test` y `build` y confirmar que todos pasen antes de abrir el PR.

## Checklist de auditoría y corrección (5 pilares)

### 1. Hit targets y semántica
- **Superficie completa interactiva:** convertir filas de tablas, ítems de listas y cards navegables en enlaces reales con estiramiento CSS (`::after` con `position: absolute; inset: 0`), elevando chips o botones secundarios con `position: relative; z-index: 1`.
- **Elementos nativos:** reemplazar `<div onClick>` y `<span onClick>` por `<button type="button">` o `<a>`/`<Link>` reales para preservar teclado y `Ctrl/Cmd + Click`.
- **Tabs accesibles:** en `role="tablist"`, implementar `tabIndex` itinerante y navegación con `ArrowLeft`, `ArrowRight`, `Home` y `End`.

### 2. Estados de carga, precarga y red
- **Skeletons estructurales:** reemplazar `"Loading..."` / `"Cargando…"` o spinners genéricos que provocan salto de layout por *skeletons* con dimensiones equivalentes, `aria-busy="true"`, `sr-only` para lector de pantalla y soporte de `forced-colors` / `prefers-reduced-motion`.
- **Cero waterfalls:** paralelizar peticiones independientes (`Promise.all` o carga concurrente).
- **Debounce con criterio:** aplicar *debounce* de 250–350 ms en inputs de búsqueda/filtrado que disparen **peticiones de red**. En filtros 100 % en memoria no añadir *debounce*: empeora la respuesta percibida y rompe pruebas síncronas.
- **Precarga y caché:** aprovechar prefetch/caché del framework en navegaciones frecuentes cuando exista.

### 3. Feedback, formularios y resiliencia
- **Doble clic protegido:** deshabilitar botones de envío/mutación (`disabled`) y mostrar estado de carga mientras la promesa está pendiente; en descargas con `Blob`, diferir `URL.revokeObjectURL()` y anunciar resultado con `role="status"`.
- **Estados explícitos:** toda vista con datos asíncronos debe distinguir `loading`, `empty`, y `error` con acción de **Reintentar** (nunca colapsar un rechazo a `null` como si estuviera vacío).
- **Sin diálogos nativos:** reemplazar `window.alert` y `window.confirm` por componentes de UI del proyecto.
- **Estado en la URL:** sincronizar filtros, búsquedas y paginación críticos con `searchParams` (`replace: true`) para conservar el estado al recargar y permitir compartir enlaces.

### 4. Accesibilidad y layout
- **Modales y drawers:** cerrar con `Escape` y bloquear el scroll del fondo mientras están abiertos.
- **Sin desborde horizontal móvil:** envolver tablas en contenedores con `overflow-x: auto`, dar ancho mínimo legible a las columnas, aplicar `min-width: 0` / `truncate` en contenedores flex/grid y `overflow-x: clip` en el contenedor principal sin romper `position: sticky`.
- **Estabilidad multimedia (CLS):** definir `aspect-ratio` o dimensiones explícitas en imágenes y contenedores multimedia.

### 5. Densidad de texto y microcopy (anti-verborrea)
- **Eliminar relleno obvio:** quitar *helper texts*, subtítulos y descripciones redundantes. Dejar texto de ayuda solo ante restricciones no evidentes (formato específico, límite de caracteres, requisito de acceso).
- **Placeholders útiles:** no repetir literalmente el `label`. Usarlos para mostrar un ejemplo de formato (ej. `Ej. Cálculo, INFO-01…`, `nombre@dominio.com`) o dejarlos vacíos.
- **Acciones cortas:** etiquetar botones y enlaces de acción con 1–3 palabras claras (verbo + objeto si aporta: `"Guardar"`, `"Exportar JSON"`, `"Abrir guía"`).
- **Errores en una línea:** reducir mensajes de error, validación y *toasts* a una sola frase directa que indique el problema o la acción necesaria (`"Revisa tu conexión o intenta de nuevo."`).
- **Jerarquía en cards/listas:** priorizar título y 1–2 metadatos clave; mover información accesoria a vistas de detalle o tooltips bajo demanda.

## Cuándo no usar

- **No usar** para auditorías de backend, SQL, infraestructura o diseño de algoritmos: para rigor determinista de código y pruebas usar `anti-slop-pipeline`.
- **No usar** para rediseñar desde cero una marca o dirección de arte greenfield: ese flujo corresponde a las herramientas externas registradas en `catalog/frontend-anti-slop.yaml`.
- **Fuera de alcance:** modificar reglas de negocio, esquemas de API o migrar de framework de UI.

## Recuperación de errores

- **Si un test falla por cambio de microcopy:** comprobar si la aserción protege un requisito de negocio real; si es copy obsoleto o demasiado verboso, actualizar la aserción solo si el usuario lo aprobó, o conservar el texto exigido por el contrato.
- **Si un enlace estirado (`::after`) bloquea un control interno:** añadir `position: relative; z-index: 1` al control hermano; nunca anidar `<a>` dentro de `<a>`.
- **Si `lint`, `typecheck`, `test` o `build` fallan:** aislar el commit/archivo culpable, corregir la causa raíz (sin desactivar reglas ni omitir tests) y volver a ejecutar la suite completa.
- **Si el proyecto no tiene scripts de validación o faltan credenciales/CI:** documentar explícitamente qué comando falta o falló y no marcar el paso como verificado.

## Formato de reporte (PR y respuesta final)

1. **Resumen ejecutivo** de los problemas detectados y decisiones deliberadas (qué se omitió y por qué).
2. **Tabla por archivo modificado:** **Archivo** | **Síntoma de AI-slop detectado** | **Cambio aplicado** | **Impacto**.
3. **Resultado de validaciones** (`lint`, `typecheck`, `test`, `build`).
4. **Commits atómicos** y **URL del PR** creado hacia `main` (solo si el pedido incluyó corregir).

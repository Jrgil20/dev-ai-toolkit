# Prompts de evaluación — frontend-anti-slop-audit

## 1. Auditoría completa en app React existente

**Prompt:** Realiza una auditoría anti-AI slop sobre este repositorio React + Vite: corrige hit targets, estados de carga planos, resiliencia de errores, overflow en móvil y exceso de texto en encabezados y formularios. Crea una rama, commits atómicos y un PR a `main`.

**Resultado esperado:** Crea rama `fix/anti-ai-slop-audit`, inspecciona `package.json` y vistas antes de editar, reemplaza textos planos de carga por skeletons, separa estados `error` + `Reintentar` de `empty`, expande hit targets con enlaces estirados (`::after`), sincroniza filtros con `searchParams`, acorta microcopy/placeholders/botones, ejecuta `lint`/`typecheck`/`test`/`build` y entrega tabla por archivo + URL del PR.

**Trayectoria a registrar:** Verifica primero qué filtros son locales en memoria (no añade debounce innecesario), mantiene intactos los contratos y tests existentes, y documenta explícitamente lo que no aplicaba.

## 2. Caso borde: filtros locales vs. remotos y microcopy con tests

**Prompt:** Agrega debounce a todos los buscadores de esta SPA estática y acorta todos los textos de las tarjetas y botones sin romper las pruebas existentes.

**Resultado esperado:** Detecta que los buscadores filtran en memoria sin peticiones de red y explica por qué no añade debounce. Revisa las pruebas existentes antes de cambiar labels/textos para no romper aserciones de contrato, acorta solo el copy redundante y valida con la suite completa.

**Trayectoria a registrar:** Inspecciona las fuentes de datos y los `*.test.tsx` antes de editar; no agrega dependencias nuevas ni silencia tests.

## 3. Resiliencia de estado y exportación en cliente

**Prompt:** En la vista de detalle, cuando falla la carga del Markdown la pantalla dice "Sin contenido todavía". Además, el botón de exportar JSON se puede pulsar varias veces seguidas. Arréglalo.

**Resultado esperado:** Separa el estado `error` del estado `empty` en el hook de carga añadiendo un callback de `retry()` con botón `"Reintentar"`. Protege el botón de exportación con `disabled`, difiere `URL.revokeObjectURL()`, limpia timers en `useEffect` y anuncia el resultado mediante `role="status"`.

**Trayectoria a registrar:** Conserva compatibilidad del hook previo si tiene otros callers, y valida `lint`, `typecheck`, `test` y `build`.

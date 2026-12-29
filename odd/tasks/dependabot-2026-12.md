# Integración de Dependabot, diciembre de 2026

Rama: `main` local, por pedido explícito (sin rama de feature, push ni cambios en GitHub) · Ruta: directa inline (merges y ediciones mecánicas) · TDD: no aplica, no hay código propio nuevo · Runner: `bash tests/*_test.sh` y los controles de `AGENTS.md`

**Objetivo:** integrar los PR #28 a #32 en `main` conservando sus commits, para que GitHub los reconozca al hacer push.
**Por qué:** los tres PR de submódulos fallan en `catalog --check` hasta que se actualiza el catálogo (`docs/maintenance.md` §4b).
**Fuera de alcance:** push, borrar ramas remotas, editar `external/`, instalar skills nuevos.

## Tareas

- [x] T1 · Revisar los diffs upstream y los SHA de las acciones.
- [x] T2 · Un merge `--no-ff` por PR y submódulos en el commit fijado.
- [x] T3 · Actualizar `catalog/community.yaml`, `CATALOG.md` y `CHANGELOG.md`.
- [x] T4 · Pasar todos los controles de `AGENTS.md` y las suites de `tests/`.

## Evidencia

- T1: los SHA de `actions/checkout` y `actions/setup-python` coinciden con las etiquetas v7.0.1 y v7.1.0. Netlify no cambia los tres skills instalados; Vercel renombra `AGENTS.md` a `REFERENCE.md`; Cloudflare rehace `security-audit` (revisión de `SKILL.md`, red y ejecución de procesos; no línea por línea).
- T2: merges `ddf93bd` (#28), `f16be0d` (#29), `28ef9d6` (#30), `fd75fe4` (#31) y `b8a51f3` (#32), sin conflictos.
- T3: en el commit que agrega este documento.
- T4: `validate` 0 errores y 2 avisos previos; `skill_lint` 0 errores; `eval_kit` 9 correctos; `catalog --check` en sincronía; 25 de 25 suites.

**Pendiente:** push de `main` (decisión del usuario) y confirmar que CI pasa en GitHub.

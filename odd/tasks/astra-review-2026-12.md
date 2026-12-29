# Correcciones de la revisión de GPT-6.3 Astra, diciembre de 2026

Rama: `main` local y un solo commit, por pedido explícito (sin rama de feature, push ni PR) · Entrega: `exception-ok` (puede superar 400 líneas: un commit pedido por el usuario) · Ruta: delegada, tres redactores con archivos disjuntos (disparador: más de 2 archivos no triviales) · TDD: activo, pedido por el usuario (cada prueba falla en `f1f98b9` antes del arreglo) · Runner: `bash tests/<nombre>_test.sh` y los controles de `AGENTS.md` · RDD: desactivado (global)

**Objetivo:** corregir los hallazgos A-01 a A-09 de la revisión independiente sobre `f1f98b9`, con prueba de regresión.
**Por qué:** `adb-phone.sh down` podía borrar un túnel ajeno, `eval_kit.py run` podía gastar toda la corrida sin guardar el informe, y varios controles aceptaban datos imposibles o no comprobaban lo que decían.
**Fuera de alcance:** push, PR, editar `external/` o `vendor/`, traducir skills, pruebas con teléfono o servicios reales.

## Decisiones

- A-01: el estado guarda `clase=puerto destino`. Un túnel sustituido se conserva, se avisa y se olvida; `down` sale con 0 porque no queda nada propio. Las líneas del formato anterior siguen siendo válidas: su destino se deduce.
- A-02: se comprueba el destino antes del primer caso; se escribe por archivo temporal y, si aun así falla, el informe va a la carpeta temporal del sistema y se sale con 2.
- A-03: un SHA o una fecha distintos del gitlink pasan de aviso a error en `validate`, `catalog` y `catalog --check`.
- A-04: la suma no puede exceder `total`; no se exige igualdad porque mutmut incluye en `total` mutantes sin revisar y rechazados por tipos que no exporta.
- A-09: códigos admitidos `es` y `en`, los únicos en uso. No se traduce ningún skill.

## Tareas

- [x] T1 · Scripts de skills: A-01, A-04 y A-06.
- [x] T2 · Evaluador y pruebas de infraestructura: A-02, A-05 y A-08.
- [x] T3 · Catálogo y metadatos: A-03, A-07 y A-09, con `docs/`.
- [x] T4 · `CHANGELOG.md`, controles de `AGENTS.md`, todas las suites y comprobación de que las pruebas nuevas fallan con el código de `f1f98b9`.

Añadidas tras la verificación de Astra sobre `1d30d47`, que dio A-02 por parcial y encontró una regresión en A-06:

- [x] T5 · V-01 y V-03 en `eval_kit.py`: elegir la forma de guardar antes del primer caso y rechazar si el informe anterior no se podría conservar; un informe con enlaces duros se reescribe en su sitio.
- [x] T6 · V-02 en `mock-audit.sh`: si falla la enumeración de archivos, salir con 2 en vez de «sin archivos».
- [x] T7 · `CHANGELOG.md`, controles, todas las suites y pruebas nuevas contra `1d30d47`.

## Evidencia

- Línea base en `f1f98b9`: 5 controles con código 0 y 25 de 25 suites.
- T1 a T3 en el commit que agrega este documento. Pruebas nuevas con el código de `f1f98b9` y con el arreglo:

| Suite | Código anterior | Con el arreglo |
|---|---|---|
| `adb_phone` (A-01) | 62 bien, 15 fallan | 77 bien |
| `eval_kit` (A-02) | 184 bien, 30 fallan | 214 bien |
| `toolkit` (A-03, A-07, A-09) | 74 bien, 51 fallan | 125 bien |
| `mutmut_gate` (A-04) | 28 bien, 29 fallan | 57 bien |
| `mock_audit` (A-06) | 63 bien, 50 fallan | 113 bien |

- A-05: con el bucle de CI cambiado por `echo`, la prueba anterior pasaba 20 de 20 y la nueva falla; también rechaza `|| true`, `|| exit 1` y una condición que omita el paso. Sin mutar: 29 bien.
- A-08: laguna de la prueba, no del instalador. La autoprueba con un instalador que sale con 7 falla con el `expect_stack` anterior. Ahora: 197 bien.
- T4: `validate` 0 errores y 2 avisos previos; `skill_lint` 0 errores; `eval_kit` 9 correctos; `catalog --check` en sincronía; `bash -n install.sh` bien; 25 de 25 suites.

Segunda ronda, T5 a T7, en el commit `fix(audit): cerrar A-02 y A-06 tras verificación Astra`. Pruebas nuevas con `1d30d47` y con el arreglo:

| Suite | `1d30d47` | Con el arreglo |
|---|---|---|
| `eval_kit` (V-01, V-03) | 229 bien, 15 fallan | 244 bien |
| `mock_audit` (V-02) | 130 bien, 25 fallan | 155 bien |

- T7: los cinco controles con código 0 y 25 de 25 suites.

**No verificado:** teléfono real, JSON de una corrida real de mutmut, ejecución en GitHub, macOS.

## Fuera de este cambio, por decidir

- `mock-audit.sh`: un archivo en la raíz cuyo nombre empieza por `-` se cuenta con 0 mocks (`grep` lo toma como opción).
- `mock-audit.sh`: con una carpeta sin rastrear ilegible, `git ls-files --others` solo avisa y sale con 0, así que las ramas de git informan del resto.
- `eval_kit.py`: un informe montado aparte (`EBUSY`) y sin permiso de lectura solo falla al guardar; el informe nuevo va a recuperación.
- `toolkit.py`: una fecha imposible sin comillas en `community.yaml` termina en traza (`ValueError` de PyYAML).
- `adb-phone.sh`: la identidad de un `forward` no incluye el serial del teléfono; falta comprobarlo con dos dispositivos.

**Pendiente:** push de `main` (decisión del usuario) y confirmar que CI pasa en GitHub.

---
name: pic-lab-sim
description: "Simulación de prácticas de microcontroladores PIC (PIC16F84A y PIC16F877A) con gputils, SDCC y un emulador PIC14, y armado del informe de laboratorio con esquemas, capturas y PDF. Usar cuando el usuario pida montar o simular una práctica de PIC, compilar .asm o .c para PIC, verificar firmware sin hardware, generar capturas de LCD, teclado o display de 7 segmentos, o armar el informe con formato de laboratorio."
metadata:
  added: "2026-12-06"
  updated: "2026-12-06"
  review-by: "2027-06-06"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# PIC Lab Sim

Verifica el firmware **ejecutándolo**, no solo compilándolo, y entrega un informe que declare
con qué se simuló. El objetivo es que una práctica de PIC quede cerrada sin depender de hardware
ni de una licencia de Proteus, y que la evidencia sea reproducible: `.hex` + emulador + capturas
+ esquemas.

## Flujo

1. **Alcance.** Identifica práctica, dispositivo (16F84A o 16F877A), periféricos, rango pedido
   (p. ej. `0..X` si el enunciado lo define) y formato de entrega. Si la cátedra exige capturas
   de Proteus, confirma si hay una licencia disponible antes de prometerlas.
2. **Toolchain.** Instala gputils (`gpasm`), SDCC, Python con Pillow y matplotlib, y PICSimLab
   como apoyo. Comandos y rutas en `references/toolchain.md`.
3. **Ensamblador.** Ensambla con `gpasm -I "<GPUTILS>/header"` y fusibles `__CONFIG`
   (XT, WDT off, PWRTE on, CP off). Verifica que el `.hex` traiga la palabra de configuración.
4. **C.** Compila con SDCC a `.asm`, ensambla con `gpasm -c` y enlaza con `gplink` usando el
   `.lkr` del dispositivo. **No uses el arranque de SDCC**: su `crt0` para PIC14 no enlaza con
   gputils y deja el programa en un lazo. Sustitúyelo por un `GOTO main` (exige
   `main < 0x800`) y fija la configuración. Sin `crt0`, `.data` y `.bss` no se inicializan:
   asigna toda variable en `main` antes de usarla (ver `references/toolchain.md`, «Arranque mínimo»).
5. **Verifica ejecutando.** Corre el `.hex` en un emulador PIC14 ciclo a ciclo: puertos, TMR0,
   interrupción externa, LCD HD44780, teclado 4×4 y display de 7 segmentos. Mide tiempos
   (196 ms, 983 ms) y registra estados reales (byte de PORTB, DDRAM del LCD), no supuestos.
6. **Figuras.** Genera diagramas de conexión (cajas + buses, sin cruces) y capturas del estado
   simulado. Cada figura debe tener pie numerado y ser citada en el texto.
7. **Informe.** Sigue la plantilla de la cátedra: encabezado, y por montaje
   Descripción del Montaje → Resultados → Análisis de Resultados, una hoja por montaje;
   al final Conclusiones y Referencias. Detalle en `references/informes.md`.
8. **PDF y entrega.** Convierte Markdown a HTML y luego a PDF con Chromium (`page.pdf`), con
   imágenes embebidas en base64. Verifica páginas e imágenes del PDF antes de comprimir el ZIP.

## Errores conocidos y cómo evitarlos

| Síntoma | Causa | Acción |
|---|---|---|
| `Include file "p16f84a.inc" not found` | `gpasm` no resuelve su carpeta `header` si la ruta tiene espacios | Pasa `-I "<GPUTILS>/header"` o define `GPUTILS_HEADER_PATH` |
| `error: Linker script not specified` | SDCC no pasa el `.lkr` a gplink | Enlaza a mano con `-s <GPUTILS>/lkr/<dev>_g.lkr` |
| El `.hex` de C no arranca o se cuelga | `crt0`/`cinit` de SDCC-pic14 incompatible con gputils | `GOTO main` en la palabra 0, `main < 0x800` y configuración explícita; inicializa `.data`/`.bss` en `main` |
| El programa se cuelga al «limpiar RAM» | `CLRF INDF` recorre los espejos de FSR/STATUS y pisa registros | No limpies RAM por indirecto; inicializa variables en C |
| En Proteus arranca en RC o se resetea | `.hex` sin palabra de configuración (WDT y LVP activos) | Fija `0x3FF1` (16F84A) o `0x3F71` (16F877A) |
| RB3 no funciona como fila del teclado | LVP habilitado en el 16F877A | Deshabilita LVP en la configuración |
| El LCD no muestra nada | Faltó espera >15 ms tras el encendido o el pulso de EN | Espera inicial y secuencia `0x38, 0x0C, 0x06, 0x01` |
| Una pulsación conmuta varias veces | Rebote mecánico | Limpiar `INTF` no filtra el rebote por sí solo: espera el rebote y limpia `INTF` antes de `RETFIE`, o mejor setea un flag en la ISR y temporiza fuera (40 ms bloqueando la ISR es un antipatrón: decláralo) |
| El temporizador pierde un desborde | `TMR0 = 0` antes de limpiar `T0IF` | Limpia `T0IF` primero; 65.536 ms supone prescaler 1:256 (sin prescaler: 256 µs) |
| LED y zumbador en un solo pin | 25 mA por pin; un zumbador activo consume 15–30 mA | Transistor (2N2222) o pines separados |

## Recuperación de errores

- **No compila en asm:** confirma el `-I` de los headers y el `LIST P=`; revisa que el símbolo
  exista en el `.inc` antes de tocar el código.
- **No compila en C:** aísla con `sdcc -S` (solo genera `.asm`); si el `.asm` es válido, el fallo
  está en el ensamblado o el enlace, no en el C.
- **El `.hex` no arranca:** desensambla la palabra 0; debe ser `GOTO main`. Si no, el parche de
  arranque no se aplicó. Comprueba también la palabra de configuración.
- **La simulación no coincide con la teoría:** instrumenta el emulador (PC, W, FSR, TMR0) antes de
  cambiar el firmware; el error suele estar en la secuencia de configuración, no en la lógica.
- **El informe desborda una página:** recorta las imágenes al contenido (bbox) y limita su altura
  por clase CSS; no reduzcas la letra del cuerpo.
- **No hay Proteus:** declara la metodología en la portada, entrega los `.hex` compatibles con
  ISIS y una guía de montaje; no afirmes que se usó Proteus.

## Cuándo no usar

- No usar para PIC32, ARM, AVR o ESP: otro toolchain y otro emulador.
- No usar para diseño de PCB ni para producción; este flujo es de laboratorio docente.
- Si hay Proteus con licencia y la cátedra exige capturas de ISIS, úsalo directamente y limita
  este skill a la compilación, verificación y armado del informe.

## Referencias

- `references/toolchain.md`: versiones, comandos verificados, arranque mínimo y palabras de
  configuración.
- `references/proteus.md`: límites de la demo, compatibilidad de los `.hex` y guía de montaje.
- `references/informes.md`: plantilla de laboratorio, reglas de maquetación y checklist de
  revisión (errores ya detectados en una entrega real).

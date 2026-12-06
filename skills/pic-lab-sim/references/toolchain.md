# Toolchain verificado

Probado en Windows 10 con: gputils **1.5.2**, SDCC **4.6.0**, PICSimLab **0.9.3**, Python **3.12**
(Pillow, matplotlib, pymupdf) y Chromium vía Playwright para el PDF.

Rutas de referencia en Windows (en Linux/macOS, `gpasm` y `gplink` suelen estar en el `PATH` y
los headers en `/usr/share/gputils/header`; SDCC usa `/usr/share/sdcc/lib/pic14` y
`/usr/share/sdcc/non-free/lib/pic14`):

```text
%GPUTILS% = C:\Program Files (x86)\gputils
%SDCC%    = C:\Program Files\SDCC
```

## Ensamblador (PIC16F84A / PIC16F877A)

```bat
"%GPUTILS%\bin\gpasm.exe" -I "%GPUTILS%\header" -o app.hex app.asm
```

- El `-I` es obligatorio si `%GPUTILS%` tiene espacios; sin él, `gpasm` no encuentra
  `p16f84a.inc` aunque el archivo exista.
- Fusibles en el `.asm`: `__CONFIG _XT_OSC & _WDT_OFF & _PWRTE_ON & _CP_OFF`.
- Verificación: el `.hex` debe incluir una línea `:02400E00...` (palabra de configuración en
  `0x2007`).

## C con SDCC (sin el arranque de SDCC)

SDCC para PIC14 genera `.asm`; el ensamblado y el enlace se hacen con gputils:

```bat
"%SDCC%\bin\sdcc.exe" -S -mpic14 -p16f84a --use-non-free app.c
"%GPUTILS%\bin\gpasm.exe" -c -o app.o app.asm
"%GPUTILS%\bin\gplink.exe" -w -r -m -o app.hex ^
  -s "%GPUTILS%\lkr\16f84a_g.lkr" ^
  -I "%SDCC%\lib\pic14" -I "%SDCC%\non-free\lib\pic14" ^
  app.o libsdcc.lib pic16f84a.lib
```

Para el 16F877A cambia `-p16f877a`, `16f877a_g.lkr` y `pic16f877a.lib`.

### Por qué no se usa el `crt0` de SDCC

`libsdcc` trae un arranque que copia `.cinit` a `idata`; con el linker de gputils el símbolo
`_cinit` queda sin sección, el lazo de copia lee código como datos y el programa nunca llega a
`main` (o limpia RAM pisando FSR/STATUS por los espejos de banco). Solución: ignorar ese arranque
y saltar directo a `main`.

### Arranque mínimo (una sola instrucción)

1. Lee `_main` del `.map` que produce `gplink -m`.
2. Verifica `_main < 0x800`: `GOTO` solo codifica 11 bits de dirección. Si el código crece,
   mueve `main` a la página 0 o carga `PCLATH` antes del salto.
3. Escribe en la palabra 0 un `GOTO main`: `0x2800 | (main & 0x7FF)`.
4. Fija la palabra de configuración.

**Costo de saltear el `crt0`:** las secciones `.data` y `.bss` (globales/estáticas de C) ya no se
inicializan. Todo objeto con estado debe asignarse en `main()` antes de usarse; si no, el primer
valor es basura de RAM.

```python
# fragmento de referencia: parchea un .hex ya enlazado
import re
main = int(re.search(r"_main\s+0x([0-9A-Fa-f]{6})\s+program", open(map_path).read()).group(1), 16)
goto = 0x2800 | (main & 0x7FF)   # GOTO main (exige main < 0x800)
# escribe goto en las direcciones 0x0000-0x0001 y la config en 0x2007
```

No borres RAM: el código C debe inicializar sus variables (las estáticas de SDCC no reciben
`memset`). En la práctica esto se cumple si toda variable se asigna antes de leerse.

## Palabras de configuración

| Dispositivo | Valor | Bits |
|---|---|---|
| PIC16F84A | `0x3FF1` | XT, WDT off, PWRTE on, CP off |
| PIC16F877A | `0x3F71` | XT, WDT off, PWRTE on, BOREN on, **LVP off**, CP/CPD off |

`LVP off` es obligatorio para usar RB3 como fila del teclado en el 16F877A. Sin configuración, el
hex arranca en RC y con WDT activo: en Proteus se reinicia o no corre.

Cómo generar el valor con el propio toolchain:

```asm
        LIST P=16F877A
        #include <p16f877a.inc>
        __CONFIG _XT_OSC & _WDT_OFF & _PWRTE_ON & _BOREN_ON & _LVP_OFF & _CP_OFF & _CPD_OFF
        ORG 0x0000
        GOTO $
        END
```

Ensambla ese archivo y lee la línea `:02400E`.

## Emulación y verificación

Emulador mínimo: memoria de programa y de datos, bancos con RP0/RP1, FSR/INDF con IRP, TMR0 con
preescalador, interrupción INT por flanco y periféricos virtuales (LCD, teclado, 7 segmentos).

Checklist de un `.hex` listo:

- [ ] Palabra 0 = `GOTO main` (o vector de reset correcto).
- [ ] Configuración en `0x2007` (XT, WDT off, LVP off).
- [ ] `TRIS` y `PORT` inicializados en `main`.
- [ ] Tiempos medidos: retardo del lazo; 65.536 ms por desborde de TMR0 a 4 MHz **con prescaler 1:256** (sin prescaler son 256 µs).
- [ ] LCD: espera >15 ms y secuencia `0x38, 0x0C, 0x06, 0x01`.
- [ ] Teclado: filas salida, columnas entrada, `RBPU = 0`.
- [ ] Interrupción: `INTF` limpio al entrar y antes de `RETFIE`.

## PICSimLab

- Soporta PIC16F628A (McLab1) y PIC16F877A (PICGenios/McLab2), pero **no PIC16F84A**: no sirve
  como única verificación para la práctica 6.
- Úsalo como segunda opinión de placas completas; para el 16F84A hace falta un emulador propio
  (núcleo de 14 bits, TMR0, INT, puertos y modelos de LCD/teclado/7 segmentos). Este skill no
  incluye ese emulador: si no existe en el entorno, impleméntalo con el checklist de arriba o
  limita la verificación al 16F877A en PICSimLab y decláralo.

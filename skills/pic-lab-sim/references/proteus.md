# Proteus: qué se puede y qué no

## Límites de la versión gratuita

La demo oficial de Proteus Design Suite:

- **No permite guardar** diseños propios.
- **No simula diseños propios** de microcontrolador (solo ejemplos incluidos).
- Limita la simulación de MCU a una ventana de evaluación.

Conclusión: la demo **no sirve** para armar y entregar una práctica. Es una restricción comercial deliberada, no un fallo del programa: no la registres como papercut. El instalador completo
requiere licencia; el `.rar` que suelen distribuir las cátedras puede estar detrás de Cloudflare,
por lo que no es una dependencia confiable.

## Qué hacer si no hay Proteus

No prometas capturas de ISIS. En su lugar:

1. Compila y verifica el firmware con el emulador PIC14 (ver `toolchain.md`).
2. Entrega los `.hex` con la palabra de configuración correcta; son **compatibles con Proteus
   ISIS** tal cual.
3. Incluye esquemas de conexión y una guía de montaje con los nombres de componente de ISIS.
4. Declara la metodología en la portada del informe: emulador ciclo a ciclo sobre los `.hex`
   reales, con modelos de LCD, teclado y display.

Una vez con Proteus disponible, cada montaje se reproduce en 10–15 minutos cargando el `.hex`.

## Montaje en ISIS

| Elemento | Librería de Proteus |
|---|---|
| PIC16F84A / PIC16F877A | `Microprocessor ICs` |
| LCD 16×2 | `Display > LM016L` (o `LM041L`) |
| Teclado 4×4 | `Keypads` o botones en matriz |
| Display 7 segmentos ánodo común | `7SEG-MPX1-CA` |
| DIP switch | `DIPSW_4` / `DIPSW_8` |
| Cristal, capacitores, resistencias | `CRYSTAL`, `CAP`, `RES` |
| Pulsador, LED | `BUTTON`, `LED-RED` |

Propiedades del microcontrolador:

- **Program File**: ruta del `.hex`.
- **Clock Frequency**: 4 MHz.
- El `.hex` ya trae `XT` y `WDT off`; si el proyecto se armó sin configuración, el PIC arranca en
  RC y se reinicia por WDT.

## Detalles que suelen fallar en ISIS

- **LVP y RB3**: en el 16F877A, si LVP queda habilitado, RB3 no funciona como E/S normal. El
  teclado de la práctica 7 usa RB3 como fila.
- **LCD**: `RW` a GND si no se lee; `RS` y `EN` en pines distintos. Sin la espera inicial el
  primer comando `0x38` se pierde.
- **Teclado**: las columnas necesitan pull-up (interno con `RBPU = 0` o externo de 10 kΩ).
- **Display ánodo común**: el común va a +5 V y los segmentos se activan con 0; una tabla de
  cátodo común invierte todos los dígitos.
- **Reloj**: el cristal de 4 MHz con 22 pF va entre OSC1/OSC2; 22 nF es un error de la lista de
  materiales, no del oscilador.

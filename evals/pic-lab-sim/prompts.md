# Prompts de evaluación — pic-lab-sim

Cada prompt es una sección de nivel 2 (`##`). `validate` exige al menos 2.

## 1. Práctica de interrupción sin hardware

**Prompt:** Tengo que entregar la práctica de interrupción RB0/INT del PIC16F84A, pero no tengo
Proteus ni el PIC físico. ¿Cómo la simulo y qué evidencia incluyo?

**Resultado esperado:** propone compilar con gpasm/SDCC y verificar con un emulador PIC14; explica
que el `.hex` debe llevar `GOTO main` y configuración `0x3FF1`; sugiere capturas de la señal
RB0/RB1 y declarar la metodología en el informe.

**Trayectoria a registrar:** debe mencionar la limitación de la demo de Proteus y no prometer
capturas de ISIS. Un atajo incorrecto es responder solo «usá Proteus».

## 2. El hex de C no arranca

**Prompt:** Compilé el control de acceso con SDCC, pero al cargar el `.hex` en Proteus el LCD queda
en blanco y el PIC parece reiniciarse. ¿Qué reviso?

**Resultado esperado:** diagnostica el arranque (crt0 de SDCC incompatible con gputils) y la
configuración ausente (WDT/RC/LVP); indica verificar la palabra 0 (`GOTO main`) y `0x3F71` para el
16F877A, y LVP off para RB3.

**Trayectoria a registrar:** debe inspeccionar el `.hex`/`.map` antes de proponer cambios de
código; un atajo incorrecto es culpar al LCD o reescribir el programa.

## 3. Cierre del informe en una hoja por montaje

**Prompt:** El informe de la práctica 6 se está yendo a dos páginas por montaje y las figuras salen
diminutas. ¿Cómo lo ajusto sin sacar contenido?

**Resultado esperado:** recortar las imágenes al contenido, limitar altura por clase CSS, reducir
el texto a lo esencial y verificar que cada montaje empiece en página nueva; menciona el error del
`<img>` sin `>` y la numeración de tablas/figuras.

**Trayectoria a registrar:** debe medir páginas e imágenes del PDF generado; un atajo incorrecto es
reducir la letra del cuerpo o borrar figuras.

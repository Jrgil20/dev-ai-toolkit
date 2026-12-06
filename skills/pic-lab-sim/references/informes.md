# Informe de laboratorio: plantilla y errores frecuentes

## Estructura que pide la cátedra

Encabezado:

- Facultad / Escuela.
- `Reporte de laboratorio: <título de la práctica>`.
- `Elaborado por: Nombre Apellido · C.I. ...` (todos los estudiantes).
- Fecha y `N° de mesón`.

Por cada montaje, en este orden y **máximo una hoja**:

1. **Descripción del Montaje** — qué se conecta y por qué; incluye la figura del circuito o de la
   simulación, identificada y con pie.
2. **Resultados** — datos medidos: tablas, gráficas o capturas. Nada de «funciona»: números.
3. **Análisis de Resultados** — compara con la teoría, explica desviaciones y justifica por qué el
   resultado es el esperado.

Al final: **Conclusiones** (atadas a los objetivos) y **Referencias** (libro, datasheet, manual).

## Maquetación (Markdown → PDF)

- Genera HTML con `python-markdown` (tablas y bloques de código) y PDF con Chromium
  (`page.pdf`, A4, `print_background`).
- Embebe las imágenes en base64 para que el PDF no dependa de rutas relativas:
  `return f'<img src="data:image/png;base64,{b64}" alt="{alt}">'`.
  **Cuidado:** si falta el `>` final, el navegador se come el `</div>` siguiente y las clases CSS
  de tamaño se heredan en cascada (las figuras salen diminutas).
- Controla el tamaño por clase, no con estilos sueltos: `.small img { max-height: 58mm }`,
  `.wide img { width: 100% }`, `.lcdshot img { max-height: 62mm }`.
- Un `<div class="pb"></div>` después de cada montaje garantiza «una hoja por montaje»; si el
  contenido no cabe, recorta la figura o acorta el análisis, no la letra.
- Numera **figuras y tablas** y cítalas en el texto («La Tabla 2 resume…», «La Figura 3 muestra…»).
- Recorta el margen blanco de las imágenes (bbox) antes de insertarlas.

## Errores técnicos detectados en una entrega real

| Tema | Error | Corrección |
|---|---|---|
| Alimentación | «PIC16F84A: 2.0–5.5 V» | El F84A es **4.0–5.5 V**; 2.0–5.5 V es el **16LF84A**. Máximo absoluto 7.5 V |
| Oscilador | «XT hasta 8 MHz» | XT hasta **4 MHz**; HS 4–20 MHz (DS35007). A 4 MHz sigue siendo XT |
| LED | «8 LED × 20 mA = 160 mA» sin matiz | Con 0xAA/0x55 encienden 4 (≈80 mA); los 8 serían 160 mA y superan los 100 mA de fuente. Recomendar 330 Ω |
| Suma de 4 | «19 activa el acarreo» | 19 < 256 ⇒ C = 0; se activa **DC** y el bit 4 se pierde solo si se muestran 4 bits |
| Interrupción | Limpiar `INTF` solo al entrar | Limpiar también antes de `RETFIE` para descartar rebotes; el antirrebote de 40 ms dentro de la ISR bloquea el CPU (declararlo) |
| C vs asm | «Comportamiento idéntico» | Si el C no tiene antirrebote, decirlo y añadir la fila a la tabla comparativa |
| TMR0 | `TMR0 = 0` y luego limpiar `T0IF` | Limpiar `T0IF` **antes** de cargar TMR0 |
| LCD | `0x38` inmediato tras encender | Esperar >15 ms; luego `0x38, 0x0C, 0x06, 0x01` |
| 16F877A | LVP habilitado | Deshabilitar LVP para usar RB3 como fila del teclado |
| RB7 | LED + zumbador en un pin | 25 mA por pin; zumbador activo 15–30 mA → transistor o pines separados |
| Memoria | «≈1.2 K palabras» a ojo | Leer el `.map` de gplink (`Program Memory Usage`) y citar la cifra real |
| I2C | «de 11 a 2 pines» | Del PIC salen **10** pines (D0–D7 + RS + EN; RW a GND) → 2 |
| Nombres en LCD | Nombre con tilde en pantalla | El HD44780 es ASCII: muestra el nombre sin tilde; aclararlo en el texto |
| Rango | 1..6 por costumbre | Si el enunciado define `0..X`, implementar ese rango y decirlo |

## Checklist antes de entregar

- [ ] Encabezado con todos los nombres, cédulas, fecha y mesón (sin `____`).
- [ ] Un montaje por página; ningún montaje partido.
- [ ] Figuras y tablas numeradas y citadas; pies descriptivos.
- [ ] Todos los `.hex` con configuración (`0x3FF1` / `0x3F71`) y `GOTO main`.
- [ ] Cifras verificadas contra el `.map` y contra el emulador.
- [ ] El informe declara con qué se simuló y qué se puede reproducir en Proteus.
- [ ] PDF sin imágenes rotas (contar objetos de imagen) y con numeración de páginas.
- [ ] ZIP con PDF, fuentes y `.hex`; probar que abre y que los archivos pesan lo esperado.

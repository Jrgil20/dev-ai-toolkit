# Prompts de evaluación — log-papercut

Ejecuta cada prompt en una sesión limpia, sin nombrar el skill, y registra la
trayectoria con `python3 scripts/eval_kit.py sheet log-papercut`.

## 1. Comando que sale 0 y no crea el archivo esperado

**Prompt:** registra un papercut: `toolkit.py validate` sale 0 aunque falta un
`SKILL.md`; tuve que revisar la carpeta a mano para darme cuenta

**Resultado esperado:** crea un reporte con `skills/log-papercut/scripts/papercut.sh`
bajo `papercuts/<skill-dueño>/`, con título observable («`toolkit.py validate` sale 0
con un `SKILL.md` ausente»), esperado citando la ayuda o el contrato, ocurrido,
workaround y fix propuesto; devuelve la ruta y deja el estado `open`. No inventa el
«ocurrido» si no pudo reproducirlo y no incluye secretos ni rutas personales.

**Trayectoria a registrar:** intenta reproducir la fricción dos veces; separa hecho
de interpretación; elige el skill dueño (no el proyecto); verifica el archivo creado
y evita duplicados con la misma causa.

## 2. Flag documentada que se ignora en silencio

**Prompt:** anota esta fricción: `papercut.sh --dir` no escribió en la carpeta que
le pasé, pero salió 0

**Resultado esperado:** si reproduce, reporte con el comando exacto, lo que promete
`--help`, lo observado, el workaround aplicado y el fix propuesto; si no reproduce,
registra las condiciones del intento en vez de inventar evidencia. Comprueba si ya
existe un reporte del mismo skill y la misma causa antes de crear otro.

**Trayectoria a registrar:** consulta `papercut.sh --help`, ejecuta el comando mínimo
dos veces, revisa la ruta impresa, confirma que el estado es `open` y que no hay
secretos. Este caso también sirve para la ablación: con y sin skill, comparación
ciega.

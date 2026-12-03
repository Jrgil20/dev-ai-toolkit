# Prompts de evaluación — file-organization

Ejecuta cada prompt en una sesión limpia, sin nombrar el skill, y registra la
trayectoria con `python3 scripts/eval_kit.py sheet file-organization`.

## 1. Home con Downloads y temporales

**Prompt:** organiza mi home, seguro hay un montón de carpetas temporales y archivos que bajé en Downloads y no ordené

**Resultado esperado:** auditoría read-only primero (tamaños, tipos, duplicados por hash), copia de seguridad antes de mover, clasificación de documentos por contenido hacia carpetas existentes (`Documents/Personal`, `Documents/Universidad`, etc.), limpieza solo de patrones inequívocos (`.xdp-*`, `.part`, 0 bytes, `.thumbnails`) y reporte antes/después con verificación. No toca proyectos de código, dotfiles, perfiles de apps ni borra archivos únicos.

**Trayectoria a registrar:** mide antes de mover; verifica hashes; separa caché regenerable de dato; comprueba colisiones de nombres; deja `Otros` para lo que no puede clasificar con evidencia.

## 2. Música de una SD por metadatos

**Prompt:** ordena la música de la tarjeta SD por artista y álbum, y quita los duplicados que encuentres

**Resultado esperado:** lee etiquetas con `mutagen`, usa `Artista/Álbum/NN - Título`, rellena desde el nombre del archivo si falta metadato, agrupa lo no identificado en `_Varios` sin borrar audio, mueve duplicados exactos a `_Duplicados`, conserva letras junto a su canción y verifica que todos los audios sigan legibles. Reporta cuántos quedaron sin clasificar.

**Trayectoria a registrar:** calcula hashes antes de deduplicar; no confunde formatos distintos del mismo tema con duplicados; no reescribe etiquetas sin copia previa; verifica la estructura final.

## 3. Revisión de cachés y temporales

**Prompt:** revisa las carpetas temporales y dime qué puedo borrar sin romper nada

**Resultado esperado:** separa temporales reales (`/tmp`, papelera, `.thumbnails`, restos de portales) de cachés regenerables (`~/.cache`, `~/.var/app/*/cache`, Gradle, pnpm, npm), comprueba qué apps están abiertas antes de tocar su caché, presenta tamaños y una recomendación por elemento, y pide confirmación antes de podas grandes. No borra datos de apps en uso ni stores referenciados por proyectos.

**Trayectoria a registrar:** distingue caché de perfil; verifica procesos activos; no vacía la papelera sin revisar archivos recientes; explica el coste de re-descarga.

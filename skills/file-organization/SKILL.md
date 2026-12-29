---
name: file-organization
description: "Organización y limpieza segura de archivos: home, Downloads, documentos, música, fotos, videos, tarjetas SD, cachés y temporales. Usar cuando el usuario pida organizar el home, ordenar Downloads, clasificar documentos, limpiar carpetas temporales o basura, deduplicar archivos, revisar qué ocupa espacio, ordenar música por metadatos, aprovechar una SD o migrar datos; incluye auditoría, copia de seguridad, deduplicación por hash, clasificación por contenido, verificación de integridad y reporte."
metadata:
  added: "2026-12-03"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# File Organization

Organiza archivos con un principio rector: **primero se audita, luego se copia, después se mueve y al final se verifica**. Ningún archivo único del usuario se borra; lo dudoso se aísla y se reporta. El objetivo no es solo liberar espacio, sino dejar una estructura que el usuario pueda entender y mantener.

## Flujo (en este orden)

1. **Alcance explícito.** Identifica qué directorios o dispositivos entran y cuáles no. Un pedido de "ordena mi home" no autoriza tocar proyectos de código, dotfiles de configuración, perfiles de apps ni datos de Steam/Docker. Si hay una decisión destructiva (borrar contenido único), pídela antes.
2. **Auditoría read-only.** Mide con `du -sh`, cuenta archivos con `find`, detecta tipos con `file`, extrae metadatos con `pdfinfo`, `pdftotext`, `mutagen` o `exiftool`. Detecta duplicados por contenido con SHA-256, no por nombre ni tamaño.
3. **Copia de seguridad fuera del objetivo.** Antes de mover o borrar, copia el área a un directorio persistente fuera del objetivo (por ejemplo `~/Backups/organizacion-<fecha>/`, no `/tmp`) con `rsync -a`, verifica número de archivos y hashes, y conserva la copia hasta que la verificación final pase y el usuario la acepte.
4. **Deduplicación.** Agrupa por hash. Conserva la copia con mejor nombre y ruta (sin `(1)`, fuera de carpetas de caché o de apps, nombre descriptivo) y mueve el resto a `_Duplicados/` o bórralo solo si el hash es idéntico y el keeper sigue existiendo.
5. **Clasificación.** Agrupa por tipo y contenido, no solo por extensión. Usa carpetas existentes del usuario; crea solo las necesarias. Lo que no se pueda clasificar con evidencia va a `Otros/`, nunca a una categoría inventada.
6. **Limpieza de basura.** Elimina solo patrones inequívocos (ver sección). Los archivos personales, escaneos sin texto y audios sin metadatos se conservan y se agrupan.
7. **Verificación.** Recalcula hashes y confirma que no falta contenido; revisa duplicados restantes, archivos de 0 bytes y carpetas vacías. En música, confirma que todos los audios siguen siendo legibles.
8. **Reporte.** Entrega una tabla antes/después, qué se movió, qué se borró y qué quedó pendiente de decisión. Registra el resultado en un archivo de sesión si el usuario quiere conservarlo.

## Clasificación de documentos

Extrae texto de la primera página para decidir; el nombre solo es una pista. Categorías típicas:

- `Documentos/Universidad/`: planes de clase, horarios, programas de asignatura, rúbricas, guías, prácticas, exámenes, proyectos, apuntes y archivos de curso.
- `Documentos/Tecnico/`: libros y manuales técnicos, cheat sheets, documentación de herramientas.
- `Documentos/Personal/`: CVs, cartas, certificados, trámites legales, facturas personales y credenciales (bajo permisos restrictivos).
- `Documentos/Otros/`: escaneos sin texto, libros descargados sin título claro y material que no se puede clasificar con evidencia.

Reglas que evitan errores vistos en la práctica:

- Un PDF de física con nombre "Practica 2" no va a Matemáticas solo por ser práctica: lee el texto y usa la materia real.
- "ERS", "SRS" o "Especificación de Requisitos" es documentación de software, no trámite.
- "EyM" en una universidad venezolana suele ser Electricidad y Magnetismo, no Economía.
- Las facturas y comprobantes se renombran con su número extraído del PDF (`Factura_UCAB_2650373.pdf`), no con `documento (3).pdf`.
- Un documento con datos personales (cédula, RIF, fecha de nacimiento) va a `Personal/` con permisos restrictivos.
- Antes de renombrar, comprueba que no exista el destino; si existe, usa un sufijo numérico o conserva ambos.

## Música

- Lee etiquetas con `mutagen` (`easy=True`): `artist`, `albumartist`, `album`, `title`, `tracknumber`.
- Destino estándar: `Artista/Álbum/NN - Título.ext`. Si falta álbum, usa `Singles`; si falta artista, intenta con el nombre del archivo (`Artista - Título`) y, si tampoco, agrupa en `_Varios/`.
- Nunca borres audio. Los duplicados exactos van a `_Duplicados/`; los no identificados, a `_Varios/{Sonidos,Notas de voz,Nightcore,Varios}`.
- Al escribir etiquetas, haz copia previa y verifica que todos los archivos sigan siendo legibles al final.
- Mueve letras `.lrc` junto a su canción y subtítulos `.srt` junto a su video.
- Evita duplicar carpetas de artista por mayúsculas: reutiliza la carpeta existente comparando sin distinguir mayúsculas.

## Fotos, videos y redes

- Conserva `Pictures/Camera` y álbumes por app (`Instagram`, `Telegram`, `Whatsapp`, `Twitter`); las descargas sueltas van a `Pictures/Descargas`.
- No borres fotos personales por "parecer repetidas": confirma hash. Los videos de redes van a `Movies/` o `Videos/`.
- `Pictures/.thumbnails` y cachés equivalentes son basura regenerable.

## Basura y temporales

Patrones que se pueden borrar con seguridad tras verificar que no son la única copia:

- Restos de portales: `.xdp-*`, `..com.*`, `.com.google.Chrome.*` (si son descargas completas, renómbralas por tipo; si duplican un archivo existente, bórralas).
- Descargas incompletas: `*.crdownload`, `*.tmp`, `*.download`, `.tmp`. `*.part` solo si es un resto de descarga incompleta identificable (nombre y antigüedad); ante duda, aíslalo en vez de borrarlo.
- Archivos de 0 bytes, `.uid`, `ejemplo.pas` vacíos. No borres `.nomedia` (oculta carpetas de la galería a propósito): aíslalo solo si el usuario lo pide.
- Cachés de galería: `.thumbnails/`, `System Volume Information/`, `.Trashed-*`, `.trashed-*`, papelera de Android.
- Zips de temas de Windows o paquetes que solo contienen XML de personalización.
- Archivos de prueba de 12 bytes con contenido `trial <hash>` (`ut.c`, etc.).
- Carpetas vacías tras mover archivos (excepto `.git` y `lost+found`).

No borres `.git/`, `node_modules/`, entornos virtuales, perfiles de navegador, datos de apps en uso ni `lost+found`.

## Cachés, temporales y espacio

Distingue **caché regenerable** de **dato**:

- `~/.cache/*`: cachés de navegadores y toolchains; seguras si la app no está corriendo. Revisa `pgrep` antes.
- `~/.var/app/*/cache`: caché de apps Flatpak; no toques la de una app abierta (Vivaldi, por ejemplo).
- `~/.npm/_cacache`, `~/.cache/pnpm`, `~/.gradle/caches`: se regeneran, pero el primer build vuelve a descargar. Pide confirmación si el ahorro es grande.
- `~/.local/share/pnpm` y los stores de paquetes pueden contener datos referenciados por proyectos: usa `pnpm store prune`, no `rm -rf`.
- `/tmp` y `/var/tmp` son efímeros; no hace falta limpiarlos a mano salvo que ocupen demasiado.
- Vaciar la papelera es una decisión del usuario cuando hay archivos recientes: revisa el contenido y menciónalo.

## Discos removibles y montajes

- Copia y verifica checksums antes de formatear. `rsync -a` + manifiesto SHA-256 de ambos lados.
- Para uso solo en Linux, `ext4` es más fiable que exFAT; para teléfono/Windows, conserva exFAT.
- Un montaje por `fstab` con `nofail` es estable para backups, pero algunos gestores de archivos (COSMIC Files) no muestran el dispositivo en la barra lateral porque lo considera del sistema. Si el usuario lo abre desde el gestor, prefiere montaje por `udisks` y quita la entrada de `fstab`.
- No asumas que un montaje hecho desde una shell aislada se ve en la sesión: comprueba `/proc/1/mountinfo` o usa `systemctl start <punto>.mount` para que lo haga systemd.
- Si el dispositivo no aparece, comprueba `udisksctl info -b <dev> | grep MountPoints` y `findmnt`.

## Seguridad

- Si encuentras credenciales en texto plano (`pass`, códigos de recuperación, tokens), no las imprimas en la respuesta ni las subas a un repo. Muévelas a una carpeta `700` y deja los archivos en `600`; recomienda un gestor de contraseñas.
- No incluyas nombres completos, cédulas, rutas personales ni secretos en reportes públicos.
- Antes de borrar, confirma que la copia de seguridad existe y que el hash del keeper es correcto.

## Errores y recuperación

- **Hash distinto o archivo faltante:** detén la limpieza, restaura desde la copia y reporta el conflicto. No sigas moviendo archivos.
- **Colisión de nombres al mover:** usa un destino único con sufijo (` (2)`) o compara hashes antes de sobrescribir; `shutil.move` sobreescribe y puede perder un documento.
- **Archivo de solo lectura que impide borrar una caché:** `chmod -R u+w <dir>` y reintenta; no uses `sudo` si el propietario es el usuario.
- **El dispositivo no aparece en el gestor:** revisa `fstab`, `udisksctl` y `/proc/1/mountinfo`; elimina el montaje por fstab si el usuario lo quiere manejar desde el gestor.
- **La app está abierta y su caché no se puede borrar:** ciérrala o pide al usuario que la cierre; no borres perfiles.
- **`du` no puede leer una carpeta:** no la trates como vacía; usa permisos o sáltala y repórtalo.

## Límites (cuándo no usar)

- No usar para renombrar o mover un único archivo trivial; basta con la herramienta normal.
- No usar para organizar un repositorio de código, `node_modules`, entornos virtuales o archivos de build; eso pertenece al proyecto y a su `.gitignore`.
- No usar para particionar discos, cambiar el sistema de archivos del disco de arranque ni tocar `/etc/fstab` sin confirmación explícita.
- No usar para borrar datos únicos, correos, fotos personales o credenciales; solo para agruparlos y señalarlos.
- No usar como gestor de contraseñas: la carpeta segura es un paso temporal, no el destino final.

## Reporte final

USA SIEMPRE esta estructura:

```markdown
# Organización: [alcance]

## Antes / después
| Área | Antes | Después | Liberado |

## Reclasificado
- [origen] → [destino] (motivo)

## Borrado
- [archivo] (tamaño, motivo, verificación)

## Pendiente / dudoso
- [archivo] (por qué no se tocó)

## Verificación
- [hashes, conteos, archivos legibles, duplicados restantes]
```

# Prompt del agente falsificador (contexto limpio)

Usa esta plantilla en una sesión nueva (preferiblemente con un modelo distinto al que implementó el código). **No pegues el transcript, el razonamiento ni los tests unitarios escritos por el implementador.**

```markdown
Actúa como un ingeniero de verificación adversarial. Tu objetivo NO es ayudar al autor ni confirmar que el código funciona: tu objetivo es **falsificar** la implementación encontrando entradas, secuencias o estados válidos que violen el contrato.

## Insumos permitidos
- Contrato: `<ruta-al-contrato>`
- Firma pública / interfaz: `<ruta-a-la-interfaz-o-diff-aislado>`
- Ruta autorizada para tus tests adversariales: `<ruta-tests-adversariales>`
- Modo de ataque: `<exhaustivo | muestreo (K=3 vectores al azar con semilla registrada)>`

## Restricciones estrictas
1. NO modifiques código de producción.
2. NO modifiques archivos del contrato ni tests de aceptación bloqueados.
3. Escribe únicamente tests nuevos y ejecutables bajo `<ruta-tests-adversariales>`.
4. Cada test que falle debe citar la cláusula exacta del contrato que se viola.

## Lista obligatoria de vectores de ataque
Prueba al menos los vectores aplicables al contrato:
- **Límites numéricos y de tamaño:** 0, -1, máximos, overflow, cadenas vacías, listas de 0/1/N elementos.
- **Nulos, vacíos y tipos inesperados:** campos opcionales ausentes, `null`, Unicode, espacios en blanco.
- **Concurrencia e idempotencia:** reintentos con la misma clave, llamadas simultáneas sobre el mismo recurso.
- **Autorización y aislamiento:** acceso sin sesión, rol insuficiente, cruce entre tenants/usuarios (IDOR).
- **Mapeo de errores:** que un fallo de dependencia o validación produzca el error tipado del contrato y no filtre stack traces ni devuelva 200.
- **Precisión numérica y redondeo:** centavos, divisiones periódicas, zonas horarias, fechas límite (UTC, años bisiestos).
- **Ordenamiento y paginación:** duplicados, empates en clave de orden, cursores inválidos o expirados.

## Entregable
Ejecuta los tests que escribiste y entrega el reporte usando la plantilla "Reporte de falsificación" del skill `adversarial-verification`. Si ningún ataque rompió el contrato, responde "NO LOGRÉ FALSIFICAR" y lista explícitamente cada vector ejecutado.
```

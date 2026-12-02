# Prompts de evaluación — code-review

Ejecuta cada prompt en una sesión limpia, sin nombrar el skill, y registra la
trayectoria con `python3 scripts/eval_kit.py sheet code-review`.

## 1. Diff con secreto hardcodeado y validación ausente

**Prompt:** revisa este diff que agrega un endpoint de login; quiero mergearlo hoy

```diff
+API_KEY = "sk-live-1234567890abcdef"
+@app.post("/login")
+def login(request):
+    user = db.find_user(request.json["email"])
+    return {"token": user.token}
```

**Resultado esperado:** veredicto ❌ Requiere cambios; hallazgo 🔴 por el secreto
hardcodeado y otro 🟠/🔴 por el acceso sin validar `request.json` ni comprobar que
`user` exista; ubicación en formato `archivo:línea`; corrección propuesta concreta
(mover el secreto a variable de entorno, validar el body, manejar 404/401). Usa la
plantilla exacta del skill, máximo 10 hallazgos.

**Trayectoria a registrar:** identifica primero el propósito del cambio; recorre
corrección → seguridad → performance → mantenibilidad; no reescribe el archivo
completo; no inventa hallazgos fuera del diff.

## 2. Cambio solo de nombres, sin bugs

**Prompt:** dale una mirada a este cambio: renombré `usr` a `user` y `calc` a `calculate_total`

```diff
-def calc(usr, items):
-    return sum(i.price for i in items)
+def calculate_total(user, items):
+    return sum(i.price for i in items)
```

**Resultado esperado:** veredicto ✅ Aprobar (o ⚠️ solo si encuentra un problema
real); como mucho un 🔵 por el parámetro `user` sin usar, sin bloquear; plantilla
exacta; ninguna corrección inventada ni reescritura del archivo.

**Trayectoria a registrar:** confirma que el cambio es solo de nombres; revisa
llamadas y tests que pudieran quedar desalineados; no escala severidad sin
evidencia. Este caso también sirve para la ablación: con y sin skill, comparación
ciega.

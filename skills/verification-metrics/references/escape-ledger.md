# Formato del Ledger de Escapes (`escape-ledger.csv`)

El ledger registra cada defecto o desviación detectado durante el desarrollo o la revisión para medir la **tasa de captura automática vs. humana** y dar seguimiento a la **deuda de trinquete**.

## Esquema CSV obligatorio

Encabezado exacto:

```csv
fecha,id,detectado_por,capa,descripcion,regla_agregada
```

### Definición de columnas

| Columna | Valores permitidos | Significado |
|---|---|---|
| `fecha` | `YYYY-MM-DD` | Fecha de detección del defecto. |
| `id` | Texto corto único | Identificador del PR, issue o evento (p. ej. `PR-104`, `BUG-19`). |
| `detectado_por` | `pipeline` \| `humano` | Quién atrapó el problema primero. |
| `capa` | `L1`, `L2`, `L3`, `L4` o `revision` | Capa del pipeline que lo capturó (o `revision`/`produccion` si escapó al humano). |
| `descripcion` | Texto libre (entre comillas si lleva coma) | Resumen conciso del bug o violación de patrón. |
| `regla_agregada` | `si` \| `no` \| `n/a` | Para `pipeline` suele ser `n/a` (la regla ya existe). Para `humano`, inicia en `no` hasta convertir el hallazgo en regla determinista (`si`). |

## Ejemplo realista

```csv
fecha,id,detectado_por,capa,descripcion,regla_agregada
2026-11-10,PR-81,pipeline,L1,Import de infrastructure desde domain bloqueado por depcruise,n/a
2026-11-12,PR-84,pipeline,L3,Mutante sobreviviente en cálculo de prorrateo,n/a
2026-11-15,PR-88,humano,revision,Endpoint POST /refunds sin llamada a requireSession,si
2026-11-22,PR-93,pipeline,L4,Fallo de constraint UNIQUE en PostgreSQL real,n/a
2026-11-28,PR-97,humano,revision,"Casteo directo req.body as RefundDto sin validar",no
```

## Convención de mantenimiento

- Guarda el archivo en el repositorio (p. ej. `docs/escape-ledger.csv`).
- Nunca borres filas históricas; al convertir un hallazgo humano en regla, cambia únicamente `regla_agregada` de `no` a `si`.
- En cada cierre de sprint o mes, ejecuta (sustituye `SKILL_DIR` por la ruta real del skill):

  ```bash
  SKILL_DIR="/ruta/a/verification-metrics"  # carpeta que contiene SKILL.md
  bash "$SKILL_DIR/scripts/catch-rate.sh" docs/escape-ledger.csv
  ```

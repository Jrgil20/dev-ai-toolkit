# Reglas arquitectónicas y comandos por stack

Referencia operativa de comandos y configuraciones para reforzar decisiones en la Capa 1 del pipeline.

## 1. Semgrep (invariantes custom multi-lenguaje)

Sustituye `SKILL_DIR` por la ruta real del skill:

```bash
SKILL_DIR="/ruta/a/architecture-fitness-functions"  # carpeta que contiene SKILL.md
# Probar las reglas contra sus fixtures emparejados (ruleid: / ok:)
semgrep --test "$SKILL_DIR/assets/semgrep"

# Ejecutar en CI bloqueando el build ante cualquier hallazgo
semgrep --config "$SKILL_DIR/assets/semgrep" --error src/
```

Notas prácticas:
- Mantén cada regla en su propio `.yaml` junto a un archivo de prueba con el **mismo nombre base** (`.ts`, `.py`, etc.) para que `semgrep --test` los empareje automáticamente.
- Evita colocar filtros `paths:` dentro de reglas que pruebas con `semgrep --test`, porque las rutas del directorio de fixtures pueden impedir que coincidan en la prueba.

## 2. TypeScript / JavaScript

### dependency-cruiser (capas y ciclos)

Copia `assets/dependency-cruiser.cjs` a la raíz como `.dependency-cruiser.cjs` y ejecuta:

```bash
pnpm exec depcruise --config .dependency-cruiser.cjs src
```

### ESLint (`no-restricted-imports` por glob de capa)

Ejemplo en formato *flat config* (`eslint.config.mjs`) para reforzar que `src/domain` no importe `infrastructure` ni frameworks:

```js
export default [
  {
    files: ["src/domain/**/*.ts"],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          patterns: [
            {
              group: ["**/infrastructure/**", "**/application/**", "express", "@prisma/client"],
              message: "La capa domain no puede importar capas externas ni infraestructura."
            }
          ]
        }
      ]
    }
  }
];
```

Para límites más ricos por etiquetas de módulos (`domain`, `application`, `infrastructure`), usa `eslint-plugin-boundaries`.

## 3. Python

### import-linter (contratos de capas)

Copia `assets/importlinter.ini` a la raíz como `.importlinter`, ajusta `root_package` y ejecuta:

```bash
lint-imports
```

### Ruff (`TID251` — `flake8-tidy-imports.banned-api`)

En `pyproject.toml`, habilita `TID` y prohíbe módulos o APIs inseguras/no portables:

```toml
[tool.ruff.lint]
select = ["E", "F", "TID"]

[tool.ruff.lint.flake8-tidy-imports.banned-api]
"os.system" = { msg = "Usa subprocess.run con lista de argumentos." }
"requests" = { msg = "Usa el cliente HTTP interno con timeout obligatorio." }
```

Ejecución:

```bash
ruff check .
```

## 4. Java — ArchUnit

```java
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.lang.ArchRule;
import org.junit.jupiter.api.Test;
import static com.tngtech.archunit.library.Architectures.layeredArchitecture;

class ArchitectureFitnessTest {
    @Test
    void layersAreRespected() {
        ArchRule rule = layeredArchitecture()
            .consideringAllDependencies()
            .layer("Domain").definedBy("..domain..")
            .layer("Application").definedBy("..application..")
            .layer("Infrastructure").definedBy("..infrastructure..")
            .whereLayer("Domain").mayOnlyBeAccessedByLayers("Application", "Infrastructure")
            .whereLayer("Application").mayOnlyBeAccessedByLayers("Infrastructure")
            .whereLayer("Infrastructure").mayNotBeAccessedByAnyLayer();

        rule.check(new ClassFileImporter().importPackages("com.example.app"));
    }
}
```

## 5. C# / .NET — ArchUnitNET

```csharp
using ArchUnitNET.Domain;
using ArchUnitNET.Loader;
using ArchUnitNET.Fluent;
using ArchUnitNET.xUnit;
using Xunit;
using static ArchUnitNET.Fluent.ArchRuleDefinition;

public class ArchitectureFitnessTests
{
    private static readonly Architecture Arch = new ArchLoader()
        .LoadAssemblies(typeof(DomainMarker).Assembly, typeof(InfraMarker).Assembly)
        .Build();

    [Fact]
    public void Domain_Must_Not_Depend_On_Infrastructure()
    {
        var domain = Types().That().ResideInNamespace(@"^MyApp\.Domain(\.|$)", useRegularExpression: true).As("Domain");
        var infra = Types().That().ResideInNamespace(@"^MyApp\.Infrastructure(\.|$)", useRegularExpression: true).As("Infrastructure");

        IArchRule rule = domain.Should().NotHaveDependencyOnAny(infra);
        rule.Check(Arch);
    }
}
```

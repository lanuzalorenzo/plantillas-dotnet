# Guía para agentes: CompanyPackage

Punto de partida de una biblioteca .NET 10 publicable como paquete NuGet, creada con la plantilla `ll-nuget`. No incluye aplicación ni feed propio. Este archivo cubre la estructura, la publicación y la verificación del repositorio.

## Estructura

- `src/CompanyPackage/`: biblioteca empaquetable. Solo este proyecto declara `IsPackable` en `true`.
- `tests/CompanyPackage.Tests/`: pruebas de la biblioteca.
- `Directory.Build.props`: versión y licencia del paquete, además de la compilación común de §Código.
- `.github/workflows/publish.yml`: etiqueta `vX.Y.Z`, compilación, pruebas, `dotnet pack` y publicación en GitHub Packages.

## Reglas

- Todo cambio de comportamiento entra con prueba en `tests/CompanyPackage.Tests`.
- La API pública del paquete se documenta y no se rompe sin subir la versión mayor.
- Los metadatos del paquete (`Description`, `PackageTags`, `PackageReadmeFile`) viven en el `.csproj` de la biblioteca; la licencia (`PackageLicenseExpression`) está en `Directory.Build.props` y no se duplica en el workflow.
- Sin secretos versionados: la publicación usa `GITHUB_TOKEN` y el consumidor, un token con `read:packages`.
- Ninguna opción de ejecución desactiva la seguridad; las opciones de la plantilla deciden qué se crea, no apagan controles.
- La versión se fija con `VersionPrefix` o con la etiqueta. `--skip-duplicate` evita republicar una versión existente.

## Código

Se aplica la guía pública [Convenciones de código](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/convenciones-de-codigo.md):

- **DDD pragmático en una biblioteca:** no hay capas de aplicación que separar; el dominio y la API pública viven en `src/CompanyPackage`, con responsabilidades separadas por tipo y sin crear capas vacías ni abstracciones especulativas. Si el paquete crece y necesita puertos, se declaran del consumidor y se justifican con ADR; sin MediatR, AutoMapper, CQRS genérico ni repositorio genérico salvo ADR.
- **SOLID y API pequeña:** interfaces pequeñas del consumidor, dependencias por constructor, composición frente a herencia y opciones validadas al arrancar; sin estado mutable compartido ni service locator.
- **TDD y pruebas:** cada cambio de comportamiento empieza por una prueba que falla por la razón esperada; dominio y lógica con dobles, sin red ni esperas reales; un control nuevo entra con su prueba.
- **Código limpio y errores:** nombres que dicen intención, funciones pequeñas, retorno temprano y sin código muerto; excepciones solo para invariantes rotas y sin capturar `Exception` genérica; los errores explican el motivo sin filtrar datos internos.
- **Configuración centralizada:** `Directory.Build.props` fija la compilación común (`Nullable`, `ImplicitUsings`, `TreatWarningsAsErrors`, `AnalysisLevel` `latest-recommended`, `EnforceCodeStyleInBuild` y `NuGetAudit` en modo `all` con `NU1901`–`NU1904` como errores) y `Directory.Packages.props` la única versión de cada paquete con `ManagePackageVersionsCentrally` y `CentralPackageTransitivePinningEnabled` en `true`; los `.csproj` no repiten esas propiedades ni llevan `Version`. `.editorconfig` solo desactiva un analizador con motivo escrito.

## Verificación

```bash
dotnet restore CompanyPackage.slnx
dotnet build CompanyPackage.slnx -c Release --no-restore
dotnet test CompanyPackage.slnx -c Release --no-build --no-restore
dotnet format CompanyPackage.slnx --verify-no-changes --no-restore
dotnet pack CompanyPackage.slnx -c Release --no-build
gitleaks detect --source . --redact --verbose --exit-code 2
```

La compilación, las pruebas, el formato, los secretos, el análisis estático y el escaneo de dependencias se ejecutan con las acciones compartidas de `core` desde `.github/workflows/ci.yml`. La publicación del SARIF solo corre con el repositorio público; en privado el análisis y el escaneo siguen corriendo y solo se omite la publicación.

**Definición de cambio listo:** los seis comandos anteriores sin fallos y el pipeline en verde, sin bypass.

## Dependabot

Si una PR de Dependabot queda `BEHIND`, actualiza su rama con `gh api -X PUT repos/OWNER/REPO/pulls/N/update-branch`; el push resultante dispara CI y el auto-merge la fusiona. No se automatiza con `GITHUB_TOKEN`: sus eventos no disparan workflows y Dependabot rechaza los comandos de `github-actions[bot]`.

La política de eventos del repositorio debe permitir `pull_request_target` para `.github/workflows/dependabot-auto-merge.yml`; desde el 2026-12-02 GitHub lo bloquea sin ella y el job no arranca ([cambio de GitHub](https://github.blog/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/)). El alta del repositorio crea la política.

## Línea base

Los identificadores y el criterio son los de [`shared-dotnet/docs/linea-base.md`](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/linea-base.md). Esta sección declara los controles obligatorios de un paquete NuGet y lo que comprueba el CI que viaja con la plantilla; lo que depende del repositorio generado queda `Parcial` o `Pendiente` con lo que falta.

| Id | Estado | Evidencia |
|---|---|---|
| `permisos-workflow` | Pendiente | `permissions: contents: read` en la raíz de `.github/workflows/ci.yml` y `.github/workflows/publish.yml`, escritura solo en los jobs de análisis y en el de publicación; falta el primer run del repositorio generado que lo demuestre. |
| `secretos` | Pendiente | job «Detección de secretos (historial completo)» con Gitleaks y `fetch-depth: 0` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sast` | Pendiente | job «Análisis estático (CodeQL)» con `lanuzalorenzo/core/actions/sast@v1.12` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sca` | Pendiente | job «Dependencias (Trivy)» con `lanuzalorenzo/core/actions/scan` sobre el sistema de archivos en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `enlaces` | Pendiente | job «Enlaces relativos» con `lanuzalorenzo/core/actions/check-links` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `dependabot` | Pendiente | `.github/dependabot.yml` cubre NuGet y GitHub Actions; `.github/workflows/dependabot-auto-merge.yml` fusiona parche y menor; falta el primer run del repositorio generado que lo demuestre. |
| `main` | Pendiente | El repositorio generado debe aplicar `regla-rama` con pull request y los checks obligatorios; la plantilla no crea el ruleset. |

## Commits

Formato: `type(scope): imperative summary in English`. Scopes: `package`, `ci`, `tests`, `docs`, `deps`, `repo`. Tipos: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`. Asunto imperativo, conciso y en inglés. El título de la PR y el commit de squash siguen el mismo formato; Dependabot se normaliza a `chore(deps): bump ...`.

Los cambios entran por rama y pull request: `main` exige PR y los checks del pipeline.

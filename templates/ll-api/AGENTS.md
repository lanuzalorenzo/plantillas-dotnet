# Guía para agentes: CompanyApi

Punto de partida de una API HTTP en .NET 10, creada con la plantilla `ll-api`. Trae la estructura en capas, la línea base de seguridad y el CI; no trae negocio, datos ni secretos. Este archivo cubre la estructura, la seguridad y la verificación del repositorio.

## Arquitectura

- Desacoplada: `Domain` sin dependencias, `Application` solo `Domain`, `Infrastructure` de ambas y el host compone todo. No debilites esa separación.
- Toda decisión estructural se documenta como ADR; el primero se crea al tomar la primera decisión que lo merezca.

## Código

Se aplica la guía pública [Convenciones de código](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/convenciones-de-codigo.md):

- **DDD pragmático:** invariantes en `Domain`, casos de uso y puertos en `Application`, adaptadores en `Infrastructure` y composición en el host; sin MediatR, AutoMapper, CQRS genérico ni repositorio genérico sin ADR. Las pruebas de arquitectura bloquean las dependencias prohibidas entre capas.
- **SOLID y TDD:** dependencias por constructor, interfaces pequeñas del consumidor, composición frente a herencia y opciones validadas al arrancar; cada cambio de comportamiento empieza por una prueba que falla por la razón esperada, con dobles y sin red ni esperas en dominio y aplicación.
- **Código limpio y errores:** nombres que dicen intención, funciones pequeñas, retorno temprano y sin código muerto; el borde valida y devuelve `ProblemDetails`; excepciones solo para invariantes rotas y sin capturar `Exception` genérica.
- **Configuración centralizada:** `Directory.Build.props` fija la compilación común (`Nullable`, `ImplicitUsings`, `TreatWarningsAsErrors`, `AnalysisLevel` `latest-recommended`, `EnforceCodeStyleInBuild` y `NuGetAudit` en modo `all` con `NU1901`–`NU1904` como errores) y `Directory.Packages.props` la única versión de cada paquete con `ManagePackageVersionsCentrally` y `CentralPackageTransitivePinningEnabled` en `true`; los `.csproj` no repiten esas propiedades ni llevan `Version`. `.editorconfig` solo desactiva un analizador con motivo escrito.

## Seguridad

- Ninguna opción de ejecución desactiva la seguridad; las opciones de la plantilla deciden qué se crea, no apagan controles.
- Security by Design y OWASP API Security Top 10.
- Los controles compartidos se consumen desde `LL.Security` y `LL.Hosting`; no los reimplementes en el host.
- CORS con denegación por defecto y orígenes explícitos.
- Dockerfile con usuario no privilegiado (`USER $APP_UID`). El CI construye la imagen, comprueba que no ejecuta como root y la escanea con Trivy; las dependencias se escanean con el mismo Trivy sobre los manifiestos.
- Sin secretos ni cadenas reales en el código: `appsettings.Local.json` (ignorado), user-secrets o variables de entorno. `appsettings.Development.json` se versiona sin secretos.
- Pruebas de integración en `tests/CompanyApi.Tests` para cualquier cambio de comportamiento.

## Verificación

```bash
dotnet restore CompanyApi.slnx
dotnet build CompanyApi.slnx -c Release --no-restore
dotnet test CompanyApi.slnx -c Release --no-build --no-restore
dotnet format CompanyApi.slnx --verify-no-changes --no-restore
gitleaks detect --source . --redact --verbose --exit-code 2
```

Las pruebas no ven la cabecera `Server` porque `TestServer` no la escribe. Para comprobarla, arranca la API y mira `/health`:

```bash
ASPNETCORE_URLS=http://127.0.0.1:8099 dotnet run --project src/CompanyApi.Api --no-launch-profile &
curl -sI http://127.0.0.1:8099/health | grep -i '^server:' && echo "publica Server" || echo "sin cabecera Server"
```

El CI usa las acciones de `core` para compilar, escanear secretos y escanear dependencias e imagen, y `github/codeql-action` para el análisis estático. El job de SCA restaura y compila antes de `scan`, como pide `core`; la construcción del contenedor, la comprobación de usuario no privilegiado y la revisión de dependencias van en el mismo workflow. El envío de SARIF y la revisión de dependencias solo corren con el repositorio público; en privado el análisis y el escaneo siguen corriendo y solo se omite la publicación. La revisión de dependencias se omite cuando la rama base aún no tiene manifiestos —la PR que crea el repositorio— y se ejecuta en las siguientes. **Definición de cambio listo:** los cinco comandos anteriores sin fallos y el pipeline en verde, sin bypass.

## Dependabot

Si una PR de Dependabot queda `BEHIND`, actualiza su rama con `gh api -X PUT repos/OWNER/REPO/pulls/N/update-branch`; el push resultante dispara CI y el auto-merge la fusiona. No se automatiza con `GITHUB_TOKEN`: sus eventos no disparan workflows y Dependabot rechaza los comandos de `github-actions[bot]`.

La política de eventos del repositorio debe permitir `pull_request_target` para `.github/workflows/dependabot-auto-merge.yml`; desde el 2026-12-02 GitHub lo bloquea sin ella y el job no arranca ([cambio de GitHub](https://github.blog/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/)). El alta del repositorio crea la política.

## Línea base

Los identificadores y el criterio son los de [`shared-dotnet/docs/linea-base.md`](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/linea-base.md). Esta sección declara los controles obligatorios de una API con contenedor y lo que comprueba el CI que viaja con la plantilla; lo que depende del repositorio generado queda `Parcial` o `Pendiente` con lo que falta.

| Id | Estado | Evidencia |
|---|---|---|
| `auth` | Pendiente | La plantilla no monta `AddHardenedJwtBearer`: no puede fijar emisor ni audiencia. Falta el registro en Entra ID y los valores por entorno. |
| `permisos` | Pendiente | Sin `AddPermissionPolicies` ni `RequirePermission`: falta declarar el permiso por rol con el tenant real. |
| `cors` | Parcial | `AddDenyByDefaultCors` y `UseCors("ApiCors")` en `src/CompanyApi.Api/Program.cs`; la plantilla no trae prueba de CORS. |
| `cabeceras` | Parcial | `UseSecurityHeaders`; `tests/CompanyApi.Tests/HealthTests.cs` comprueba `X-Content-Type-Options` y `X-Frame-Options` y el job «Compilación, formato y pruebas (.NET 10)» del CI las ejecuta; la ausencia de la cabecera `Server` se comprueba fuera del repositorio generado con `scripts/verify-template.sh`, no en ese CI; falta el run del CI del repositorio generado que lo demuestre. |
| `csp` | Pendiente | `UseSecurityHeaders()` en `src/CompanyApi.Api/Program.cs` se registra sin `Csp`; la plantilla no escribe `Content-Security-Policy`. Falta definirla y comprobarla. |
| `limite` | Parcial | `AddRemoteIpRateLimiting` y `UseRateLimiter()` en `src/CompanyApi.Api/Program.cs`; sin prueba de 429 en la plantilla. |
| `problemdetails` | Parcial | `AddApiProblemDetails` y `UseApiProblemDetails` en `src/CompanyApi.Api/Program.cs`; sin prueba de `application/problem+json` en la plantilla. |
| `salud` | Parcial | `tests/CompanyApi.Tests/HealthTests.cs` verifica `/health` anónimo con 200 y el job «Compilación, formato y pruebas (.NET 10)» del CI lo ejecuta; la ausencia de la cabecera `Server` se comprueba fuera del repositorio generado con `scripts/verify-template.sh`, no en ese CI; falta el run del CI del repositorio generado que lo demuestre. |
| `permisos-workflow` | Pendiente | `permissions: contents: read` en la raíz de `.github/workflows/ci.yml`, escritura solo en los jobs de análisis, contenedor y revisión de dependencias; falta el primer run del repositorio generado que lo demuestre. |
| `secretos` | Pendiente | job «Detección de secretos (historial completo)» con Gitleaks y `fetch-depth: 0` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sast` | Pendiente | job «Análisis estático (CodeQL)» con `github/codeql-action` y `security-extended` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sca` | Pendiente | job «Dependencias (Trivy)» con `lanuzalorenzo/core/actions/scan` sobre el sistema de archivos en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `contenedor` | Pendiente | job «Contenedor (hardening y escaneo)»: `container-publish`, comprobación de UID distinto de 0 y Trivy sobre la imagen en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `enlaces` | Pendiente | job «Enlaces relativos» con `lanuzalorenzo/core/actions/check-links` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `dependabot` | Pendiente | `.github/dependabot.yml` cubre NuGet, Docker y GitHub Actions; `.github/workflows/dependabot-auto-merge.yml` fusiona parche y menor; falta el primer run del repositorio generado que lo demuestre. |
| `main` | Pendiente | El repositorio generado debe aplicar `regla-rama` con pull request y los checks obligatorios; la plantilla no crea el ruleset. |

## Commits

Formato: `type(scope): imperative summary in English`. Scopes: `api`, `ci`, `tests`, `docs`, `deps`, `repo`. Tipos: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`. Asunto imperativo, conciso y en inglés. El título de la PR y el commit de squash siguen el mismo formato; Dependabot se normaliza a `chore(deps): bump ...`.

Los cambios entran por rama y pull request: `main` exige PR y los checks del pipeline.

# Guía para agentes: CompanyWeb

Punto de partida de una aplicación web Blazor WebAssembly en .NET 10, creada con la plantilla `ll-blazor`. Este archivo cubre la estructura, la seguridad y la verificación del repositorio.

## Arquitectura

- La aplicación se ejecuta en el navegador: no contiene lógica de servidor ni secretos. Todo lo que se publica en `wwwroot` es público.
- La API se consume por HTTP. La dirección vive en `wwwroot/appsettings.json` (`ApiBaseUrl`) y el cliente en `Services/ApiClient.cs`.
- La aplicación no referencia capas de servidor. Si necesita un DTO de la API, lo declara en su propio proyecto.

## Código

Se aplica la guía pública [Convenciones de código](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/convenciones-de-codigo.md):

- **DDD pragmático adaptado al cliente:** la lógica de presentación se separa de los componentes en servicios y ViewModels con responsabilidad propia, y las dependencias externas entran por interfaces del consumidor; el cliente HTTP es el único puerto de salida. No se crean capas de servidor ni vacías.
- **SOLID y composición:** una responsabilidad por clase y componente, dependencias por constructor, interfaces pequeñas del consumidor, composición frente a herencia y opciones tipadas validadas al arrancar; sin service locator ni estado estático mutable.
- **TDD y pruebas:** todo cambio de comportamiento del cliente empieza por una prueba que falla por la razón esperada; sin red, reloj real ni esperas, con dobles del cliente HTTP.
- **Código limpio y errores:** nombres que dicen intención, funciones pequeñas, retorno temprano, sin código muerto ni duplicación de reglas; los errores del cliente se muestran con mensaje claro y sin tragar excepciones.
- **Configuración centralizada:** `Directory.Build.props` fija la compilación común (`Nullable`, `ImplicitUsings`, `TreatWarningsAsErrors`, `AnalysisLevel` `latest-recommended`, `EnforceCodeStyleInBuild` y `NuGetAudit` en modo `all` con `NU1901`–`NU1904` como errores) y `Directory.Packages.props` la única versión de cada paquete con `ManagePackageVersionsCentrally` y `CentralPackageTransitivePinningEnabled` en `true`; los `.csproj` no repiten esas propiedades ni llevan `Version`. `.editorconfig` solo desactiva un analizador con motivo escrito.

## Seguridad

- Ninguna opción de ejecución desactiva la seguridad; las opciones de la plantilla deciden qué se crea, no apagan controles.
- Sin secretos, credenciales ni cadenas reales. Todo lo que se publica en `wwwroot` es público: no pongas ahí configuración sensible.
- El contenedor usa nginx sin privilegios y sirve en el puerto 8080. `nginx.conf` añade `X-Content-Type-Options`, `X-Frame-Options` y `Referrer-Policy`.
- La API debe permitir el origen de la aplicación en su lista de CORS; no se relaja la denegación por defecto de la API para que la web cargue.
- Pruebas en `tests/CompanyWeb.Tests` para cualquier cambio de comportamiento del cliente.

## Interfaz

La especificación de pantalla y su estado viven en `DESIGN.md`. La aplicación consume la capa pública [`core/identidad`](https://github.com/lanuzalorenzo/core/tree/identidad-v2.3.0/identidad) fijada en `identidad.version` mediante la acción `lanuzalorenzo/core/actions/identidad@v1.12` y `scripts/identidad.sh`. Al abrir o cambiar una pantalla se actualiza `DESIGN.md` y se aplica su regla de medición; lo que falte queda **Parcial** hasta completarlo.

- La aplicación debe seguir la identidad visual del portfolio —paleta, tipografía, espacio, forma, estados, foco y copy— consumida de `core/identidad` por etiqueta fijada. La especificación de interfaz y los valores concretos se escriben en `DESIGN.md` del repositorio generado, con valores en línea o consumiendo la capa pública por etiqueta fijada. No se inventan hex, tipografía, componentes ni estados fuera de la marca.
- Toda pantalla nueva o cambio de interfaz se especifica por escrito antes de programar: estructura, jerarquía, estados —carga, vacío, error con reintento, éxito—, foco, objetivo táctil y comportamiento adaptable.
- No se añade un hex ni un acento nuevos. Las diferencias entre web y móvil son de plataforma y renderizado, no de identidad; si hay varios clientes, el cambio va en el mismo lote y lo pendiente queda **Parcial**.
- Se comprueba sobre captura o medición real a 320, 375, 768, 1024 y 1440 px. La lectura del CSS o del XAML no aprueba un layout; sin medición el cambio queda **Parcial**.

## Verificación

```bash
bash scripts/identidad.sh
dotnet restore CompanyWeb.slnx
dotnet build CompanyWeb.slnx -c Release --no-restore
dotnet test CompanyWeb.slnx -c Release --no-build --no-restore
dotnet format CompanyWeb.slnx --verify-no-changes --no-restore
gitleaks detect --source . --redact --verbose --exit-code 2
```

La compilación, las pruebas, el formato, los secretos, el análisis estático y el escaneo de dependencias y del contenedor se ejecutan con las acciones compartidas de `core` desde `.github/workflows/ci.yml`; el workflow construye la imagen, comprueba que no ejecuta como root y la escanea. La publicación del SARIF solo corre con el repositorio público; en privado el análisis y el escaneo siguen corriendo y solo se omite la publicación. **Definición de cambio listo:** los seis comandos anteriores sin fallos y el pipeline en verde, sin bypass.

## Dependabot

Si una PR de Dependabot queda `BEHIND`, actualiza su rama con `gh api -X PUT repos/OWNER/REPO/pulls/N/update-branch`; el push resultante dispara CI y el auto-merge la fusiona. No se automatiza con `GITHUB_TOKEN`: sus eventos no disparan workflows y Dependabot rechaza los comandos de `github-actions[bot]`.

La política de eventos del repositorio debe permitir `pull_request_target` para `.github/workflows/dependabot-auto-merge.yml`; desde el 2026-12-02 GitHub lo bloquea sin ella y el job no arranca ([cambio de GitHub](https://github.blog/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/)). El alta del repositorio crea la política.

## Línea base

Los identificadores y el criterio son los de [`shared-dotnet/docs/linea-base.md`](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/linea-base.md). Esta sección declara los controles obligatorios de una aplicación web con contenedor y lo que comprueba el CI que viaja con la plantilla; lo que depende del repositorio generado queda `Parcial` o `Pendiente` con lo que falta.

| Id | Estado | Evidencia |
|---|---|---|
| `cabeceras` | Parcial | `nginx.conf` añade `X-Content-Type-Options`, `X-Frame-Options` y `Referrer-Policy`; el CI construye la imagen pero no mide las cabeceras. |
| `permisos-workflow` | Pendiente | `permissions: contents: read` en la raíz de `.github/workflows/ci.yml`, escritura solo en los jobs de análisis y contenedor; falta el primer run del repositorio generado que lo demuestre. |
| `secretos` | Pendiente | job «Detección de secretos (historial completo)» con Gitleaks y `fetch-depth: 0` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sast` | Pendiente | job «Análisis estático (CodeQL)» con `lanuzalorenzo/core/actions/sast@v1.12` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `sca` | Pendiente | job «Dependencias (Trivy)» con `lanuzalorenzo/core/actions/scan` sobre el sistema de archivos y job «Contenedor (hardening y escaneo)» con el `scan` sobre la imagen en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `dependabot` | Pendiente | `.github/dependabot.yml` cubre NuGet, Docker y GitHub Actions; `.github/workflows/dependabot-auto-merge.yml` fusiona parche y menor; falta el primer run del repositorio generado que lo demuestre. |
| `contenedor` | Pendiente | job «Contenedor (hardening y escaneo)»: `container-publish`, comprobación de UID distinto de 0 y Trivy sobre la imagen en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `enlaces` | Pendiente | job «Enlaces relativos» con `lanuzalorenzo/core/actions/check-links` en `.github/workflows/ci.yml`; falta el primer run del repositorio generado que lo demuestre. |
| `main` | Pendiente | El repositorio generado debe aplicar `regla-rama` con pull request y los checks obligatorios; la plantilla no crea el ruleset. |

## Commits

Formato: `type(scope): imperative summary in English`. Scopes: `web`, `ci`, `tests`, `docs`, `deps`, `repo`. Tipos: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`. Asunto imperativo, conciso y en inglés. El título de la PR y el commit de squash siguen el mismo formato; Dependabot se normaliza a `chore(deps): bump ...`.

Los cambios entran por rama y pull request: `main` exige PR y los checks del pipeline.

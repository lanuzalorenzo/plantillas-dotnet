# Guía para agentes: plantillas-dotnet

Plantillas de `dotnet new` que crean repositorios con la línea base del portfolio. Este repositorio no contiene la aplicación ni los controles: la primera vive en el repositorio generado y los segundos en `shared-dotnet`.

## Estructura

- `templates/<nombre>/`: una plantilla. El contenido generado está en la raíz de la carpeta y la definición en `.template.config/template.json`.
- `docs/guia-de-plantillas.md`: el procedimiento para crear un proyecto seguro y convertirlo en plantilla.
- `docs/evidencia/ll-blazor-interfaz/`: capturas y mediciones renderizadas que sostienen el estado de la interfaz de `ll-blazor`.
- `assets/iconos/`: icono del repositorio y, dentro de cada plantilla, el suyo, con los valores en línea.
- `scripts/empaquetar-plantilla.sh`: empaqueta una plantilla en un `.nupkg` local para consumirla como la consume `dotnet new`, sin publicarlo en ningún feed.
- `scripts/verify-template.sh`: empaqueta cada plantilla en un `.nupkg` local y la instala desde el paquete, genera el proyecto, restaura, compila, prueba, verifica el formato, comprueba que conserva la línea base y la configuración centralizada (`Directory.Build.props`, `Directory.Packages.props`, `.editorconfig` y `AGENTS.md`, sin propiedades repetidas ni `Version` en los `.csproj`) y no arrastra `.template.config`, comprueba que el CI generado ejecuta `sast`, `scan`, `check-linea-base` y `check-links`, que el workflow de formato de commits llama a `commit-format` y publica su check —y, con `Dockerfile`, que escanea la imagen y comprueba que no ejecuta como root—, comprueba que todos los workflows generados declaran `permissions` de raíz con `contents: read`, en una plantilla con capa de identidad descarga y prepara el paquete fijado y comprueba que la versión y los tres recursos de uso cuadran, comprueba con el paso del CI que la revisión de dependencias se omite cuando la rama base no tiene manifiestos y se ejecuta cuando tiene `.csproj`, `Directory.Packages.props` o `packages.lock.json`, comprueba que la API generada no publica la cabecera `Server` y empaqueta lo publicable. Con `--promover-run <url-del-run> [AGENTS.md]`, lee un run real de un repositorio generado y promueve a `Validado` solo las filas de `## Línea base` que ese run demuestra, con el enlace del run en la evidencia.
- `.github/workflows/`: CI del repositorio, formato de commits (`commit-format.yml`) y flujo de auto-merge de Dependabot; las plantillas incluyen el mismo workflow `commit-format.yml`.

## Reglas

- Una plantilla no duplica la lógica de `shared-dotnet`: la consume por versión publicada.
- La versión de .NET, las actualizaciones mayores y las dependencias directas y transitivas siguen la [política de plataforma](https://github.com/lanuzalorenzo/core/blob/main/docs/versiones-y-dependencias.md): LTS, mayores de la familia bloqueados y pin de transitivas en el centro.
- **Sin rutas locales ni repos privados:** ni el contenido generado ni el resto del repositorio añaden repositorios privados, rutas del workspace, documentos internos ni rutas locales del equipo (prefijos de directorio personal o `~`) en archivos nuevos, modificados o commits nuevos; en plantillas, scripts y documentos se usan rutas relativas al clon o variables. El historial completo se revisa antes de abrir o publicar un cambio y la exposición histórica se documenta sin reescribir para ocultar errores.
- Sin secretos ni credenciales versionadas. En `templates/ll-api`, el `NuGet.config` lee `GH_PACKAGES_TOKEN` del entorno; `templates/ll-blazor` solo usa nuget.org.
- La línea base de los repos públicos se aplica aquí sin excepción: Gitleaks sobre el historial completo, Dependabot con auto-merge de parche y minor, política de eventos cuando un workflow use `pull_request_target`, permisos mínimos y `main` con rama y pull request.
- Si una PR de Dependabot queda `BEHIND`, actualiza su rama con `gh api -X PUT repos/lanuzalorenzo/plantillas-dotnet/pulls/N/update-branch`; así se hizo con la [#15](https://github.com/lanuzalorenzo/plantillas-dotnet/pull/15) y el push resultante disparó CI y el auto-merge la fusionó. No se automatiza con `GITHUB_TOKEN`: sus eventos no disparan workflows y Dependabot rechaza los comandos de `github-actions[bot]`.
- Una plantilla nueva entra con su recorrido de verificación. Una plantilla que no puede generar, compilar y probar un proyecto no se publica.
- El recorrido de verificación instala cada plantilla desde un `.nupkg` local; empaquetarla para esa prueba no la publica como paquete ([ADR 0003](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/adr/0003-plantillas-fuera-del-repositorio.md)).
- Un proyecto que se declare publicable se comprueba además con `dotnet pack`; el recorrido falla si el `.nupkg` no contiene la biblioteca.
- Toda plantilla incluye `Directory.Build.props`, `Directory.Packages.props`, `.editorconfig` y un `AGENTS.md` que resume las convenciones de código y enlaza la guía pública; `scripts/verify-template.sh` lo comprueba.
- Las comprobaciones de seguridad no se relajan para que una plantilla pase.

## Código

Las plantillas heredan la guía pública [Convenciones de código](https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/convenciones-de-codigo.md), que obliga a todo proyecto generado y a las propias plantillas:

- **DDD pragmático:** las plantillas de API separan `Domain`, `Application`, `Infrastructure` y host con dependencias en un solo sentido, invariantes en `Domain` y puertos y casos de uso en `Application`; sin MediatR, AutoMapper, CQRS genérico ni repositorio genérico sin ADR, y con pruebas de arquitectura que bloquean dependencias prohibidas.
- **SOLID y composición:** una responsabilidad por clase, dependencias por constructor, interfaces pequeñas del consumidor, composición frente a herencia y opciones tipadas validadas al arrancar; sin service locator ni estado estático mutable.
- **TDD y pruebas:** todo comportamiento entra con su prueba; dominio y aplicación con dobles, sin red ni esperas; contrato y arquitectura con pruebas propias; sin debilitar una prueba para que pase el código.
- **Código limpio y errores:** nombres que dicen intención, funciones pequeñas, retorno temprano, sin código muerto; el borde valida y devuelve `ProblemDetails`; excepciones solo para invariantes rotas y sin capturar `Exception` genérica.
- **Configuración centralizada:** `Directory.Build.props` fija la compilación común (`Nullable`, `ImplicitUsings`, `TreatWarningsAsErrors`, `AnalysisLevel` `latest-recommended`, `EnforceCodeStyleInBuild` y `NuGetAudit` en modo `all` con `NU1901`–`NU1904` como errores), `Directory.Packages.props` la única versión de cada paquete con `ManagePackageVersionsCentrally` y `CentralPackageTransitivePinningEnabled` en `true`, y `.editorconfig` el formato. Los `.csproj` generados no repiten esas propiedades ni llevan `Version`; una plantilla que los pierda falla en `scripts/verify-template.sh`.

## Verificación

```bash
./scripts/verify-template.sh
gitleaks detect --source . --redact --verbose --exit-code 2
```

El CI ejecuta el mismo recorrido y escanea secretos con la acción de `core`. Un cambio está listo cuando el pipeline pasa en verde y los comandos anteriores no fallan.

## Commits

Formato: `type(scope): imperative summary in English`. Tipos: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`. Scopes: `template`, `ci`, `docs`, `deps`, `repo`. Asunto imperativo, conciso y en inglés. El título de la PR y el commit de squash siguen el mismo formato; Dependabot se normaliza a `chore(deps): bump ...`.

Los cambios entran por rama y pull request. `main` exige los checks del repositorio y rama actualizada; no hagas push directo.

Licencia: MIT.

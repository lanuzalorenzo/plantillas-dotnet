# Guía para agentes: plantillas-dotnet

Plantillas de `dotnet new` que crean repositorios con la línea base del portfolio. Este repositorio no contiene la aplicación ni los controles: la primera vive en el repositorio generado y los segundos en `shared-dotnet`.

## Estructura

- `templates/<nombre>/`: una plantilla. El contenido generado está en la raíz de la carpeta y la definición en `.template.config/template.json`.
- `docs/guia-de-plantillas.md`: el procedimiento para crear un proyecto seguro y convertirlo en plantilla.
- `assets/iconos/`: icono del repositorio y, dentro de cada plantilla, el suyo, con los valores en línea.
- `scripts/empaquetar-plantilla.sh`: empaqueta una plantilla en un `.nupkg` local para consumirla como la consume `dotnet new`, sin publicarlo en ningún feed.
- `scripts/verify-template.sh`: empaqueta cada plantilla en un `.nupkg` local y la instala desde el paquete, genera el proyecto, restaura, compila, prueba, verifica el formato, comprueba que conserva la línea base y no arrastra `.template.config`, comprueba que el CI generado ejecuta `sast`, `scan`, `check-linea-base` y `check-links`, que el workflow de formato de commits llama a `commit-format` y publica su check —y, con `Dockerfile`, que escanea la imagen y comprueba que no ejecuta como root—, comprueba que todos los workflows generados declaran `permissions` de raíz con `contents: read`, comprueba con el paso del CI que la revisión de dependencias se omite cuando la rama base no tiene manifiestos y se ejecuta cuando tiene `.csproj`, `Directory.Packages.props` o `packages.lock.json`, comprueba que la API generada no publica la cabecera `Server` y empaqueta lo publicable. Con `--promover-run <url-del-run> [AGENTS.md]`, lee un run real de un repositorio generado y promueve a `Validado` solo las filas de `## Línea base` que ese run demuestra, con el enlace del run en la evidencia.
- `.github/workflows/`: CI del repositorio, formato de commits (`commit-format.yml`) y flujo de auto-merge de Dependabot; las plantillas incluyen el mismo workflow `commit-format.yml`.

## Reglas

- Una plantilla no duplica la lógica de `shared-dotnet`: la consume por versión publicada.
- La versión de .NET, las actualizaciones mayores y las dependencias directas y transitivas siguen la [política de plataforma](https://github.com/lanuzalorenzo/core/blob/main/docs/versiones-y-dependencias.md): LTS, mayores de la familia bloqueados y pin de transitivas en el centro.
- **Sin rutas locales ni repos privados:** ni el contenido generado ni el resto del repositorio añaden repositorios privados, rutas del workspace, documentos internos ni rutas locales del equipo (prefijos de directorio personal o `~`) en archivos nuevos, modificados o commits nuevos; en plantillas, scripts y documentos se usan rutas relativas al clon o variables. El historial completo se revisa antes de abrir o publicar un cambio y la exposición histórica se documenta sin reescribir para ocultar errores.
- Sin secretos ni credenciales versionadas. En `templates/ll-api`, el `NuGet.config` lee `GH_PACKAGES_TOKEN` del entorno; `templates/ll-blazor` solo usa nuget.org.
- La línea base de los repos públicos se aplica aquí sin excepción: Gitleaks sobre el historial completo, Dependabot con auto-merge de parche y minor, permisos mínimos y `main` con rama y pull request.
- Si una PR de Dependabot queda `BEHIND`, actualiza su rama con `gh api -X PUT repos/lanuzalorenzo/plantillas-dotnet/pulls/N/update-branch`; así se hizo con la [#15](https://github.com/lanuzalorenzo/plantillas-dotnet/pull/15) y el push resultante disparó CI y el auto-merge la fusionó. No se automatiza con `GITHUB_TOKEN`: sus eventos no disparan workflows y Dependabot rechaza los comandos de `github-actions[bot]`.
- Una plantilla nueva entra con su recorrido de verificación. Una plantilla que no puede generar, compilar y probar un proyecto no se publica.
- El recorrido de verificación instala cada plantilla desde un `.nupkg` local; empaquetarla para esa prueba no la publica como paquete (ADR 0003).
- Un proyecto que se declare publicable se comprueba además con `dotnet pack`; el recorrido falla si el `.nupkg` no contiene la biblioteca.
- Las comprobaciones de seguridad no se relajan para que una plantilla pase.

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

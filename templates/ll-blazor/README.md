<img src="assets/iconos/ll-blazor.svg" width="64" alt="Icono de la aplicación web">

# CompanyWeb

Aplicación Blazor WebAssembly en .NET 10 con la línea base del portfolio: compilación centralizada, pruebas, CI y contenedor nginx sin privilegios. Consume una API por HTTP; no contiene lógica de servidor ni secretos. La interfaz sigue la capa pública [`core/identidad`](https://github.com/lanuzalorenzo/core/tree/identidad-v2.2.1/identidad), fijada en `identidad.version`; la especificación de pantalla está en `DESIGN.md`.

## Estructura

- `src/CompanyWeb`: aplicación Blazor WebAssembly. El cliente HTTP y su configuración viven en `Program.cs` y `wwwroot/appsettings.json`.
- `scripts/identidad.sh`, `scripts/preparar-identidad.sh`, `identidad.version` y `DESIGN.md`: descarga local de la capa de identidad por la etiqueta fijada, copia de los recursos de uso y especificación de la interfaz. El paquete completo se descarga en `_identidad/` y solo `identidad.css`, `menu.js` y `marca-tile.svg` pasan a `src/CompanyWeb/wwwroot/_identidad/`; ninguno de los dos directorios se guarda en Git.
- `tests/CompanyWeb.Tests`: pruebas del cliente HTTP con un manejador falso.
- `Directory.Build.props` y `Directory.Packages.props`: compilación común, auditoría que falla ante cualquier vulnerabilidad conocida (`NU1901`–`NU1904`) y una sola versión por paquete.
- `Dockerfile` y `nginx.conf`: publicación estática con cabeceras de seguridad y usuario sin privilegios.

## Puesta en marcha

```bash
bash scripts/identidad.sh
dotnet restore CompanyWeb.slnx
dotnet run --project src/CompanyWeb
```

La aplicación queda en `http://localhost:5080`. La dirección de la API se configura en `src/CompanyWeb/wwwroot/appsettings.json` (`ApiBaseUrl`); por defecto apunta a `http://localhost:5094/`.

Si la API aplica CORS con denegación por defecto, añade `http://localhost:5080` a sus orígenes permitidos. El navegador no carga la respuesta si el origen no está en la lista.

## Verificación

```bash
bash scripts/identidad.sh
dotnet restore CompanyWeb.slnx
dotnet build CompanyWeb.slnx -c Release --no-restore
dotnet test CompanyWeb.slnx -c Release --no-build --no-restore
dotnet format CompanyWeb.slnx --verify-no-changes --no-restore
gitleaks detect --source . --redact --verbose --exit-code 2
```

El CI usa las acciones de [`core`](https://github.com/lanuzalorenzo/core): compila, prueba y verifica el formato con `dotnet`, escanea secretos con Gitleaks sobre el historial completo, analiza el código con CodeQL y escanea dependencias e imagen con Trivy. También construye la imagen y comprueba que el contenedor no ejecuta como root.

La publicación del SARIF solo corre con el repositorio público; en privado el análisis y el escaneo siguen corriendo y solo se omite la publicación.

## Docker

```bash
bash scripts/identidad.sh
docker build -t company-web .
docker run --rm -p 8080:8080 company-web
```

La imagen sirve los archivos estáticos con nginx sin privilegios. `appsettings.json` se publica como archivo estático: si cambias la dirección de la API después de compilar, edita ese archivo en la imagen o vuelve a publicar.

Licencia: MIT.

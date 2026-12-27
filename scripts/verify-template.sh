#!/usr/bin/env bash
# Recorre todas las plantillas, empaqueta cada una en un .nupkg local, la instala
# desde el paquete, genera un proyecto y comprueba que restaura, compila, pasa
# las pruebas y respeta el formato. Es el mismo recorrido que ejecuta el CI.
#
# Con `--promover-run <url-del-run> [AGENTS.md]` no verifica plantillas: lee el
# run real de un repositorio generado y promueve a Validado las filas de la
# línea base que ese run demuestra.
set -euo pipefail

modo="verificar"
run_url=""
agents="AGENTS.md"

if [ "$#" -gt 0 ]; then
  if [ "$1" = "--promover-run" ]; then
    if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
      echo "Uso: $0 --promover-run <url-del-run> [AGENTS.md]" >&2
      exit 2
    fi
    modo="promover"
    run_url="$2"
    if [ "$#" -eq 3 ]; then
      agents="$3"
    fi
  else
    echo "Uso: $0 [--promover-run <url-del-run> [AGENTS.md]]" >&2
    exit 2
  fi
fi

api_get() {
  local endpoint="$1"
  if command -v gh >/dev/null 2>&1; then
    gh api "$endpoint"
    return
  fi
  local token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
  if [ -z "$token" ]; then
    echo "Falta gh o GH_TOKEN para consultar la API de GitHub" >&2
    return 1
  fi
  curl -fsSL \
    -H "Authorization: Bearer $token" \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "https://api.github.com/$endpoint"
}

promover_linea_base() {
  local url="$1"
  local destino="$2"
  if [ ! -f "$destino" ]; then
    echo "No existe el archivo de línea base: $destino" >&2
    exit 1
  fi
  command -v python3 >/dev/null || { echo "Falta python3 para leer el run y reescribir la tabla" >&2; exit 1; }
  if [[ ! "$url" =~ ^https://github\.com/([A-Za-z0-9._-]+)/([A-Za-z0-9._-]+)/actions/runs/([0-9]+)/?$ ]]; then
    echo "URL de run no válida: $url" >&2
    echo "Se esperaba https://github.com/OWNER/REPO/actions/runs/ID" >&2
    exit 1
  fi
  local owner="${BASH_REMATCH[1]}"
  local repo="${BASH_REMATCH[2]}"
  local run_id="${BASH_REMATCH[3]}"
  local url_canonica="https://github.com/$owner/$repo/actions/runs/$run_id"
  local tmp
  tmp="$(mktemp -d)"
  trap "rm -rf '$tmp'" EXIT
  local run_json="$tmp/run.json"
  local jobs_json="$tmp/jobs.json"
  api_get "repos/$owner/$repo/actions/runs/$run_id" > "$run_json"
  api_get "repos/$owner/$repo/actions/runs/$run_id/jobs?per_page=100" > "$jobs_json"
  python3 - "$run_json" "$jobs_json" "$destino" "$run_id" "$url_canonica" <<'PY'
import json
import re
import sys

run_path, jobs_path, agents_path, run_id, run_url = sys.argv[1:6]
run_url = run_url.rstrip("/")

with open(run_path, encoding="utf-8") as fichero:
    run = json.load(fichero)
with open(jobs_path, encoding="utf-8") as fichero:
    jobs_data = json.load(fichero)

estado = run.get("status")
conclusion = run.get("conclusion")
if estado != "completed" or conclusion != "success":
    print(
        f"El run {run_id} no terminó en verde (estado: {estado}, conclusión: {conclusion}); no se promueve nada.",
        file=sys.stderr,
    )
    sys.exit(1)

ruta_workflow = run.get("path")
if ruta_workflow != ".github/workflows/ci.yml":
    print(
        f"El run {run_id} no corresponde a .github/workflows/ci.yml (workflow: {ruta_workflow!r}); no se promueve nada.",
        file=sys.stderr,
    )
    sys.exit(1)

jobs = jobs_data.get("jobs", [])
total = jobs_data.get("total_count", len(jobs))
if total > len(jobs):
    print(
        f"El run {run_id} declara {total} jobs y solo se leyeron {len(jobs)}; no se promueve nada.",
        file=sys.stderr,
    )
    sys.exit(1)
por_nombre = {}
for job in jobs:
    por_nombre.setdefault(job.get("name", ""), []).append(job.get("conclusion"))

# Cada control se promueve solo si el job que lo demuestra está en el run y
# terminó en `success`. Los controles que dependen del repositorio, del tenant
# o de una prueba que el CI no ejecuta no están aquí y siguen como estaban.
mapeo = {
    "permisos-workflow": (["Línea base"], None),
    "secretos": (["Detección de secretos (historial completo)"], None),
    "sast": (["Análisis estático (CodeQL)"], None),
    "sca": (["Dependencias (Trivy)"], None),
    "contenedor": (["Contenedor (hardening y escaneo)"], None),
    "enlaces": (["Enlaces relativos"], None),
    # En la API, HealthTests (dentro del job de compilación y pruebas) demuestra
    # cabeceras y salud; la ausencia de la cabecera Server la comprueba
    # verify-template.sh fuera del repositorio generado, no ese job. En la web
    # la fila de cabeceras no las mide el CI y no contiene ese marcador.
    "cabeceras": (["Compilación, formato y pruebas (.NET 10)"], "HealthTests"),
    "salud": (["Compilación, formato y pruebas (.NET 10)"], "HealthTests"),
}

with open(agents_path, encoding="utf-8") as fichero:
    lineas = fichero.readlines()

en_seccion = False
vistas_seccion = False
promovidas = []
restantes = []
salida = []

patron_fila = re.compile(r"^\|\s*`([^`]+)`\s*\|\s*(Pendiente|Parcial)\s*\|\s*(.*?)\s*\|\s*$")

for linea in lineas:
    sin_fin = linea.rstrip("\n")
    fin = linea[len(sin_fin):]
    if sin_fin.startswith("## "):
        en_seccion = sin_fin.strip() == "## Línea base"
        if en_seccion:
            vistas_seccion = True
        salida.append(linea)
        continue
    if not en_seccion:
        salida.append(linea)
        continue

    coincidencia = patron_fila.match(sin_fin)
    if not coincidencia:
        if sin_fin.startswith("| `") and "| Validado |" in sin_fin:
            ident = sin_fin.split("`")[1]
            restantes.append((ident, "Validado"))
        salida.append(linea)
        continue

    ident = coincidencia.group(1)
    evidencia = coincidencia.group(3)
    if ident in mapeo:
        jobs_requeridos, marcador = mapeo[ident]
        if marcador is not None and marcador not in evidencia:
            restantes.append((ident, "sin prueba en el CI"))
            salida.append(linea)
            continue
        jobs_requeridos = list(jobs_requeridos)
        if ident == "sca" and "Contenedor (hardening y escaneo)" in evidencia:
            jobs_requeridos.append("Contenedor (hardening y escaneo)")
        for job in jobs_requeridos:
            if job not in por_nombre:
                print(
                    f"El control `{ident}` necesita el job «{job}», que no está en el run {run_id}; no se promueve nada.",
                    file=sys.stderr,
                )
                sys.exit(1)
            conclusiones = por_nombre[job]
            if any(conclusion != "success" for conclusion in conclusiones):
                print(
                    f"El control `{ident}` necesita todos los jobs «{job}» en success y están en {conclusiones!r}; no se promueve nada.",
                    file=sys.stderr,
                )
                sys.exit(1)

        evidencia_nueva = re.sub(
            r"[;,]?\s*falta el (?:primer )?run (?:del CI )?del repositorio generado que lo demuestre\.?",
            "",
            evidencia,
            flags=re.IGNORECASE,
        ).strip()
        evidencia_nueva = evidencia_nueva.rstrip("; ,")
        if not evidencia_nueva.endswith("."):
            evidencia_nueva += "."
        evidencia_nueva = f"{evidencia_nueva} [Run {run_id}]({run_url})."
        salida.append(f"| `{ident}` | Validado | {evidencia_nueva} |{fin}")
        promovidas.append(ident)
    else:
        restantes.append((ident, coincidencia.group(2)))
        salida.append(linea)

if not vistas_seccion:
    print(f"No se encontró la sección «## Línea base» en {agents_path}.", file=sys.stderr)
    sys.exit(1)

contenido_nuevo = "".join(salida)
with open(agents_path, encoding="utf-8") as fichero:
    contenido_viejo = fichero.read()
if contenido_nuevo != contenido_viejo:
    with open(agents_path, "w", encoding="utf-8") as fichero:
        fichero.write(contenido_nuevo)

if promovidas:
    print("Controles promovidos a Validado: " + ", ".join(f"`{ident}`" for ident in promovidas))
else:
    print("Sin cambios: el run no añadió ningún control nuevo a Validado.")
pendientes = [ident for ident, estado_actual in restantes if estado_actual != "Validado"]
if pendientes:
    print("Siguen sin Validado (no los demuestra este run): " + ", ".join(f"`{ident}`" for ident in pendientes))
PY
}

if [ "$modo" = "promover" ]; then
  promover_linea_base "$run_url" "$agents"
  exit 0
fi

command -v unzip >/dev/null || { echo "Falta unzip para comprobar el paquete" >&2; exit 1; }
command -v curl >/dev/null || { echo "Falta curl para comprobar la cabecera Server" >&2; exit 1; }
command -v git >/dev/null || { echo "Falta git para comprobar la revisión de dependencias" >&2; exit 1; }
command -v python3 >/dev/null || { echo "Falta python3 para leer template.json" >&2; exit 1; }

raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
trabajo="$(mktemp -d)"
hive="$trabajo/templateengine"

# Aísla el motor de plantillas en un hive temporal para no desinstalar ni pisar
# plantillas instaladas por el usuario; al limpiar se elimina el hive completo.
nuevo() {
  dotnet new --debug:custom-hive "$hive" "$@"
}

limpiar() {
  rm -rf "$trabajo"
}
trap limpiar EXIT

verificadas=0

# La revisión de dependencias compara la PR con el grafo de la rama base; en la
# PR que crea el repositorio la base solo tiene el README y la acción falla con
# un 403. Se ejecuta el paso del CI generado contra un repositorio temporal con
# y sin manifiestos en la base.
probar_condicion_dependencias() {
  local ci="$1"
  local paso
  paso="$(mktemp -d "$trabajo/prueba-condicion-dependencias.XXXXXX")"
  local guion="$paso/paso.sh"

  awk '
    /^[[:space:]]*id:[[:space:]]*base[[:space:]]*$/ { paso=1; next }
    paso && /^[[:space:]]*run:[[:space:]]*\|[[:space:]]*$/ { dentro=1; next }
    dentro && /^          / { sub(/^          /, ""); print; next }
    dentro && /^$/ { print ""; next }
    dentro { exit }
  ' "$ci" > "$guion"

  if ! grep -q 'hay-grafo=true' "$guion" || ! grep -q 'hay-grafo=false' "$guion"; then
    echo "  El CI generado no comprueba si la base tiene grafo de dependencias" >&2
    exit 1
  fi

  git init -q "$paso/clon"
  git -C "$paso/clon" config user.email "verificacion@example.invalid"
  git -C "$paso/clon" config user.name "Verificacion"
  git -C "$paso/clon" checkout -q -b base
  printf '# README\n' > "$paso/clon/README.md"
  git -C "$paso/clon" add README.md
  git -C "$paso/clon" commit -q -m "README inicial"
  local sin_grafo
  sin_grafo="$(git -C "$paso/clon" rev-parse HEAD)"
  git clone --bare -q "$paso/clon" "$paso/origen.git"
  git -C "$paso/clon" remote add origin "file://$paso/origen.git"

  ejecutar_paso() {
    local sha="$1"
    : > "$paso/salida"
    : > "$paso/resumen"
    (cd "$paso/clon" && BASE_SHA="$sha" GITHUB_OUTPUT="$paso/salida" GITHUB_STEP_SUMMARY="$paso/resumen" bash -eo pipefail "$guion")
  }

  ejecutar_paso "$sin_grafo"
  if ! grep -qx 'hay-grafo=false' "$paso/salida" || ! grep -q 'se omite' "$paso/resumen"; then
    echo "  La revisión de dependencias no se omite sin grafo en la base" >&2
    exit 1
  fi

  local manifiesto anterior=""
  for manifiesto in Sample.csproj Directory.Packages.props src/packages.lock.json; do
    if [ -n "$anterior" ]; then
      git -C "$paso/clon" rm -q "$anterior"
    fi
    mkdir -p "$(dirname "$paso/clon/$manifiesto")"
    case "$manifiesto" in
      *.json) printf '{}\n' > "$paso/clon/$manifiesto" ;;
      *) printf '<Project />\n' > "$paso/clon/$manifiesto" ;;
    esac
    git -C "$paso/clon" add "$manifiesto"
    git -C "$paso/clon" commit -q -m "Manifiesto: $manifiesto"
    local con_grafo
    con_grafo="$(git -C "$paso/clon" rev-parse HEAD)"
    git -C "$paso/origen.git" fetch -q "$paso/clon" base:base
    ejecutar_paso "$con_grafo"
    if ! grep -qx 'hay-grafo=true' "$paso/salida"; then
      echo "  La revisión de dependencias no se ejecuta cuando la base tiene $manifiesto" >&2
      exit 1
    fi
    anterior="$manifiesto"
  done

  echo "  Revisión de dependencias condicionada al grafo de la base"
}

# La configuración de compilación, paquetes y convenciones vive en la raíz del
# proyecto generado; ningún .csproj puede repetirla ni fijar Version.
comprobar_configuracion_centralizada() {
  local destino="$1"
  python3 - "$destino" <<'PY'
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

raiz = pathlib.Path(sys.argv[1])
errores = []


def fallo(mensaje):
    errores.append(mensaje)


def leer_propiedades(archivo):
    if not archivo.is_file():
        fallo(f"Falta {archivo.name} en la raíz del proyecto generado")
        return {}
    try:
        arbol = ET.parse(archivo)
    except ET.ParseError as error:
        fallo(f"No se pudo leer {archivo.name}: {error}")
        return {}
    valores = {}
    for grupo in arbol.getroot().iter("PropertyGroup"):
        for propiedad in grupo:
            valores.setdefault(propiedad.tag, []).append((propiedad.text or "").strip())
    return valores


def exigir_propiedad(valores, archivo, nombre, esperado):
    actuales = valores.get(nombre, [])
    if not any(actual.strip().casefold() == esperado.casefold() for actual in actuales):
        fallo(f"{archivo.name} debe fijar {nombre}={esperado} (actual: {actuales!r})")


build = leer_propiedades(raiz / "Directory.Build.props")
for nombre, esperado in {
    "TargetFramework": "net10.0",
    "Nullable": "enable",
    "ImplicitUsings": "enable",
    "TreatWarningsAsErrors": "true",
    "AnalysisLevel": "latest-recommended",
    "EnforceCodeStyleInBuild": "true",
    "NuGetAudit": "true",
    "NuGetAuditMode": "all",
}.items():
    exigir_propiedad(build, raiz / "Directory.Build.props", nombre, esperado)

codigos_vulnerabilidad = ("NU1901", "NU1902", "NU1903", "NU1904")
avisos_como_error = {
    parte.strip().upper()
    for valor in build.get("WarningsAsErrors", [])
    for parte in valor.split(";")
    if parte.strip()
}
faltan = [codigo for codigo in codigos_vulnerabilidad if codigo not in avisos_como_error]
if faltan:
    fallo(f"Directory.Build.props debe tratar como error {' y '.join(faltan)}")
for valor in build.get("WarningsNotAsErrors", []):
    rebajados = {parte.strip().upper() for parte in valor.split(";") if parte.strip()}
    for codigo in codigos_vulnerabilidad:
        if codigo in rebajados:
            fallo(f"Directory.Build.props no puede rebajar {codigo} de error")
for etiqueta in ("NoWarn", "NuGetAuditSuppress"):
    if build.get(etiqueta) or any(
        elemento.tag == etiqueta
        for elemento in ET.parse(raiz / "Directory.Build.props").getroot().iter()
    ):
        fallo(f"Directory.Build.props no puede suprimir avisos con {etiqueta}")

paquetes = leer_propiedades(raiz / "Directory.Packages.props")
for nombre in ("ManagePackageVersionsCentrally", "CentralPackageTransitivePinningEnabled"):
    exigir_propiedad(paquetes, raiz / "Directory.Packages.props", nombre, "true")

editorconfig = raiz / ".editorconfig"
if not editorconfig.is_file():
    fallo("Falta .editorconfig en la raíz del proyecto generado")
else:
    texto_editorconfig = editorconfig.read_text(encoding="utf-8-sig")
    if not any(
        re.match(r"^\s*root\s*=\s*true\s*(?:[#;].*)?$", linea, re.IGNORECASE)
        for linea in texto_editorconfig.splitlines()
    ):
        fallo(".editorconfig debe declarar root = true fuera de comentarios")

agents = raiz / "AGENTS.md"
guia = "https://github.com/lanuzalorenzo/shared-dotnet/blob/main/docs/convenciones-de-codigo.md"
if not agents.is_file():
    fallo("Falta AGENTS.md en la raíz del proyecto generado")
elif guia not in agents.read_text(encoding="utf-8"):
    fallo("AGENTS.md debe enlazar la guía pública de convenciones de código")

prohibidas = {
    "Nullable",
    "ImplicitUsings",
    "TreatWarningsAsErrors",
    "AnalysisLevel",
    "EnforceCodeStyleInBuild",
    "NuGetAudit",
    "NuGetAuditMode",
    "WarningsAsErrors",
    "WarningsNotAsErrors",
    "ManagePackageVersionsCentrally",
    "CentralPackageTransitivePinningEnabled",
    "TargetFramework",
    "TargetFrameworks",
    "Version",
    "VersionPrefix",
    "VersionSuffix",
    "VersionOverride",
    "NoWarn",
    "NuGetAuditSuppress",
}
proyectos = [
    ruta
    for ruta in raiz.rglob("*.csproj")
    if "bin" not in ruta.parts and "obj" not in ruta.parts
]
if not proyectos:
    fallo("El proyecto generado no contiene ningún .csproj")
for proyecto in proyectos:
    try:
        arbol = ET.parse(proyecto)
    except ET.ParseError as error:
        fallo(f"No se pudo leer {proyecto.relative_to(raiz)}: {error}")
        continue
    relativa = proyecto.relative_to(raiz)
    for elemento in arbol.getroot().iter():
        if elemento.tag in prohibidas:
            fallo(f"{relativa} repite o relaja {elemento.tag}, que pertenece a la configuración centralizada")
        if elemento.tag == "PackageVersion":
            fallo(f"{relativa} declara PackageVersion; la versión vive en Directory.Packages.props")
        for atributo in ("Version", "VersionOverride"):
            if atributo in elemento.attrib:
                fallo(f"{relativa} fija {atributo} en {elemento.tag}")

if errores:
    for error in errores:
        print(f"  {error}", file=sys.stderr)
    sys.exit(1)

print("  Configuración centralizada y convenciones en la raíz")
PY
}

# La capa de identidad se descarga por la etiqueta fijada y deja solo los tres
# recursos de uso en wwwroot/_identidad. La versión de identidad.version tiene
# que coincidir con las referencias del código y del CI antes de ejecutar la
# descarga, que verifica las huellas del paquete.
verificar_identidad() {
  local destino="$1"
  if [ ! -f "$destino/identidad.version" ]; then
    if [ -e "$destino/scripts/identidad.sh" ] || [ -e "$destino/scripts/preparar-identidad.sh" ]; then
      echo "  Hay scripts de identidad sin identidad.version en el proyecto generado" >&2
      exit 1
    fi
    return 0
  fi
  python3 - "$destino" <<'PY'
import pathlib
import re
import sys

raiz = pathlib.Path(sys.argv[1])
archivo_version = raiz / "identidad.version"
if not archivo_version.is_file():
    sys.exit("Falta identidad.version en el proyecto generado")

version = archivo_version.read_text(encoding="utf-8").strip()
if not re.fullmatch(r"\d+\.\d+\.\d+", version):
    print(f"identidad.version no declara una versión válida: {version!r}", file=sys.stderr)
    sys.exit(1)


def fallo(mensaje):
    print(mensaje, file=sys.stderr)
    sys.exit(1)


for script in ("scripts/identidad.sh", "scripts/preparar-identidad.sh"):
    if not (raiz / script).is_file():
        fallo(f"Falta {script} en el proyecto generado con identidad.version")

indices = list((raiz / "src").glob("*/wwwroot/index.html"))
if len(indices) != 1:
    fallo(f"Se esperaba un index.html en src/*/wwwroot y hay {len(indices)}")
index = indices[0].read_text(encoding="utf-8")
encontradas = re.findall(r"_identidad/identidad\.css\?v=([0-9.]+)", index)
if encontradas != [version]:
    fallo(f"index.html fija identidad.css en {encontradas!r} y identidad.version es {version!r}")
for recurso in ("_identidad/identidad.css", "css/app.css"):
    if recurso not in index:
        fallo(f"index.html no referencia {recurso}")
if index.index("_identidad/identidad.css") > index.index("css/app.css"):
    fallo("index.html carga css/app.css antes de _identidad/identidad.css")

menus = list((raiz / "src").glob("*/wwwroot/js/menu-identidad.js"))
if len(menus) != 1:
    fallo(f"Se esperaba un menu-identidad.js en src/*/wwwroot/js y hay {len(menus)}")
encontradas = re.findall(r"_identidad/menu\.js\?v=([0-9.]+)", menus[0].read_text(encoding="utf-8"))
if encontradas != [version]:
    fallo(f"menu-identidad.js fija menu.js en {encontradas!r} y identidad.version es {version!r}")

ci = raiz / ".github" / "workflows" / "ci.yml"
encontradas = re.findall(r"version:\s*identidad-v([0-9.]+)", ci.read_text(encoding="utf-8"))
if not encontradas or any(v != version for v in encontradas):
    fallo(f"ci.yml fija la capa en {encontradas!r} y identidad.version es {version!r}")

for documento in ("DESIGN.md", "README.md", "AGENTS.md"):
    ruta = raiz / documento
    if not ruta.is_file():
        continue
    texto = ruta.read_text(encoding="utf-8")
    for encontrada in re.findall(r"(?<![0-9.])\d+\.\d+\.\d+(?![0-9.])", texto):
        if encontrada != version:
            fallo(f"{documento} cita la versión {encontrada} y identidad.version es {version}")
PY

  bash "$destino/scripts/identidad.sh"
  local version
  version="$(tr -d '[:space:]' < "$destino/identidad.version")"
  if [ ! -f "$destino/_identidad/VERSION" ] || [ "$(tr -d '[:space:]' < "$destino/_identidad/VERSION")" != "$version" ]; then
    echo "  La capa descargada no declara la versión $version" >&2
    exit 1
  fi

  local directorios=()
  while IFS= read -r directorio; do
    directorios+=("$directorio")
  done < <(find "$destino/src" -type d -path '*/wwwroot/_identidad' -print)
  if [ "${#directorios[@]}" -ne 1 ]; then
    echo "  Se esperaba un único wwwroot/_identidad en el proyecto generado" >&2
    exit 1
  fi

  local ficheros=()
  while IFS= read -r fichero; do
    ficheros+=("$fichero")
  done < <(find "${directorios[0]}" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort)
  if [ "${#ficheros[@]}" -ne 3 ] || [ "${ficheros[0]}" != "identidad.css" ] || [ "${ficheros[1]}" != "marca-tile.svg" ] || [ "${ficheros[2]}" != "menu.js" ]; then
    echo "  wwwroot/_identidad no contiene solo identidad.css, menu.js y marca-tile.svg: ${ficheros[*]}" >&2
    exit 1
  fi
  for fichero in "${ficheros[@]}"; do
    if ! cmp -s "$destino/_identidad/$fichero" "${directorios[0]}/$fichero"; then
      echo "  El recurso copiado no coincide con el paquete: $fichero" >&2
      exit 1
    fi
  done
  echo "  Capa de identidad $version descargada y preparada"
}

for plantilla in "$raiz"/templates/*; do
  [ -d "$plantilla" ] || continue

  nombre="$(basename "$plantilla")"
  corto="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["shortName"])' "$plantilla/.template.config/template.json")"
  destino="$trabajo/$nombre/Sample"

  echo "Verificando plantilla: $nombre ($corto)"
  paquete_plantilla="$(bash "$raiz/scripts/empaquetar-plantilla.sh" "$plantilla" "$trabajo/$nombre/plantilla")"

  nuevo install "$paquete_plantilla" >/dev/null
  nuevo "$corto" -n Sample -o "$destino"

  # El proyecto generado desde el paquete conserva los archivos ocultos y de la
  # línea base (y .dockerignore si hay Dockerfile), la licencia en la raíz y no
  # arrastra la definición de plantilla.
  for obligatorio in ".editorconfig" ".gitignore" ".github/dependabot.yml" ".github/workflows/ci.yml" ".github/workflows/commit-format.yml" ".github/workflows/dependabot-auto-merge.yml" "AGENTS.md" "Directory.Build.props" "Directory.Packages.props" "LICENSE"; do
    if [ ! -f "$destino/$obligatorio" ]; then
      echo "  Falta en el proyecto generado: $obligatorio" >&2
      exit 1
    fi
  done
  comprobar_configuracion_centralizada "$destino"
  if [ -f "$destino/Dockerfile" ] && [ ! -f "$destino/.dockerignore" ]; then
    echo "  Falta en el proyecto generado: .dockerignore" >&2
    exit 1
  fi
  if [ -e "$destino/LICENSE/LICENSE" ]; then
    echo "  El proyecto generado contiene LICENSE/LICENSE" >&2
    exit 1
  fi
  if [ -e "$destino/.template.config" ]; then
    echo "  El proyecto generado conserva .template.config" >&2
    exit 1
  fi
  if [ "$nombre" = "ll-nuget" ] && [ ! -f "$destino/.github/workflows/publish.yml" ]; then
    echo "  Falta en el proyecto generado: .github/workflows/publish.yml" >&2
    exit 1
  fi

  # La línea base se comprueba sobre el proyecto generado, no sobre la plantilla:
  # el CI tiene que ejecutar la revisión de la línea base y la de enlaces, y
  # todos los workflows tienen que declarar permisos mínimos en la raíz.
  if [ ! -f "$destino/.github/workflows/ci.yml" ]; then
    echo "  El proyecto generado no tiene .github/workflows/ci.yml" >&2
    exit 1
  fi
  if ! grep -qE '^[[:space:]]*uses:[[:space:]]*lanuzalorenzo/core/actions/check-linea-base@' "$destino/.github/workflows/ci.yml"; then
    echo "  El CI generado no ejecuta check-linea-base de core" >&2
    exit 1
  fi
  if ! grep -qE '^[[:space:]]*uses:[[:space:]]*lanuzalorenzo/core/actions/check-links@' "$destino/.github/workflows/ci.yml"; then
    echo "  El CI generado no ejecuta check-links de core" >&2
    exit 1
  fi
  if ! grep -qE '^[[:space:]]*uses:[[:space:]]*lanuzalorenzo/core/actions/commit-format@' "$destino/.github/workflows/commit-format.yml"; then
    echo "  El workflow de formato de commits no llama a commit-format de core" >&2
    exit 1
  fi
  if ! grep -qE '^[[:space:]]*name:[[:space:]]*Commit format[[:space:]]*$' "$destino/.github/workflows/commit-format.yml"; then
    echo "  El workflow de formato de commits no publica el check Commit format" >&2
    exit 1
  fi

  workflows=()
  while IFS= read -r workflow; do
    workflows+=("$workflow")
  done < <(find "$destino/.github/workflows" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) -print | sort)
  if [ "${#workflows[@]}" -eq 0 ]; then
    echo "  El proyecto generado no tiene workflows en .github/workflows" >&2
    exit 1
  fi
  for workflow in "${workflows[@]}"; do
    # Solo cuenta `permissions:` en la columna 1 (raíz del workflow) y, dentro
    # de ese bloque, `contents: read`; el `permissions:` de un job va indentado.
    if ! awk '
      { sub(/\r$/, "") }
      BEGIN { raiz = 0; permisos = 0; contents = 0 }
      /^[^[:space:]#]/ {
        raiz = 0
        if ($0 ~ /^permissions:[[:space:]]*(#.*)?$/) {
          raiz = 1
          permisos = 1
          next
        }
      }
      raiz && /^[[:space:]]+contents:[[:space:]]*["'\'']?read["'\'']?[[:space:]]*(#.*)?$/ {
        contents = 1
      }
      END { exit !(permisos && contents) }
    ' "$workflow"; then
      echo "  El workflow generado no declara permissions de raíz con contents: read: $(basename "$workflow")" >&2
      exit 1
    fi
  done

  verificar_identidad "$destino"

  # La cabecera del README apunta a un archivo que tiene que viajar con la plantilla.
  while IFS= read -r ruta; do
    if [ ! -f "$destino/$ruta" ]; then
      echo "  El README apunta a un icono que no existe: $ruta" >&2
      exit 1
    fi
  done < <(grep -o 'src="[^"]*"' "$destino/README.md" | sed 's/^src="//;s/"$//' | grep -vE '^https?://' || true)

  dotnet restore "$destino/Sample.slnx"
  dotnet build "$destino/Sample.slnx" -c Release --no-restore

  pruebas=()
  while IFS= read -r proyecto; do
    pruebas+=("$proyecto")
  done < <(find "$destino" -name '*Tests.csproj' -print)

  if [ "${#pruebas[@]}" -gt 0 ]; then
    for proyecto in "${pruebas[@]}"; do
      dotnet test "$proyecto" -c Release --no-build --no-restore
    done
  else
    echo "  Sin proyecto de pruebas"
  fi

  dotnet format "$destino/Sample.slnx" --verify-no-changes --no-restore

  # La línea base exige análisis estático y escaneo en todo artefacto: el CI que
  # viaja con la plantilla tiene que ejecutarlos. `ll-api` aún declara CodeQL
  # con `github/codeql-action` aunque `core/actions/sast` ya condiciona la
  # publicación del SARIF a la visibilidad del repositorio.
  if ! grep -qE "^[[:space:]]*uses:[[:space:]]*(lanuzalorenzo/core/actions/sast|github/codeql-action/analyze)@" "$destino/.github/workflows/ci.yml"; then
    echo "  El CI generado no ejecuta análisis estático" >&2
    exit 1
  fi
  if ! grep -qE "^[[:space:]]*uses:[[:space:]]*lanuzalorenzo/core/actions/scan@" "$destino/.github/workflows/ci.yml"; then
    echo "  El CI generado no ejecuta scan de core" >&2
    exit 1
  fi

  # Un artefacto con contenedor se escanea como imagen y se comprueba sin root.
  if [ -f "$destino/Dockerfile" ]; then
    if ! grep -qE '^[[:space:]]*scan-type:[[:space:]]*image' "$destino/.github/workflows/ci.yml"; then
      echo "  El CI generado no escanea la imagen" >&2
      exit 1
    fi
    if ! grep -qE '^[[:space:]]*image-ref:' "$destino/.github/workflows/ci.yml"; then
      echo "  El CI generado no pasa la imagen al escaneo" >&2
      exit 1
    fi
    if ! grep -q -- '--entrypoint id' "$destino/.github/workflows/ci.yml"; then
      echo "  El CI generado no comprueba que el contenedor no ejecuta como root" >&2
      exit 1
    fi
  fi

  # La revisión de dependencias no puede fallar en la PR que crea el
  # repositorio: se condiciona a que la base tenga manifiestos y se prueba la
  # condición con el propio paso del CI generado.
  if grep -qE "^[[:space:]]*uses:[[:space:]]*actions/dependency-review-action@" "$destino/.github/workflows/ci.yml"; then
    if ! grep -qE "^[[:space:]]*if:[[:space:]]*steps\.base\.outputs\.hay-grafo[[:space:]]*==[[:space:]]*'true'" "$destino/.github/workflows/ci.yml"; then
      echo "  La revisión de dependencias no está condicionada al grafo de la base" >&2
      exit 1
    fi
    probar_condicion_dependencias "$destino/.github/workflows/ci.yml"
  fi

  # La API generada arranca con Kestrel y no debe anunciarse en la cabecera Server;
  # la prueba no lo ve porque TestServer no escribe la cabecera.
  if [ "$nombre" = "ll-api" ]; then
    puerto=8099
    ASPNETCORE_URLS="http://127.0.0.1:${puerto}" ASPNETCORE_ENVIRONMENT=Production \
      dotnet run --project "$destino/src/Sample.Api" -c Release --no-build --no-launch-profile \
      >/dev/null 2>&1 &
    api_pid=$!

    cabeceras=""
    respondio=0
    for _ in $(seq 1 30); do
      if ! kill -0 "$api_pid" 2>/dev/null; then
        break
      fi
      if cabeceras="$(curl -fsS -D - -o /dev/null --connect-timeout 1 --max-time 2 "http://127.0.0.1:${puerto}/health" 2>/dev/null)"; then
        respondio=1
        break
      fi
      sleep 1
    done

    kill "$api_pid" >/dev/null 2>&1 || true
    wait "$api_pid" 2>/dev/null || true

    if [ "$respondio" -ne 1 ]; then
      echo "  La API generada no respondió en /health" >&2
      exit 1
    fi
    if printf '%s\n' "$cabeceras" | grep -qiE '^server:'; then
      echo "  La API generada publica la cabecera Server" >&2
      exit 1
    fi
    echo "  /health sin cabecera Server"
  fi

  # Empaquetar la solución si algún proyecto se declara publicable, con el mismo
  # comando que documenta la plantilla, y comprobar el contenido de cada .nupkg.
  publicables=0
  while IFS= read -r proyecto; do
    if ! valor="$(dotnet msbuild "$proyecto" -getProperty:IsPackable -nologo)"; then
      echo "  No se pudo leer IsPackable en $proyecto" >&2
      exit 1
    fi
    if [ "$valor" = "true" ]; then
      publicables=$((publicables + 1))
    fi
  done < <(find "$destino" -name '*.csproj' -print)

  if [ "$publicables" -gt 0 ]; then
    dotnet pack "$destino/Sample.slnx" -c Release --no-build --no-restore -o "$trabajo/$nombre/paquetes"

    paquetes=()
    while IFS= read -r paquete; do
      paquetes+=("$paquete")
    done < <(find "$trabajo/$nombre/paquetes" -name '*.nupkg' -print)

    if [ "${#paquetes[@]}" -eq 0 ]; then
      echo "  Hay proyectos publicables y no se generó el paquete" >&2
      exit 1
    fi

    for paquete in "${paquetes[@]}"; do
      listado="$(unzip -l "$paquete")"
      if ! grep -Eq 'lib/[^/]+/[^/]+\.dll' <<< "$listado"; then
        echo "  El paquete no contiene la biblioteca: $(basename "$paquete")" >&2
        exit 1
      fi
      if grep -rq --include='*.csproj' '<PackageReadmeFile>' "$destino" && ! grep -q 'README.md' <<< "$listado"; then
        echo "  El paquete no contiene el README: $(basename "$paquete")" >&2
        exit 1
      fi
      echo "  Paquete generado: $(basename "$paquete")"
    done
  elif grep -rq --include='*.csproj' '<PackageReadmeFile>' "$destino"; then
    echo "  La plantilla declara un paquete y no hay proyectos publicables" >&2
    exit 1
  fi

  verificadas=$((verificadas + 1))
  echo "Plantilla verificada: $nombre"
done

if [ "$verificadas" -eq 0 ]; then
  echo "No hay plantillas que verificar" >&2
  exit 1
fi

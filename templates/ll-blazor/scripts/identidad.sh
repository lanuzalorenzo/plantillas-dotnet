#!/usr/bin/env bash
# Descarga la capa de identidad en _identidad/ desde la versión fijada en
# identidad.version y copia solo los recursos de uso a wwwroot/_identidad. Usa
# el mismo script y el mismo contrato que la acción de core: descarga por el
# commit de la etiqueta y comprueba SHA256SUMS.
#
#   bash scripts/identidad.sh
#
# Sale 0 si la etiqueta fijada es la última, la descarga y las huellas cuadran;
# 1 si la etiqueta va por detrás de la última, no existe o un archivo no coincide.

set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
VERSION_FILE="$RAIZ/identidad.version"
# El ejecutor se fija por commit y huella, no por etiqueta: una etiqueta puede
# moverse y este script se ejecuta en local y en CI. Al cambiar el ejecutor se
# actualizan estos tres valores; el `uses:` del workflow se fija aparte.
# `ultima.sh` viaja al lado porque identidad.sh lo busca para comparar la
# etiqueta con la última publicada.
ACCION_COMMIT="9ab3f0a98937777e12412fae035a930db4295bc1"
ACCION_SHA256="ca1a8425741e15f8b6e4273d8a6ab5486fe172d8f10b97810fcd18262668ca63"
ULTIMA_SHA256="8b1cfaf8f7ea11d9e0a841a3b4e12e8de58f3071af82193dd8721e71bcb32e42"
REPO="lanuzalorenzo/core"
DESTINO="_identidad"

if [ ! -f "$VERSION_FILE" ]; then
  echo "identidad: falta identidad.version con la versión del paquete" >&2
  exit 1
fi

version="$(tr -d '[:space:]' < "$VERSION_FILE")"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "identidad: versión inválida '$version' en identidad.version" >&2
  exit 1
fi

ejecutor="$(mktemp -d)"
trampa() { rm -rf "$ejecutor"; }
trap trampa EXIT

for fichero in identidad.sh ultima.sh; do
  curl -sSfL --retry 3 --connect-timeout 10 --max-time 60 \
    "https://raw.githubusercontent.com/$REPO/$ACCION_COMMIT/actions/identidad/$fichero" \
    -o "$ejecutor/$fichero"
done
printf '%s  %s\n' "$ACCION_SHA256" "$ejecutor/identidad.sh" | sha256sum -c - --quiet || {
  echo "identidad: el ejecutor descargado no coincide con la huella fijada" >&2
  exit 1
}
printf '%s  %s\n' "$ULTIMA_SHA256" "$ejecutor/ultima.sh" | sha256sum -c - --quiet || {
  echo "identidad: ultima.sh descargado no coincide con la huella fijada" >&2
  exit 1
}
WORKSPACE="$RAIZ" INPUT_VERSION="identidad-v$version" INPUT_DESTINO="$DESTINO" \
  INPUT_REPO="$REPO" bash "$ejecutor/identidad.sh"
bash "$RAIZ/scripts/preparar-identidad.sh"

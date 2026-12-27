#!/usr/bin/env bash
# Prepara en src/CompanyWeb/wwwroot/_identidad solo los recursos de uso del
# paquete ya descargado en _identidad/ por la acción identidad o
# scripts/identidad.sh. Falla si falta un archivo o si VERSION no coincide con
# identidad.version.
#
#   bash scripts/preparar-identidad.sh

set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
VERSION_FILE="$RAIZ/identidad.version"
ORIGEN="$RAIZ/_identidad"
DESTINO="$RAIZ/src/CompanyWeb/wwwroot/_identidad"
FICHEROS=(identidad.css menu.js marca-tile.svg)

if [ ! -f "$VERSION_FILE" ]; then
  echo "identidad: falta identidad.version con la versión del paquete" >&2
  exit 1
fi

version="$(tr -d '[:space:]' < "$VERSION_FILE")"
if [ ! -f "$ORIGEN/VERSION" ]; then
  echo "identidad: falta $ORIGEN/VERSION; descarga primero el paquete en _identidad/" >&2
  exit 1
fi

version_paquete="$(tr -d '[:space:]' < "$ORIGEN/VERSION")"
if [ "$version_paquete" != "$version" ]; then
  echo "identidad: el paquete descargado es $version_paquete y identidad.version fija $version" >&2
  exit 1
fi

for fichero in "${FICHEROS[@]}"; do
  if [ ! -f "$ORIGEN/$fichero" ]; then
    echo "identidad: falta $ORIGEN/$fichero en el paquete descargado" >&2
    exit 1
  fi
done

rm -rf "$DESTINO"
mkdir -p "$DESTINO"
for fichero in "${FICHEROS[@]}"; do
  cp "$ORIGEN/$fichero" "$DESTINO/$fichero"
done

echo "identidad: $version copiada en src/CompanyWeb/wwwroot/_identidad"

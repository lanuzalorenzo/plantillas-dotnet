#!/usr/bin/env bash
# Empaqueta una plantilla en un .nupkg local para probarla como la consume
# `dotnet new`, sin publicarla en ningún feed.
# Uso: empaquetar-plantilla.sh <directorio-plantilla> <directorio-salida>
# Escribe en la salida estándar la ruta del .nupkg generado.
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "Uso: $0 <directorio-plantilla> <directorio-salida>" >&2
  exit 2
fi

command -v dotnet >/dev/null || { echo "Falta dotnet para empaquetar la plantilla" >&2; exit 1; }
command -v python3 >/dev/null || { echo "Falta python3 para leer template.json" >&2; exit 1; }

plantilla="$(cd "$1" && pwd)"
salida="$2"
mkdir -p "$salida"
salida="$(cd "$salida" && pwd)"

definicion="$plantilla/.template.config/template.json"
if [ ! -f "$definicion" ]; then
  echo "La plantilla no tiene .template.config/template.json: $plantilla" >&2
  exit 1
fi

id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["identity"])' "$definicion")"
version="0.1.0"

trabajo="$(mktemp -d)"
limpiar() {
  rm -rf "$trabajo"
}
trap limpiar EXIT

# El csproj de empaquetado queda fuera de la copia de la plantilla para no
# heredar su Directory.Build.props ni sus propiedades de proyecto.
empaque="$trabajo/empaque"
mkdir -p "$empaque/content"
cp -a "$plantilla/." "$empaque/content/"

cat > "$empaque/pack.csproj" <<EOF
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <PackageId>$id</PackageId>
    <Version>$version</Version>
    <Authors>Lorenzo Lanuza</Authors>
    <Description>Plantilla de dotnet new: $id</Description>
    <PackageType>Template</PackageType>
    <ContentTargetFolders>content</ContentTargetFolders>
    <IncludeBuildOutput>false</IncludeBuildOutput>
    <EnableDefaultItems>false</EnableDefaultItems>
    <NoDefaultExcludes>true</NoDefaultExcludes>
    <NoWarn>\$(NoWarn);NU5128</NoWarn>
  </PropertyGroup>
  <ItemGroup>
    <Content Include="content/**/*" Exclude="content/**/bin/**;content/**/obj/**">
      <Pack>true</Pack>
      <PackagePath Condition="'%(Extension)' != ''">content/%(RecursiveDir)%(Filename)%(Extension)</PackagePath>
      <PackagePath Condition="'%(Extension)' == ''">content/</PackagePath>
    </Content>
  </ItemGroup>
</Project>
EOF

dotnet pack "$empaque/pack.csproj" -c Release -o "$salida" --nologo >&2

nupkg="$salida/$id.$version.nupkg"
if [ ! -f "$nupkg" ]; then
  echo "No se generó el paquete de la plantilla: $nupkg" >&2
  exit 1
fi

echo "$nupkg"

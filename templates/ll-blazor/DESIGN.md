# Interfaz de CompanyWeb

> **Estado:** Parcial (2026-12-28). Especificación escrita y capa de identidad 2.3.0 consumida; la medición a 320, 375, 768, 1024 y 1440 px, zoom 200 % y movimiento reducido (604 comprobaciones, 0 fallos) se hizo con la capa anterior, así que falta repetirla con 2.3.0. Evidencia de la medición anterior: [capturas y mediciones](https://github.com/lanuzalorenzo/plantillas-dotnet/tree/main/docs/evidencia/ll-blazor-interfaz).

Esta página describe cómo se ve y se comporta la aplicación web que genera la plantilla. Sirve para que cualquier cambio de pantalla respete la misma marca que el resto del portfolio y se pueda comprobar sin leer el código. Funciona como la ficha de una tienda: dice qué cartel, qué mostrador y qué avisos tiene, mientras que el color y la tipografía los pone la marca compartida.

CompanyWeb es una aplicación Blazor WebAssembly. Su interfaz consume la capa de identidad pública
[`lanuzalorenzo/core/identidad`](https://github.com/lanuzalorenzo/core/tree/identidad-v2.3.0/identidad),
fijada en la etiqueta `identidad-v2.3.0`: `identidad.css`, `menu.js` y `marca-tile.svg`.
La acción `lanuzalorenzo/core/actions/identidad@v1.12` descarga el paquete en `_identidad/` y
comprueba sus huellas; solo los tres recursos de uso se copian a
`src/CompanyWeb/wwwroot/_identidad/`. Ninguno de los dos directorios se versiona.
No se copian ni definen tokens, colores, tipografía, radios, botones, foco ni estados propios:
todo eso viene de `identidad.css` v2.3.0. `CompanyWeb` es el nombre del proyecto generado.

## Marco

`MainLayout` reproduce la estructura de la capa: enlace `.skip-link` a `#contenido`;
`header.site-header` con `a.wordmark` (baldosa de 40×40, etiqueta «Lorenzo Lanuza, inicio»),
`button.menu-toggle` (solo ≤850 px) y `nav.site-nav#site-nav` con un único enlace «Inicio» a `/`
(activo con `is-active` y `aria-current="page"` solo en `/`); `main#contenido` con `tabindex="-1"`;
`footer.site-footer` con wordmark, «Volver arriba» a `#contenido` y el nombre de la aplicación.
`_identidad/menu.js?v=2.3.0` se carga una vez, sin modificar, después del primer render del marco.
Un componente `FocoContenido` fuera de `Router` escucha el cambio de ruta y, una vez renderizada
la nueva vista, mueve el foco a `main#contenido` con ayuda de `js/menu-identidad.js`; la carga
inicial no lo mueve para respetar el orden de Tab.
Cabecera de 78 px (68 px ≤850 px); contenido `.section-wrap`: 1180 px como máximo con 80 px de
margen, 680 px entre 728 y 850 px, y 100 %−40 px a ≤620 px.
`index.html`: `lang="es"`, `theme-color` `#07131e`, `color-scheme` `dark`, descripción
«CompanyWeb consulta el saludo de la API y lo muestra en esta página.», favicon
`_identidad/marca-tile.svg` y hoja `_identidad/identidad.css?v=2.3.0` antes de `css/app.css`;
`#app` muestra `Cargando la aplicación…` con `role="status"` hasta que Blazor lo sustituye.

`css/app.css` solo añade layout: `overflow-x: clip` en `html, body`; `h1` con la receta de titular
de sección (`clamp(36px, 4.6vw, 56px)`, peso 680, interletra −0.07em, `line-height` 1.1,
`overflow-wrap: break-word`); bloques `.vista` (rejilla, hueco 16, padding superior 48, 32 a
≤850 px) y `.estado` (rejilla, hueco 24, `justify-items: start`, margen superior 24, padding
inferior 64, 48 a ≤850 px, `min-width: 0`); `.vista-con-pie` da al bloque de página no encontrada
el mismo padding inferior de 64 px, 48 a ≤850 px; párrafos sin margen con `overflow-wrap: anywhere`;
`.estado-cargando` en `--muted`; estilo de posición y tokens del aviso `#blazor-error-ui`. Nada más.

## Pantalla de inicio

`h1`: «CompanyWeb». Intro: «Consulta el saludo de la API y lo muestra aquí.»
Bloque `section#estado.section-wrap.estado[tabindex=-1][role=status][aria-live=polite][aria-atomic=true]`,
hijo directo de `main#contenido`, persistente entre estados:

| Estado | Cuándo | Texto | Control |
|---|---|---|---|
| Carga | Inicial y en cada reintento | `Consultando la API…` | — |
| Éxito | 2xx y `mensaje` cadena no vacía | el mensaje recortado | — |
| Vacío | 2xx sin `mensaje`, `null` o solo espacios | `La API ha respondido sin mensaje; todavía no hay un texto que mostrar.` | `Volver a consultar la API` |
| Error | red, tiempo, no 2xx, JSON inválido o `mensaje` no cadena | `No se ha podido consultar la API. Comprueba que el servicio esté disponible y vuelve a intentarlo.` | `Volver a consultar la API` |

Botón `button.button.button-light` (48 px de alto mínimo, 11 px/700). El reintento no se solapa,
emite una nueva petición `GET api/saludo`, pasa por Carga y mueve el foco a `#estado` para que el
estado nuevo se lea al desaparecer el botón. Sin tarjeta, sin radio, sin borde lateral, sin color
de estado como fondo.

## Página no encontrada

`App.razor` `NotFound` dentro del mismo marco: bloque `.section-wrap.vista.vista-con-pie`; `h1`
«Página no encontrada»; texto «No hay ninguna página en esta dirección. Vuelve al inicio para
seguir en CompanyWeb.»; enlace `button.button-light` «Volver al inicio» a `/`. Título: `Página no
encontrada — Lorenzo Lanuza`. «Inicio» no activo.

## Títulos y textos

- Inicio: `CompanyWeb — Lorenzo Lanuza`.
- No encontrada: `Página no encontrada — Lorenzo Lanuza`.
- Aviso de carga fallida: «No se ha podido cargar la aplicación.», enlace «Recargar la aplicación»,
  botón «Cerrar aviso» con objetivo de 44×44.
- Una sola raya como separador; `Lorenzo Lanuza` al final.

## Adaptación

| Ancho | Cabecera | Contenido | `h1` |
|---|---|---|---|
| 320 | 68, 20 de padding, menú | 280 | 36 |
| 375 | 68, 20 de padding, menú | 335 | 36 |
| 768 | 68, 24 de padding, menú | 680 | 36 |
| 1024 | 78, 40 de padding, nav | 944 | 47,1 |
| 1440 | 78, 40 de padding, nav | 1180 | 56 |

Sin desbordamiento horizontal en ninguno; a zoom 200 % sobre 1024 y 1440 tampoco; entre 360 y
1280 px CSS la etiqueta del botón no se parte en dos líneas.

## Comprobación

Los criterios de medición, sobre captura o medición renderizada a 320, 375, 768, 1024 y 1440 px,
zoom 200 % y movimiento reducido, son: `_identidad/identidad.css` 200; contraste ≥4,5:1 en texto
y ≥3:1 en borde de control; ningún texto por debajo de 11 px; objetivos táctiles ≥44 px; líneas
de 45 a 75 caracteres en 768–1440 px; un solo `h1`, sin saltos; `scrollWidth <= innerWidth` en 320
y con `overflow-x: clip` desactivado; foco `:focus-visible` de 2 px `#38bdf8` con 4 px de separación
y sin transición; etiqueta de botón en una línea; `h1` no tapado por la cabecera al saltar a
`#contenido`; `lang`, `title` y descripción correctos; los cuatro estados y `NotFound` con su copy
y su control; menú de la capa (abre, trampa de Tab, Escape devuelve foco, cierra al navegar).
La última medición, cerrada con 604 comprobaciones y 0 fallos, corresponde a la capa anterior; con
2.3.0 falta repetirla. Mientras no se haga, el estado de la interfaz es **Parcial**.

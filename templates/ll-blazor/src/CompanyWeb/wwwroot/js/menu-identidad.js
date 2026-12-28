window.cargarMenuIdentidad = () => {
  if (document.querySelector("script[data-menu-identidad]")) {
    return;
  }

  const script = document.createElement("script");
  script.src = "_identidad/menu.js?v=2.3.0";
  script.dataset.menuIdentidad = "";
  document.head.appendChild(script);
};

window.enfocarContenidoRuta = () => {
  document.getElementById("contenido")?.focus();
};

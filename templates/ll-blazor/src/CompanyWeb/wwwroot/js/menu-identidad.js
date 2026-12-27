window.cargarMenuIdentidad = () => {
  if (document.querySelector("script[data-menu-identidad]")) {
    return;
  }

  const script = document.createElement("script");
  script.src = "_identidad/menu.js?v=2.2.1";
  script.dataset.menuIdentidad = "";
  document.head.appendChild(script);
};

window.enfocarContenidoRuta = () => {
  document.getElementById("contenido")?.focus();
};

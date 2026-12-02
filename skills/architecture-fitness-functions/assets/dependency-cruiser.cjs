/** @type {import('dependency-cruiser').IConfiguration} */
module.exports = {
  forbidden: [
    {
      name: "domain-no-infrastructure",
      severity: "error",
      comment: "La capa domain no puede depender de infrastructure.",
      from: { path: "^src/domain" },
      to: { path: "^src/infrastructure" },
    },
    {
      name: "domain-no-application",
      severity: "error",
      comment: "La capa domain no puede depender de application.",
      from: { path: "^src/domain" },
      to: { path: "^src/application" },
    },
    {
      name: "application-no-infrastructure",
      severity: "error",
      comment: "La capa application solo depende de domain y puertos; no de infrastructure.",
      from: { path: "^src/application" },
      to: { path: "^src/infrastructure" },
    },
    {
      name: "no-circular",
      severity: "error",
      comment: "No se permiten dependencias circulares entre módulos.",
      from: {},
      to: { circular: true },
    },
  ],
  options: {
    doNotFollow: {
      path: "node_modules",
    },
    tsPreCompilationDeps: true,
  },
};

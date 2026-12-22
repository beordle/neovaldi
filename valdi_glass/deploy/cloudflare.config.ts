export default {
  worker: {
    name: "neovaldi-design",
    compatibilityDate: "2026-12-22",
    domains: ["design.wisp.me"],
    assets: {
      htmlHandling: "auto-trailing-slash",
      notFoundHandling: "none",
    },
    observability: {
      enabled: true,
      logs: {
        enabled: true,
      },
      traces: {
        enabled: true,
      },
    },
  },
};

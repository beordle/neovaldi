export default {
  worker: {
    name: "neovaldi-design",
    compatibilityDate: "2026-12-22",
    domains: ["design.wisp.me"],
    // Cache lifetimes are not set here: tools/stage_web_dist.sh writes them to the _headers file
    // of the directory that is deployed (a build's own directory b/<id>/ for a year, immutable;
    // the document, sw.js, the manifest and the icons revalidated every time).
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

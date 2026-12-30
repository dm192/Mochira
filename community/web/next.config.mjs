export default {
  experimental: { cpus: 2 },
  poweredByHeader: false,
  async rewrites() {
    return ["/works/:key", "/authors/:id", "/favorites", "/studio", "/review"].map((source) => ({
      source,
      destination: "/",
    }));
  },
};

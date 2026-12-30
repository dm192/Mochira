export default {
  experimental: { cpus: 2 },
  poweredByHeader: false,
  async rewrites() {
    return ["/download", "/works/:key", "/authors/:id", "/favorites", "/studio", "/review"].map(
      (source) => ({
        source,
        destination: "/",
      }),
    );
  },
};

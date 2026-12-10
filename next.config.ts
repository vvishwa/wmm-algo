import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  reactStrictMode: true,
  outputFileTracingIncludes: {
    "/api/field": ["./data/**/*"],
  },
};

export default nextConfig;

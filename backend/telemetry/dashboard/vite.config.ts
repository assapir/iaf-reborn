import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Served by the Worker's static assets at /dashboard/ (wrangler.toml [assets] = dashboard/dist).
export default defineConfig({
  root: __dirname,
  base: "/dashboard/",
  plugins: [react()],
  build: { outDir: "dist/dashboard", emptyOutDir: true, chunkSizeWarningLimit: 1000 },
  server: { proxy: { "/api": "http://127.0.0.1:8787" } },
});

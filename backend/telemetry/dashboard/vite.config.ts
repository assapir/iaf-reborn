import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Served by the Worker's static assets at /dashboard/ (wrangler.toml [assets] = dashboard/dist).
export default defineConfig({
  root: import.meta.dirname,
  base: "/dashboard/",
  plugins: [react()],
  build: {
    outDir: "dist/dashboard",
    emptyOutDir: true,
    // React apart from the charts, so each script stays under Vite's 500 kB.
    rolldownOptions: { output: { codeSplitting: { groups: [{ name: "react", test: /node_modules[\\/](react|react-dom|scheduler)[\\/]/ }] } } },
  },
  server: { proxy: { "/api": "http://127.0.0.1:8787" } },
});

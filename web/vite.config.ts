import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// In development and preview, /api is forwarded to the Flask API, so the browser
// talks to one origin. Set VITE_API_URL to call another API address instead.
const apiProxy = {
  "/api": {
    target: "http://127.0.0.1:5000",
    changeOrigin: true,
    rewrite: (path: string) => path.replace(/^\/api/, ""),
  },
};

export default defineConfig({
  plugins: [react()],
  server: { port: 5173, proxy: apiProxy },
  preview: { port: 4173, proxy: apiProxy },
});

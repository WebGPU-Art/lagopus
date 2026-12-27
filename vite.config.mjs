import path from "node:path";
import { fileURLToPath } from "node:url";
import glsl from "vite-plugin-glsl";
import { defineConfig } from "vite";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export default defineConfig({
  base: process.env.VITE_BASE_URL || "./",
  resolve: {
    alias: {
      "@calcit/js-ffi": path.resolve(__dirname, ".calcit/modules/js-ffi"),
    },
  },
  plugins: [
    glsl({
      // include: /wgsl/i,
    }),
  ],
  build: {
    rollupOptions: {
      input: {
        main: path.resolve(__dirname, "index.html"),
        webxr: path.resolve(__dirname, "webxr.html"),
      },
      treeshake: false,
    },
  },
});

// How it builds for older LG TVs is taken from Hopper's vite.config.ts.
import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vitest/config";
import { classicScriptsHtml, isolateChunk } from "./src/hopper/platform/classicScripts";
import { cssMathFallback } from "./src/hopper/platform/cssMathFallback";
import { flexGapFallback } from "./src/hopper/platform/flexGapFallback";

const version = JSON.parse(readFileSync(resolve(__dirname, "package.json"), "utf8")).version as string;

export default defineConfig({
  define: { __APP_VERSION__: JSON.stringify(version), __TMDB_KEY__: JSON.stringify((process.env.TMDB_KEY ?? "").trim()) },
  plugins: [
    react(),
    {
      name: "app-version",
      apply: "build",
      closeBundle() {
        const file = resolve(__dirname, "dist/appinfo.json");
        const info = { ...JSON.parse(readFileSync(file, "utf8")), version };
        writeFileSync(file, `${JSON.stringify(info, null, 2)}\n`);
      }
    },
    {
      // webOS 5 and 6 have no flex gap, and webOS 5 no CSS min() or clamp().
      name: "flex-gap-fallback",
      apply: "build",
      enforce: "post",
      generateBundle(_options, bundle) {
        for (const file of Object.values(bundle)) {
          if (file.type !== "asset" || !file.fileName.endsWith(".css")) continue;
          const text = typeof file.source === "string" ? file.source : new TextDecoder().decode(file.source);
          file.source = cssMathFallback(text);
          for (const side of ["rtl", "ltr"] as const) this.emitFile({ type: "asset", fileName: `flex-gap-${side}.css`, source: cssMathFallback(flexGapFallback(text, side)) });
        }
      }
    },
    {
      // webOS 5 and 6 don't load an installed app's module scripts.
      name: "classic-scripts",
      apply: "build",
      generateBundle: {
        order: "post",
        handler(_options, bundle) {
          for (const file of Object.values(bundle)) if (file.type === "chunk") file.code = isolateChunk(file.code);
        }
      },
      transformIndexHtml: {
        order: "post",
        handler: (html, context) => context.bundle
          ? classicScriptsHtml(html, readFileSync(resolve(__dirname, "node_modules/systemjs/dist/s.min.js"), "utf8"))
          : html
      }
    }
  ],
  base: "./",
  build: {
    target: "chrome68",
    cssCodeSplit: false,
    modulePreload: false,
    rollupOptions: { output: { format: "system" } },
    outDir: "dist",
    emptyOutDir: true
  },
  test: { environment: "jsdom", include: ["test/**/*.test.{ts,tsx}"] }
});

import * as esbuild from "esbuild";

const watch = process.argv.includes("--watch");

const options = {
  entryPoints: ["app/javascript/application.jsx"],
  bundle: true,
  format: "esm",
  sourcemap: process.env.RAILS_ENV !== "production",
  outdir: "app/assets/builds",
  publicPath: "/assets",
  jsx: "automatic",
  loader: { ".js": "jsx" },
  minify: process.env.RAILS_ENV === "production",
  logLevel: "info",
};

if (watch) {
  const context = await esbuild.context(options);
  await context.watch();
} else {
  await esbuild.build(options);
}

#!/usr/bin/env node
// Régénère les planches d'effets de Branches depuis les sources PixelFX (MIT) et la configuration
// tools/vfx/pixelfx_branches.json. Hors jeu : le jeu ne charge que art/vfx/*.png et scripts/visual/vfx_catalog.gd.
//
//   node tools/vfx/bake_pixelfx.mjs <dossier des sources PixelFX décompressées>
//
// Pour chaque effet : rendu sans fond ni personnage (palette de Branches), images [début, fin, pas], recadrage sur
// l'union des pixels visibles, planche en grille, fichier .import (filtre nearest, sans compression).

import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { join, dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const GAME = resolve(HERE, "..", "..");
const PX = resolve(process.argv[2] ?? "");
if (!process.argv[2]) {
  console.error("usage : node tools/vfx/bake_pixelfx.mjs <sources PixelFX>");
  process.exit(2);
}
const lib = await import(pathToFileURL(join(PX, "tools", "lib", "fxlib.mjs")));
const { encodePNG } = await import(pathToFileURL(join(PX, "tools", "lib", "png.mjs")));
const cfg = JSON.parse(readFileSync(join(HERE, "pixelfx_branches.json"), "utf8"));
const OUT = join(GAME, "art", "vfx");
mkdirSync(OUT, { recursive: true });

const entries = [];
for (const e of cfg.effets) {
  const fx = await lib.loadEffect(e.src);
  const options = {};
  if (e.palette) options.palette = cfg.palettes[e.palette];
  if (e.stars) options.stars = e.stars;
  if (e.palette_src) options.palette = (await lib.loadEffect(e.palette_src)).meta.options.palette;
  const r = lib.renderFrames(fx, { bg: "none", actor: false, fps: e.fps, options });
  const [a, b, step] = e.frames;
  const picked = [];
  for (let i = a; i <= Math.min(b, r.n - 1); i += step) picked.push(r.frames[i].clear);
  // Union des pixels visibles (alpha > 8) pour recadrer.
  let x0 = r.w, y0 = r.h, x1 = -1, y1 = -1;
  for (const px of picked)
    for (let y = 0; y < r.h; y++)
      for (let x = 0; x < r.w; x++)
        if (px[(y * r.w + x) * 4 + 3] > 8) {
          if (x < x0) x0 = x;
          if (y < y0) y0 = y;
          if (x > x1) x1 = x;
          if (y > y1) y1 = y;
        }
  const fw = x1 - x0 + 1, fh = y1 - y0 + 1, n = picked.length;
  const cols = Math.min(n, Math.max(1, Math.ceil(Math.sqrt((n * fh) / fw))));
  const rows = Math.ceil(n / cols);
  const W = cols * fw, H = rows * fh, img = new Uint8ClampedArray(W * H * 4);
  picked.forEach((px, i) => {
    const ox = (i % cols) * fw, oy = Math.floor(i / cols) * fh;
    for (let y = 0; y < fh; y++)
      for (let x = 0; x < fw; x++) {
        const s = ((y + y0) * r.w + (x + x0)) * 4, d = ((oy + y) * W + (ox + x)) * 4;
        img[d] = px[s];
        img[d + 1] = px[s + 1];
        img[d + 2] = px[s + 2];
        img[d + 3] = px[s + 3];
      }
  });
  const png = join(OUT, `${e.id}.png`);
  writeFileSync(png, encodePNG(W, H, img));
  writeFileSync(png + ".import", importFile(e.id));
  const pivot = [fx.meta.origin[0] - x0, fx.meta.origin[1] - y0];
  entries.push({ id: e.id, frame: [fw, fh], columns: cols, frames: n, fps: e.fps / step, pivot, src: e.src });
  console.log(`${e.id} : ${n} images ${fw}x${fh}, planche ${W}x${H}`);
}

const lines = entries.map((e) =>
  `\t&"${e.id}": {"tex": "res://art/vfx/${e.id}.png", "frame": Vector2i(${e.frame[0]}, ${e.frame[1]}), ` +
  `"columns": ${e.columns}, "frames": ${e.frames}, "fps": ${e.fps}, "pivot": Vector2(${e.pivot[0]}, ${e.pivot[1]})},  # ${e.src}`);
writeFileSync(join(GAME, "scripts", "visual", "vfx_catalog.gd"),
  `class_name VfxCatalog
extends RefCounted
## Planches d'effets générées par tools/vfx/bake_pixelfx.mjs (PixelFX 0.3.1, MIT : voir THIRD_PARTY_LICENSES.txt).
## Ne pas modifier à la main : changer tools/vfx/pixelfx_branches.json puis régénérer. Catalogue : docs/vfx/CATALOGUE_VFX.md.

const SHEETS: Dictionary = {
${lines.join("\n")}
}
`);
console.log(`${entries.length} effets -> art/vfx, scripts/visual/vfx_catalog.gd`);

function importFile(id) {
  return `[remap]

importer="texture"
type="CompressedTexture2D"
path="res://.godot/imported/${id}.png.ctex"
metadata={
"vram_texture": false
}

[deps]

source_file="res://art/vfx/${id}.png"
dest_files=["res://.godot/imported/${id}.png.ctex"]

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
`;
}

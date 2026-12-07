// ASTRAL AGE — Astral Age Sprint: One Minute of Star Magic
// Entrypoint: copies the judge sheet (keyframes.jpg, 8 stills of video.mp4)
// to /output/entry.png and prints its path. Standard library only.
import { copyFileSync, existsSync, mkdirSync, rmSync, statSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const sheet = join(here, "keyframes.jpg");
const outDir = process.env.MAKEFUN_OUTPUT_DIR ?? "/output";
const out = join(outDir, "entry.png");

if (!existsSync(sheet)) {
  throw new Error("keyframes.jpg is missing — run ./build_video.sh first");
}
mkdirSync(outDir, { recursive: true });
// Never leave a stale entry behind: remove it first, then verify the copy.
rmSync(out, { force: true });
copyFileSync(sheet, out);
const [src, dst] = [statSync(sheet), statSync(out)];
if (src.size !== dst.size || dst.size > 1_048_576) {
  throw new Error(`entry.png failed verification (sheet ${src.size} B, copied ${dst.size} B)`);
}
console.log(out);

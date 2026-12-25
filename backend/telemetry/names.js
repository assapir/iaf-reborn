// Writes src/names.json, the dashboard's mission names, from the game's data: `npm run names`. Each mission number
// (menu_id) becomes [English title, jet]. test/names.test.js fails when the file is behind the data.
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const data = new URL("../../modern-iaf/data/", import.meta.url);
const out = new URL("src/names.json", import.meta.url);
const read = (path) => JSON.parse(readFileSync(new URL(path, data), "utf8"));

export function names() {
  const { jets } = read("training/course.json");
  const rows = readdirSync(new URL("missions/", data))
    .filter((f) => f.endsWith(".json"))
    .map((f) => {
      const m = read(`missions/${f}`);
      const jet = jets[m.start?.unit]?.name.en;
      if (!m.menu_id || !m.title?.en || !jet) throw new Error(`${f}: no menu_id, English title or named jet`);
      return [m.menu_id, [m.title.en, jet]];
    });
  return Object.fromEntries(rows.sort((a, b) => a[0] - b[0]));
}

export const text = () =>
  `{\n${Object.entries(names())
    .map(([k, v]) => ` "${k}": ${JSON.stringify(v)}`)
    .join(",\n")}\n}\n`;

if (process.argv[1] === fileURLToPath(import.meta.url)) writeFileSync(out, text());

import { readdir, readFile } from "node:fs/promises";
import { extname, join, relative } from "node:path";
import luaparse from "luaparse";

const roots = ["addon"];
const files = [];

async function collect(directory) {
  let entries;
  try {
    entries = await readdir(directory, { withFileTypes: true });
  } catch {
    return;
  }
  for (const entry of entries) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) {
      await collect(path);
    } else if (extname(entry.name) === ".lua") {
      files.push(path);
    }
  }
}

for (const root of roots) await collect(root);
files.sort();

let failed = false;
for (const file of files) {
  try {
    luaparse.parse(await readFile(file, "utf8"), {
      luaVersion: "5.1",
      locations: true,
    });
  } catch (error) {
    failed = true;
    console.error(`${relative(".", file)}: ${error.message}`);
  }
}

if (failed) process.exitCode = 1;
else console.log(`Parsed ${files.length} Lua files as Lua 5.1.`);

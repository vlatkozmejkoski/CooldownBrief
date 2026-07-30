import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { DataFileSchema } from "../schemas/index.js";
import { generateDataLua } from "../tools/generate.js";

describe("CooldownBrief data", () => {
  it("validates default.json", async () => {
    const source = await readFile(resolve("data/default.json"), "utf8");
    const data = DataFileSchema.parse(JSON.parse(source));
    expect(data.dungeons).toHaveLength(2);
    expect(data.dungeons[0]?.id).toBe("WINDRUNNER_SPIRE");
    expect(data.dungeons[0]?.navLabel).toBe("SPIRE");
    expect(data.dungeons[0]?.bosses).toHaveLength(4);
    expect(data.dungeons[1]?.id).toBe("SEAT_TRIUMVIRATE");
    expect(data.dungeons[1]?.navLabel).toBe("SEAT");
    expect(data.dungeons[1]?.bosses).toHaveLength(4);
    expect(data.cooldowns.length).toBeGreaterThan(10);
  });

  it("generates lua containing CDB.Data", async () => {
    const source = await readFile(resolve("data/default.json"), "utf8");
    const data = DataFileSchema.parse(JSON.parse(source));
    const lua = generateDataLua(data);
    expect(lua).toContain("CDB.Data");
    expect(lua).toContain("WINDRUNNER_SPIRE");
    expect(lua).toContain("SEAT_TRIUMVIRATE");
    expect(lua).toContain("Emberdawn");
    expect(lua).toContain("Zuraal the Ascended");
  });

  it("cooldown tokens are unique", async () => {
    const source = await readFile(resolve("data/default.json"), "utf8");
    const data = DataFileSchema.parse(JSON.parse(source));
    const tokens = data.cooldowns.map((cd) => cd.token);
    expect(new Set(tokens).size).toBe(tokens.length);
  });
});

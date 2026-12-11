const test = require("node:test");
const assert = require("node:assert");
const { tableKeys } = require("../../../typescript/post-process/drill-manifest");

test("quoted and bare keys are both names; nested objects are not", () => {
    const src = `export const TABLE: Record<string, Entry> = { "lane-stand": { cast: { r: [1] } }, pull: { cast: {} } };`;
    assert.deepStrictEqual(tableKeys(src), ["lane-stand", "pull"]);
});

test("a spread or computed key fails the build rather than dropping a drill", () => {
    assert.throws(() => tableKeys(`export const TABLE = { ...OTHER, a: {} };`), /not name: value/);
    assert.throws(() => tableKeys(`export const TABLE = { [NAME]: {} };`), /computed/);
});

test("the committed manifest holds exactly the keys of drill.ts TABLE (a stale one needs npm run build:lua)", () => {
    const fs = require("node:fs");
    const path = require("node:path");
    const root = path.join(__dirname, "..", "..", "..");
    const table = tableKeys(fs.readFileSync(path.join(root, "typescript/bots/FunLib/humaniser/drill.ts"), "utf8"));
    const manifest = JSON.parse(fs.readFileSync(path.join(root, "bots/FunLib/humaniser/drill_manifest.json"), "utf8"));
    assert.deepStrictEqual(manifest.drills, table);
});

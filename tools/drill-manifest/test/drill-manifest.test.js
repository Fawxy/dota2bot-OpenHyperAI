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

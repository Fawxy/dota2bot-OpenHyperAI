// Writes bots/FunLib/humaniser/drill_manifest.json: the names of the keys of drill.ts's `TABLE`, which dotactl reads from a
// commit's snapshot to refuse `--drill <name>` for a drill the commit does not have. Read from the TS source, not executed.
// Committed with the built Lua (unlike build_info.lua), so a commit's manifest is the one its table had.
const fs = require("fs");
const path = require("path");
const ts = require("typescript");

const SOURCE = path.join(__dirname, "../bots/FunLib/humaniser/drill.ts");
const OUT = path.join(__dirname, "../../bots/FunLib/humaniser/drill_manifest.json");

/** The keys of `export const TABLE = { ... }` in drill.ts source text, in declaration order. */
function tableKeys(text) {
    const file = ts.createSourceFile("drill.ts", text, ts.ScriptTarget.ES2020, true);
    let table;
    file.forEachChild(node => {
        if (!ts.isVariableStatement(node)) return;
        for (const d of node.declarationList.declarations) {
            if (ts.isIdentifier(d.name) && d.name.text === "TABLE") table = d.initializer;
        }
    });
    if (!table || !ts.isObjectLiteralExpression(table)) throw new Error("drill.ts: no `TABLE` object literal");
    return table.properties.map(p => {
        // A spread or computed key has no name a reader of the source can see, so a manifest built from it would be a guess.
        if (!ts.isPropertyAssignment(p) && !ts.isMethodDeclaration(p)) throw new Error(`drill.ts: TABLE entry that is not name: value (${p.getText(file)})`);
        if (ts.isIdentifier(p.name) || ts.isStringLiteral(p.name)) return p.name.text;
        throw new Error(`drill.ts: TABLE key is computed or numeric (${p.name.getText(file)})`);
    });
}

function main() {
    const names = tableKeys(fs.readFileSync(SOURCE, "utf8"));
    fs.writeFileSync(OUT, JSON.stringify({ drills: names }, null, 4) + "\n");
    console.log(`drill-manifest: ${names.length} drills`);
}

module.exports = { tableKeys };
if (require.main === module) main();

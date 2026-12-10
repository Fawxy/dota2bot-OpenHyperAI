// Parses every .lua file under the given paths as LuaJIT (Dota's dialect) and reports syntax errors.
// Also fails on a global `Think` assigned by a module: a file below bots/ runs in _G, and a Think there takes the whole
// team off mode selection for the rest of the game (master docs/team/VALVE-MODES-ENGINE.md). The files directly in bots/
// are the engine's own scripts, each loaded in its own scope, where a Think is the mode's or the hero's.
const fs = require('fs'), path = require('path'), luaparse = require('luaparse');
let files = [], bad = 0, thinks = 0;
function walk(p){ const s=fs.statSync(p); if(s.isDirectory()) for(const f of fs.readdirSync(p)) walk(path.join(p,f)); else if(p.endsWith('.lua')) files.push(p); }
process.argv.slice(2).forEach(walk);

/** Lines where a chunk assigns the global Think: `function Think` or `Think =` with no `local Think` in the file. */
function globalThinks(ast) {
  const lines = [];
  let local = false;
  (function visit(n) {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) return n.forEach(visit);
    if (n.type === 'LocalStatement' && n.variables.some(v => v.name === 'Think')) local = true;
    if (n.type === 'FunctionDeclaration' && n.isLocal && n.identifier && n.identifier.name === 'Think') local = true;
    if (n.type === 'FunctionDeclaration' && !n.isLocal && n.identifier && n.identifier.type === 'Identifier' && n.identifier.name === 'Think') lines.push(n.loc.start.line);
    if (n.type === 'AssignmentStatement') for (const v of n.variables) if (v.type === 'Identifier' && v.name === 'Think') lines.push(v.loc.start.line);
    for (const k of Object.keys(n)) if (k !== 'loc') visit(n[k]);
  })(ast);
  return local ? [] : lines;
}

for (const f of files) {
  let ast;
  try { ast = luaparse.parse(fs.readFileSync(f,'utf8').replace(/\bbreak\s*;/g,'break '), {luaVersion:'LuaJIT', comments:false, locations:true}); }
  catch(e){ bad++; console.log(`${f}: ${e.message}`); continue; }
  if (path.basename(path.dirname(f)) === 'bots') continue;
  for (const line of globalThinks(ast)) { thinks++; console.log(`${f}:${line}: a module assigns the global Think`); }
}
console.log(`checked ${files.length} files, ${bad} with syntax errors, ${thinks} global Think`);
process.exit(bad || thinks ? 1 : 0);

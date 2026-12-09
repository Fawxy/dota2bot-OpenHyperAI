'use strict';
// Free lowercase names in a Lua file: read, never declared local and never assigned as a global in the file. OHA
// names its file and function locals in lowercase (bot, botTarget, nEnemyHeroes) and Dota's API in PascalCase or
// UPPER_CASE, so a free lowercase read is almost always a local the code forgot to declare, and is nil in the game.
// Each 7.40 neutral item that read one (pollen bag, Flayer's Bota, Mandible, Minotaur Horn) threw or never fired.
// A lowercase global assigned anywhere in the file clears every read of that name in it, before the assignment and
// in other functions too: in ability_item_usage_generic.lua shouldTp, farmTpLoc, hEffectTarget and nInRangeEnemy
// are such names, and none of them hides a nil read today.
const fs = require('fs'), path = require('path'), luaparse = require('luaparse');

const BUILTIN = new Set(('pairs ipairs next type tostring tonumber print require select unpack string math table os debug '
    + 'coroutine error pcall xpcall assert setmetatable getmetatable rawget rawset rawequal collectgarbage dofile '
    + 'loadstring load bit jit module package setfenv getfenv self _G _VERSION').split(' '));

function freeNames(src) {
    const ast = luaparse.parse(src.replace(/\bbreak\s*;/g, 'break '), { scope: true, locations: true, luaVersion: 'LuaJIT' });
    const reads = new Map(), assigned = new Set();
    (function walk(n) {
        if (!n || typeof n !== 'object') return;
        if (Array.isArray(n)) { n.forEach(walk); return; }
        if (n.type === 'AssignmentStatement') {
            for (const v of n.variables) { if (v.type === 'Identifier' && !v.isLocal) assigned.add(v.name); else walk(v); }
            n.init.forEach(walk);
            return;
        }
        if (n.type === 'FunctionDeclaration' && n.identifier && n.identifier.type === 'Identifier' && !n.isLocal) assigned.add(n.identifier.name);
        if (n.type === 'Identifier' && !n.isLocal && /^[a-z_]/.test(n.name) && !BUILTIN.has(n.name)) {
            if (!reads.has(n.name)) reads.set(n.name, n.loc.start.line);
        }
        for (const k in n) {
            if (k === 'loc' || k === 'range') continue;
            if (n.type === 'MemberExpression' && k === 'identifier') continue;
            if (n.type === 'TableKeyString' && k === 'key') continue;
            if ((n.type === 'GotoStatement' || n.type === 'LabelStatement') && k === 'label') continue;
            walk(n[k]);
        }
    })(ast);
    return [...reads].filter(([name]) => !assigned.has(name)).map(([name, line]) => ({ name, line }));
}

// OHA's shared files: the bots/ root and FunLib/, not hero files or the humaniser's generated Lua.
function ohaFiles(bots) {
    const root = fs.readdirSync(bots).filter(f => f.endsWith('.lua') && !f.startsWith('--'));
    const lib = fs.readdirSync(path.join(bots, 'FunLib')).filter(f => f.endsWith('.lua')).map(f => 'FunLib/' + f);
    return [...root, ...lib];
}

module.exports = { freeNames, ohaFiles };

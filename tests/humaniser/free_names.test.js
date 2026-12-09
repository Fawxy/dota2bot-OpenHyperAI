'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs'), path = require('path');
const { freeNames, ohaFiles } = require('./free_names');

const BOTS = path.join(__dirname, '../../bots');

// Found 10/12/2026 and not yet read: each is a lead for its own fix (BACKLOG oha), not a ruling that it is safe.
const KNOWN = {
    'mode_roam_generic.lua': ['botLevel'],
    'FunLib/aba_item.lua': ['tNeutralItemLevelList'],
    'FunLib/jmz_func.lua': ['bot', 'cache', 'loc'],
};

test('a read of an undeclared lowercase name is found; locals, upvalues, fields and in-file globals are not', () => {
    const src = [
        'local bot = GetBot()',
        'local X = {}',
        'gShared = 1',
        'X.f = function(hItem)',
        '  local nRadius = hItem:GetSpecialValueInt("r")',
        '  for _, u in pairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do print(u.loc, nRadius, gShared) end',
        '  local t = { botLocation = 1 }',
        '  return J.GetEnemiesNearLoc(botLocation, nRadius)',
        'end',
        'for i = 1, 2 do if i == 1 then goto skip end ::skip:: end',
    ].join('\n');
    assert.deepStrictEqual(freeNames(src), [{ name: 'botLocation', line: 8 }]);
});

test("OHA's shared files read no undeclared lowercase name beyond the known list", () => {
    const files = ohaFiles(BOTS);
    assert.ok(files.includes('ability_item_usage_generic.lua') && files.includes('FunLib/jmz_func.lua') && files.length > 40);
    const found = [], stale = [];
    for (const f of files) {
        const names = freeNames(fs.readFileSync(path.join(BOTS, f), 'utf8'));
        const known = KNOWN[f] || [];
        for (const { name, line } of names) if (!known.includes(name)) found.push(`${f}:${line} ${name}`);
        for (const k of known) if (!names.some(n => n.name === k)) stale.push(`${f} ${k}`);
    }
    for (const f of Object.keys(KNOWN)) if (!files.includes(f)) stale.push(`${f} (no such file)`);
    assert.deepStrictEqual(found, [], 'undeclared names (nil in the game): declare the local or read the value it meant');
    assert.deepStrictEqual(stale, [], 'fixed: drop these from KNOWN');
});

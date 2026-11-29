'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { buildSec } = require('../replay_sec');
const { BASE } = require('../lane_front');

const hero = (pid, x, y, v = [1, 1], lh = 0) => [pid, x, y, 600, 600, 300, 300, 1, 0, 1, v[0], v[1], 0, lh, 0];
const creepOf = new Map([['r', [2, 'mid']], ['r2', [2, 'mid']], ['d', [3, 'mid']]]);
const at = (t, creeps, heroes) => [{ k: 'pos', t, u: creeps }, { k: 'hs', t, h: heroes }];
const columns = ['t', 'pid', 'team', 'lane', 'x', 'y', 'hp', 'mhp', 'own_f', 'en_f', 'tw_own', 'tw_en', 'ec500', 'ac500', 'ne_pid', 'ne_d', 'na_pid', 'na_d',
    'en900', 'al900', 'c_dmg_out', 'c_dmg_in', 'c_dmg_creep', 'c_dmg_tower', 'c_lh', 'c_dn', 'c_gold', 'c_xp', 'c_deaths'];
const row = (r, pid, t) => {
    const h = r.heroRows.find(x => x[0] === t && x[1] === pid);
    return h && Object.fromEntries(columns.map((c, i) => [c, h[i]]));
};

test('past the own front is positive towards the enemy base, and the hero sits in the lane of its nearest own front', () => {
    const d = (x, y) => Math.hypot(x - BASE[2].x, y - BASE[2].y);
    const lines = at(1, [['r', 0, 0], ['d', 3000, 3000]], [hero(0, 500, 500), hero(1, -500, -500)]);
    const r = buildSec(lines, creepOf, 2);
    assert.strictEqual(row(r, 0, 1).own_f, Math.round(d(0, 0) - d(500, 500)));
    assert.ok(row(r, 0, 1).own_f > 0);
    assert.ok(row(r, 1, 1).own_f < 0);
    assert.strictEqual(row(r, 0, 1).lane, 'mid');
});

test('the clash point exists only when the two fronts are within 1000', () => {
    const near = buildSec(at(1, [['r', 0, 0], ['d', 1000, 0]], []), creepOf, 1).laneRows;
    const far = buildSec(at(1, [['r', 0, 0], ['d', 1001, 0]], []), creepOf, 1).laneRows;
    assert.deepStrictEqual(near.filter(r => r[0] === 1).map(r => [r[7], r[8]]), [[500, 0], [500, 0]]);
    assert.deepStrictEqual(far.filter(r => r[0] === 1).map(r => [r[7], r[8]]), [[null, null], [null, null]]);
});

test('running totals: an event is counted from the second it falls in, gold bar sales, deaths from the dead second on', () => {
    const lines = [
        ...at(1, [], [hero(0, 0, 0), hero(5, 100, 0)]), ...at(2, [], [hero(0, 0, 0), hero(5, 100, 0)]),
        { k: 'hs', t: 2.4, h: [[0, 0, 0, 0, 600, 300, 300, 1, 0, 0, 1, 1, 0, 0, 0]] },
        ...at(3, [], [hero(5, 100, 0)]), ...at(4, [], [hero(0, 0, 0, [1, 1], 2), hero(5, 100, 0)]),
        { k: 'hit', t: 1.5, ak: 'hero', at: 2, ap: 0, tk: 'hero', tt: 3, tp: 5, dmg: 100 },
        { k: 'hit', t: 2.0, ak: 'lane', at: 3, tk: 'hero', tt: 2, tp: 0, dmg: 30 },
        { k: 'gold', t: 2.5, pid: 0, v: 200, r: 0 }, { k: 'gold', t: 2.5, pid: 0, v: 50, r: 6 },
    ];
    const r = buildSec(lines, creepOf, 4);
    assert.strictEqual(row(r, 0, 1).c_dmg_out, 0);
    assert.strictEqual(row(r, 0, 2).c_dmg_out, 100);
    assert.strictEqual(row(r, 5, 2).c_dmg_in, 100);
    assert.strictEqual(row(r, 0, 2).c_dmg_creep, 30);
    assert.strictEqual(row(r, 0, 2).c_gold, 0);
    assert.strictEqual(row(r, 0, 4).c_gold, 200);
    assert.strictEqual(row(r, 0, 3), undefined);
    assert.strictEqual(row(r, 0, 4).c_deaths, 1);
    assert.strictEqual(row(r, 0, 4).c_lh, 2);
});

test('the nearest enemy hero must be visible to the hero\'s team; the 900 counts do not need sight', () => {
    const lines = at(1, [], [hero(0, 0, 0), hero(5, 300, 0, [0, 0]), hero(6, 800, 0, [1, 1]), hero(1, 400, 0)]);
    const x = row(buildSec(lines, creepOf, 1), 0, 1);
    assert.strictEqual(x.ne_pid, 6);
    assert.strictEqual(x.ne_d, 800);
    assert.strictEqual(x.en900, 2);
    assert.strictEqual(x.na_pid, 1);
    assert.strictEqual(x.al900, 1);
});

test('tower deaths remove the tower from the nearest-tower distances', () => {
    const { TOWERS } = require('../lane_front');
    const t = TOWERS[3].find(k => k.i === 3); // dire mid tier 1
    const lines = [...at(1, [], [hero(0, t.x, t.y)]), ...at(3, [], [hero(0, t.x, t.y)]), { k: 'tower', t: 2.2, team: 3, name: 'npc_dota_badguys_tower1_mid' }];
    const r = buildSec(lines, creepOf, 3);
    assert.strictEqual(row(r, 0, 1).tw_en, 0);
    assert.ok(row(r, 0, 3).tw_en > 0);
    assert.strictEqual(r.towerRows.length, 1);
    assert.strictEqual(r.towerRows[0][3], t.x);
});

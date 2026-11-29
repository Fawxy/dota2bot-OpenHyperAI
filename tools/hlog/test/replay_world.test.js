'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { DatabaseSync } = require('node:sqlite');
const proxy = require('../damage_proxy');
const { loadGame, worldAt, BASE } = require('../replay_world');

// A made-up hero: no primary-attribute bonus (universal at 0 attributes would still add), so the numbers below are the stats given.
proxy.HEROES.testhero = {
    prim: 'DOTA_ATTRIBUTE_STRENGTH', str: 20, sg: 0, agi: 0, ag: 0, int: 0, ig: 0, dmin: 50, dmax: 70, bat: 2, bas: 100, range: 150, ms: 300, armor: 5,
    abilities: [
        { name: 'big', cls: 'counted', ult: 0, max: 4, dmg: [200, 200, 200, 200], dot: 0, type: 2, cd: [10, 10, 10, 10], mana: [100, 100, 100, 100] },
        { name: 'small', cls: 'counted', ult: 0, max: 4, dmg: [40, 40, 40, 40], dot: 0, type: 1, cd: [3, 3, 3, 3], mana: [50, 50, 50, 50] },
    ],
};
const tgt = { hero: 'testhero', lvl: 1 };
const att = (o = {}) => ({ hero: 'testhero', lvl: 1, mana: 1000, casts: [], now: 100, ...o });

test('armour: 5 armour lets 1 - 0.3 / 1.3 of a physical hit through, -5 lets 1 + 0.3 / 1.3', () => {
    assert.ok(Math.abs(proxy.physMult(5) - (1 - 0.3 / 1.3)) < 1e-9);
    assert.ok(Math.abs(proxy.physMult(-5) - (1 + 0.3 / 1.3)) < 1e-9);
});

test('attacks over the window: mean hit (60 + 20 strength) x attacks a second (100 / (100 x 2)) x armour', () => {
    const e = proxy.estimate(att(), tgt, 3, true);
    assert.ok(Math.abs(e.attacks - 80 * 0.5 * 3 * proxy.physMult(5)) < 1e-9);
    assert.strictEqual(e.spells, 0);
});

test('spells, when counted: off cooldown and affordable only, the bigger one paid for first', () => {
    proxy.setSpellClasses(['counted']);
    try {
        const magic = 0.75 * 200, phys = 40 * proxy.physMult(5);
        assert.ok(Math.abs(proxy.estimate(att({ lvl: 3 }), tgt, 3, true).spells - (magic + phys)) < 1e-9);
        // 120 mana pays the 100-mana spell and then cannot pay the 50: the cheaper hit is the one given up
        assert.ok(Math.abs(proxy.estimate(att({ lvl: 3, mana: 120 }), tgt, 3, true).spells - magic) < 1e-9);
        // `big` cast 4 s ago has 6 s of its 10 left; `small` cast 4 s ago is back (3 s)
        const cast = [[96, 'big', 1], [96, 'small', 1]];
        assert.ok(Math.abs(proxy.estimate(att({ lvl: 3, casts: cast }), tgt, 3, true).spells - phys) < 1e-9);
    } finally {
        proxy.setSpellClasses([]);
    }
});

function store() {
    const db = new DatabaseSync(':memory:');
    db.exec(`CREATE TABLE rp_hero (game_id, pid, hero, team, lane, pos, swap);
        CREATE TABLE ev_bot (game_id, pid, hero, team, pos);
        CREATE TABLE hero_pos (game_id, t, pid, x, y, hp, maxhp, mana, maxmana, lvl, yaw, alive, v2, v3, act);
        CREATE TABLE hero_cast (game_id, t, pid, inf, lvl, tn, tp);
        CREATE TABLE rp_unit (game_id, uid, kind, team, lane);
        CREATE TABLE unit_pos (game_id, uid, t, x, y, hp);`);
    return db;
}

test('a team\'s front in a lane is its creep nearest the enemy base; neutrals and base creeps are not one', () => {
    const db = store();
    const u = db.prepare('INSERT INTO rp_unit VALUES (1, ?, ?, ?, ?)'), p = db.prepare('INSERT INTO unit_pos VALUES (1, ?, 5, ?, ?, 100)');
    for (const [uid, kind, team, lane, x, y] of [
        ['a', 'lane', 2, 'mid', -1500, -1500], ['b', 'lane', 2, 'mid', -200, -300], ['c', 'lane', 2, 'base', 5000, 5000],
        ['d', 'neutral', 2, null, 6000, 6000], ['e', 'lane', 3, 'mid', 1200, 1300], ['f', 'lane', 3, 'mid', 300, 200],
    ]) { u.run(uid, kind, team, lane); p.run(uid, x, y); }
    const G = loadGame(db, 1, 10);
    const f = G.front[5];
    assert.deepStrictEqual([f[2].mid[0], f[2].mid[1]], [-200, -300]);
    assert.deepStrictEqual([f[3].mid[0], f[3].mid[1]], [300, 200]);
    assert.strictEqual(f[2].top, undefined);
    assert.ok(Math.abs(f[2].mid[2] - Math.hypot(-200 - BASE[2].x, -300 - BASE[2].y)) < 1e-9);
});

test('the world: a hero the team still sees is `he`, one it saw and lost is `hu` with the seconds since and where, one it never saw is `hn`, a dead one is none', () => {
    const db = store();
    for (const [pid, hero, team] of [[0, 'testhero', 2], [5, 'testhero', 3], [6, 'testhero', 3], [7, 'testhero', 3], [8, 'testhero', 3]]) db.prepare('INSERT INTO rp_hero VALUES (1, ?, ?, ?, NULL, 1, 0)').run(pid, hero, team);
    const row = db.prepare('INSERT INTO hero_pos VALUES (1, ?, ?, ?, ?, 500, 600, 300, 300, 5, 0, 1, ?, ?, 0)');
    for (let k = 40; k <= 60; k++) row.run(k / 5, 0, -3000, -3000, 1, 0);
    for (let k = 40; k <= 60; k++) row.run(k / 5, 5, 100 * (k / 5), 0, k <= 50 ? 1 : 0, 1); // seen by Radiant until 10 s, at x = 100 t
    for (let k = 40; k <= 60; k++) row.run(k / 5, 6, 5000, 5000, 0, 1); // never seen by Radiant
    for (let k = 40; k <= 42; k++) row.run(k / 5, 7, 4000, 4000, 1, 1); // dead after 8.4 s: no rows
    const G = loadGame(db, 1, 20);
    assert.strictEqual(worldAt(G, 0, 9.5).he.map(h => h.pid).join(), '5');
    const w = worldAt(G, 0, 12);
    assert.strictEqual(w.he.length, 0);
    assert.deepStrictEqual(w.hu.map(h => [h.pid, h.tss, Math.round(h.x)]), [[5, 2, 1000]]);
    assert.deepStrictEqual(w.hn, [6]);
});

test('Danger.At on a replay-shaped world: the reacher\'s damage is its share of HP, a never-sighted hero is `nos`, an enemy tower over the place is `dtw`, a hero out of sight is `away`', () => {
    const { replay } = require('../cut');
    const world = {
        t: 300, team: 2, pid: 0, ours: {},
        bot: { x: 0, y: 0, hp: 500, mhp: 600, range: 150, hull: 24, speed: 300, esc: 0, prs: 0, arm: 800 },
        ce: [], ca: [], ha: [],
        he: [{ pid: 5, x: 300, y: 0, hp: 600, range: 150, hull: 24, speed: 300, atk: 0, eng: 0, e3: 150, e6: 300, ill: 0 }],
        hu: [{ pid: 6, x: 4000, y: 0, tss: 8, sp: 300 }], hn: [9],
        towers: [{ team: 3, i: 3, x: 600, y: 0, range: 700, hull: 144, tgt: '-' }],
        place: { x: 0, y: 0 }, secs: 4,
    };
    const p = replay('danger_at', world).parts;
    assert.strictEqual(p.dn, 1);
    assert.ok(Math.abs(p.dbu - 0.3) < 1e-9);
    assert.strictEqual(p.nos, 1);
    assert.strictEqual(p.dtw, 1);
    assert.deepStrictEqual(p.away.map(a => [a.pid, a.tss, Math.round(a.dist)]), [[6, 8, 4000]]);
    const far = replay('danger_at', { ...world, towers: [{ ...world.towers[0], x: 5000 }] }).parts;
    assert.strictEqual(far.dtw, 0);
});

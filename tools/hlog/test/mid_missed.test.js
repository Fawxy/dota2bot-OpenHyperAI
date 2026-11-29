'use strict';
// @mid_missed on a hand-made pro game: one enemy lane creep per link and cause the rows give to a creep the mid did not last-hit. The creeps die at different
// times so that each one's window of hero_pos rows is its own; the mid stands where the case needs it.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-mm-'));
const at = (t0, t1) => { const out = []; for (let i = Math.round(t0 * 5); i <= Math.round(t1 * 5); i++) out.push(Number((i / 5).toFixed(1))); return out; };

// A is pid 0 (sven, melee, base range 150, team 2) and B pid 5 (zuus, team 3); the creeps are team 3's, in the mid lane, at (100, 0).
// a mid's window: x, yaw, and the swing (act 1503 from `sw0`, released at `lat` from then on), per creep.
const CASES = [
    { uid: '1.0', td: 100, by: ['hero', 0], x: 0, yaw: 0 },
    { uid: '2.0', td: 130, by: ['tower', null], x: 0, yaw: 0, sw: [129.6, 129.8, 129.8] },
    { uid: '3.0', td: 160, by: ['deny', 5], x: 0, yaw: 0 },
    { uid: '4.0', td: 190, by: ['creep', null], x: 0, yaw: 180, sw: [188.8, 189, 189], other: 189 },
    { uid: '5.0', td: 220, by: ['tower', null], x: -900, yaw: 0 },
    { uid: '6.0', td: 250, by: ['tower', null], x: -3000, yaw: 0 },
    { uid: '7.0', td: 280, by: ['creep', null], x: -6500, y: -6000, yaw: 0 },
    { uid: '8.0', td: 310, by: ['creep', null], x: 0, yaw: 0, dead: true },
    { uid: '9.0', td: 340, by: ['hero', 3], x: 0, yaw: 0 },
];

function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_1.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 ? 'sven' : pid === 5 ? 'zuus' : 'tiny', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_1', players });
    const db = store.db;
    db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    for (const p of players) hero.run(g, p.pid, p.hero, p.team, 'mid', p.pid === 0 || p.pid === 5 ? 2 : 1);
    const unit = db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, lane, type, t0, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', 3, 'npc_dota_creep_badguys_melee', 'mid', 'melee', 1, ?, 100, 0, 550, 'death', ?, ?, ?)`);
    const hp5 = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, yaw, act, lat, alive) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?)');
    const rs = db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp) VALUES (?, ?, 0, 2, ?, ?, ?, 500, 500)');
    for (const c of CASES) {
        unit.run(g, c.uid, c.td, c.by[0], c.by[1], c.by[0] === 'hero' && c.by[1] === 0 ? 2 : c.by[0] === 'hero' ? 2 : c.by[0] === 'deny' ? 3 : 2);
        for (const t of at(c.td - 2.6, c.td + 0.3)) {
            const [s0, s1, lat] = c.sw || [];
            const swinging = c.sw && t >= s0 && t <= s1 + 0.2;
            hp5.run(g, t, c.x, c.y || 0, c.yaw, swinging ? 1503 : 1500, c.sw && t >= s1 ? lat : null, c.dead ? 0 : 1);
        }
        rs.run(g, Math.floor(c.td - 0.5), c.x === -3000 ? 'top' : 'mid', c.x, c.y || 0);
    }
    // case 4's swing is at another creep: the mid's hit on it, a creep of another kind, lands at the release
    db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tn, dmg, inf) VALUES (?, 189.1, 'hero', 2, 0, 'lane', 3, 'npc_dota_creep_badguys_ranged', 50, '')`).run(g);
    return store;
}

test('link and cause per creep: a swing facing it, no swing in reach (idle or busy on another creep), out of reach near or away (base, a lane), dead', () => {
    const rows = build().query(read('mid_missed_rows.sql'), { game: null, arm: null, pid: null, chance: null, reach: null, clean: null, lh: 0, like: null });
    assert.deepStrictEqual(rows.map(r => [r.uid, r.who, r.link, r.cause, r.detail]), [
        ['2.0', 'tower', 'success', 'tower', 'rel'],
        ['3.0', 'deny', 'take', 'idle', null],
        ['4.0', 'creep', 'take', 'busy', 'enemy_creep'],
        ['5.0', 'tower', 'position', 'near', null],
        ['6.0', 'tower', 'position', 'away', 'top'],
        ['7.0', 'creep', 'position', 'away', 'base'],
        ['8.0', 'creep', 'position', 'dead', null],
        ['9.0', 'ally_hero', 'take', 'idle', null],
    ]);
    // released at 129.8 for a creep dying at 130; the mid's median release-to-hit flight in the game is the 0.1 s of its one hit (case 4)
    assert.strictEqual(rows[0].late_s, -0.1);
});

test('the summary counts the mid\'s own last hit in the creeps and not among the misses', () => {
    const cells = Object.fromEntries(build().query(read('mid_missed.sql'), { game: null, arm: null, pid: null, chance: null, reach: null, clean: null, like: null })
        .filter(r => r.arm === 'pro').map(r => [r.cell, r.value]));
    assert.deepStrictEqual([cells.creeps_per_game, cells.lh_per_game, cells.success_per_game, cells.take_per_game, cells.position_per_game, cells.position_dead_per_game], [9, 1, 1, 3, 4, 1]);
});

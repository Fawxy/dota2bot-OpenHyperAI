'use strict';
// @side_missed_rows on a hand-made pro game: the core is Radiant's pos 1 (pid 0, bot lane, the safe lane), its lane partner pid 1 (pos 5, bot), another ally pid 2 (pos 4, top).
// Pins the two rules the query adds to @mid_missed: who splits ally_hero by the core's lane partner, and the XP count (allies alive within 1500 of the creep's death spot).
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-sm-'));

// uid, td, killer, then where the core, the partner and the other ally stand (x; y 0) at the death, the creep dying at the origin
const CASES = [
    { uid: '1.0', td: 100, by: ['hero', 1], at: [100, 1400, 1400] },
    { uid: '2.0', td: 130, by: ['hero', 2], at: [100, 1600, 1400] },
    { uid: '3.0', td: 160, by: ['hero', 0], at: [1499, 3000, 3000] },
    { uid: '4.0', td: 190, by: ['tower', null], at: [1501, 1400, 1400], dead: [1] },
];

function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_1.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 ? 'sven' : 'tiny', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_1', players });
    const db = store.db;
    db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    for (const p of players) {
        const lane = p.pid === 0 || p.pid === 1 ? 'bot' : p.pid === 2 ? 'top' : 'mid';
        hero.run(g, p.pid, p.hero, p.team, lane, p.pid === 0 ? 1 : p.pid === 1 ? 5 : p.pid === 2 ? 4 : p.pid + 10);
    }
    const unit = db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, lane, type, t0, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', 3, 'npc_dota_creep_badguys_melee', 'bot', 'melee', 1, ?, 0, 0, 550, 'death', ?, ?, 2)`);
    const pos = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, yaw, act, lat, alive) VALUES (?, ?, ?, ?, 0, 0, 1500, NULL, ?)');
    for (const c of CASES) {
        unit.run(g, c.uid, c.td, c.by[0], c.by[1]);
        c.at.forEach((x, pid) => { for (const t of [c.td - 0.2, c.td]) pos.run(g, t, pid, x, (c.dead || []).includes(pid) ? 0 : 1); });
    }
    return store;
}

test('who: a kill by the core\'s lane partner is ally_lane, by another ally ally_other', () => {
    const rows = build().query(read('side_missed_rows.sql'), { game: null, arm: null, pid: null, chance: null, reach: null, lh: 1, like: null, ctype: null });
    assert.deepStrictEqual(rows.map(r => [r.uid, r.who, r.pos, r.lane]), [
        ['1.0', 'ally_lane', 1, 'bot'], ['2.0', 'ally_other', 1, 'bot'], ['3.0', 'lh', 1, 'bot'], ['4.0', 'tower', 1, 'bot'],
    ]);
});

test('XP share: allies alive within 1500 of the death spot, the partner told apart; a dead ally and a hero 1501 away do not count', () => {
    const rows = build().query(read('side_missed_rows.sql'), { game: null, arm: null, pid: null, chance: null, reach: null, lh: 1, like: null, ctype: null });
    assert.deepStrictEqual(rows.map(r => [r.uid, r.xs, r.xn, r.xp]), [
        ['1.0', 1, 2, 1],
        ['2.0', 1, 1, 0],
        ['3.0', 1, 0, 0],
        ['4.0', 0, 1, 0],
    ]);
});

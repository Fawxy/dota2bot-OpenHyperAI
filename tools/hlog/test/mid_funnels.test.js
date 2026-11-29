'use strict';
// @mid_creeps and @mid_harass on a hand-made pro game: which seconds are clean, which creep deaths are opportunities, the outcome and the
// landed / cancelled split follow the definitions in the query headers.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-mf-'));

// A is pid 0 (sven, melee, team 2), B is pid 5 (zuus, ranged, team 3); the other eight stand at (9000, 9000) unless a second says so.
function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_1.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 ? 'sven' : pid === 5 ? 'zuus' : 'tiny', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_1', players });
    store.db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = store.db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    for (const p of players) hero.run(g, p.pid, p.hero, p.team, 'mid', p.pid === 0 || p.pid === 5 ? 2 : 1);
    const rs = store.db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, x, y, hp, mhp, ec500) VALUES (?, ?, ?, ?, ?, ?, 500, 500, 1)');
    const second = (t, a, b, extra = {}) => {
        rs.run(g, t, 0, 2, a[0], a[1]);
        if (b) rs.run(g, t, 5, 3, b[0], b[1]);
        for (const p of players) if (p.pid !== 0 && p.pid !== 5) rs.run(g, t, p.pid, p.team, ...(extra[p.pid] || [9000, 9000]));
    };
    second(10, [0, 0], [1000, 0]);
    second(11, [0, 0], [1000, 0], { 1: [500, 0] });
    second(12, [0, 0], [2000, 0]);
    second(13, [0, 0], null);
    second(14, [0, 0], [500, 0]);
    second(15, [0, 0], [400, 0]);
    second(16, [0, 0], [400, 0]);
    second(17, [0, 0], [400, 0]);
    second(18, [0, 0], [900, 0], { 6: [2800, 0] });
    second(600, [0, 0], [1000, 0]);
    const unit = store.db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', ?, ?, ?, ?, 0, 550, 'death', ?, ?, ?)`);
    const melee = t => (t === 2 ? 'npc_dota_creep_goodguys_melee' : 'npc_dota_creep_badguys_melee');
    let n = 0;
    const die = (team, t, x, by, pid) => unit.run(g, `${++n}.0`, team, melee(team), t, x, by, pid, by === 'creep' ? 3 : pid === 5 ? 3 : 2);
    die(3, 10.5, 300, 'hero', 0);
    die(3, 10.8, 900, 'hero', 0);
    die(2, 10.9, 800, 'deny', 0);
    die(3, 11.5, 300, 'hero', 0);
    die(3, 12.5, 300, 'hero', 0);
    die(3, 13.5, 300, 'hero', 0);
    die(3, 14.2, 100, 'creep', null);
    die(3, 14.6, 100, 'hero', 0);
    die(3, 14.7, 100, 'hero', 0);
    die(3, 18.5, 200, 'hero', 0);
    die(3, 600.5, 300, 'hero', 0);
    store.db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tn, dmg, inf) VALUES (?, ?, 'hero', 2, 0, 'lane', 3, ?, 50, '')`).run(g, 10.5, melee(3));
    const withInf = store.db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tn, dmg, inf) VALUES (?, ?, 'hero', 2, 0, 'lane', 3, ?, 50, ?)`);
    withInf.run(g, 14.6, melee(3), 'sven_storm_hammer');
    withInf.run(g, 14.7, melee(3), 'sven_great_cleave');
    store.db.prepare('INSERT INTO hero_cast (game_id, t, pid, inf) VALUES (?, ?, 0, ?)').run(g, 12.9, 'sven_storm_hammer');
    const vis = store.db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, v2, v3, act) VALUES (?, ?, 0, 0, 0, 1, ?, 0)');
    for (const [t, v] of [[14, 1], [15, 1], [16, 0], [17, 1]]) vis.run(g, t, v);
    const order = store.db.prepare('INSERT INTO hero_order (game_id, t, pid, type, tp) VALUES (?, ?, 5, ?, ?)');
    order.run(g, 14.1, 4, 0);
    order.run(g, 15.1, 4, 0);
    order.run(g, 15.3, 1, null);
    const hit = store.db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tp, dmg, inf) VALUES (?, ?, 'hero', 3, 5, 'hero', 2, 0, 60, '')`);
    hit.run(g, 14.5);
    hit.run(g, 15.8);
    return store;
}

test('creep funnel: only clean seconds count, a death by a hero, a deny and a creep are classified, a far death is a count', () => {
    const rows = build().query(read('mid_creeps_rows.sql'));
    assert.deepStrictEqual(rows.map(r => [r.pid, r.td, r.outcome, r.way ?? null]), [
        [0, 10.5, 'lh', 'attack'],
        [5, 10.9, 'denied', null],
        [0, 14.2, 'creep_or_tower', null],
        [0, 14.6, 'lh', 'spell'],
        [0, 14.7, 'lh', 'modifier'],
    ]);
});

test('creep funnel summary: the far death and nothing else is further', () => {
    const cells = Object.fromEntries(build().query(read('mid_creeps.sql')).map(r => [r.cell, r.value]));
    assert.strictEqual(cells.opps, 5);
    assert.strictEqual(cells.further, 1);
    assert.strictEqual(cells['share_lh all'], 0.6);
    assert.strictEqual(cells.spell_lh_per_game, 1);
    assert.strictEqual(cells.modifier_lh_per_game, 1);
});

test('harass funnel: a hit after a move order is cancelled, one before it landed, out of sight is no opportunity', () => {
    const rows = build().query(read('mid_harass_rows.sql'));
    assert.deepStrictEqual(rows.map(r => [r.pid, r.t, r.taken, r.ord_outcome, r.hit]), [
        [5, 14, 1, 'landed', 1],
        [5, 15, 1, 'cancelled', 1],
        [5, 17, 0, null, 0],
    ]);
});

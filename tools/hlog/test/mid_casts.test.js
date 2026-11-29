'use strict';
// @mid_casts on a hand-made pro game: the class rules, the hit window ending at the next cast of the same ability, a kill credited to the other mid, a deny that is
// no last hit, the setup count taking the cast's own kills out, and only clean seconds holding casts.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-mc-'));

// A is pid 0 (sven, team 2), B is pid 5 (zuus, team 3); seconds 9..23 are clean, second 30 has A alone.
function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_2.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 ? 'sven' : pid === 5 ? 'zuus' : 'tiny', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_2', players });
    store.db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = store.db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    for (const p of players) hero.run(g, p.pid, p.hero, p.team, 'mid', p.pid === 0 || p.pid === 5 ? 2 : 1);
    const rs = store.db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, x, y, hp, mhp, ec500, c_lh, c_dn, c_gold, c_dmg_in) VALUES (?, ?, ?, ?, ?, ?, 500, 500, 1, ?, ?, ?, 0)');
    // A's counters: a last hit at 10.62 (cast 1's), one at 16.5, a deny at 19.05
    const lh = t => (t >= 17 ? 2 : t >= 11 ? 1 : 0);
    for (let t = 9; t <= 23; t++) {
        rs.run(g, t, 0, 2, 0, 0, lh(t), t >= 20 ? 1 : 0, 40 * lh(t));
        rs.run(g, t, 5, 3, 1000, 0, 0, 0, 0);
        for (const p of players) if (p.pid !== 0 && p.pid !== 5) rs.run(g, t, p.pid, p.team, 9000, 9000, 0, 0, 0);
    }
    rs.run(g, 30, 0, 2, 0, 0, 2, 1, 80);
    const unit = store.db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', ?, ?, ?, 300, 0, 550, 'death', ?, ?, ?)`);
    const melee = team => (team === 2 ? 'npc_dota_creep_goodguys_melee' : 'npc_dota_creep_badguys_melee');
    unit.run(g, 'u1', 3, melee(3), 10.62, 'hero', 0, 2); // killed by A during cast 1
    unit.run(g, 'u2', 2, melee(2), 19.05, 'deny', 0, 2); // A's own creep denied during cast 4
    unit.run(g, 'u3', 3, melee(3), 20.1, 'hero', 5, 3); // killed by B during cast 5
    store.db.prepare('INSERT INTO unit_pos (game_id, uid, t, x, y, hp) VALUES (?, ?, ?, 300, 0, 200)').run(g, 'u1', 9);
    const cast = store.db.prepare('INSERT INTO hero_cast (game_id, t, pid, inf) VALUES (?, ?, 0, ?)');
    const hit = store.db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tp, tn, dmg, inf) VALUES (?, ?, 'hero', 2, 0, ?, ?, ?, ?, ?, ?)`);
    // an earlier cast outside any clean second: it makes the mid know lina_light_strike_array at level 2 (110 mana), and a level-1 cast of it before that is outgrown
    store.db.prepare('INSERT INTO hero_cast (game_id, t, pid, inf, lvl) VALUES (?, ?, 0, ?, ?)').run(g, 3, 'lina_light_strike_array', 1);
    store.db.prepare('INSERT INTO hero_cast (game_id, t, pid, inf, lvl) VALUES (?, ?, 0, ?, ?)').run(g, 5, 'lina_light_strike_array', 2);
    cast.run(g, 10.5, 'x');
    hit.run(g, 10.6, 'lane', 3, null, melee(3), 50, 'x');
    hit.run(g, 10.7, 'hero', 3, 5, 'npc_dota_hero_zuus', 80, 'x');
    cast.run(g, 12, 'y');
    hit.run(g, 12.1, 'lane', 3, null, melee(3), 50, 'y');
    cast.run(g, 13, 'y');
    hit.run(g, 13.1, 'hero', 3, 5, 'npc_dota_hero_zuus', 60, 'y');
    cast.run(g, 15, 'z');
    cast.run(g, 19, 'w');
    hit.run(g, 19.04, 'lane', 2, null, melee(2), 50, 'w');
    cast.run(g, 20, 'v');
    hit.run(g, 20.1, 'lane', 3, null, melee(3), 50, 'v');
    cast.run(g, 30.5, 'q');
    const pos = store.db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, mana, maxmana, lvl) VALUES (?, ?, 0, 0, 0, ?, 300, 2)');
    pos.run(g, 9, 300);
    pos.run(g, 10.4, 300);
    pos.run(g, 10.9, 240);
    return store;
}

test('cast funnel: class, creeps killed and denied, and the hit window ends at the next cast of the same ability', () => {
    const rows = build().query(read('mid_casts_rows.sql'));
    assert.deepStrictEqual(rows.map(r => [r.inf, r.class, r.kills, r.denies, r.cr_hits, r.hero_hits, r.hero_dmg]), [
        ['x', 'lh+hero', 1, 0, 1, 1, 80],
        ['y', 'creeps', 0, 0, 1, 0, 0],
        ['y', 'hero', 0, 0, 0, 1, 60],
        ['z', 'none', 0, 0, 0, 0, 0],
        ['w', 'none', 0, 1, 0, 0, 0],
        ['v', 'creeps', 0, 0, 1, 0, 0],
    ]);
});

test('cast funnel: followed leaves out the cast\'s own kill, the state and the price read at the right rows', () => {
    const rows = build().query(read('mid_casts_rows.sql'));
    const x = rows.find(r => r.inf === 'x');
    assert.deepStrictEqual([x.followed, x.mana_spent, x.gold3, x.mana, x.lvl, x.half], [0, 60, 40, 1, 2, 1]);
    const z = rows.find(r => r.inf === 'z');
    assert.deepStrictEqual([z.followed, z.expected, z.excess], [1, 0.6, 0.4]);
});

test('cast funnel summary: class shares and last hits per cast', () => {
    const cells = Object.fromEntries(build().query(read('mid_casts.sql')).map(r => [`${r.arm} ${r.cell}`, r.value]));
    assert.strictEqual(cells['pro share_none'], 0.3333);
    assert.strictEqual(cells['pro share_creeps'], 0.3333);
    assert.strictEqual(cells['pro lh_per_cast all'], 0.1667);
    assert.strictEqual(cells['pro top_none_1 w'], 0.5);
});

test('mana reserve: mana after the cast over the costliest other ability already cast, at the level of its latest cast', () => {
    const rows = build().query(read('mid_casts_rows.sql'));
    const x = rows.find(r => r.inf === 'x');
    assert.deepStrictEqual([x.mana_after, x.mana_after_share, x.res_cost, x.reserve_k], [240, 0.8, 110, 2.18]);
    assert.strictEqual(rows.find(r => r.inf === 'y').res_cost, 110);
});

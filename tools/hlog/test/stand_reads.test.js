'use strict';
// @stand_walk, @stand_class and @stand_rhythm (and their rows) on a hand-made pro game. Pid 0 is Radiant's pos 1 (sven, melee, base range 150, so a creep is in reach within 248) in the bot lane;
// pid 5 (sven) and pid 6 (sniper, range 550: reaches 648) are Dire's. The creeps are Dire's bot-lane creeps at the origin (F at Radiant's tier-1 bot tower), each dying in a window of its own where pid 0 stands as the case needs:
//   A td 100, killed by pid 0's attack: 600 away to second 97, walks in at 300 a second, on it from 99; then stays near a live creep G (never killed) at (400, 300) and walks away from it
//   B td 115, denied by Dire: 800 away.   C td 125, ranged, killed by Radiant's tower: 248 away, at the edge of reach.   D td 135, killed by pid 0's spell: 100 away.
//   E td 145, tower: 1600 away (not near).   F td 155 at the own tier-1 tower, killed by pid 0's attack, 100 away.   Pid 0 dies at 158 and has no row until 175 (c_deaths 1).
// Enemies: pid 6 at 1200 from the origin to 98.5 and at 500 to 99.5; pid 5 at 200 from 97.9 to 99.5.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-stand-'));
const FAR = [9000, 9000];
const CREEPS = [
    { uid: 'A', td: 100, by: ['hero', 0, 2], type: 'melee', hit: '' },
    { uid: 'B', td: 115, by: ['deny', 5, 3], type: 'melee' },
    { uid: 'C', td: 125, by: ['tower', null, 2], type: 'ranged' },
    { uid: 'D', td: 135, by: ['hero', 0, 2], type: 'melee', hit: 'sven_storm_bolt' },
    { uid: 'E', td: 145, by: ['tower', null, 2], type: 'melee' },
    { uid: 'F', td: 155, by: ['hero', 0, 2], type: 'melee', hit: '', at: [4800, -6379] },
];
const between = (t, a, b) => t >= a - 0.1 && t <= b + 0.1;

function pos(pid, t) {
    if (pid === 0) {
        if (between(t, 94.9, 100)) return [t <= 97 ? 600 : t <= 99 ? 600 - 300 * (t - 97) : 0, 0];
        if (t > 100.1 && t <= 106) return [400 * (t - 100), 0];
        if (between(t, 109.9, 115)) return [800, 0];
        if (between(t, 119.9, 125)) return [248, 0];
        if (between(t, 129.9, 135)) return [100, 0];
        if (between(t, 139.9, 145)) return [1600, 0];
        if (between(t, 149.9, 155)) return [4900, -6379];
        return [3000, 3000];
    }
    if (pid === 6) return t < 98.5 && t > 95 ? [1200, 0] : t >= 98.5 && t <= 99.5 ? [500, 0] : FAR;
    if (pid === 5) return t >= 97.9 && t <= 99.5 ? [200, 0] : FAR;
    return FAR;
}
const alive = (pid, t) => !(pid === 0 && t > 157.5 && t < 174);

function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_7.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 || pid === 5 ? 'sven' : pid === 6 ? 'sniper' : 'tiny', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_7', players });
    const db = store.db;
    db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    for (const p of players) hero.run(g, p.pid, p.hero, p.team, p.pid === 0 ? 'bot' : p.pid === 6 ? 'bot' : 'mid', p.pid === 0 ? 1 : p.pid === 6 ? 3 : p.pid + 10);
    const unit = db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, lane, type, t0, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', 3, ?, 'bot', ?, ?, ?, ?, ?, 550, 'death', ?, ?, ?)`);
    const upos = db.prepare('INSERT INTO unit_pos (game_id, uid, t, x, y, hp) VALUES (?, ?, ?, ?, ?, 100)');
    const hit = db.prepare('INSERT INTO unit_hit (game_id, t, ak, ap, tk, tp, tt, tn, dmg, inf) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
    for (const c of CREEPS) {
        const [cx, cy] = c.at || [0, 0];
        const name = `npc_dota_creep_badguys_${c.type}`;
        unit.run(g, c.uid, name, c.type, c.td - 6, c.td, cx, cy, c.by[0], c.by[1], c.by[2]);
        for (let s = c.td - 6; s <= c.td; s++) upos.run(g, c.uid, s, cx, cy);
        if (c.hit !== undefined) hit.run(g, c.td, 'hero', 0, 'lane', null, 3, name, 40, c.hit);
    }
    db.prepare("INSERT INTO rp_unit (game_id, uid, kind, team, name, lane, type, t0, end) VALUES (?, 'G', 'lane', 3, 'npc_dota_creep_badguys_melee', 'bot', 'melee', 90, 'alive')").run(g);
    for (let s = 101; s <= 106; s++) upos.run(g, 'G', s, 400, 300);
    hit.run(g, 97.5, 'hero', 6, 'hero', 0, 2, 'npc_dota_hero_sven', 50, 'sniper_assassinate');
    hit.run(g, 98.5, 'lane', null, 'hero', 0, 2, 'npc_dota_hero_sven', 20, '');
    const hp = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, hp, maxhp, alive, v2, v3, act, lat) VALUES (?, ?, ?, ?, ?, ?, 100, 1, 1, ?, 1500, NULL)');
    const rs = db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp, tw_en, ec500, c_deaths) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 100, ?, 0, ?)');
    for (let i = 56 * 5; i <= 176 * 5; i++) {
        const t = Number((i / 5).toFixed(1));
        for (const p of players) if (alive(p.pid, t)) { const [x, y] = pos(p.pid, t); hp.run(g, t, p.pid, x, y, p.pid === 0 && t >= 140 ? 50 : 100, p.pid === 0 && t >= 100.5 && t <= 102 ? 0 : 1); }
        if (i % 5 === 0) for (const p of players) if (alive(p.pid, t)) {
            const [x, y] = pos(p.pid, t);
            rs.run(g, t, p.pid, p.team, p.pid === 0 || p.pid === 6 ? 'bot' : 'mid', x, y, p.pid === 0 && t >= 140 ? 50 : 100, p.pid === 0 && t >= 151 && t <= 155 ? 500 : 2000, p.pid === 0 && t > 157.5 ? 1 : 0);
        }
    }
    return store;
}

const store = build();
function run(file, p = {}) {
    const params = { like: null, game: null, arm: null, grp: null, pid: null, rg_max: null, from: null, until: null, by: null, ...p };
    for (;;) {
        try { return store.query(read(file), params).map(r => ({ ...r })); } catch (e) {
            const unknown = (e.message.match(/Unknown named parameter '(\w+)'/) || [])[1];
            if (!unknown || !(unknown in params)) throw e;
            delete params[unknown];
        }
    }
}
const walk = pid => run('stand_walk_rows.sql', { pid }).filter(r => r.pid === pid);

test('walk rows: gaps by seconds before the death, the credit and the killing hit, reach and who covered', () => {
    const rows = walk(0);
    assert.deepStrictEqual(rows.map(r => r.uid), ['A', 'B', 'C', 'D', 'F']);
    const [a, b, c, d, f] = rows;
    assert.deepStrictEqual([a.g5, a.g4, a.g3, a.g2, a.g1, a.g0], [352, 352, 352, 52, 0, 0]);
    assert.deepStrictEqual([a.lh, a.kill, a.reach_s, a.reach_cap, a.ec_in, a.in_tw], [1, 'attack', 1.8, 0, 1, 0]);
    assert.deepStrictEqual([a.pg2, b.pg2], [52, 552]);
    assert.strictEqual(b.g3, 552);
    assert.deepStrictEqual([b.lh, b.kill], [0, null]);
    assert.strictEqual(c.g3, 0);
    assert.deepStrictEqual([d.lh, d.kill, d.reach_s], [1, 'spell', null]);
    assert.deepStrictEqual([f.lh, f.in_tw, f.kill], [1, 1, 'attack']);
    assert.ok(a.g5 >= 0 && rows.every(r => r.d3 <= 1500));
});

test('walk cells: the last-hit rate by the gap three seconds before, and the creep class split', () => {
    const cells = run('stand_walk.sql', { arm: 'pro' }).filter(r => r.grp === 'melee' && r.cls === 'all' && r.tw === 'all');
    const get = c => cells.find(r => r.cell === c);
    assert.deepStrictEqual([get('lh_b0').n, get('lh_b0').mean], [3, 0.6667]);
    assert.deepStrictEqual([get('lh_b2').n, get('lh_b2').mean], [1, 1]);
    assert.deepStrictEqual([get('lh_b3').n, get('lh_b3').mean], [1, 0]);
    assert.strictEqual(get('lh_att').mean, 0.4);
    assert.strictEqual(get('reach_s').median, 1.8);
    const proxy = run('stand_walk.sql', { arm: 'pro' }).filter(r => r.grp === 'melee' && r.cls === 'all' && r.tw === 'all' && /^n_p/.test(r.cell)).map(r => [r.cell, r.n]);
    assert.deepStrictEqual(proxy, [['n_p0', 3], ['n_p1', 1], ['n_p3', 1]]);
    const ranged = run('stand_walk.sql', { arm: 'pro' }).filter(r => r.grp === 'melee' && r.cls === 'r' && r.tw === 'all' && r.cell === 'lh');
    assert.deepStrictEqual([ranged[0].n, ranged[0].mean], [1, 0]);
    const inside = run('stand_walk.sql', { arm: 'pro' }).filter(r => r.grp === 'melee' && r.cls === 'all' && r.tw === 'in' && r.cell === 'lh');
    assert.deepStrictEqual([inside[0].n, inside[0].mean], [1, 1]);
});

const sec = (rows, s) => rows.find(r => r.s === s);
test('class rows: reach by the walk to the creep due, exposure by who covers whom', () => {
    const rows = run('stand_class_rows.sql', { pid: 0, from: 60, until: 175 });
    assert.deepStrictEqual([96, 97, 98, 99].map(s => sec(rows, s).reach), ['w2', 'w2', 'w05', 'in_reach']);
    assert.deepStrictEqual([100, 105].map(s => sec(rows, s).reach), ['none', 'none']);
    assert.deepStrictEqual([96, 98, 99, 105].map(s => sec(rows, s).expo), ['they', 'both', 'two', 'none']);
    assert.deepStrictEqual([96, 98, 99].map(s => [sec(rows, s).e, sec(rows, s).m]), [[1, 0], [1, 1], [2, 1]]);
});

test('class rows: HP lost over the next five seconds, deaths within eight, the enemy tower', () => {
    const rows = run('stand_class_rows.sql', { pid: 0, from: 60, until: 175 });
    assert.deepStrictEqual([92, 93, 97, 98].map(s => [sec(rows, s).hl_h, sec(rows, s).hl_c]), [[0, 0], [50, 0], [50, 20], [0, 20]]);
    assert.deepStrictEqual([145, 150, 157].map(s => sec(rows, s).died), [0, 1, 1]);
    assert.strictEqual(sec(rows, 149).died, 0);
    assert.deepStrictEqual([150, 151, 155, 156].map(s => sec(rows, s).tw_in), [0, 1, 1, 0]);
    assert.strictEqual(sec(rows, 160), undefined);
});

test('class rows: unseen is the enemy team\'s visibility of the hero, from hero_pos v3 for a Radiant hero', () => {
    const rows = run('stand_class_rows.sql', { pid: 0, from: 60, until: 175 });
    assert.deepStrictEqual([99, 100, 101, 102, 103].map(s => sec(rows, s).unseen), [0, 0, 1, 1, 0]);
    const c = run('stand_class.sql', { arm: 'pro', pid: 0, from: 99, until: 102, by: 'all' }).find(r => r.grp === 'melee' && r.hpb === 'all');
    assert.deepStrictEqual([c.unseen, c.unseen_n], [0.5, 4]);
});

test('class cells: share of seconds by exposure and the hero-game count', () => {
    const cells = run('stand_class.sql', { arm: 'pro', pid: 0, from: 94, until: 100, by: 'expo' }).filter(r => r.grp === 'melee' && r.hpb === 'all');
    assert.deepStrictEqual(cells.map(r => [r.expo, r.n]), [['both', 1], ['none', 3], ['they', 2], ['two', 1]]);
    assert.ok(cells.every(r => r.hg === 1 && r.thin === 1));
    const hp = run('stand_class.sql', { arm: 'pro', pid: 0, from: 138, until: 142, by: 'all' }).filter(r => r.grp === 'melee');
    assert.deepStrictEqual(hp.map(r => [r.hpb, r.n]).sort(), [['all', 5], ['hi', 2], ['mid', 3]]);
});

test('rhythm: forward stints, the spells between them and the spot after an attack last hit', () => {
    const cells = run('stand_rhythm.sql', { arm: 'pro', pid: 0, from: 60, until: 175 }).filter(r => r.grp === 'melee');
    const get = c => cells.find(r => r.cell === c);
    assert.deepStrictEqual([get('stint_len').n, get('stint_len').q1, get('stint_len').median, get('stint_len').q3], [4, 4, 6, 6]);
    assert.deepStrictEqual([get('away_len').n, get('away_len').q1, get('away_len').median, get('away_len').q3], [3, 4, 14, 18]);
    assert.deepStrictEqual([1, 2, 3, 5].map(k => get(`after${k}`).median), [300, 500, 854.4, 1627.9]);
    assert.deepStrictEqual([1, 2, 3, 5].map(k => get(`fwd_after${k}`).mean), [1, 0, 0, 0]);
});

'use strict';
// @mid_deny_contest on a hand-made pro game: one moment (an own mid-lane creep at deny HP, the enemy mid in range) per choice label. The mid (sven, pid 0, melee, team 2) stands at the origin, its
// creep to the north (yaw 90) and the enemy mid (zuus, pid 5) to the east (yaw 0), so a swing's target is told by its facing. Cases are 100 s apart so each one's hero_pos rows are its own.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-dc-'));
const at = (t0, t1) => { const out = []; for (let i = Math.round(t0 * 5); i <= Math.round(t1 * 5); i++) out.push(Number((i / 5).toFixed(1))); return out; };

// s is the start second and the creep dies at s + dur. swings: release times and the yaw the mid holds from then on; hits: unit_hit rows (what and when); orders: hero_order rows by the mid.
const CASES = [
    { uid: 'k1.0', s: 100, orders: [[100.4, { tu: 'k1.0' }]], swings: [[101, 90]], hits: [[101.02, 'creep']], fate: ['deny', 0] },
    { uid: 'k2.0', s: 200, orders: [[199.7, { tp: 5 }]], swings: [[201, 0]], hits: [[201.02, 'hero']], fate: ['creep', null], price: true },
    { uid: 'k3.0', s: 300, orders: [[300.4, { tu: 'k3.0' }], [301.4, { tp: 5 }]], swings: [[300.6, 90], [301.6, 0]], hits: [[300.62, 'creep'], [301.62, 'hero']], fate: ['creep', null] },
    { uid: 'k4.0', s: 400, orders: [[400.4, { tp: 5 }], [401.4, { tu: 'k4.0' }]], swings: [[400.6, 0], [401.6, 90]], hits: [[400.62, 'hero'], [401.62, 'creep']], fate: ['creep', null] },
    { uid: 'k5.0', s: 500, orders: [[500.4, { tu: 'e5.0' }]], swings: [[501, 180]], hits: [[501.02, 'enemy_creep']], fate: ['tower', null], enemyLastHit: 501.5 },
    { uid: 'k6.0', s: 600 - 0.0, orders: [], swings: [], hits: [], fate: ['tower', null] },
    { uid: 'k7.0', s: 109, orders: [[109.4, { tp: 5 }], [109.7, { type: 1 }]], swings: [], hits: [], fate: ['tower', null] },
    { uid: 'k8.0', s: 120, dur: 0.3, orders: [], swings: [], hits: [], fate: ['tower', null] },
];
// a case that would start at 600 s is outside the read; move it
CASES[5].s = 550;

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
        VALUES (?, ?, 'lane', ?, ?, 'mid', 'melee', 1, ?, 0, 100, 550, 'death', ?, ?, ?)`);
    const upos = db.prepare('INSERT INTO unit_pos (game_id, uid, t, x, y, hp) VALUES (?, ?, ?, 0, 100, 200)');
    const rs = db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp, ec500, c_dmg_out, c_dmg_in, c_dmg_creep, c_lh, c_dn, c_gold, c_xp) VALUES (?, ?, ?, ?, ?, ?, ?, 500, 500, 1, ?, 0, 0, 0, 0, 0, 0)');
    const hp = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, yaw, act, lat, alive, v2, v3, mana, maxmana) VALUES (?, ?, ?, ?, ?, ?, 1500, ?, 1, 1, 1, 100, 200)');
    const hit = db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, an, tk, tt, tp, tn, dmg, inf) VALUES (?, ?, 'hero', 2, 0, 'sven', ?, ?, ?, ?, 50, '')`);
    const ord = db.prepare('INSERT INTO hero_order (game_id, t, pid, type, tp, tu, q) VALUES (?, ?, 0, ?, ?, ?, 0)');
    for (const c of CASES) {
        const td = c.s + (c.dur || 3);
        unit.run(g, c.uid, 2, 'npc_dota_creep_goodguys_melee', td, c.fate[0] === 'deny' ? 'deny' : c.fate[0], c.fate[1], 2);
        for (let t = c.s; t < td; t++) upos.run(g, c.uid, t);
        for (const t of [c.s, c.s + 5]) {
            rs.run(g, t, 0, 2, 'mid', 0, 0, c.price && t > c.s ? 100 : 0);
            rs.run(g, t, 5, 3, 'mid', 200, 0, 0);
        }
        for (const t of at(c.s - 0.4, td + 0.4)) {
            const done = c.swings.filter(([a]) => a <= t);
            const last = done[done.length - 1];
            hp.run(g, t, 0, 0, 0, last ? last[1] : 0, last ? last[0] : null);
            hp.run(g, t, 5, 200, 0, 180, null);
        }
        for (const [t, k] of c.hits) {
            if (k === 'hero') hit.run(g, t, 'hero', 3, 5, 'zuus');
            else if (k === 'creep') hit.run(g, t, 'lane', 2, null, 'npc_dota_creep_goodguys_melee');
            else hit.run(g, t, 'lane', 3, null, 'npc_dota_creep_badguys_melee');
        }
        for (const [t, o] of c.orders) ord.run(g, t, o.type || 4, o.tp ?? null, o.tu ?? null);
        if (c.enemyLastHit) {
            unit.run(g, 'e5.0', 3, 'npc_dota_creep_badguys_melee', c.enemyLastHit, 'hero', 0, 3);
        }
    }
    return store;
}

const P = { game: null, arm: null, pid: null, like: null, win: null, mindur: null, strict: null, edge: null, comp: null, esw: null };

test('each moment gets the label its swings give, and the one its orders give (a cancelled hero order, and one issued just before the start, are read as orders)', () => {
    const rows = build().query(read('mid_deny_contest_rows.sql'), P);
    assert.deepStrictEqual(rows.map(r => [r.uid, r.choice, r.choice_ord, r.cancel, r.deny_got, r.standing]), [
        ['k1.0', 'deny', 'deny', null, 1, null],
        ['k7.0', 'neither', 'punish', 'move', 0, null],
        ['k8.0', 'neither', 'neither', null, 0, null],
        ['k2.0', 'punish', 'punish', null, 0, 'hero'],
        ['k3.0', 'both_deny_first', 'both_deny_first', 'landed', 0, null],
        ['k4.0', 'both_punish_first', 'both_punish_first', 'landed', 0, null],
        ['k5.0', 'lasthit', 'lasthit', null, 0, null],
        ['k6.0', 'neither', 'neither', null, 0, null],
    ]);
});

test('win ends the read early (the second swing falls outside), mindur drops a moment too short to act in, and the price is the totals 5 s on minus those at the start', () => {
    const store = build();
    const by = p => Object.fromEntries(store.query(read('mid_deny_contest_rows.sql'), { ...P, ...p }).map(r => [r.uid, r]));
    assert.strictEqual(by({})['k3.0'].choice, 'both_deny_first');
    assert.strictEqual(by({ win: 1.2 })['k3.0'].choice, 'deny');
    assert.strictEqual(Object.keys(by({ mindur: 0.5 })).length, 7);
    assert.strictEqual(by({})['k2.0'].m5_dealt, 100);
    assert.strictEqual(by({})['k1.0'].m5_dealt, 0);
});

test('the summary counts each choice once and gives the shares of the moments', () => {
    const cells = Object.fromEntries(build().query(read('mid_deny_contest.sql'), P).filter(r => r.arm === 'pro').map(r => [r.cell, r.value]));
    assert.deepStrictEqual([cells.share_deny, cells.share_punish, cells.share_both_deny_first, cells.share_both_punish_first, cells.share_lasthit, cells.share_neither],
        [0.125, 0.125, 0.125, 0.125, 0.125, 0.375]);
    assert.strictEqual(cells.deny_got_of_try, 0.3333);
    assert.strictEqual(cells['price m5_dealt punish'], 100);
});

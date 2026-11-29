'use strict';
// @lasthit_timing on a hand-made pro game: Part A matches the mid's hits to a creep's HP trace (a hit and a tower shot on one tick, a killing hit)
// and counts them against the tower's damage; Part B reads each mid's swing start from lat and the act flag; Part C reads the reach and facing.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-lt-'));
const at = (t0, t1) => { const out = []; for (let i = Math.round(t0 * 5); i <= Math.round(t1 * 5); i++) out.push(Number((i / 5).toFixed(1))); return out; };

// A is pid 0 (sven, melee, team 2), B is pid 5 (zuus, ranged, team 3); the other eight stand far off.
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
    const rs = db.prepare('INSERT INTO rs_hero (game_id, t, pid, team, x, y, hp, mhp, ec500) VALUES (?, ?, ?, ?, ?, ?, 500, 500, 1)');
    for (const t of [12, 14, 15]) {
        rs.run(g, t, 0, 2, 0, 0);
        rs.run(g, t, 5, 3, 900, 0);
        for (const p of players) if (p.pid !== 0 && p.pid !== 5) rs.run(g, t, p.pid, p.team, 9000, 9000);
    }
    const unit = db.prepare(`INSERT INTO rp_unit (game_id, uid, kind, team, name, lane, type, t1, x1, y1, maxhp, end, by_kind, by_pid, by_team)
        VALUES (?, ?, 'lane', 3, 'npc_dota_creep_badguys_melee', 'mid', 'melee', ?, ?, 0, 550, 'death', ?, ?, ?)`);
    unit.run(g, '1.0', 12, 100, 'hero', 0, 2);
    unit.run(g, '2.0', 15, 300, 'deny', 5, 3);
    const pos = db.prepare('INSERT INTO unit_pos (game_id, uid, t, x, y, hp) VALUES (?, ?, ?, ?, 0, 1)');
    for (const [t, x] of [[9, 600], [10, 600], [11, 100], [12, 100]]) pos.run(g, '1.0', t, x);
    for (const t of [14, 15]) pos.run(g, '2.0', t, 300);
    // creep 1: 400 HP; towers hit at 9.0, 10.5 and 11.5 (the last on the tick of the mid's second hit), the mid at 10.0, 11.5 and 12.0 (the kill)
    const hp = db.prepare('INSERT INTO creep_hp (game_id, uid, t, hp) VALUES (?, ?, ?, ?)');
    for (const [t, v] of [[8, 400], [9, 320], [10, 270], [10.5, 190], [11.5, 60], [12, 0]]) hp.run(g, '1.0', t, v);
    for (const [t, v] of [[13, 100], [14.7, 60], [15, 0]]) hp.run(g, '2.0', t, v);
    const shot = db.prepare('INSERT INTO tower_shot (game_id, t, ts, tower, team, uid, dmg, d) VALUES (?, ?, ?, 3, 2, ?, 80, 500)');
    for (const t of [9, 10.5, 11.5]) shot.run(g, t, t - 0.5, '1.0');
    const hit = db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tn, dmg, inf) VALUES (?, ?, 'hero', ?, ?, 'lane', 3, 'npc_dota_creep_badguys_melee', ?, '')`);
    for (const [t, d] of [[10, 50], [11.5, 50], [12, 60]]) hit.run(g, t, 2, 0, d);
    hit.run(g, 3, 3, 5, 40);
    // heroes every 0.2 s: sven stands still and swings (act 1503) from 11.8 with a release at 12.0, and at 14.6 to 15.0 with none; zuus swings from 14.8, released at 15.0
    const hp5 = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, yaw, act, lat) VALUES (?, ?, ?, ?, 0, ?, ?, ?)');
    for (const t of at(9, 15.2)) {
        const swinging = (t >= 11.8 && t <= 12.2) || (t >= 14.6 && t <= 15);
        hp5.run(g, t, 0, 0, t === 11.8 ? 90 : 0, swinging ? 1503 : 1500, t >= 12.2 ? 12 : null);
    }
    for (const t of at(14, 15.2)) hp5.run(g, t, 5, 900, 180, t >= 14.8 ? 1503 : 1500, t >= 15.2 ? 15 : 13);
    return store;
}

test('Part A: hits matched to the creep trace, one on the tick of a tower shot, in tower-damage units', () => {
    const [r] = build().query(read('lasthit_timing_rows.sql'));
    assert.deepStrictEqual([r.outcome, r.shots, r.hits, r.lead, r.shots_before, r.hp_tw], ['lh', 3, 3, 2, 1, 2.38]);
    assert.deepStrictEqual(JSON.parse(r.hit_list), [[-2, -0.5, 4, 6.4], [-0.5, null, 2.38, 3.8], [0, null, 0.75, 1.2]]);
});

test('Part B: a swing begins at the first act sample of its run; one not released was in progress when the creep died', () => {
    const [r] = build().query(read('lasthit_timing_rows_b.sql'));
    assert.deepStrictEqual([r.outcome, r.m_sw, r.e_sw, r.m_land, r.e_land, r.lead, r.m_hp_x, r.e_hp_x], ['denied', -0.4, -0.2, 0, 1, -0.2, 2, 1.5]);
});

test('Part C: reach is counted from the last time the creep, interpolated between seconds, was outside it; facing is read at the swing start', () => {
    const [r] = build().query(read('lasthit_timing_rows_c.sql'));
    assert.deepStrictEqual([r.reach_lead, r.s0, r.face_err], [1.2, 11.8, 90]);
});

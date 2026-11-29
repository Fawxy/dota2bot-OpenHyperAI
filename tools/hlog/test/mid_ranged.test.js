'use strict';
// @mid_ranged on a hand-made pro game: one enemy ranged creep per `close` label and per look-alike of a draw (an attack order on the enemy mid with an enemy creep near the mid). Each creep gets its own 50 s of the
// game, dies at 50 * i + 20.4, so the moments it reads (T-5, T-2, the last swing moment T-0.5 for the melee mid) are whole seconds of its own.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-mr-'));
const P = { game: null, like: null, arm: null, pid: null, chance: null, clean: null, aggro: null, spell: null, still: null };

// Pid 0 is sven (melee, base range 150: in reach within 248 of a creep) in team 2, pid 5 zuus in team 3. Positions are x along the lane (y 0) at s-8..s (the creep) and at s-5, s-2 and the last swing moment (the mid),
// where s = floor(T). The mid's tier-1 tower is at (-1544, -1408), 860 of reach; the creeps stand near the lane's middle, outside it.
const CREEP = (a, b) => [a, a, a, a, b, b, b, b, b];
const CASES = [
    { name: 'already', mid: [400, 400, 400], cr: CREEP(500, 500) },
    { name: 'mid_walked', mid: [0, 0, 700], cr: CREEP(800, 800), lh: true },
    { name: 'creep_came', mid: [0, 0, 0], cr: [800, 800, 800, 800, 600, 400, 200, 100, 100] },
    { name: 'both', mid: [0, 150, 300], cr: [800, 800, 800, 800, 700, 600, 600, 500, 500] },
    { name: 'not_closed', mid: [0, 0, 0], cr: CREEP(800, 800) },
    // an attack order on the enemy mid at T-6 and a move 0.2 s later, the enemy melee creep at (100, 0) near the mid; this creep comes 300 closer in the 3 s after it
    { name: 'draw', mid: [0, 0, 0], cr: [800, 800, 800, 700, 600, 500, 500, 500, 500], helper: true, order: { dt: 6, then: { type: 1, after: 0.2 } } },
    { name: 'interrupted_swing', mid: [0, 0, 0], cr: CREEP(800, 800), helper: true, order: { dt: 6, then: { type: 1, after: 0.6 }, swing: true } },
    { name: 'attack_hold_attack', mid: [0, 0, 0], cr: CREEP(800, 800), helper: true, order: { dt: 6, then: { type: 10, after: 0.15 }, hit: 0.4 } },
    { name: 'no_creep_near', mid: [0, 0, 0], cr: CREEP(800, 800), order: { dt: 6, then: { type: 1, after: 0.2 } } },
    { name: 'order_before_window', mid: [0, 0, 0], cr: CREEP(800, 800), helper: true, order: { dt: 9, then: { type: 1, after: 0.2 } } },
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
        VALUES (?, ?, 'lane', 3, ?, 'mid', ?, 1, ?, ?, 0, 550, 'death', ?, ?, ?)`);
    const upos = db.prepare('INSERT INTO unit_pos (game_id, uid, t, x, y, hp) VALUES (?, ?, ?, ?, ?, 300)');
    const hpos = db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, yaw, act, alive) VALUES (?, ?, ?, ?, 0, 0, ?, 1)');
    const rs = db.prepare(`INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp, c_dmg_out, c_dmg_in, c_dmg_creep, c_lh, c_dn, c_deaths) VALUES (?, ?, ?, ?, 'mid', ?, 0, 500, 500, ?, ?, ?, ?, ?, ?)`);
    const order = db.prepare('INSERT INTO hero_order (game_id, t, pid, type, tp) VALUES (?, ?, 0, ?, ?)');
    CASES.forEach((c, i) => {
        const s = 50 * i + 20, td = s + 0.4;
        c.uid = `${i + 1}.0`;
        c.s = s;
        unit.run(g, c.uid, 'npc_dota_creep_badguys_ranged', 'ranged', td, c.cr[8], c.lh ? 'hero' : 'creep', c.lh ? 0 : null, c.lh ? 2 : null);
        c.cr.forEach((x, k) => upos.run(g, c.uid, s - 8 + k, x, 0));
        const midAt = { [s - 6]: c.mid[0], [s - 5]: c.mid[0], [s - 2]: c.mid[1], [s]: c.mid[2], [s + 3]: c.mid[2], [s + 10]: c.mid[2] };
        for (const [t, x] of Object.entries(midAt)) {
            const price = c.lh ? { [s - 2]: [5, 10, 2, 5, 0, 0], [s + 3]: [25, 40, 12, 5, 0, 1], [s]: [25, 40, 12, 5, 0, 1], [s + 10]: [25, 40, 12, 7, 1, 1] }[t] : null;
            rs.run(g, Number(t), 0, 2, x, ...(price || [0, 0, 0, 0, 0, 0]));
            rs.run(g, Number(t), 5, 3, 900, 0, 0, 0, t === String(s + 10) ? 2 : 1, 0, 0);
        }
        // the mid's 5 Hz samples around the last swing moment s - 0.1 (the melee mid's T - 0.5)
        hpos.run(g, s - 0.4, 0, c.mid[2], 1500);
        hpos.run(g, s - 0.2, 0, c.mid[2], 1500);
        if (c.helper) {
            unit.run(g, `h${i}.0`, 'npc_dota_creep_badguys_melee', 'melee', s + 50, 100, 'creep', null, null);
            for (let t = s - 12; t <= s; t++) upos.run(g, `h${i}.0`, t, 100, 0);
        }
        if (c.order) {
            const ot = td - c.order.dt;
            order.run(g, ot, 4, 5);
            order.run(g, ot + c.order.then.after, c.order.then.type, null);
            if (c.order.swing) for (const t of [ot + 0.2, ot + 0.4]) hpos.run(g, t, 0, 0, 1503);
            if (c.order.hit !== undefined) db.prepare(`INSERT INTO unit_hit (game_id, t, ak, at, ap, tk, tt, tp, tn, dmg, inf) VALUES (?, ?, 'hero', 2, 0, 'hero', 3, 5, 'npc_dota_hero_zuus', 50, '')`).run(g, ot + c.order.hit);
        }
    });
    // a ranged creep inside the tower's reach and a melee one outside it are no rows
    unit.run(g, '98.0', 'npc_dota_creep_badguys_ranged', 'ranged', 1500.4, -1500, 'creep', null, null);
    unit.run(g, '99.0', 'npc_dota_creep_badguys_melee', 'melee', 1600.4, 500, 'creep', null, null);
    return store;
}

const rowsOf = () => Object.fromEntries(build().query(read('mid_ranged_rows.sql'), P).map(r => [r.uid, r]));

test('close: the gap from T-5 to the last swing moment, split between the mid and the creep; a creep inside the tower reach or a melee one is no row', () => {
    const rows = rowsOf();
    assert.deepStrictEqual(Object.keys(rows).sort(), CASES.map(c => c.uid).sort());
    const got = Object.fromEntries(CASES.slice(0, 5).map(c => [c.name, [rows[c.uid].close, rows[c.uid].mid_adv, rows[c.uid].cr_adv]]));
    assert.deepStrictEqual(got, {
        already: ['already', 0, 0],
        mid_walked: ['mid_walked', 700, 0],
        creep_came: ['creep_came', 0, 700],
        both: ['both', 300, 300],
        not_closed: ['not_closed', 0, 0],
    });
    assert.strictEqual(rows['1.0'].def_5, -148);
    assert.strictEqual(rows['5.0'].def_5, 552);
    assert.strictEqual(rows['2.0'].out, 'lh');
    assert.ok(CASES.filter(c => !c.lh).every(c => rows[c.uid].out !== 'lh'));
});

test('draw: an attack order on an enemy hero with a creep near, cancelled within 1.5 s with no swing begun and no hit on the target; not an interrupted swing, a hit after attack-hold-attack, an empty radius or an old order', () => {
    const rows = rowsOf();
    const got = Object.fromEntries(CASES.slice(5).map(c => [c.name, [rows[c.uid].draw, rows[c.uid].ordk]]));
    assert.deepStrictEqual(got, {
        draw: [1, 'cancel'],
        interrupted_swing: [0, 'order'],
        attack_hold_attack: [0, 'order'],
        no_creep_near: [0, 'none'],
        order_before_window: [0, 'none'],
    });
    const d = rows['6.0'];
    assert.deepStrictEqual([d.draw_dt, d.draw_nc, d.draw_cn], [6, 1, 0.2]);
    // the creep stood 800 from the mid at the draw's second and 500 three seconds later
    assert.strictEqual(d.cr_resp, 300);
    assert.strictEqual(rows['1.0'].draw, 0);
});

test('price: damage and deaths from T-2 to T+3, last hits and denies from T to T+10, by keyed subtraction of the running totals', () => {
    const r = rowsOf()['2.0'];
    assert.deepStrictEqual([r.dmg_in3, r.dmg_out3, r.creep3, r.deaths3, r.ld10, r.eld10], [30, 20, 10, 1, 3, 1]);
});

test('the summary: last-hit share by close label, and the same creeps by the order-based draw', () => {
    const cells = Object.fromEntries(build().query(read('mid_ranged.sql'), { ...P, cut: null }).filter(r => r.arm === 'pro').map(r => [r.cell, r.value]));
    assert.strictEqual(cells['n all'], CASES.length);
    assert.strictEqual(cells['lh_share close=mid_walked'], 1);
    assert.strictEqual(cells['lh_share close=not_closed'], 0);
    assert.strictEqual(cells['n draw=1'], 1);
    assert.strictEqual(cells['n close=not_closed'], 6);
});

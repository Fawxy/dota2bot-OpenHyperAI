'use strict';
// @regen on a hand-made pro game: a low spell is one run between the two thresholds (HP 0.45 down, 0.55 up), what ended it (a right-kind regen use, the fountain, a death, the
// end of the window), a spell of mana read from hero_pos, and a use broken only by damage landing inside the item's duration.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const read = f => fs.readFileSync(path.join(__dirname, '..', 'queries', f), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-regen-'));
const FOUNTAIN = [-6850, -6461];

function build() {
    const store = new Store(':memory:');
    const file = path.join(dir, 'pro_3.dem');
    fs.writeFileSync(file, '');
    const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: 'sven', team: pid < 5 ? 2 : 3 }));
    const g = store.registerReplayGame(file, { label: 'pro_3', players });
    store.db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
    const hero = store.db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, CAST(? AS INTEGER), 0, 0)');
    for (const p of players) hero.run(g, p.pid, p.hero, p.team, 'mid', p.pid <= 7 ? (p.pid % 5) + 1 : null);
    const lane = store.db.prepare("INSERT INTO rs_lane (game_id, t, lane, team, fx, fy) VALUES (?, ?, 'mid', ?, 0, 0)");
    for (let t = 0; t <= 600; t++) for (const team of [2, 3]) lane.run(g, t, team);
    const rs = store.db.prepare("INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp, c_dmg_in, c_dmg_tower) VALUES (?, ?, ?, ?, 'mid', ?, ?, ?, 1000, ?, ?)");
    const pos = store.db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, hp, maxhp, mana, maxmana, lvl) VALUES (?, ?, ?, 0, 0, 1000, 1000, ?, 1000, 1)');
    // hp(t) -> share; undefined: dead (no row). Every hero stands at the lane front except where `at` says otherwise.
    const hpRows = (pid, team, f, at = () => [0, 0], dmg = () => [0, 0]) => {
        for (let t = 0; t <= 600; t++) {
            const h = f(t);
            if (h === undefined) continue;
            const [x, y] = at(t), [d, tw] = dmg(t);
            rs.run(g, t, pid, team, x, y, Math.round(h * 1000), d, tw);
        }
    };
    const full = () => 1;
    hpRows(0, 2, t => (t === 10 ? 0.4 : t === 11 ? 0.5 : t === 12 ? 0.4 : t === 13 ? 0.6 : 1)); // passive, one spell across the 0.5 dip
    hpRows(1, 2, t => (t >= 10 && t <= 14 ? 0.4 : 1)); // salve inside
    hpRows(2, 2, t => (t >= 10 && t <= 12 ? 0.4 : 1)); // clarity inside: wrong kind
    hpRows(3, 2, t => (t >= 10 && t <= 11 ? 0.4 : 0.7), t => (t >= 12 ? FOUNTAIN : [0, 0])); // back at the fountain
    hpRows(4, 2, t => (t === 10 || t === 11 ? 0.4 : t >= 12 && t <= 20 ? undefined : 1)); // dies at 12
    hpRows(5, 3, t => (t >= 590 ? 0.4 : 1)); // still low at 600
    hpRows(6, 3, full);
    for (let t = 0; t <= 600; t++) pos.run(g, t, 6, t >= 10 && t <= 12 ? 200 : 500);
    // pid 7: the damage counters. Bottle at 20.5 (2.7 s): hero damage at 22 lands inside it. Bottle at 40.5: damage at 40 is before it. Flask at 60 (13 s): tower damage at 70.
    hpRows(7, 3, full, () => [0, 0], t => [t >= 40 ? 80 : t >= 22 ? 50 : 0, t >= 70 ? 90 : 0]);
    const item = store.db.prepare('INSERT INTO hero_item (game_id, t, pid, inf) VALUES (?, ?, ?, ?)');
    item.run(g, 11.2, 1, 'item_flask');
    item.run(g, 11, 2, 'item_clarity');
    item.run(g, 11.1, 6, 'item_clarity');
    item.run(g, 20.5, 7, 'item_bottle');
    item.run(g, 40.5, 7, 'item_bottle');
    item.run(g, 60, 7, 'item_flask');
    return store;
}

test('low spell: one run between the thresholds, ended by a right-kind regen, the fountain, a death or the window', () => {
    const rows = build().query(read('regen_rows.sql')).filter(r => r.rec === 'low');
    const by = pid => rows.filter(r => r.pid === pid).map(r => [r.what, r.t, r.t_end, r.len, r.how, r.cause]);
    assert.deepStrictEqual(by(0), [['hp', 10, 13, 3, 'cross', 'passive']]);
    assert.deepStrictEqual(by(1), [['hp', 10, 15, 5, 'cross', 'regen']]);
    assert.deepStrictEqual(by(2), [['hp', 10, 13, 3, 'cross', 'passive']]);
    assert.deepStrictEqual(by(3), [['hp', 10, 12, 2, 'cross', 'base']]);
    assert.deepStrictEqual(by(4), [['hp', 10, 12, 2, 'died', 'died']]);
    assert.deepStrictEqual(by(5), [['hp', 590, 600, 10, 'open', 'open']]);
    assert.deepStrictEqual(by(6), [['mana', 10, 13, 3, 'cross', 'regen']]);
});

test('broken: only damage inside the duration counts, hero or tower', () => {
    const rows = build().query(read('regen_rows.sql')).filter(r => r.rec === 'use' && r.pid === 7);
    assert.deepStrictEqual(rows.map(r => [r.what, r.t, r.broken]), [['bottle', 20.5, 1], ['bottle', 40.5, 0], ['flask', 60, 1]]);
});

test('pos filter: a single position given as a number and a comma list both select heroes', () => {
    const store = build();
    const pids = p => [...new Set(store.query(read('regen_rows.sql'), p).filter(r => r.rec === 'low').map(r => r.pid))].sort();
    assert.deepStrictEqual(pids({ pos: 2 }), [1, 6]);
    assert.deepStrictEqual(pids({ pos: '1,5' }), [0, 4, 5]);
});

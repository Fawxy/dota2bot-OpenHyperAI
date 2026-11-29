'use strict';
// @gain_ledger on a hand-made store: the reason codes land in their sources, sales are dropped, the cumulative minutes and the
// pro win/lose split follow the definitions in the query header.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const SQL = fs.readFileSync(path.join(__dirname, '..', 'queries', 'gain_ledger.sql'), 'utf8');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-gl-'));

function build() {
    const store = new Store(':memory:');
    const game = (label, players) => {
        const file = path.join(dir, `${label}.dem`);
        fs.writeFileSync(file, '');
        const id = store.registerReplayGame(file, { label, players });
        store.db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(id);
        return id;
    };
    const pro = game('pro_1', [{ pid: 0, hero: 'a', team: 2 }, { pid: 5, hero: 'b', team: 3 }]);
    const ours = game('x_A_rad_1', [{ pid: 0, hero: 'a', team: 2, pos: 1 }, { pid: 5, hero: 'b', team: 3, pos: 1 }]);
    const heroes = store.db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)');
    heroes.run(pro, 0, 'a', 2, 'bot', 1);
    heroes.run(pro, 5, 'b', 3, 'bot', 3);
    const gain = store.db.prepare('INSERT INTO hero_gain (game_id, t, pid, kind, v, reason) VALUES (?, ?, ?, ?, ?, ?)');
    for (const [t, pid, kind, v, reason] of [
        [30, 0, 'gold', 40, 13], [100, 0, 'gold', 40, 13], [130, 0, 'gold', 100, 12], [140, 0, 'gold', -60, 1],
        [150, 0, 'gold', 200, 6], [160, 0, 'gold', 25, 99], [30, 0, 'xp', 50, 2], [130, 0, 'xp', 80, 1], [131, 0, 'xp', 7, 8],
        [50, 5, 'gold', 40, 13],
        [200, 0, 'gold', 40, 13], [200, 5, 'gold', 34, 13],
    ]) gain.run(pro, t, pid, kind, v, reason);
    for (const [t, pid, kind, v, reason] of [[200, 0, 'gold', 40, 13], [200, 5, 'gold', 34, 13]]) gain.run(ours, t, pid, kind, v, reason);
    const unit = store.db.prepare("INSERT INTO rp_unit (game_id, uid, kind, end, by_kind, by_pid, t1) VALUES (?, ?, 'lane', 'death', ?, ?, ?)");
    unit.run(pro, 'a.1', 'deny', 0, 70);
    unit.run(pro, 'a.2', 'hero', 0, 71);
    const pos = store.db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y) VALUES (?, ?, ?, ?, ?)');
    for (let t = 60; t < 300; t += 5) { pos.run(ours, t, 0, 0, 0); pos.run(ours, t, 5, -6592, -3408); }
    return store;
}

const at = (rows, source, minute, extra = {}) => rows.find(r => r.source === source && r.minute === minute && Object.entries(extra).every(([k, v]) => r[k] === v));

test('reason codes land in their sources, cumulative by minute, sales dropped', () => {
    const rows = build().query(SQL, { per: 'hero', arm: 'pro' }).filter(r => r.pid === 0);
    assert.strictEqual(at(rows, 'creep', 1).gold, 40);
    assert.strictEqual(at(rows, 'creep', 2).gold, 80);
    assert.strictEqual(at(rows, 'kill', 2).gold, 0);
    assert.strictEqual(at(rows, 'kill', 3).gold, 100);
    assert.strictEqual(at(rows, 'death', 3).gold, -60);
    assert.strictEqual(at(rows, 'other', 3).gold, 25);
    assert.strictEqual(at(rows, 'total', 3).gold, 40 + 40 + 100 + 25 + 1.46 * 180);
    assert.strictEqual(at(rows, 'xp_creep', 1).xp, 50);
    assert.strictEqual(at(rows, 'xp_hero', 3).xp, 80);
    assert.strictEqual(at(rows, 'xp_other', 3).xp, 7);
    assert.strictEqual(at(rows, 'xp_total', 3).xp, 137);
    assert.strictEqual(at(rows, 'deny', 1).cnt, 0);
    assert.strictEqual(at(rows, 'deny', 2).cnt, 1);
});

test('the winner of a pro lane is the side with the higher summed gold', () => {
    const rows = build().query(SQL, { wl: 1, arm: 'pro_win,pro_lose' }).filter(r => r.source === 'total' && r.minute === 10);
    assert.deepStrictEqual(rows.map(r => [r.arm, r.pos]).sort(), [['pro_lose', 3], ['pro_win', 1]]);
});

test('our games split into ours (the label seat) and oha, the lane from where the hero stood', () => {
    const rows = build().query(SQL, { arm: 'ours,oha' }).filter(r => r.source === 'creep' && r.minute === 10);
    assert.deepStrictEqual(rows.map(r => [r.arm, r.lane, r.gold]).sort(), [['oha', 'top', 34], ['ours', 'mid', 40]]);
});

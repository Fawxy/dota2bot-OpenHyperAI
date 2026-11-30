'use strict';
// @side_missed_log_rows on a synthetic game: our pos 1 (pid 0, Radiant, so the safe lane bot, found from its snapshots over 1:00-5:00), its lane partner pid 1 (also in the bot lane), another ally pid 2 (top)
// and OHA's pos 3 (pid 5, Dire, bot lane = its off lane; no Radiant creep is seen, so it has no rows). Pins the core choice and the ally_lane / ally_other and XP rules.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const snap = (t, pid, x, y, alive = 1) => line(t, `snap pid=${pid} x=${x} y=${y} alive=${alive} hp=90 ar=150 mode=laning ln=bot act=1`);
const seen = (cid, lane) => line(60, `unit_seen team=3 cid=${cid} kind=lane type=creep_badguys_melee lane=${lane} x=0 y=0`);
const gone = (t, cid) => line(t, `unit_gone team=3 cid=${cid} x=0 y=0 hp=0.1 by=none`);
const taker = (t, cid, by) => line(t, `creep_death team=2 kind=melee x=0 y=0 hp=0.05 by=${by} tw=0 cid=${cid}`);

function load() {
    const L = [
        line(-90, 'bot pid=0 hero=sven team=2 pos=1'), line(-90, 'bot pid=1 hero=tiny team=2 pos=5'), line(-90, 'bot pid=2 hero=tiny team=2 pos=4'),
        line(-90, 'bot pid=5 hero=zuus team=3 pos=3'), line(-90, 'bot pid=6 hero=tiny team=3 pos=4'),
        seen(101, 'bot'), seen(102, 'bot'), seen(103, 'bot'),
    ];
    // 1:00 to 5:00 every second: the core and its partner in the bot lane, pid 2 in the top lane, OHA's pos 3 in the bot lane
    for (let t = 60; t < 300; t++) L.push(snap(t, 0, 4000, -6000), snap(t, 1, 4000, -6000), snap(t, 2, -6000, 3000), snap(t, 5, 4000, -6000), snap(t, 6, 4000, -6000));
    // C1 at 400: the partner's last hit, the core and the partner in range, pid 2 out of range
    L.push(gone(400, 101), taker(400, 41, 1), snap(399.5, 0, 400, 0), snap(400.5, 0, 400, 0), snap(399.5, 1, 1400, 0), snap(400.5, 1, 1400, 0), snap(399.5, 2, 3000, 0), snap(400.5, 2, 3000, 0));
    // C2 at 430: another ally's last hit; the core stands 1600 away, pid 2 in range
    L.push(gone(430, 102), taker(430, 42, 2), snap(429.5, 0, 1600, 0), snap(430.5, 0, 1600, 0), snap(429.5, 2, 1000, 0), snap(430.5, 2, 1000, 0));
    // C3 at 460: the partner is dead
    L.push(gone(460, 103), taker(460, 43, 'none'), snap(459.5, 0, 200, 0), snap(460.5, 0, 200, 0), snap(459.5, 1, 200, 0, 0), snap(460.5, 1, 200, 0, 0));
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-sml-'));
    const file = path.join(dir, '2026-12-01T00-00-00-sml_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, L.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sqlOf = name => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');
const like = '%sml_A_offrad_1%';

test('side_missed_log_rows: only pos 1 / 3 in the lane of their role are cores; who splits the partner from another ally; the XP count follows the snapshots', () => {
    const rows = load().query(sqlOf('side_missed_log_rows'), { like, lh: 1 }).map(r => ({ ...r }));
    const ours = rows.filter(r => r.arm === 'ours');
    assert.deepStrictEqual([...new Set(rows.map(r => `${r.arm}:${r.pid}:${r.pos}:${r.lane}`))].sort(), ['ours:0:1:bot']);
    assert.deepStrictEqual(ours.map(r => [r.td, r.who, r.xs, r.xn, r.xp]), [
        [400, 'ally_lane', 1, 1, 1],
        [430, 'ally_other', 0, 1, 0],
        [460, 'creep', 1, 0, 0],
    ]);
});

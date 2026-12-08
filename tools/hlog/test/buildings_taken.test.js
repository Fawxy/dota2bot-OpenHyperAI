'use strict';
// Query buildings_taken: the buildings a team took by tier and band, and the fights it won. A synthetic game, window 600 to 1000 in bands of 200:
// Radiant pids 0-2, Dire pids 5-7. A hero's death is a gap of 40 s in its snapshots, the counter rising at the next one (fragment ep_death dates
// it at the last snapshot before the gap).
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const fall = (t, team, kind, tier) => line(t, `building_fall team=${team} id=${Math.round(t)} kind=${kind} tier=${tier}`);

function hero(pid, deaths) {
    const out = [];
    for (let t = 590; t <= 1010; t++) {
        const n = deaths.filter(d => t >= d + 40).length;
        if (deaths.some(d => t > d && t < d + 40)) continue;
        out.push(line(t, `snap pid=${pid} x=0 y=0 alive=1 hp=90 deaths=${n}`));
    }
    return out;
}

function gameLines() {
    return [
        ...[0, 1, 2].map(p => line(-90, `bot pid=${p} hero=sniper team=2 pos=${p + 1}`)),
        ...[5, 6, 7].map(p => line(-90, `bot pid=${p} hero=zuus team=3 pos=${p - 4}`)),
        // Radiant's rout of 620-630 (one fight, though 625 and 630 each have two enemy deaths after them); Dire's 800/805 with a Radiant death
        // at 805 (net one: no fight); Dire's win at 850/855, whose own-death window [840, 870] leaves out its death at 838; a rout at 930/935,
        // too late to judge (until - 90 is 910).
        ...hero(0, [805]), ...hero(1, [850]), ...hero(2, [855]),
        ...hero(5, [620, 800, 930]), ...hero(6, [625, 805, 935]), ...hero(7, [630, 838]),
        fall(590, 3, 'tower', 1),     // before from
        fall(610, 3, 'tower', 1),     // Radiant took it
        fall(700, 3, 'rax', 1),
        fall(810, 2, 'tower', 2),     // Dire took it
        fall(899, 2, 'tower', 3),
        fall(999.5, 2, 'tower', 1),
        fall(1000, 2, 'tower', 4),    // at until
    ];
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-buildings-'));
    const file = path.join(dir, '2026-12-09T00-00-00-bt_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, gameLines().sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'buildings_taken.sql'), 'utf8');

test('buildings_taken: the taker, tier and band of each fall, and won fights by their first death', () => {
    const rows = load().query(sql, { batch: 'bt', from: 600, until: 1000, band: 200 }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.team, r.side, r.band, r.tower1, r.tower2, r.tower3, r.tower4, r.rax, r.taken, r.won, r.won_built]), [
        [2, 'test', 600, 1, 0, 0, 0, 1, 2, 1, 1],
        [2, 'test', 800, 0, 0, 0, 0, 0, 0, 0, 0],
        [3, 'opp', 600, 0, 0, 0, 0, 0, 0, 0, 0],
        [3, 'opp', 800, 1, 1, 1, 0, 0, 3, 1, 1],
    ]);
});

test('buildings_taken: a won fight no building follows within 110 s counts as won only', () => {
    const lines = gameLines().filter(l => !/ev=building_fall team=3 id=700/.test(l));
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-buildings-'));
    const file = path.join(dir, '2026-12-09T00-00-00-bt_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    const rad = store.query(sql, { batch: 'bt', from: 600, until: 1000, band: 400 }).filter(r => r.team === 2);
    assert.deepStrictEqual(rad.map(r => [r.band, r.won, r.won_built]), [[600, 1, 0]]);
});

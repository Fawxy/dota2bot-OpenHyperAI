'use strict';
// The camp-clear rig's view (queries/camp_clear_rig.sql). Synthetic game: Radiant luna, kind n3 at level 3: four clean reps of 10, 20, 30 and
// 40 s losing 0.1, 0.2, 0.3 and 0.4 of max HP (medians 25 s, 0.25), one dirty rep (a lane creep near, 5 s) and one that never attacked; the
// model's live path says 50 s and 0.5, the table 12.5 s and 0.125. Dire dragon_knight, kind n6 at level 6: one rep ending on the HP floor.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const q = () => fs.readFileSync(path.join(__dirname, '..', 'queries', 'camp_clear_rig.sql'), 'utf8');
const res = (t, team, hero, rep, kind, lvl, n0, o) =>
    line(t, `camp_clear ph=result pid=${team === 2 ? 0 : 5} team=${team} hero=${hero} rep=${rep} kind=${kind} lvl=${lvl} cidx=1 ctype=small n0=${n0} ` +
        `mls=${o.mls ?? 50} mlh=${o.mlh ?? 0.5} mln=${n0} mts=12.5 mth=0.125 atk=50 spa=1.4 arm=3 mhp=600 regen=1 end=${o.end ?? 'cleared'}` +
        `${o.secs === undefined ? '' : ` secs=${o.secs} hpl=${o.hpl}`} killed=${o.killed ?? n0} maxn=${o.maxn ?? n0} lanes=${o.lanes ?? 0} lvl1=${lvl}`);

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-camp-clear-'));
    const file = path.join(dir, '2026-12-01T00-00-00-ccr_A_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    const lines = [
        res(150, 2, 'luna', 1, 'n3', 3, 3, { secs: 10, hpl: 0.1 }),
        res(330, 2, 'luna', 3, 'n3', 3, 3, { secs: 20, hpl: 0.2 }),
        res(510, 2, 'luna', 5, 'n3', 3, 3, { secs: 30, hpl: 0.3 }),
        res(690, 2, 'luna', 7, 'n3', 3, 3, { secs: 40, hpl: 0.4 }),
        res(870, 2, 'luna', 9, 'n3', 3, 3, { secs: 5, hpl: 0.05, lanes: 2 }),
        res(1050, 2, 'luna', 11, 'n3', 3, 3, { end: 'empty', killed: 0 }),
        res(400, 3, 'dragon_knight', 2, 'n6', 6, 6, { secs: 30, hpl: 0.85, end: 'hp', killed: 4, mls: 100, mlh: 1.7 }),
    ];
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}

test('camp_clear_rig: one row per rep with its model and result, the dirty rep flagged', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%' }).map(r => ({ ...r }));
    assert.strictEqual(rows.length, 7);
    const dirty = rows.find(r => r.secs === 5);
    assert.deepStrictEqual([dirty.team, dirty.kind, dirty.lvl, dirty.dirty], [2, 'n3', 3, 1]);
});

test('camp_clear_rig: by=kind gives the medians per side and level and the actual over each path', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%', by: 'kind' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.team, r.kind, r.lvl, r.n, r.cleared, r.hp, r.dirty]), [[2, 'n3', 3, 6, 5, 0, 1], [3, 'n6', 6, 1, 0, 1, 0]]);
    // The dirty rep and the one that never attacked count in n, but only reps that attacked enter the medians: 5, 10, 20, 30, 40 s -> 20.
    assert.deepStrictEqual([rows[0].secs, rows[0].hpl, rows[0].r_ls, rows[0].r_lh, rows[0].r_ts, rows[0].r_th], [20, 0.2, 0.4, 0.4, 1.6, 1.6]);
});

test('camp_clear_rig: clean=1 leaves out the dirty rep and the ones that did not end cleared or hp', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%', by: 'kind', clean: 1 }).map(r => ({ ...r }));
    assert.deepStrictEqual([rows[0].n, rows[0].secs, rows[0].hpl], [4, 25, 0.25]);
});

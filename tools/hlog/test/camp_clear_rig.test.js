'use strict';
// The camp-clear rig's view (queries/camp_clear_rig.sql). Synthetic game: Radiant luna, kind n3 at level 3: four clean reps of 10, 20, 30 and
// 40 s losing 0.1, 0.2, 0.3 and 0.4 of max HP (medians 25 s, 0.25), one dirty rep (a lane creep near, 5 s) and one that never attacked; the
// model's live path says 50 s and 0.5, the table 12.5 s and 0.125. Each clean rep clears 300 HP of neutrals. Dire dragon_knight at level 6:
// one n3 and two n3s reps (casts 2 and 4, ability levels logged), the n3s clearing the same 300 HP faster and losing less.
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
        `mls=${o.mls ?? 50} mlh=${o.mlh ?? 0.5} mln=${n0} mts=12.5 mth=0.125 atk=50 spa=1.4 arm=3 mhp=600 regen=1 nhp=300 nmx=300 abl=${o.abl ?? '0:0,1:0'} mp0=1 end=${o.end ?? 'cleared'}` +
        `${o.secs === undefined ? '' : ` secs=${o.secs} hpl=${o.hpl} hpg=${o.hpg ?? o.hpl}`} killed=${o.killed ?? n0} maxn=${o.maxn ?? n0} lanes=${o.lanes ?? 0} lvl1=${lvl} ` +
        `${o.secs === undefined ? '' : `tdead=${o.secs + 1.5} `}nhp1=${o.nhp1 ?? 0} mp1=${o.mp1 ?? 1} casts=${o.casts ?? 0} cl=${o.cl ?? ''}` +
        `${o.nh === undefined ? '' : ` nh=${o.nh} hsec=${o.hsec} hshare=${o.hshare} mov=${o.mov} na=${o.na} stp=${o.stp ?? 0} lh=${o.lh ?? 3}`}` +
        `${o.wv0 === undefined ? '' : ` wv0=${o.wv0} wv1=${o.wv1}`}${o.strays === undefined ? '' : ` strays=${o.strays}`}`);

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
        res(1230, 2, 'luna', 13, 'n3', 3, 4, { secs: 12, hpl: 0.1 }),
        res(400, 3, 'dragon_knight', 2, 'n3', 6, 3, { secs: 30, hpl: 0.4, hpg: 0.5 }),
        res(580, 3, 'dragon_knight', 4, 'n3s', 6, 3, { secs: 10, hpl: 0.1, hpg: 0.2, casts: 2, cl: 'dragon_knight_breathe_fire:2', abl: '0:2,1:0,2:1', mp1: 0.8 }),
        res(760, 3, 'dragon_knight', 6, 'n3s', 6, 3, { secs: 20, hpl: 0.2, hpg: 0.3, casts: 4, cl: 'dragon_knight_breathe_fire:4', abl: '0:2,1:0,2:1', mp1: 0.6 }),
    ];
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}

test('camp_clear_rig: one row per rep with its model and result, the dirty rep flagged', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%' }).map(r => ({ ...r }));
    assert.strictEqual(rows.length, 10);
    const dirty = rows.find(r => r.secs === 5);
    assert.deepStrictEqual([dirty.team, dirty.kind, dirty.lvl, dirty.dirty], [2, 'n3', 3, 1]);
});

test('camp_clear_rig: by=kind gives the medians per side and level and the actual over each path', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%', by: 'kind' }).map(r => ({ ...r }));
    // A four-neutral camp is its own cell.
    assert.deepStrictEqual(rows.map(r => [r.team, r.hero, r.kind, r.lvl, r.n0, r.n, r.cleared, r.hp, r.dirty]),
        [[2, 'luna', 'n3', 3, 3, 6, 5, 0, 1], [2, 'luna', 'n3', 3, 4, 1, 1, 0, 0], [3, 'dragon_knight', 'n3', 6, 3, 1, 1, 0, 0], [3, 'dragon_knight', 'n3s', 6, 3, 2, 2, 0, 0]]);
    // The dirty rep and the one that never attacked count in n, but only reps that attacked enter the medians: 5, 10, 20, 30, 40 s -> 20.
    const luna = rows.find(r => r.hero === 'luna' && r.n0 === 3);
    assert.deepStrictEqual([luna.secs, luna.hpl, luna.r_ls, luna.r_lh, luna.r_ts, luna.r_th], [20, 0.2, 0.4, 0.4, 1.6, 1.6]);
});

test('camp_clear_rig: by=kind sets n3 against n3s per hero with the removed-HP rate, HP lost per 1,000 removed and casts', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%', by: 'kind' }).map(r => ({ ...r }));
    const n3 = rows.find(r => r.kind === 'n3' && r.hero === 'dragon_knight');
    const n3s = rows.find(r => r.kind === 'n3s');
    // n3: 300 HP in 30 s = 10 a second, 0.5 gross of 600 max HP = 300 HP lost: 1,000 per 1,000 removed (net 0.4: 800).
    assert.deepStrictEqual([n3.nrps, n3.hp1k, n3.hp1kn, n3.casts], [10, 1000, 800, 0]);
    // n3s: 10 s and 20 s give 15 s; 30 and 15 HP a second give 22.5; gross 0.2 and 0.3 of 600 over 300 HP removed give 400 and 600, median 500.
    // tdead is seconds from release to the last death: secs plus 1.5 s of lead in the synthetic lines.
    assert.strictEqual(n3s.tdead, 16.5);
    assert.deepStrictEqual([n3s.secs, n3s.nrps, n3s.hpg, n3s.hp1k, n3s.casts, n3s.mp1], [15, 22.5, 0.25, 500, 3, 0.7]);
});

test('camp_clear_rig: a rep row carries the ability levels and which casts', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%' }).map(r => ({ ...r }));
    const r = rows.find(x => x.kind === 'n3s' && x.rep === 4);
    assert.deepStrictEqual([r.abl, r.casts, r.cl, r.hp1k], ['0:2,1:0,2:1', 2, 'dragon_knight_breathe_fire:2', 400]);
});

test('camp_clear_rig: clean=1 leaves out the dirty rep and the ones that did not end cleared or hp', () => {
    const rows = load().query(q(), { like: '%ccr_A_1%', by: 'kind', clean: 1 }).map(r => ({ ...r }));
    const luna = rows.find(r => r.hero === 'luna' && r.n0 === 3);
    assert.deepStrictEqual([luna.n, luna.secs, luna.hpl], [4, 25, 0.25]);
});

test('camp_clear_rig: by=kind gives hits a second, share of seconds hit, distance moved and attacks a second per kind', () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-camp-clear-'));
    const file = path.join(dir, '2026-12-01T00-00-00-ccr_B_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    const lines = [
        res(150, 2, 'luna', 1, 'n3', 6, 3, { secs: 20, hpl: 0.3, nh: 10, hsec: 8, hshare: 0.4, mov: 0, na: 30 }),
        res(270, 2, 'luna', 2, 'n3k', 6, 3, { secs: 20, hpl: 0.15, nh: 4, hsec: 3, hshare: 0.15, mov: 900, na: 24, stp: 22 }),
        res(390, 2, 'luna', 3, 'n3w', 6, 3, { secs: 20, hpl: 0.1, nh: 3, hsec: 3, hshare: 0.15, mov: 0, na: 10, wv0: 4, wv1: 1 }),
    ];
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    const rows = store.query(q(), { like: '%ccr_B_1%', by: 'kind' }).map(r => ({ ...r }));
    const cell = k => rows.find(r => r.kind === k);
    assert.deepStrictEqual([cell('n3').hitps, cell('n3k').hitps, cell('n3w').hitps], [0.5, 0.2, 0.15]);
    assert.deepStrictEqual([cell('n3').hshare, cell('n3k').hshare, cell('n3k').mov, cell('n3').mov, cell('n3k').nas, cell('n3').nas], [0.4, 0.15, 900, 0, 1.2, 1.5]);
    assert.deepStrictEqual([cell('n3k').stp, cell('n3w').wv0, cell('n3w').wv1], [22, 4, 1]);
});

function loadLines(name, lines) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-camp-clear-'));
    const file = path.join(dir, `2026-12-01T00-00-00-${name}.log`);
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}

test('camp_clear_rig: n3w is dirty on a stray lane creep, not on its own wave; other kinds on any', () => {
    const store = loadLines('ccr_C_1', [
        // Logs without `strays`: lanes above the wave left alive is a stray; lanes equal to it is the wave alone.
        res(150, 2, 'luna', 3, 'n3w', 6, 3, { secs: 8, hpl: 0.1, lanes: 5, wv0: 4, wv1: 4 }),
        res(270, 2, 'luna', 7, 'n3w', 6, 3, { secs: 8, hpl: 0.1, lanes: 4, wv0: 4, wv1: 4 }),
        // With `strays` it decides, whatever `lanes` says.
        res(390, 2, 'luna', 11, 'n3w', 6, 3, { secs: 8, hpl: 0.1, lanes: 5, wv0: 4, wv1: 4, strays: 0 }),
        res(510, 2, 'luna', 15, 'n3w', 6, 3, { secs: 8, hpl: 0.1, lanes: 4, wv0: 4, wv1: 4, strays: 1 }),
        res(630, 2, 'luna', 1, 'n3', 6, 3, { secs: 12, hpl: 0.2, lanes: 1 }),
        res(750, 2, 'luna', 5, 'n3', 6, 3, { secs: 12, hpl: 0.2, lanes: 0 }),
    ]);
    const rows = store.query(q(), { like: '%ccr_C_1%' }).map(r => ({ ...r }));
    const dirtyOf = rep => rows.find(r => r.rep === rep).dirty;
    assert.deepStrictEqual([3, 7, 11, 15].map(dirtyOf), [1, 0, 0, 1]);
    assert.deepStrictEqual([1, 5].map(dirtyOf), [1, 0]);
});

test('camp_clear_rig: nolvl pools levels only when truthy', () => {
    const store = loadLines('ccr_D_1', [
        res(150, 2, 'luna', 1, 'n3', 6, 3, { secs: 10, hpl: 0.1 }),
        res(390, 2, 'luna', 5, 'n3', 7, 3, { secs: 20, hpl: 0.2 }),
    ]);
    const n = p => store.query(q(), { like: '%ccr_D_1%', by: 'kind', ...p }).length;
    assert.deepStrictEqual([n({}), n({ nolvl: '0' }), n({ nolvl: '1' })], [2, 2, 1]);
});

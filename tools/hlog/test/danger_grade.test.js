'use strict';
// The danger grade (danger_grade.js over queries/danger_rows.sql and danger_deaths.sql) on a synthetic game.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');
const { grade, text, load, likeOf } = require('../danger_grade');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const danger = (t, pid, cls, o = {}) => line(t, `danger pid=${pid} hp=${o.hp ?? 80} hpp=${o.hpp ?? 80} dmg=${o.dmg ?? 0} stn=0 stm=0 slw=0 ne=1 vis=${o.vis ?? 1} fog=0`
    + ` wf=20 wc=20 otw=${o.otw ?? 0} etw=0 na=0 cls=${cls}`);
const snap = (t, pid, hp, deaths) => line(t, `snap pid=${pid} x=0 y=0 alive=1 hp=${hp} deaths=${deaths} mode=laning`);

/**
 * Two bots. Hero 0 (a visible enemy on its lines) dies at 100; its lethal lines: 30 (nothing follows), 50 (a retreat at 52), 95 (the
 * death in 5 s), 96 (the death and a retreat at 97: one followed line, not two). Hero 1 dies at 200 with only fog lines (vis 0) and no
 * zone or lethal line before it.
 */
function storeOf(build = base) {
    const out = build();
    return store(out);
}

function base() {
    const out = [line(-90, 'bot pid=0 hero=luna team=2 pos=1'), line(-90, 'bot pid=1 hero=lich team=2 pos=5')];
    for (let t = 0; t <= 300; t++) {
        const dead0 = t > 100 && t < 110;
        const dead1 = t > 200 && t < 210;
        if (!dead0) out.push(snap(t, 0, 80, t >= 110 ? 1 : 0));
        if (!dead1) out.push(snap(t, 1, 80, t >= 210 ? 1 : 0));
    }
    for (let t = 20; t <= 100; t++) {
        const lethal = [30, 50, 95, 96].includes(t);
        out.push(danger(t, 0, lethal ? 'lethal' : 'safe', { vis: 1 }));
    }
    for (let t = 180; t <= 200; t++) out.push(danger(t, 1, 'safe', { vis: 0 }));
    out.push(line(52, 'mode pid=0 from=laning to=retreat d=0.5'), line(97, 'mode pid=0 from=laning to=retreat d=0.5'));
    return out;
}

function store(out, label = 'dg_A_rad_1') {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-danger-'));
    const file = path.join(dir, `2026-12-11T00-00-00-${label}.log`);
    fs.writeFileSync(file, out.sort((a, b) => Number(a.match(/t=(-?[\d.]+)/)[1]) - Number(b.match(/t=(-?[\d.]+)/)[1])).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}

test('danger rows carry the next death, retreat and HP lost', () => {
    const store = storeOf();
    const { rows, deaths } = load(store, '%dg_A%');
    const at = t => rows.find(r => r.pid === 0 && r.t === t);
    assert.strictEqual(at(95).to_death, 5);
    assert.strictEqual(at(95).lost5, 80);
    assert.strictEqual(at(50).retreat5, 1);
    assert.strictEqual(at(30).retreat5, 0);
    assert.strictEqual(at(30).to_death, 70);
    assert.deepStrictEqual(deaths.map(d => [d.pid, d.t]), [[0, 100], [1, 200]]);
    store.close();
});

test('recall counts a death after a lethal line; a death with no visible enemy is left out of the visible split', () => {
    const store = storeOf();
    const { rows, deaths } = load(store, '%dg_A%');
    const g = grade(rows, deaths);
    assert.deepStrictEqual(g.b.all, { n: 2, w26: 1, w38: 1 });
    assert.deepStrictEqual(g.b.visible, { n: 1, w26: 1, w38: 1 });
    assert.strictEqual(g.b.pass, true);
    store.close();
});

test('precision counts a lethal line once however many outcomes follow it', () => {
    const store = storeOf();
    const { rows, deaths } = load(store, '%dg_A%');
    const g = grade(rows, deaths);
    // 30: nothing; 50: retreat; 95: death; 96: death and retreat
    assert.deepStrictEqual({ lines: g.precision.lines, followed: g.precision.followed }, { lines: 4, followed: 3 });
    assert.deepStrictEqual({ lines: g.cls.lethal.lines, deaths: g.cls.lethal.deaths }, { lines: 4, deaths: 2 });
    assert.match(text(g), /Gate B .*PASS/);
    store.close();
});

/**
 * Three heroes, all dying at 100 with a visible enemy on every line. Hero 0's only lethal line is at 99 (1 s before: inside neither recall
 * window), hero 1's at 93 (7 s: the 3-8 s window only), hero 2's at 96 (inside both). Hero 2 also has chip lines at 50-52 under its own tower at
 * 30% HP and a snapshot at 53 with 4% HP (26 points lost, no death), a safe line under the tower at 60, a teleport scroll cast at 71 and
 * a teleport that began at 78.
 */
function windows() {
    const out = [0, 1, 2].map(p => line(-90, `bot pid=${p} hero=h${p} team=2 pos=${p + 1}`));
    for (let t = 0; t <= 300; t++) {
        for (const p of [0, 1, 2]) {
            if (t > 100 && t < 110) continue;
            out.push(snap(t, p, (p === 2 && t === 53 ? 4 : p === 1 && t === 95 ? 40 : 80), t >= 110 ? 1 : 0));
        }
    }
    const lethal = { 0: 99, 1: 93, 2: 96 };
    for (const p of [0, 1, 2]) {
        for (let t = 20; t <= 100; t++) {
            if (t === lethal[p]) out.push(danger(t, p, 'lethal'));
            else if (p === 2 && t >= 50 && t <= 52) out.push(danger(t, p, 'chip', { hpp: 30, otw: 1 }));
            else if (p === 2 && t === 60) out.push(danger(t, p, 'safe', { hpp: 30, otw: 1 }));
            else out.push(danger(t, p, 'safe'));
        }
    }
    out.push(line(71, 'cast pid=2 ab=item_tpscroll'), line(81, 'tp pid=2 team=2 fx=0 fy=0 x=0 y=0 dur=3 dist=0'));
    return out;
}

test('recall windows: a lethal line 1 s before does not count, 7 s before counts for 3-8 s only', () => {
    const s = storeOf(windows);
    const { rows, deaths } = load(s, '%dg_A%');
    const g = grade(rows, deaths);
    assert.deepStrictEqual(g.b.visible, { n: 3, w26: 1, w38: 2 });
    s.close();
});

test('gate A, the volume figure and precision on the same game', () => {
    const s = storeOf(windows);
    const { rows, deaths } = load(s, '%dg_A%');
    const g = grade(rows, deaths);
    assert.deepStrictEqual(g.a.low, { lines: 240, deaths: 16 });
    assert.ok(Math.abs(g.a.lethalRate - 2 / 3) < 1e-9);
    assert.strictEqual(g.a.pass, true);
    assert.deepStrictEqual(g.volume, { lines: 243, lethal: 3, share: 3 / 243 });
    // 99 and 96 end in the death; 93 is 7 s from it and followed only by 40 points of HP lost (hero 1's snapshot at 95)
    assert.deepStrictEqual({ lines: g.precision.lines, followed: g.precision.followed }, { lines: 3, followed: 3 });
    s.close();
});

test('HP lost comes from snapshots when no death follows; a teleport counts from its start', () => {
    const s = storeOf(windows);
    const { rows } = load(s, '%dg_A%');
    const at = (p, t) => rows.find(r => r.pid === p && r.t === t);
    assert.strictEqual(at(2, 50).to_death, 50);
    assert.strictEqual(at(2, 50).lost5, 26);
    assert.strictEqual(at(2, 60).lost5, -50);
    assert.strictEqual(at(2, 66).tp5, 1);
    assert.strictEqual(at(2, 65).tp5, 0);
    assert.strictEqual(at(2, 71).tp5, 0);
    assert.strictEqual(at(2, 73).tp5, 1);
    assert.strictEqual(at(2, 78).tp5, 0);
    s.close();
});

test('the slice: lines under an allied tower at low HP, by class', () => {
    const s = storeOf(windows);
    const { rows, deaths } = load(s, '%dg_A%');
    const g = grade(rows, deaths);
    assert.deepStrictEqual(g.slice.chip, { lines: 3, deaths: 0, lost: 3 });
    assert.deepStrictEqual(g.slice.safe, { lines: 1, deaths: 0, lost: 0 });
    assert.deepStrictEqual(g.slice.lethal, { lines: 0, deaths: 0, lost: 0 });
    s.close();
});

test('a bare label matches exactly, so one label does not take the label that extends it', () => {
    const a = storeOf(windows);
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-danger-'));
    assert.strictEqual(likeOf('danger-read_smoke'), 'danger-read\\_smoke');
    assert.strictEqual(likeOf('%smoke%'), '%smoke%');
    assert.ok(load(a, likeOf('dg_A_rad_1')).rows.length > 0);
    assert.strictEqual(load(a, likeOf('dg_A_rad')).rows.length, 0);
    assert.strictEqual(load(a, likeOf('dgxA_rad_1')).rows.length, 0);
    a.close();
});

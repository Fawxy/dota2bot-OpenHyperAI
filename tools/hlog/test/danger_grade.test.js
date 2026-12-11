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
    assert.deepStrictEqual(g.b.all, { n: 2, w26: 1, w38: 1, l26: 1, l38: 1 });
    assert.deepStrictEqual(g.b.visible, { n: 1, w26: 1, w38: 1, l26: 1, l38: 1 });
    assert.strictEqual(g.b.pass, true);
    store.close();
});

test('precision: hard and soft follow-ups counted once a line, and lift over the safe base rate', () => {
    const store = storeOf();
    const { rows, deaths } = load(store, '%dg_A%');
    const g = grade(rows, deaths);
    // lethal 30: nothing; 50: a retreat (soft); 95 and 96: the death (hard) and the retreat at 97 (soft)
    assert.deepStrictEqual(g.precision.lethal, { lines: 4, hard: 2, soft: 3 });
    // safe: hard at 97-100 (hero 0) and 195-200 (hero 1); soft before the retreats at 52 (47-49, 51) and 97 (92-94)
    assert.deepStrictEqual(g.precision.safe, { lines: 98, hard: 10, soft: 7 });
    assert.ok(Math.abs(g.precision.liftHard.lift - 0.5 / (10 / 98)) < 1e-9);
    assert.ok(Math.abs(g.precision.liftSoft.lift - 0.75 / (7 / 98)) < 1e-9);
    assert.match(text(g), /hard lift.*4\.9 x.*PASS/);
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
    assert.deepStrictEqual(g.b.visible, { n: 3, w26: 1, w38: 2, l26: 1, l38: 2 });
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
    s.close();
});

test('lift is over safe lines only, and a lethal class with no follow-up fails it', () => {
    const s = storeOf(windows);
    const { rows, deaths } = load(s, '%dg_A%');
    const g = grade(rows, deaths);
    // 99 and 96 end in the death; 93 is 7 s from it and followed only by 40 points of HP lost (hero 1's snapshot at 95)
    assert.deepStrictEqual(g.precision.lethal, { lines: 3, hard: 3, soft: 0 });
    // the chip lines' 26 points lost do not enter the base
    assert.deepStrictEqual(g.precision.chip, { lines: 3, hard: 3, soft: 0 });
    assert.ok(Math.abs(g.precision.liftHard.base - 22 / 237) < 1e-9);
    assert.strictEqual(g.precision.liftSoft.lift, 0);
    assert.strictEqual(g.precision.liftSoft.pass, false);
    assert.match(text(g), /soft lift.*FAIL/);
    s.close();
});

test('lethal-only recall leaves out a death whose only warning was a zone line', () => {
    const zoned = () => windows().map(l => (l.startsWith('[HEV] t=97.000 ev=danger pid=0 ') ? l.replace('cls=safe', 'cls=zone') : l));
    const s = storeOf(zoned);
    const { rows, deaths } = load(s, '%dg_A%');
    const g = grade(rows, deaths);
    assert.deepStrictEqual(g.b.visible, { n: 3, w26: 2, w38: 3, l26: 1, l38: 2 });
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

test('low HP: a safe line under 40% is after a zone or lethal line in the 6 s before, after 6 clean seconds, or short of 6 s of lines', () => {
    const line = (pid, t, cls, hpp, death) => ({ game_id: 1, pid, t, cls, hpp, to_death: death === undefined ? null : death - t });
    const rows = [];
    for (let t = 0; t <= 20; t++) rows.push(line(0, t, t === 10 ? 'zone' : 'safe', 30, 22));
    rows.push(line(1, 50, 'safe', 80, 52));
    const g = grade(rows, []);
    // 0-4 have under 5 s of lines behind them; 5-9 are clean; 11-16 follow the zone line at 10; 17-20 are clean again and die at 22.
    assert.deepStrictEqual(g.lowHp.gap, { lines: 5, deaths: 0 });
    assert.deepStrictEqual(g.lowHp.after, { lines: 6, deaths: 1 });
    assert.deepStrictEqual(g.lowHp.clean, { lines: 9, deaths: 4 });
    // Every safe line at any HP, the 80% hero's too.
    assert.deepStrictEqual(g.lowHp.safe, { lines: 21, deaths: 6 });
});

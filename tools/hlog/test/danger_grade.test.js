'use strict';
// The danger grade (danger_grade.js over queries/danger_rows.sql and danger_deaths.sql) on a synthetic game.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');
const { grade, text, load } = require('../danger_grade');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const danger = (t, pid, cls, o = {}) => line(t, `danger pid=${pid} hp=${o.hp ?? 80} hpp=${o.hpp ?? 80} dmg=${o.dmg ?? 0} stn=0 stm=0 slw=0 ne=1 vis=${o.vis ?? 1} fog=0`
    + ` wf=20 wc=20 otw=${o.otw ?? 0} etw=0 na=0 cls=${cls}`);
const snap = (t, pid, hp, deaths) => line(t, `snap pid=${pid} x=0 y=0 alive=1 hp=${hp} deaths=${deaths} mode=laning`);

/**
 * Two bots. Hero 0 (a visible enemy on its lines) dies at 100; its lethal lines: 30 (nothing follows), 50 (a retreat at 52), 95 (the
 * death in 5 s), 96 (the death and a retreat at 97: one followed line, not two). Hero 1 dies at 200 with only fog lines (vis 0) and no
 * zone or lethal line before it.
 */
function storeOf() {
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
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-danger-'));
    const file = path.join(dir, '2026-12-11T00-00-00-dg_A_rad_1.log');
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

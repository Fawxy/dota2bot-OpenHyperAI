'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const read = (name) => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');

function store(lines) {
    const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-leash-')), 'a.log');
    fs.writeFileSync(f, lines.sort((a, b) => Number(a.match(/t=([\d.]+)/)[1]) - Number(b.match(/t=([\d.]+)/)[1])).join('\n') + '\n');
    const s = new Store(':memory:');
    s.ingest(f);
    s.refreshViews();
    return s;
}

const snap = (t, pid, ar) => line(t, `snap pid=${pid} x=1000 y=-6000 alive=1 hp=80 mode=laning d=0.3 deaths=0 ln=bot ol=0 ar=${ar} hit=0`);
const base = 'bx=0 by=0 cl1=-10 wk1=0.5 wk0=0 nen=1 nun=0';
const leash = (t, use, f) => line(t, `leash use=${use} ${f}`);
const header = [
    line(0, 'bot pid=1 hero=melee team=2 pos=1'), line(0, 'bot pid=2 hero=ranged team=2 pos=2'),
    snap(1, 1, 150), snap(2, 1, 160), snap(1, 2, 600), snap(2, 2, 550),
];

test('leash_creep: attacks inside reach by melee and ranged, what the leash recovers and the walk it adds', () => {
    const s = store([
        ...header,
        // melee: one inside reach (cl0 -50, the leash clears it at +30 for 0.4 s of walk), one clear, one with no enemy (cl0 absent)
        leash(10, 'creep', `pid=1 tgt=5 ph=act hx=0 hy=0 sx=0 sy=0 cl0=-50 cl1=30 wk0=0 wk1=0.4 bx=0 by=0 nen=1 nun=0`),
        leash(11, 'creep', `pid=1 tgt=6 ph=act hx=0 hy=0 sx=0 sy=0 cl0=40 cl1=60 wk0=0 wk1=0.2 bx=0 by=0 nen=1 nun=0`),
        leash(12, 'creep', `pid=1 tgt=7 ph=act hx=0 hy=0 sx=0 sy=0 bx=0 by=0 cl1=10 wk0=0 wk1=0.1 nen=0 nun=0`),
        // the offers are not counted; a ranged hero's inside attack
        leash(9, 'creep', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=-80 cl1=30 wk0=0.1 wk1=0.4 bx=0 by=0 nen=1 nun=0`),
        leash(20, 'creep', `pid=2 tgt=8 ph=act hx=0 hy=0 sx=0 sy=0 cl0=-20 cl1=0 wk0=0 wk1=0.3 bx=0 by=0 nen=1 nun=0`),
    ]);
    const out = s.query(read('leash_creep'), { like: '%', batch: null, until: null });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.reach, r.n, r.inside, r.inside_share, r.cleared, r.recovers, r.adds_walk]), [
        ['melee', 3, 1, 0.5, 1, 80, 0.4],
        ['ranged', 1, 1, 1, 1, 20, 0.3],
    ]);
});

test('leash_harass: starts with a band narrower than MinBand, and the swings the leash would end, by source', () => {
    const s = store([
        ...header,
        // row starts (aid set): one narrow band (13 < 135), one wide, one with no band
        leash(10, 'harass', `pid=1 aid=1 tgt=hero:6 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=100 wk0=0 ${base} bw=13 mb=48 bws=13`),
        leash(20, 'harass', `pid=1 aid=2 tgt=hero:6 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=100 wk0=0 ${base} bw=300 mb=48 bws=300`),
        leash(30, 'harass', `pid=1 aid=3 tgt=hero:6 ph=offer hx=0 hy=0 sx=0 sy=0 ${base} nen=0`),
        // a shadow start
        leash(40, 'harass', `pid=2 tgt=hero:6 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=-5 wk0=0 ${base} bw=-20 mb=100`),
        // the row's swings: one the leash ends and whose step would delay the next attack and leave the gate, one it does not end
        leash(11, 'swing', `pid=1 aid=1 tgt=hero:6 ph=act hx=0 hy=0 sx=0 sy=0 cl0=-30 wk0=0 ${base} bw=13 mb=135 ebd=1 ebs=1 sbk=1 sdl=1 sgt=1`),
        leash(12, 'swing', `pid=1 aid=1 tgt=hero:6 ph=act hx=0 hy=0 sx=0 sy=0 cl0=20 wk0=0 ${base} bw=13 mb=135 ebd=0 ebs=0 sbk=0 sdl=0 sgt=0`),
        leash(13, 'swing', `pid=1 aid=1 tgt=hero:6 ph=act hx=0 hy=0 sx=0 sy=0 cl0=-30 wk0=0 ${base} bw=13 mb=135 ebd=1 ebs=0 sbk=1 sdl=0 sgt=0`),
    ]);
    const out = s.query(read('leash_harass'), { like: '%', batch: null, until: null });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.src, r.starts, r.banded, r.narrow, r.narrow_share, r.spelled, r.narrow_s, r.swings, r.ebd, r.ebs, r.sbk, r.sdl, r.sgt, r.sgt_share]), [
        ['own', 3, 2, 1, 0.5, 2, 1, 3, 2, 1, 2, 1, 1, 0.5],
        ['shadow', 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    ]);
});

test('leash_stand: seconds with a creep due soon, uncovered and standing away from the leash spot', () => {
    const s = store([
        ...header,
        // covered (cov 1); due too far; uncovered and 100 away; uncovered and 500 away (hero at 0,0, leash spot at 300,400)
        leash(10, 'stand', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=-5 wk0=0 bx=0 by=100 cl1=-5 wk1=0.3 nen=1 nun=0 due=3 cov=1`),
        leash(11, 'stand', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=50 wk0=0 bx=0 by=500 cl1=80 wk1=1.6 nen=1 nun=0 due=9 cov=0`),
        leash(12, 'stand', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=50 wk0=0 bx=0 by=100 cl1=80 wk1=0.3 nen=1 nun=0 due=4 cov=0`),
        leash(13, 'stand', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=50 wk0=0 bx=300 by=400 cl1=80 wk1=1.6 nen=1 nun=0 due=5.5 cov=0`),
    ]);
    const out = s.query(read('leash_stand'), { like: '%', batch: null, until: null });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.secs, r.due6, r.uncovered, r.unused, r.unused_per_min]), [[4, 3, 2, 1, 15]]);
});

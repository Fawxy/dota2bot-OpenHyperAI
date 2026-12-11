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
        // Ours.CreepStand: the melee hero's offer was given the spot (std=1), a second was not; two last hits ordered a walk to it (one ended on it)
        // and one did not; a ranged hero's offer given the spot and no walk; a deny's end and a spell are not counted
        leash(9.5, 'creep', `pid=1 tgt=6 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=40 cl1=60 wk0=0.1 wk1=0.4 bx=0 by=0 nen=1 nun=0 std=0`),
        leash(9.6, 'creep', `pid=1 tgt=5 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=-80 cl1=30 wk0=0.1 wk1=0.4 bx=0 by=0 nen=1 nun=0 std=1`),
        leash(9.7, 'creep', `pid=2 tgt=8 ph=offer hx=0 hy=0 sx=0 sy=0 cl0=-80 cl1=30 wk0=0.1 wk1=0.4 bx=0 by=0 nen=1 nun=0 std=1`),
        line(13, 'job pid=1 aid=1 job=creep k=lh phase=end why=ok st=3 sd=4'),
        line(14, 'job pid=1 aid=2 job=creep k=lh phase=end why=ok st=5 sd=120'),
        line(15, 'job pid=1 aid=3 job=creep k=lh phase=end why=ok st=0 sd=0'),
        line(16, 'job pid=1 aid=4 job=creep k=dn phase=end why=ok st=2 sd=0'),
    ]);
    const out = s.query(read('leash_creep'), { like: '%', batch: null, until: null });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.reach, r.n, r.inside, r.inside_share, r.cleared, r.recovers, r.adds_walk, r.given, r.ordered, r.on_spot]), [
        ['melee', 3, 1, 0.5, 1, 80, 0.4, 1, 2, 1],
        ['ranged', 1, 1, 1, 1, 20, 0.3, 1, 0, 0],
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

// Two games of one batch, arms `on` and `off`, each a file whose name carries the run label.
function arms(files) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-leash-arms-'));
    const s = new Store(':memory:');
    for (const [name, lines] of Object.entries(files)) {
        const f = path.join(dir, `${name}.log`);
        fs.writeFileSync(f, lines.sort((a, b) => Number(a.match(/t=([\d.]+)/)[1]) - Number(b.match(/t=([\d.]+)/)[1])).join('\n') + '\n');
        s.ingest(f);
    }
    s.refreshViews();
    return s;
}

// A hero's HP by second: 100 (percent) unless `loss` names a second and the points lost to a hero in it.
const hp = (loss) => {
    const out = [];
    let h = 100;
    for (let t = 5; t <= 40; t++) {
        const l = loss[t] ?? 0;
        h -= l;
        out.push(line(t, `snap pid=1 x=0 y=-2500 alive=1 hp=${h} hv=${h * 6} deaths=0 hit=${l > 0 ? 1 : 0} hc=0 ht=0 ah=${l > 0 ? 1 : 0} ac=0 an=0 at=0`));
    }
    return out;
};
const swing = (t, sbk, cl0 = sbk ? -30 : 20) => leash(t, 'swing', `pid=1 aid=1 tgt=hero:6 ph=act hx=0 hy=0 sx=0 sy=0 cl0=${cl0} wk0=0 ${base} bw=13 mb=135 ebd=${sbk} sbk=${sbk}`);
const jobHarass = (t, phase, why) => line(t, `job pid=1 job=harass aid=1 phase=${phase} why=${why} host=17 tgt=hero:6`);
const choice = (t, f) => line(t, `choice pid=1 kind=${f}`);

test('leash_harm: swings split by sbk, and the HP lost in the 5 s after a would-be harass exit, per arm', () => {
    const s = arms({
        lh1_A_on_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'), line(0, 'bot pid=6 hero=foe team=3 pos=1'),
            ...hp({ 11: 20, 22: 5 }),
            swing(10, 1), swing(12, 0), swing(14, 0, -10),
            choice(20, 'harass_exit go=0 want=1 why=off src=shadow aid=1'),
        ],
        lh1_A_off_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'), line(0, 'bot pid=6 hero=foe team=3 pos=1'),
            ...hp({ 21: 20 }),
            choice(20, 'harass_exit go=0 want=1 why=off src=shadow aid=1'),
        ],
    });
    const out = s.query(read('leash_harm'), { lbl: '%lh1%' });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.arm, r.use, r.cell, r.n, r.harmed, r.loss_pts]), [
        ['off', 'exit', 'would', 1, 1, 20],
        ['on', 'exit', 'would', 1, 0, 5],
        ['on', 'swing', 'clear', 1, 0, 0],
        ['on', 'swing', 'inside', 1, 0, 0],
        ['on', 'swing', 'sbk', 1, 1, 20],
    ]);
});

test('leash_exit: per arm the starts, the would-be exits and the would-be refusals', () => {
    const s = arms({
        le1_A_on_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'),
            jobHarass(10, 'start', 'go'), jobHarass(20, 'start', 'go'), jobHarass(30, 'start', 'go'), jobHarass(40, 'start', 'go'),
            choice(12, 'harass_exit go=0 want=1 why=off src=shadow aid=1'),
            choice(15, 'harass go=0 want=1 why=closing src=shadow hep=6'), choice(16, 'harass go=0 want=1 why=closing src=shadow hep=6'),
            choice(25, 'harass go=0 want=1 why=off src=shadow hep=6'),
        ],
        le1_A_off_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'),
            jobHarass(10, 'start', 'go'), jobHarass(20, 'start', 'go'),
        ],
    });
    const out = s.query(read('leash_exit'), { lbl: '%le1%', until: null });
    s.db.close();
    assert.deepStrictEqual(out.map((r) => [r.arm, r.starts, r.would_exit, r.would_refuse, r.would_exit_per_start, r.would_refuse_per_start]), [
        ['off', 2, 0, 0, 0, 0],
        ['on', 4, 1, 2, 0.25, 0.5],
    ]);
});

test('exit_hits: one row per would-be exit and refusal with the detail and whether a hero hit ours in 3 s; grouped by cdur, lure, ein and position', () => {
    const d = (cdur, lure, ein, epos) => `cdur=${cdur} lure=${lure} ein=${ein} epos=${epos} eat=me`;
    const s = arms({
        eh1_A_on_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'),
            // a hit 2 s after the first exit (20 points), none after the second, a hit 4 s after the refusal
            ...hp({ 12: 20, 34: 20 }),
            choice(10, `harass_exit go=0 want=1 why=off src=shadow ${d(0.6, 0, 1, 2)}`),
            choice(20, `harass_exit go=0 want=1 why=off src=shadow ${d(0.5, 0, 1, 2)}`),
            choice(30, `harass go=0 want=1 why=closing src=shadow hep=6 ${d(1.4, 1, 0, 5)}`),
        ],
        eh1_A_off_1: [
            line(0, 'bot pid=1 hero=ranged team=2 pos=2'),
            ...hp({}),
            choice(10, `harass_exit go=0 want=1 why=off src=shadow ${d(0.2, 0, 0, 4)}`),
        ],
    });
    const rows = s.query(read('exit_hits'), { lbl: '%eh1%', grp: 0 });
    assert.deepStrictEqual(rows.map((r) => [r.arm, r.kind, r.t, r.cband, r.pos, r.hit3, r.hl5]), [
        ['off', 'exit', 10, '0-0.4', 'support', 0, 0],
        ['on', 'exit', 10, '0.4-1', 'core', 1, 20],
        ['on', 'exit', 20, '0.4-1', 'core', 0, 0],
        ['on', 'refusal', 30, '1+', 'support', 0, 20],
    ]);
    const g = s.query(read('exit_hits'), { lbl: '%eh1%', grp: 1 });
    s.db.close();
    assert.deepStrictEqual(g.map((r) => [r.arm, r.kind, r.cband, r.lure, r.ein, r.pos, r.n, r.hit3, r.hl5, r.harmed]), [
        ['off', 'exit', '0-0.4', 0, 0, 'support', 1, 0, 0, 0],
        ['on', 'exit', '0.4-1', 0, 1, 'core', 2, 1, 10, 1],
        ['on', 'refusal', '1+', 1, 0, 'support', 1, 0, 20, 1],
    ]);
});

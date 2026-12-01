'use strict';
// The creep row's live approaches (queries/approach_attempts.sql, approach_attempts_summary.sql, fragment creep_approach_rows). A synthetic game: Radiant sniper (pid 2, pos 2)
// with a snapshot a second and Radiant pos 1 (pid 4) with none:
//   P1 100  cid 1 begins, handed at 101.2 (aps 1.2), the row ends ok; the creep dies 102 to pid 2          ae handed, fate row, hp 600 > 590
//   P2 120  cid 2 begins, ends far at 120.8 (aps 0.8); dies 124 to pid 3 (a mate)                          ae far, fate mate
//   P3 140  cid 3 begins, cut by attack at 141.5; the creep dies 144 to pid 2 (not by an attempt)         ae cut:attack, fate self, hit by a hero in the window
//   P4 160  cid 4 begins and the log ends: no closing line                                                  ae open
//   P5 180  cid 5 (pid 4, pos 1) begins, handed at 181 (aps 1.0), the row ends taken_by_other; denied 183  ae handed, fate denied
//   P6 200  cid 6 begins, refused:race at 200.6 (aps 0.6); dies 202 to pid 2; the hero dies at 203.5       ae refused:race, died5
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const snap = (t, o = {}) => line(t, `snap pid=${o.pid ?? 2} x=0 y=0 alive=${o.alive ?? 1} hp=90 hv=${o.hv ?? 600} deaths=${o.deaths ?? 0} mode=laning${o.hit ? ' hit=1' : ''}${o.hc ? ' hc=1' : ''}`);
const begin = (t, pid, aid, cid, hold) => line(t, `job pid=${pid} aid=${aid} job=creep k=lh phase=approach why=trigger hold=soft host=17 cid=${cid} gd=1 gn=2.4 apg=${hold} hp0=600`);
const aend = (t, pid, aid, cid, why, aps, hp1 = 600) => line(t, `job pid=${pid} aid=${aid} job=creep k=lh phase=approach_end why=${why} hold=soft host=17 cid=${cid} aps=${aps} tk=0 tks=0 hp0=600 hp1=${hp1}`);
const start = (t, pid, aid, cid, aps) => line(t, `job pid=${pid} aid=${aid} job=creep k=lh phase=start why=trigger host=17 cid=${cid} gw=0.5 gd=1.2 rng=150 aps=${aps}`);
const end = (t, pid, aid, cid, why, hp1) => line(t, `job pid=${pid} aid=${aid} job=creep k=lh phase=end why=${why} host=17 cid=${cid} aps=1 tin=0.3 sw=1 hp0=600 hp1=${hp1}`);
const death = (t, cid, by) => line(t, `creep_death team=2 kind=melee x=0 y=0 hp=0.05 by=${by} tw=0 cid=${cid} p2d=500 p2r=150 p2t=0 p2a=0.3 p1d=500 p1r=150 p1t=0 p1a=0.3`);

function gameLines() {
    const out = [line(-90, 'bot pid=2 hero=sniper team=2 pos=2'), line(-90, 'bot pid=3 hero=lion team=2 pos=4'), line(-90, 'bot pid=4 hero=axe team=2 pos=1')];
    for (let t = 90; t <= 220; t++) out.push(snap(t, { deaths: t >= 204 ? 1 : 0 }));
    const over = (t, o) => { const i = out.findIndex(l => l.startsWith(`[HEV] t=${t.toFixed(3)} ev=snap`)); out[i] = snap(t, o); };
    over(141, { hv: 560, hit: true });
    over(142, { hv: 560, hit: true });
    over(203, { hv: 100 });
    out.push(
        begin(100, 2, 1, 1, 1.1), start(101.2, 2, 1, 1, 1.2), end(102, 2, 1, 1, 'ok', 590), death(102, 1, '2'),
        begin(120, 2, 2, 2, 0.9), aend(120.8, 2, 2, 2, 'far', 0.8), death(124, 2, '3'),
        begin(140, 2, 3, 3, 1.0), aend(141.5, 2, 3, 3, 'cut:attack', 1.5, 560), death(144, 3, '2'),
        begin(160, 2, 4, 4, 1.0),
        begin(180, 4, 1, 5, 0.9), start(181, 4, 1, 5, 1.0), end(182, 4, 1, 5, 'taken_by_other', 600), death(183, 5, 'deny'),
        begin(200, 2, 5, 6, 0.8), aend(200.6, 2, 5, 6, 'refused:race', 0.6), death(202, 6, '2'),
        line(203.5, 'death pid=2 killer=0 x=0 y=0'),
    );
    return out;
}

function load(lines = gameLines(), name = 'pa_A_on_1') {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-approach-attempts-'));
    const file = path.join(dir, `2026-12-02T00-00-00-${name}.log`);
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sqlOf = (name) => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');
const like = '%pa_A_on_1%';

test('approach_attempts: one row per approach with how it ended, the seconds held and who got the creep', () => {
    const rows = load().query(sqlOf('approach_attempts'), { like }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.pid, r.pos, r.aid, r.cid, r.ae, r.handed, r.aps, r.fate]), [
        [2, 2, 1, 1, 'handed', 1, 1.2, 'row'],
        [2, 2, 2, 2, 'far', 0, 0.8, 'mate'],
        [2, 2, 3, 3, 'cut:attack', 0, 1.5, 'self'],
        [2, 2, 4, 4, 'open', 0, null, 'nobody'],
        [2, 2, 5, 6, 'refused:race', 0, 0.6, 'self'],
        [4, 1, 1, 5, 'handed', 1, 1.0, 'denied'],
    ].sort((a, b) => a[0] - b[0] || a[2] - b[2]));
});

test('approach_attempts: a handed approach carries the attempt\'s own end and its HP lost; the hero\'s HP lost to heroes and its death come from the snapshots and deaths', () => {
    const rows = load().query(sqlOf('approach_attempts'), { like }).map(r => ({ ...r }));
    const by = Object.fromEntries(rows.filter(r => r.pid === 2).map(r => [r.aid, r]));
    assert.strictEqual(by[1].why, 'ok');
    assert.strictEqual(by[1].hplost, 10, '600 at the begin, 590 at the attempt\'s end');
    assert.strictEqual(by[3].hplost, 40, 'an unhanded one reads the approach_end line\'s HP');
    assert.strictEqual(by[3].hurt_h, 1, 'the snapshot at 141 is in the window, the one at 142 is after the cut');
    assert.strictEqual(by[1].hurt_h, 0);
    assert.strictEqual(by[5].died5, 1, 'the hero died 3 s after the approach ended');
    assert.strictEqual(by[2].died5, 0);
});

test('approach_attempts_summary: per arm and position, the ends, the fates and the seconds held', () => {
    const rows = load().query(sqlOf('approach_attempts_summary'), { like }).map(r => ({ ...r }));
    const p2 = rows.find(r => r.pos === 2);
    assert.deepStrictEqual([p2.n, p2.handed, p2.e_far, p2.e_cut, p2.e_refused, p2.e_open, p2.e_gone, p2.e_claimed], [5, 1, 1, 1, 1, 1, 0, 0]);
    assert.deepStrictEqual([p2.f_row, p2.f_self, p2.f_mate, p2.f_nobody, p2.h_row, p2.h_self], [1, 2, 1, 1, 1, 0]);
    assert.deepStrictEqual([p2.aps_q1, p2.aps_med, p2.aps_q3], [0.6, 1.0, 1.5]);
    assert.strictEqual(p2.died5, 1);
    const p1 = rows.find(r => r.pos === 1);
    assert.deepStrictEqual([p1.n, p1.handed, p1.f_denied, p1.h_denied, p1.aps_med], [1, 1, 1, 1, 1]);
});

test('approach_shadow: a go with the switch on (`why=on`) is a go, the same bucket as `off`', () => {
    const lines = [line(-90, 'bot pid=2 hero=sniper team=2 pos=2'), line(100, 'choice pid=2 kind=approach go=1 want=1 why=on src=shadow lane=3 slot=100 cid=1 ck=m appn=1 appatk=none appx=300 appy=-5000 appdue=101 appdies=103 appwalk=2 appgo=0.8 appcl=400 mode=laning hpp=1'),
        line(102, 'creep_death team=2 kind=melee x=0 y=0 hp=0.05 by=2 tw=0 cid=1 p2d=500 p2r=550 p2t=0 p2a=0.3')];
    const rows = load(lines, 'pa_B_on_1').query(sqlOf('approach_shadow'), { like: '%pa_B_on_1%' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.cid, r.why, r.go]), [[1, 'off', 1]]);
});

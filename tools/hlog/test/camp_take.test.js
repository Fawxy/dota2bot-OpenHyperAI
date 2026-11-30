'use strict';
// The camp take shadow's views (queries/camp_take.sql, camp_take_windows.sql, fragment camp_take_rows). A synthetic game: Radiant sniper (pid 0,
// pos 1) with snapshots every few seconds and camptake lines for camp 1 (weak at 120, go at 130, quiet at 200, go again at 300 with no
// snapshot after it) and camp 2 (far at 130); Dire zuus (pid 5, pos 2) has no line.
//   go at 130, away 20: the last snapshot at or before is 125 (nw 1100, lh 12), the first at or after 150 is 152 (nw 1160, lh 14): d_nw 60, d_lh 2, span 27
//   go at 300: the log's last snapshot is 152, none at or after 320: no earn
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const snap = (t, nw, lh) => line(t, `snap pid=0 x=0 y=0 alive=1 hp=90 nw=${nw} lh=${lh}`);
const take = (t, camp, go, why, o = {}) => line(t, `choice pid=0 kind=camptake go=${go} want=${go} why=${why} src=shadow lane=3 slot=${t} ctidx=${camp} cttype=small ctteam=2 ` +
    `ctdist=${o.dist ?? 1265} ctn=${o.n ?? 6} ctsrc=rules ctage=0 ctstrong=${(o.n ?? 6) >= 6 ? 1 : 0} ctnear=1 ctsecs=10 ctphp=0.15 ctwalk=6 ctaway=${o.away ?? 20} ctgold=17.5 ` +
    `ctpay=${o.pay ?? 105} ctmn=${o.mn ?? 0} ctmg=${o.mg ?? 0} ctfc=1 cthz=20 cthpg=26 ctnet=${o.net ?? 79} cthp=1 ctq=0${o.go1 === undefined ? '' : ` ctgo1=${o.go1} ctwhy1=${o.go1 ? 'ok' : 'price'}`}`);

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-camp-take-'));
    const file = path.join(dir, '2026-12-01T00-00-00-ct_A_off_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    const lines = [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=1'),
        line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        snap(100, 1000, 10), snap(125, 1100, 12), snap(152, 1160, 14),
        take(120, 1, 0, 'weak', { n: 3, pay: 53, net: -11 }),
        take(130, 1, 1, 'off', { net: 70 }),
        take(130, 2, 0, 'far', { dist: 2200, n: 6 }),
        take(200, 1, 0, 'quiet'),
        take(300, 1, 1, 'off', { away: 20, net: 60 }),
        take(126, 3, 0, 'weak', { n: 3, go1: 1, net: 40, pay: 53 }),
    ];
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sqlOf = (name) => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');
const like = '%ct_A_off_1%';

test('camp_take_windows: a go earns what its own snapshots show over its away, and none where the log ends', () => {
    const rows = load().query(sqlOf('camp_take_windows'), { like }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.pid, r.team, r.pos, r.t, r.camp, r.away, r.take, r.held, r.d_nw, r.d_lh, r.lh_g, r.span, r.gap_lh, r.gap_nw]), [
        [0, 2, 1, 130, 1, 20, 79, 70, 60, 2, 79, 27, 0, 19],
        [0, 2, 1, 300, 1, 20, 79, null, null, null, null, null, null, null],
    ]);
});

test('camp_take: per hero-game counts of camps, lines and each why, and the earn over the go windows that have one', () => {
    const rows = load().query(sqlOf('camp_take'), { like }).map(r => ({ ...r }));
    assert.strictEqual(rows.length, 1);
    const r = rows[0];
    assert.deepStrictEqual([r.pos, r.hero_games, r.camps, r.lines, r.stacked, r.go, r.w_weak, r.w_far, r.w_quiet, r.w_hp, r.w_price, r.earn_nw, r.earn_lh, r.earn_lhg, r.take, r.n_earn],
        [1, 1, 3, 6, 4, 2, 2, 1, 1, 0, 0, 60, 2, 79, 79, 1]);
    assert.strictEqual(r.net, 65);
});

test('camp_take: by=game gives a row per game and team', () => {
    const rows = load().query(sqlOf('camp_take'), { like, by: 'game' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.team, r.pos]), [[2, 1]]);
});

test('camp_take: win=go1 defines the windows by the stack-free answer, so a build with no stacks has rows', () => {
    const rows = load().query(sqlOf('camp_take_windows'), { like, win: 'go1' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.camp, r.t, r.go, r.go1, r.d_nw]), [[3, 126, 0, 1, 60]]);
    const sum = load().query(sqlOf('camp_take'), { like, win: 'go1' }).map(r => ({ ...r }))[0];
    assert.deepStrictEqual([sum.go1, sum.n_earn, sum.earn_nw, sum.w1_price], [1, 1, 60, 0]);
});

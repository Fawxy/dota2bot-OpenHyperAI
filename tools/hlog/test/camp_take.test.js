'use strict';
// The camp take shadow's views (queries/camp_take.sql, camp_take_windows.sql, fragment camp_take_rows). A synthetic game: Radiant sniper (pid 0,
// pos 1) with snapshots every few seconds and camptake lines for camp 4 (a wave of ours at it: wave go at 135, quiet at 160) and camp 5 (no wave); camp 1 (weak at 120, go at 130, quiet at 200, go again at 300 with no
// snapshot after it) and camp 2 (far at 130); Dire zuus (pid 5, pos 2) has no line.
//   go at 130, away 20: the last snapshot at or before is 125 (nw 1100, lh 12), the first at or after 150 is 152 (nw 1160, lh 14): d_nw 60, d_lh 2, span 27
//   wave go at 135, wavy away 14: the last snapshot at or before is 125 (nw 1100, lh 12), the first at or after 149 is 152 (nw 1160, lh 14)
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
    `ctpay=${o.pay ?? 105} ctmn=${o.mn ?? 0} ctmg=${o.mg ?? 0} ctfc=1 cthz=20 cthpg=26 ctnet=${o.net ?? 79} cthp=1 ctq=0${o.go1 === undefined ? '' : ` ctgo1=${o.go1} ctwhy1=${o.go1 ? 'ok' : 'price'}`}` +
    `${o.gow === undefined ? '' : ` ctwv=${o.wv ?? 2} ctwe=${o.we ?? 0}${o.pull ? ` ctpull=${o.pull}` : ''} ctgow=${o.gow} ctwhyw=${o.gow ? 'ok' : (o.whyw ?? 'nowave')} ctnetw=${o.netw ?? 50} ctpayw=${o.payw ?? 63} cthpgw=${o.hpgw ?? 13} ctawayw=${o.awayw ?? 14} ctmgw=${o.mgw ?? 0}`}`);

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
        take(135, 4, 0, 'weak', { n: 3, gow: 1, wv: 3, we: 1, pull: 'pull', payw: 63, hpgw: 13, awayw: 14, netw: 50 }),
        take(160, 4, 0, 'weak', { n: 3, gow: 0, wv: 2, whyw: 'quiet' }),
        take(170, 5, 0, 'weak', { n: 3, gow: 0, wv: 0 }),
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
        [1, 1, 5, 9, 4, 2, 5, 1, 1, 0, 0, 60, 2, 79, 79, 1]);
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

test('camp_take_windows: win=wave takes the wave go lines, priced at the wave pay and away, earned over the wave away', () => {
    const rows = load().query(sqlOf('camp_take_windows'), { like, win: 'wave' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.camp, r.t, r.go, r.gow, r.wv, r.we, r.pull, r.away, r.pay, r.hp_g, r.take, r.net, r.d_nw, r.d_lh, r.span, r.gap_nw]),
        [[4, 135, 0, 1, 3, 1, 'pull', 14, 63, 13, 50, 50, 60, 2, 27, -10]]);
});

test('camp_take: win=wave counts the wave windows, the camps priced with a wave and the refusals by ctwhyw', () => {
    const r = load().query(sqlOf('camp_take'), { like, win: 'wave' }).map(r => ({ ...r }))[0];
    assert.deepStrictEqual([r.wave_camps, r.wave_lines, r.gow, r.ww_quiet, r.ww_pull, r.away, r.take, r.net, r.n_earn, r.earn_nw],
        [1, 2, 1, 1, 1, 14, 50, 50, 1, 60]);
    const plain = load().query(sqlOf('camp_take'), { like }).map(r => ({ ...r }))[0];
    assert.strictEqual(plain.gow, 1);
});

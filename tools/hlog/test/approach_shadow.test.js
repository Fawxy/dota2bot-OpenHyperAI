'use strict';
// The core's approach shadow's views (queries/approach_shadow.sql, approach_summary.sql, fragment approach_rows). A synthetic game: Radiant sniper (pid 2, pos 2)
// with a snapshot a second, and a Radiant pos 4 support (pid 3) that has no line. The shadow's lines (`ev=choice kind=approach`) and the creeps' deaths:
//   A1 100  cid 1 go (hold 0.8, due 101, dies 103); dies 102 to pid 2 and the creep row ended ok on it           fate row,  due_err 1
//   A2 120  cid 2 far, then at 121 go (hold 1.2, due 121); dies 123 to pid 3: starts at its first go line, 121      fate mate, due_err 2
//   A3 140  cid 3 go (hold 0.5, due 141), the hero's line goes to none at 141; dies 144 to pid 2, no attempt      fate self, window to the death
//   A4 160  cid 4 claimed; dies 163 denied                                                                          fate denied
//   A5 180  cid 5 danger; dies 183 to a tower                                                                       fate nobody
//   A6 200  cid 6 go, none, far, go (a creep that flickers is one approach); dies 205 to pid 2                      one row, hold from the first go line
//   A7 210  cid 7 far only; dies 212                                                                                why far
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const snap = (t, o = {}) => line(t, `snap pid=2 x=0 y=0 alive=1 hp=90 hv=${o.hv ?? 600} mode=${o.mode ?? 'laning'}${o.tid ? ` tid=${o.tid}` : ''}${o.hc ? ' hc=1' : ''}${o.hit ? ' hit=1' : ''}`);
const ap = (t, cid, go, why, o = {}) => line(t, `choice pid=2 kind=approach go=${go} want=${go} why=${why} src=shadow lane=3 slot=${t}` +
    (cid === undefined ? '' : ` cid=${cid} ck=m appn=${o.n ?? 1} appatk=${o.atk ?? 'none'} appx=${o.x ?? 300} appy=-5000 appdue=${o.due} appdies=${o.dies ?? -1} appwalk=${o.walk ?? 2}${o.hold === undefined ? '' : ` appgo=${o.hold}`} appcl=400`) +
    ' mode=laning hpp=1');
const jobStart = (t, cid) => line(t, `job pid=2 job=creep phase=start why=trigger host=17 cid=${cid} gw=0.5 gd=1.2 rng=550`);
const jobEnd = (t, cid, why) => line(t, `job pid=2 job=creep phase=end why=${why} host=17 cid=${cid} tin=0.3 sw=1 hp0=600 hp1=600`);
const death = (t, cid, by) => line(t, `creep_death team=2 kind=melee x=0 y=0 hp=0.05 by=${by} tw=0 cid=${cid} p2d=500 p2r=550 p2t=0 p2a=0.3`);

function gameLines() {
    const out = [line(-90, 'bot pid=2 hero=sniper team=2 pos=2'), line(-90, 'bot pid=3 hero=lion team=2 pos=4')];
    for (let t = 90; t <= 220; t++) out.push(snap(t));
    const over = (t, o) => { const i = out.findIndex(l => l.startsWith(`[HEV] t=${t.toFixed(3)} ev=snap`)); out[i] = snap(t, o); };
    over(100, { tid: 'u1', hv: 600 });
    over(101, { tid: 'u1', hv: 590, hc: true });
    over(120, { tid: 'h5', hv: 600 });
    over(121, { tid: 'h5', hv: 590, hit: true });
    over(122, { hv: 560, hit: true });
    over(140, { tid: 'u3', mode: 'attack' });
    out.push(
        ap(100, 1, 1, 'off', { due: 101, dies: 103, hold: 0.8 }), jobStart(100.5, 1), jobEnd(101.9, 1, 'ok'), death(102, 1, '2'),
        ap(120, 2, 0, 'far', { due: 121, dies: 124, walk: 4 }), ap(121, 2, 1, 'off', { due: 121, dies: 124, hold: 1.2 }), death(123, 2, '3'),
        ap(140, 3, 1, 'off', { due: 141, dies: 143, hold: 0.5 }), ap(141, undefined, 0, 'none'), death(144, 3, '2'),
        ap(160, 4, 0, 'claimed', { due: 161 }), death(163, 4, 'deny'),
        ap(180, 5, 0, 'danger', { due: 181, hold: 0.9 }), death(183, 5, 'none'),
        ap(200, 6, 1, 'off', { due: 201, dies: 203, hold: 1.0 }), ap(201, undefined, 0, 'none'), ap(202, 6, 0, 'far', { due: 201 }), ap(203, 6, 1, 'off', { due: 203, hold: 0.4 }), death(205, 6, '2'),
        ap(210, 7, 0, 'far', { due: 211 }), death(212, 7, 'none'),
    );
    return out;
}

function load(lines = gameLines(), name = 'ap_A_on_1') {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-approach-'));
    const file = path.join(dir, `2026-12-01T00-00-00-${name}.log`);
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sqlOf = (name) => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');
const like = '%ap_A_on_1%';

test('approach_shadow: one row per hero and creep, from its first go line to its death, whatever far and none lines come between', () => {
    const rows = load().query(sqlOf('approach_shadow'), { like }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.pid, r.pos, r.cid, r.t0, r.t1, r.why, r.go, r.nlines, r.hold]), [
        [2, 2, 1, 100, 102, 'off', 1, 1, 0.8],
        [2, 2, 2, 121, 123, 'off', 1, 2, 1.2],
        [2, 2, 3, 140, 144, 'off', 1, 1, 0.5],
        [2, 2, 4, 160, 163, 'claimed', 0, 1, null],
        [2, 2, 5, 180, 183, 'danger', 0, 1, 0.9],
        [2, 2, 6, 200, 205, 'off', 1, 3, 1.0],
        [2, 2, 7, 210, 212, 'far', 0, 1, null],
    ]);
});

test('approach_shadow: the fate by who was paid, and the forecast error at the start', () => {
    const rows = load().query(sqlOf('approach_shadow'), { like }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.cid, r.fate, r.death_t, r.due_t, r.due_err, r.dies_err]), [
        [1, 'row', 102, 101, 1, -1],
        [2, 'mate', 123, 121, 2, -1],
        [3, 'self', 144, 141, 3, 1],
        [4, 'denied', 163, 161, 2, null],
        [5, 'nobody', 183, 181, 2, null],
        [6, 'self', 205, 201, 4, 2],
        [7, 'nobody', 212, 211, 1, null],
    ]);
});

test('approach_shadow: what stock did over the window, from the hero\'s snapshots', () => {
    const rows = load().query(sqlOf('approach_shadow'), { like }).map(r => ({ ...r }));
    const by = Object.fromEntries(rows.map(r => [r.cid, r]));
    assert.deepStrictEqual([by[1].snaps, by[1].s_creep, by[1].s_this, by[1].hp_lost, by[1].c_hits], [2, 2, 2, 10, 1]);
    assert.deepStrictEqual([by[2].snaps, by[2].s_hero, by[2].s_none, by[2].hp_lost, by[2].h_hits], [2, 1, 1, 30, 2], 'the window starts at the first go line, not the far line before it');
    assert.deepStrictEqual([by[3].snaps, by[3].s_creep, by[3].s_none, by[3].s_attack], [4, 1, 3, 1], 'a none line between does not end the window');
});

test('approach_summary: per hero-game counts by why, the hold quartiles, the fates and the forecast error over the go approaches', () => {
    const rows = load().query(sqlOf('approach_summary'), { like }).map(r => ({ ...r }));
    assert.strictEqual(rows.length, 1, 'the support has no line, so no row');
    const r = rows[0];
    assert.deepStrictEqual([r.pos, r.hero_games, r.n, r.w_off, r.w_danger, r.w_far, r.w_claimed], [2, 1, 7, 4, 1, 1, 1]);
    assert.deepStrictEqual([r.hold_q1, r.hold_med, r.hold_q3], [0.5, 0.9, 1.2]);
    assert.deepStrictEqual([r.f_row, r.f_self, r.f_mate, r.f_denied, r.f_nobody, r.got, r.ungot], [1, 2, 1, 0, 0, 0.75, 0.25]);
    assert.deepStrictEqual([r.err_q1, r.err_med, r.err_q3], [1, 2.5, 4]);
    assert.deepStrictEqual([r.st_creep, r.st_hero, r.st_none, r.st_this, r.c_hit, r.h_hit, r.hp_lost], [0.23, 0.08, 0.69, 0.23, 0.08, 0.15, 10]);
});

test('approach_summary: all=1 reads the stock columns over every approach, by=game a row per game and team', () => {
    const store = load();
    const all = store.query(sqlOf('approach_summary'), { like, all: '1' }).map(r => ({ ...r }))[0];
    assert.strictEqual(all.w_off, 4, 'the counts by why do not change');
    assert.notStrictEqual(all.st_creep, 0.23, 'the stock shares now include the claimed and danger windows');
    const game = store.query(sqlOf('approach_summary'), { like, by: 'game' }).map(r => ({ ...r }));
    assert.deepStrictEqual(game.map(r => [r.team, r.pos]), [[2, 2]]);
});

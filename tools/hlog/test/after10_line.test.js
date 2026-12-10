'use strict';
// Query after10_line: the phase 1a line per team-game, its guards, and NULL where the creep log does not cover the window. Window 600 to 800.
// Game 1 (set CreepDeathUntil=1000): Radiant sniper (pid 0, pos 2, range 550), lion (pid 1, pos 5, range 600), Dire zuus (pid 5, pos 2, range
// 500). Dire's creeps, at (0, 0) unless said (Radiant's `theirs`):
//   A 610 ranged   sniper's last hit, sniper 400 away                    in
//   B 620 melee    nobody; no Radiant snapshot within 1.5 s              none
//   C 630 melee    zuus denies it; sniper 1,200 away                      r1500 (no last hit)
//   D 640 melee    lion's last hit, lion 1,000 away, sniper 3,000          r1500, no core within 1,500
//   E 650 melee    sniper's last hit at (100, 100), sniper 806 away       r300
//   F 660 melee    nobody, sniper 400 away                                in
//   G 800, H 599   at `until` and before `from`
// Dire's: one Radiant creep (cid 6) zuus last-hits at 650. Neutrals: sniper's at 700, zuus's at 710, one nobody took at 720, and the sniper's
// at 800 and 590. Last hits: sniper 10 at 599.5 and 14 at 799.5 (a snapshot after `until` says 99), lion 2 and 3, zuus 20 and 26.
// Deaths: sniper at 750 (the last snapshot before a gap); lion at 570; zuus at 801 (its rise logged at 845).
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const seen = (cid, type, team = 3) => line(60, `unit_seen team=${team} cid=${cid} kind=lane type=${type} lane=mid x=0 y=0`);
const gone = (t, team, cid, by = 'none', x = 0, y = 0) => line(t, `unit_gone team=${team} cid=${cid} x=${x} y=${y} hp=0.1 by=${by}`);
const taker = (t, team, cid, by, kind, x = 0, y = 0) => line(t, `creep_death team=${team} kind=${kind} x=${x} y=${y} hp=0.05 by=${by} tw=0 cid=${cid}`);
const snap = (t, pid, x, { lh = 0, deaths = 0, ar = 550, kills = 0, as, nw = 0 } = {}) =>
    line(t, `snap pid=${pid} x=${x} y=0 alive=1 hp=90 ar=${ar} lh=${lh} deaths=${deaths} kills=${kills} nw=${nw}${as === undefined ? '' : ` as=${as}`}`);
const nSeen = (team, cid, y) => line(60, `unit_seen team=${team} cid=${cid} kind=neutral type=npc_dota_neutral_x camp=3 x=${team * 1000} y=${y}`);
const nGone = (t, team, cid, y, by) => line(t, `unit_gone team=${team} cid=${cid} x=${team * 1000} y=${y} hp=0 by=${by}`);

function game1() {
    const dire = [[1, 'ranged'], [2, 'melee'], [3, 'melee'], [4, 'melee'], [5, 'melee'], [7, 'melee'], [8, 'melee'], [9, 'melee']];
    return [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=2'), line(-90, 'bot pid=1 hero=lion team=2 pos=5'), line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        ...dire.map(([c, k]) => seen(c, `npc_dota_creep_badguys_${k}`)), seen(6, 'npc_dota_creep_goodguys_ranged', 2),
        gone(610, 3, 1), taker(610, 2, 41, 0, 'ranged'),
        gone(620, 3, 2),
        gone(630, 3, 3, 5), taker(630, 2, 43, 'none', 'melee'),
        gone(640, 3, 4), taker(640, 2, 44, 1, 'melee'),
        gone(650, 3, 5, 'none', 100, 100), taker(650, 2, 45, 0, 'melee', 100, 100),
        gone(660, 3, 7),
        gone(800, 3, 8), taker(800, 2, 48, 0, 'melee'), gone(599, 3, 9), taker(599, 2, 49, 0, 'melee'),
        gone(650, 2, 6), taker(650, 3, 46, 5, 'ranged'),
        nSeen(2, 100, 3000), nGone(700, 2, 100, 3000, 0), nSeen(2, 101, 3600), nGone(720, 2, 101, 3600, 'none'),
        nSeen(2, 102, 4200), nGone(800, 2, 102, 4200, 0), nSeen(2, 103, 4800), nGone(590, 2, 103, 4800, 0), nSeen(3, 100, 3000), nGone(710, 3, 100, 3000, 5),
        line(700, 'building_fall team=2 id=1 kind=tower tier=1'), line(590, 'building_fall team=3 id=2 kind=tower tier=1'), line(800, 'building_fall team=3 id=3 kind=tower tier=2'),
        snap(599.5, 0, -5000, { lh: 10 }), snap(609.5, 0, -400, { lh: 10 }), snap(610.5, 0, -400, { lh: 11 }),
        snap(629.5, 0, -1200, { lh: 11 }), snap(630.5, 0, -1200, { lh: 11 }), snap(639.5, 0, -3000, { lh: 11 }), snap(640.5, 0, -3000, { lh: 11 }),
        snap(649.5, 0, -700, { lh: 11 }), snap(650.5, 0, -700, { lh: 12 }), snap(659.5, 0, -400, { lh: 12 }), snap(660.5, 0, -400, { lh: 12 }),
        snap(699.5, 0, -400, { lh: 12 }), snap(700.5, 0, -400, { lh: 13 }), snap(750, 0, -400, { lh: 13 }),
        snap(790, 0, -6000, { lh: 13, deaths: 1 }), snap(799.5, 0, -6000, { lh: 14, deaths: 1 }), snap(810, 0, -6000, { lh: 99, deaths: 1 }), snap(845, 0, -6000, { lh: 99, deaths: 1 }),
        snap(570, 1, -6000, { lh: 2, ar: 600 }), snap(595, 1, -6000, { lh: 2, deaths: 1, ar: 600 }),
        snap(639.5, 1, -1000, { lh: 2, deaths: 1, ar: 600 }), snap(640.5, 1, -1000, { lh: 3, deaths: 1, ar: 600 }), snap(780, 1, -6000, { lh: 3, deaths: 1, ar: 600 }), snap(845, 1, -6000, { lh: 3, deaths: 1, ar: 600 }),
        snap(599.5, 5, 3000, { lh: 20, ar: 500 }), snap(649.5, 5, 300, { lh: 20, ar: 500 }), snap(650.5, 5, 300, { lh: 21, ar: 500 }),
        snap(709.5, 5, 3000, { lh: 21, ar: 500 }), snap(710.5, 5, 3000, { lh: 22, ar: 500 }), snap(799.5, 5, 3000, { lh: 26, ar: 500 }),
        snap(801, 5, 3000, { lh: 26, ar: 500 }), snap(845, 5, 3000, { lh: 40, deaths: 1, ar: 500 }),
    ];
}

function game2() {
    return [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=2'), line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        seen(1, 'npc_dota_creep_badguys_ranged'), gone(610, 3, 1), taker(610, 2, 41, 0, 'ranged'),
        snap(599.5, 0, -5000, { lh: 10 }), snap(609.5, 0, -400, { lh: 10 }), snap(610.5, 0, -400, { lh: 11 }), snap(799.5, 0, -400, { lh: 14 }),
        snap(599.5, 5, 3000, { ar: 500 }), snap(799.5, 5, 3000, { ar: 500 }),
    ];
}

// Game 3, a host arm: no `set` on its start line, and its creep log ran on (a creep dies at 790, past the default 720). Sniper (pos 2) has 1
// kill, 0 assists and 5,000 net worth at 599.5, then 3, 2 and 6,500 by 799.5 (and 9 kills after `until`); lion (pos 5) 1 assist and 2,000,
// then 4 and 2,400. Lion's two camp trips left at 650 (cleared, 3 last hits) and 700 (cut, from a lane front); sniper's left at 590.
function game3() {
    const trip = (t, pid, left, why, orig, kills) => line(t, `camp_trip pid=${pid} left=${left} why=${why} orig=${orig} kills=${kills}`);
    return [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=2'), line(-90, 'bot pid=1 hero=lion team=2 pos=5'), line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        seen(1, 'npc_dota_creep_badguys_ranged'), gone(790, 3, 1), taker(790, 2, 41, 0, 'ranged'),
        trip(665, 1, 650, 'cleared', 'off', 3), trip(712, 1, 700, 'cut', 'lane', 0), trip(605, 0, 590, 'cleared', 'off', 2),
        snap(599.5, 0, -400, { lh: 10, kills: 1, as: 0, nw: 5000 }), snap(789.5, 0, -400, { lh: 10, kills: 3, as: 2, nw: 6400 }), snap(790.5, 0, -400, { lh: 11, kills: 3, as: 2, nw: 6450 }),
        snap(799.5, 0, -400, { lh: 11, kills: 3, as: 2, nw: 6500 }), snap(805, 0, -400, { lh: 11, kills: 9, as: 2, nw: 9000 }),
        snap(599.5, 1, -6000, { ar: 600, as: 1, nw: 2000 }), snap(799.5, 1, -6000, { ar: 600, as: 4, nw: 2400 }),
        snap(599.5, 5, 3000, { ar: 500, as: 0 }), snap(799.5, 5, 3000, { ar: 500, as: 0 }),
    ];
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-after10-'));
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    const write = (name, lines, set) => {
        const start = `10/29 10:00:00 [DOTACTL] ev=start worktree=w mode=bots human=none timescale=8 seed=30${set ? ` set="${set}"` : ''}`;
        fs.writeFileSync(path.join(dir, `2026-12-09T00-00-00-${name}.log`), [start, ...lines.sort((x, y) => at(x) - at(y))].join('\n') + '\n');
    };
    write('a10_A_offrad_1', game1(), 'Humaniser.Telemetry.CreepDeathUntil=1000');
    write('a10_A_offrad_2', game2());
    write('a10_A_onrad_3', game3());
    const store = new Store(':memory:');
    for (const f of fs.readdirSync(dir).sort()) store.ingest(path.join(dir, f));
    store.refreshViews();
    return store;
}
const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'after10_line.sql'), 'utf8');
const rows = (store, p) => store.query(sql, { batch: 'a10', ...p }).map(r => ({ ...r }));
const cols = ['theirs', 't_lh', 'share', 't_none', 'c300', 'c300_lh', 'c300_share', 'n_lh', 'lh_tot', 'lh_rest', 'deaths', 'bldg_lost'];
const pick = r => cols.map(c => r[c]);

test('after10_line: the line, its guards, the window edges, and side from the label', () => {
    const r = rows(load(), { from: 600, until: 800 }).filter(x => x.label === 'a10_A_offrad_1');
    assert.deepStrictEqual(r.map(x => [x.team, x.side, x.arm, x.logged_until]), [[2, 'test', 'off', 845], [3, 'opp', 'off', 845]]);
    assert.deepStrictEqual(pick(r[0]), [6, 3, 0.5, 1, 3, 2, 0.667, 1, 5, 1, 1, 1]);
    assert.deepStrictEqual(pick(r[1]), [1, 1, 1, 0, 1, 1, 1, 1, 6, 4, 0, 0]);
});

test('after10_line: a window past what the creep log covers is NULL for the creep parts, not 0, and still reads snapshots', () => {
    const store = load();
    const g2 = rows(store, { from: 600, until: 800 }).filter(x => x.label === 'a10_A_offrad_2' && x.team === 2)[0];
    assert.deepStrictEqual([g2.logged_until, ...pick(g2)], [720, null, null, null, null, null, null, null, null, 4, null, 0, 0]);
    const inside = rows(store, { from: 600, until: 700 }).filter(x => x.label === 'a10_A_offrad_2' && x.team === 2)[0];
    assert.deepStrictEqual(pick(inside), [1, 1, 1, 0, 1, 1, 1, 0, 1, 0, 0, 0], 'the same game read to 700 is covered');
    const dflt = rows(store, {}).filter(x => x.label === 'a10_A_offrad_1' && x.team === 2)[0];
    assert.strictEqual(dflt.theirs, null, 'the default window is 600 to 1200, past this game\'s 845');
    assert.strictEqual(dflt.lh_tot, 90, 'and its last hits run to the last snapshot at or before 1200');
});

test('after10_line: a host arm with no `set` is covered as far as its own unit lines run; kills, assists, net worth and trips', () => {
    const store = load();
    const r = rows(store, { from: 600, until: 800 }).filter(x => x.label === 'a10_A_onrad_3' && x.team === 2)[0];
    assert.deepStrictEqual([r.logged_until, r.theirs, r.t_lh], [805, 1, 1], 'covered: a creep line at 790 is past the default 720');
    assert.deepStrictEqual([r.kills, r.assists, r.nw_gain, r.nw_gain_cores], [2, 5, 1900, 1500]);
    assert.deepStrictEqual([r.trips, r.trips_cleared, r.trips_lane, r.trip_lh], [2, 1, 1, 3], 'the trip that left at 590 is before the window');
    assert.deepStrictEqual([r.batch, r.lineup, r.arm, r.seat_team, r.rep], ['a10', 'A', 'on', 2, 3]);
    const old = rows(store, { from: 600, until: 800 }).filter(x => x.label === 'a10_A_offrad_1' && x.team === 2)[0];
    assert.deepStrictEqual([old.kills, old.assists], [0, null], 'a log with no `as` has no assists, not 0');
});

test('a `-- default:` header gives a param its value only when the caller passes none', () => {
    const store = new Store(':memory:');
    const sqlText = '-- default: a=5 b=7\nSELECT :a AS a, :b AS b';
    assert.deepStrictEqual({ ...store.query(sqlText, { b: 1 })[0] }, { a: 5, b: 1 });
    assert.deepStrictEqual({ ...store.query(sqlText)[0] }, { a: 5, b: 7 });
});

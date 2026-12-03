'use strict';
// The pressure a team put on the enemy's heroes (queries/pressure_games.sql). One game, our arm on Radiant:
//   Radiant pid 0 (pos 1), 3 (pos 4), 4 (pos 5); Dire pid 5 (pos 1), 6 (pos 2).
//   100-104  pid 3 attacks pid 5 in the bot lane, pid 0 joins at 103-104; pid 5 falls to 30% from 100%, hit by heroes: one kill
//            attempt (both a core and a support took part), 700 HP lost in bot
//   150      pid 0 loses 100 HP to a hero out of the lanes: the Dire team's pressure, away
//   200-201  pid 4 attacks pid 6 in mid; pid 6 loses 50 HP to the hit, then 50 more to a creep alone (not a hero's)
//   640      past :to: pid 4 attacks pid 5 and pid 5 loses HP to it; neither counts
//   kills    pid 0's counter reads 2 at 300 and 3 at 700: 2 at 10:00
//   gain     pid 0 (pos 1): net worth 1000, 5000 from 300, 9000 at 700; last hits 0, 7, 12. pid 3 (pos 4): 2000, 1 hit, 2 denies.
//            pid 4 (pos 5): 1500, no hits. pid 5 (pos 1): 3000, 20 hits. A third game (lineup C) repeats game A with deaths:
//            pid 4 one from 300, pid 6 two from 700 (a death opens a kill attempt, so game A has none).
// A second game on a build with no HP value (`hv`) gives hp NULL and still its HP-% points.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const BOTS = [
    line(-90, 'bot pid=0 hero=h0 team=2 pos=1'), line(-90, 'bot pid=3 hero=h3 team=2 pos=4'), line(-90, 'bot pid=4 hero=h4 team=2 pos=5'),
    line(-90, 'bot pid=5 hero=h5 team=3 pos=1'), line(-90, 'bot pid=6 hero=h6 team=3 pos=2'),
];
const BOT = 'x=2000 y=-6200';
const MID = 'x=0 y=0';
const JUNGLE = 'x=0 y=-2500';

/** One snapshot; `hv` false drops the HP value as older builds did. */
const snap = (t, pid, { at, hp = 100, tid = '', hit = 0, hc = 0, ac = 0, kills = 0, hv = true, gain = '', deaths = 0 }) => line(t, `snap pid=${pid} ${at} alive=1 hp=${hp}`
    + `${hv ? ` hv=${hp * 10}` : ''} mode=laning deaths=${deaths} kills=${kills} hit=${hit} hc=${hc} ht=0 ah=${hit} ac=${ac} an=0 at=0${tid ? ` tid=${tid}` : ''}${gain}`);

function gameLines(hv, dies = false) {
    const G = g => (hv ? g : '');
    const out = [...BOTS];
    const p5hp = { 100: 90, 101: 80, 102: 70, 103: 50, 104: 30 };
    for (const t of [...Array(120).keys()].map(i => 95 + i).concat([300, 639, 640, 641, 700])) {
        out.push(snap(t, 0, { at: t === 150 || t === 149 ? JUNGLE : BOT, hp: t >= 150 && t < 160 ? 90 : 100,
            hit: t === 150 ? 1 : 0, tid: t === 103 || t === 104 ? 'h5' : '', kills: t >= 700 ? 3 : t >= 300 ? 2 : 0, hv,
            gain: G(` nw=${t >= 700 ? 9000 : t >= 300 ? 5000 : 1000} lh=${t >= 700 ? 12 : t >= 300 ? 7 : 0} dn=0`) }));
        out.push(snap(t, 3, { at: BOT, tid: t >= 100 && t <= 104 ? 'h5' : '', hv, gain: G(' nw=2000 lh=1 dn=2') }));
        out.push(snap(t, 4, { at: MID, tid: t === 200 || t === 201 || t === 640 ? 'h6' : t === 641 ? 'h5' : '', hv, deaths: dies && t >= 300 ? 1 : 0, gain: G(' nw=1500 lh=0 dn=0') }));
        const p5 = t >= 105 && t < 200 ? 30 : t > 641 ? 60 : t === 641 ? 70 : p5hp[t] ?? 100;
        out.push(snap(t, 5, { at: BOT, hp: p5, hit: (t >= 100 && t <= 104) || t === 641 ? 1 : 0, hv,
            gain: G(' nw=3000 lh=20 dn=0') }));
        const p6 = t === 200 ? 95 : t >= 201 && t < 210 ? 90 : 100;
        out.push(snap(t, 6, { at: MID, hp: p6, hit: t === 200 ? 1 : 0, hc: t === 201 ? 1 : 0, ac: t === 201 ? 1 : 0, hv, deaths: dies && t >= 700 ? 2 : 0 }));
    }
    return out;
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-pressure-'));
    const store = new Store(':memory:');
    for (const [name, hv, dies] of [['pg1_A_onrad_1', true], ['pg1_B_onrad_1', false], ['pg1_C_onrad_1', true, true]]) {
        const file = path.join(dir, `2026-12-02T00-00-00-${name}.log`);
        const at = l => Number(l.match(/t=(\S+)/)[1]);
        fs.writeFileSync(file, gameLines(hv, dies).sort((x, y) => at(x) - at(y)).join('\n') + '\n');
        store.ingest(file);
    }
    store.refreshViews();
    return store;
}

const SQL = fs.readFileSync(path.join(__dirname, '..', 'queries', 'pressure_games.sql'), 'utf8');

test('pressure_games: HP lost to heroes by the victim\'s lane, attack seconds by position, attempts by who took part', () => {
    const rows = load().query(SQL, { like: '%pg1%', batch: 'pg1', from: 0, to: 600 }).map(r => ({ ...r }));
    const a = rows.filter(r => r.lineup === 'A');
    const rad = a.find(r => r.team === 2);
    const dire = a.find(r => r.team === 3);
    assert.deepStrictEqual([rad.side, dire.side, rad.arm, rad.rep], ['test', 'opp', 'on', 1]);
    // pid 5's 70 points in bot and pid 6's 5 in mid; pid 6's creep-only loss and pid 5's loss at 641 are not in it.
    assert.deepStrictEqual([rad.hp, rad.hp_bot, rad.hp_mid, rad.hp_top, rad.hp_away, rad.hp_pct], [750, 700, 50, 0, 0, 75]);
    assert.deepStrictEqual([dire.hp, dire.hp_away, dire.hp_pct], [100, 100, 10]);
    assert.deepStrictEqual([rad.atk_p1, rad.atk_p4, rad.atk_p5, rad.atk_p2, rad.atk_p3], [2, 5, 2, 0, 0]);
    // The run on pid 6 never took it to 40%: no attempt. The run on pid 5 did: one, a core and a support in it.
    assert.deepStrictEqual([rad.ka, rad.ka_killed, rad.ka_p1, rad.ka_p4, rad.ka_p5, rad.ka_core, rad.ka_sup], [1, 0, 1, 1, 0, 1, 1]);
    assert.deepStrictEqual([dire.ka, dire.atk_p1, dire.kills], [0, 0, 0]);
    assert.strictEqual(rad.kills, 2);
    const old = rows.find(r => r.lineup === 'B' && r.team === 2);
    assert.deepStrictEqual([old.hp, old.hp_pct], [null, 75]);
});

test('pressure_games: the window moves every measure; an attempt counts by its start', () => {
    const rows = load().query(SQL, { like: '%pg1%', batch: 'pg1', from: 102, to: 700 }).map(r => ({ ...r }));
    const rad = rows.find(r => r.lineup === 'A' && r.team === 2);
    // 102 to 104 of pid 5's loss (500), its 300 at 641 (the hero hit after the old :to), pid 6's 200.
    assert.deepStrictEqual([rad.hp_bot, rad.hp_mid], [800, 50]);
    assert.deepStrictEqual([rad.atk_p4, rad.atk_p5, rad.ka, rad.kills], [3, 4, 0, 3]);
});

test('pressure_games: a team\'s net worth, last hits, denies and deaths at :to, and by position; a build with none logs NULL', () => {
    const store = load();
    const at = to => store.query(SQL, { like: '%pg1%', batch: 'pg1', from: 0, to }).map(r => ({ ...r })).filter(r => r.lineup === 'A');
    const pick = r => [r.nw, r.lh, r.dn, r.deaths];
    const [rad, dire] = [2, 3].map(t => at(600).find(r => r.team === t));
    assert.deepStrictEqual([pick(rad), pick(dire)], [[8500, 8, 2, 0], [3000, 20, 0, 0]]);
    assert.deepStrictEqual([rad.nw_p1, rad.nw_p4, rad.nw_p5, rad.lh_p1, rad.lh_p4, rad.lh_p5, rad.nw_p2], [5000, 2000, 1500, 7, 1, 0, null]);
    // At 700 pid 0's last snapshot reads 9000 and 12.
    const late = at(700).find(r => r.team === 2);
    assert.deepStrictEqual([late.nw, late.lh], [12500, 13]);
    // Deaths (game C): pid 4's from 300 are in at 600, pid 6's two from 700 only at 700.
    const dies = to => [2, 3].map(t => store.query(SQL, { like: '%pg1%', batch: 'pg1', from: 0, to }).find(r => r.lineup === 'C' && r.team === t).deaths);
    assert.deepStrictEqual([dies(600), dies(700)], [[1, 0], [1, 2]]);
    // By position: pid 4 (Radiant pos 5) died once, pid 6 (Dire pos 2) twice from 700; no other position died.
    const byPos = (to, t) => { const r = store.query(SQL, { like: '%pg1%', batch: 'pg1', from: 0, to }).find(x => x.lineup === 'C' && x.team === t); return [1, 2, 3, 4, 5].map(p => r[`deaths_p${p}`]); };
    assert.deepStrictEqual([byPos(700, 2), byPos(700, 3)], [[0, null, null, 0, 1], [0, 2, null, null, null]]);
    // Before 300 s the totals are the early ones: the window ends the sum, :from never starts it.
    assert.deepStrictEqual([at(250).find(r => r.team === 2).nw, store.query(SQL, { like: '%pg1%', batch: 'pg1', from: 200, to: 250 }).find(r => r.lineup === 'A' && r.team === 2).nw], [4500, 4500]);
    const old = store.query(SQL, { like: '%pg1%', batch: 'pg1', from: 0, to: 600 }).find(r => r.lineup === 'B' && r.team === 2);
    assert.deepStrictEqual([old.nw, old.lh, old.nw_p1], [null, null, null]);
});

'use strict';
// The pressure a team put on the enemy's heroes (queries/pressure_games.sql). One game, our arm on Radiant:
//   Radiant pid 0 (pos 1), 3 (pos 4), 4 (pos 5); Dire pid 5 (pos 1), 6 (pos 2).
//   100-104  pid 3 attacks pid 5 in the bot lane, pid 0 joins at 103-104; pid 5 falls to 30% from 100%, hit by heroes: one kill
//            attempt (both a core and a support took part), 700 HP lost in bot
//   150      pid 0 loses 100 HP to a hero out of the lanes: the Dire team's pressure, away
//   200-201  pid 4 attacks pid 6 in mid; pid 6 loses 50 HP to the hit, then 50 more to a creep alone (not a hero's)
//   640      past :to: pid 4 attacks pid 5 and pid 5 loses HP to it; neither counts
//   kills    pid 0's counter reads 2 at 300 and 3 at 700: 2 at 10:00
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
const snap = (t, pid, { at, hp = 100, tid = '', hit = 0, hc = 0, ac = 0, kills = 0, hv = true }) => line(t, `snap pid=${pid} ${at} alive=1 hp=${hp}`
    + `${hv ? ` hv=${hp * 10}` : ''} mode=laning deaths=0 kills=${kills} hit=${hit} hc=${hc} ht=0 ah=${hit} ac=${ac} an=0 at=0${tid ? ` tid=${tid}` : ''}`);

function gameLines(hv) {
    const out = [...BOTS];
    const p5hp = { 100: 90, 101: 80, 102: 70, 103: 50, 104: 30 };
    for (const t of [...Array(120).keys()].map(i => 95 + i).concat([300, 639, 640, 641, 700])) {
        out.push(snap(t, 0, { at: t === 150 || t === 149 ? JUNGLE : BOT, hp: t >= 150 && t < 160 ? 90 : 100,
            hit: t === 150 ? 1 : 0, tid: t === 103 || t === 104 ? 'h5' : '', kills: t >= 700 ? 3 : t >= 300 ? 2 : 0, hv }));
        out.push(snap(t, 3, { at: BOT, tid: t >= 100 && t <= 104 ? 'h5' : '', hv }));
        out.push(snap(t, 4, { at: MID, tid: t === 200 || t === 201 || t === 640 ? 'h6' : t === 641 ? 'h5' : '', hv }));
        const p5 = t >= 105 && t < 200 ? 30 : t > 641 ? 60 : t === 641 ? 70 : p5hp[t] ?? 100;
        out.push(snap(t, 5, { at: BOT, hp: p5, hit: (t >= 100 && t <= 104) || t === 641 ? 1 : 0, hv }));
        const p6 = t === 200 ? 95 : t >= 201 && t < 210 ? 90 : 100;
        out.push(snap(t, 6, { at: MID, hp: p6, hit: t === 200 ? 1 : 0, hc: t === 201 ? 1 : 0, ac: t === 201 ? 1 : 0, hv }));
    }
    return out;
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-pressure-'));
    const store = new Store(':memory:');
    for (const [name, hv] of [['pg1_A_onrad_1', true], ['pg1_B_onrad_1', false]]) {
        const file = path.join(dir, `2026-12-02T00-00-00-${name}.log`);
        const at = l => Number(l.match(/t=(\S+)/)[1]);
        fs.writeFileSync(file, gameLines(hv).sort((x, y) => at(x) - at(y)).join('\n') + '\n');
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

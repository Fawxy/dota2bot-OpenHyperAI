'use strict';
// @stand_hazard (queries/stand_hazard.sql and its _rows form, fragment stand_hazard_rows) on a synthetic game. Seat team Radiant
// (label `_onrad_`), so the default side is Dire's heroes. Snapshots once a second at s + 0.2 from 55 to 215. Dire's creep front
// in the bot lane is at x = 2400.
//   pid 5  Dire sven pos 1, bot lane: x 2800 (front 400 away) to 99, 2500 (100) 100-129, 2800 130-149, 3300 (900) 150-169;
//          takes 20 points from a hero at 115 and 25 from a creep at 140; dies at 170 (last living snapshot 169.2)
//   pid 0  Radiant sven pos 1, bot lane: next to pid 5 (200 away) at 110-119 and 156-165, 800+ away otherwise
//   pid 7  Dire sven pos 5, bot lane, 200-500 from pid 5 through 140, then at the Dire fountain: pid 5's lane partner until then
//   pid 6  Dire sniper pos 3 alone in the top lane (range 550)
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const HEROES = [[0, 'sven', 2, 1], [5, 'sven', 3, 1], [6, 'sniper', 3, 3], [7, 'sven', 3, 5]];

function at(pid, s) {
    const st = { x: 0, y: -6200, hp: 100, hit: 0, hc: 0, deaths: 0 };
    if (pid === 0) st.x = (s >= 110 && s < 120) ? 2300 : (s >= 156 && s < 166) ? 3100 : 1700;
    if (pid === 5) {
        st.x = s < 100 ? 2800 : s < 130 ? 2500 : s < 150 ? 2800 : 3300;
        st.hp = s < 115 ? 100 : s < 140 ? 80 : 55;
        st.hit = s === 115 ? 1 : 0;
        st.hc = s === 140 ? 1 : 0;
        if (s === 170) st.hp = 0;
        if (s >= 178) Object.assign(st, { x: 6900, y: 6300, hp: 100, deaths: 1 });
    }
    if (pid === 6) Object.assign(st, { x: -6000, y: 3000 });
    if (pid === 7) Object.assign(st, s <= 140 ? { x: 3000 } : { x: 7000, y: 6400 });
    return st;
}

function gameLines() {
    const out = HEROES.map(([pid, hero, team, pos]) => line(-90, `bot pid=${pid} hero=${hero} team=${team} pos=${pos}`));
    for (let s = 55; s <= 215; s++) {
        for (const [pid] of HEROES) {
            if (pid === 5 && s > 170 && s < 178) continue;
            const a = at(pid, s);
            out.push(line(s + 0.2, `snap pid=${pid} x=${a.x} y=${a.y} alive=1 hp=${a.hp} hv=${a.hp * 10} mode=laning deaths=${a.deaths} `
                + `kills=0 lh=0 dn=0 hit=${a.hit} hc=${a.hc} ht=0 ah=${a.hit} ac=${a.hc} an=0 at=0`));
        }
        for (const team of [2, 3]) {
            out.push(line(s + 0.1, `front team=${team} top=0.5 topx=-6000 topy=3000 mid=0.5 midx=0 midy=0 bot=0.5 botx=2400 boty=-6200`));
        }
    }
    return out;
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-stand-hazard-'));
    const store = new Store(':memory:');
    const file = path.join(dir, '2026-12-03T00-00-00-sh1_A_onrad_1.log');
    const t = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, gameLines().sort((x, y) => t(x) - t(y)).join('\n') + '\n');
    store.ingest(file);
    store.refreshViews();
    return store;
}

const QUERIES = path.join(__dirname, '..', 'queries');
const CELLS = fs.readFileSync(path.join(QUERIES, 'stand_hazard.sql'), 'utf8');
const ROWS = fs.readFileSync(path.join(QUERIES, 'stand_hazard_rows.sql'), 'utf8');
const store = load();
const rows = p => store.query(ROWS, { like: '%sh1%', ...p }).map(r => ({ ...r }));
const cells = p => store.query(CELLS, { like: '%sh1%', ...p }).map(r => ({ ...r }));
const secs = (rs, f) => rs.filter(f).map(r => r.sec);
const range = (a, b) => { const o = []; for (let s = a; s <= b; s += 2) o.push(s); return o; };

test('stand_hazard: the band follows the hero\'s distance to its front, and the situation at each second', () => {
    const rs = rows({});
    assert.deepStrictEqual(secs(rs, r => r.band === 'a <300'), range(100, 128));
    assert.deepStrictEqual(secs(rs, r => r.band === 'b 300-499'), [...range(60, 98), ...range(130, 148)]);
    assert.deepStrictEqual(secs(rs, r => r.band === 'd 800+'), range(150, 168));
    assert.deepStrictEqual(secs(rs, r => r.partner === 1), range(60, 140));
    // pid 0 stands within sven's 150 + 98 of it only while next to it
    assert.deepStrictEqual(secs(rs, r => r.e_reach === 1), [...range(110, 118), ...range(156, 164)]);
    assert.deepStrictEqual(secs(rs, r => r.hpb === 'mid'), range(140, 168));
});

test('stand_hazard: HP lost counts only in the seconds whose window holds the loss; heroes apart from anything', () => {
    const rs = rows({});
    // a hero's 200 HP at 115.2 lies in (112, 117] and (114, 119], not (110, 115] or (116, 121]
    assert.deepStrictEqual(secs(rs, r => r.hp_lost_h > 0), [112, 114]);
    assert.deepStrictEqual(rs.filter(r => r.sec === 112 || r.sec === 114).map(r => [r.hp_lost_h, r.hp_lost]), [[200, 200], [200, 200]]);
    // a creep's 250 at 140.2 is in anything's window (136-140), never in heroes'; the death's remaining HP is a loss of no hero
    // hit too (166, 168)
    assert.deepStrictEqual(secs(rs, r => r.hp_lost > 0 && r.hp_lost_h === 0), [136, 138, 140, 166, 168]);
    assert.deepStrictEqual(rs.filter(r => r.sec === 136).map(r => [r.hp_lost_h, r.hp_lost]), [[0, 250]]);
    // a longer window reaches back to 110
    assert.deepStrictEqual(secs(rows({ win: 7 }), r => r.hp_lost_h > 0), [110, 112, 114]);
});

test('stand_hazard: died marks the sampled seconds within dwin before the death, none after', () => {
    // last living snapshot 169.2: in (t, t + 8] from 162 on, and no row for the dead hero
    assert.deepStrictEqual(secs(rows({}), r => r.died === 1), [162, 164, 166, 168]);
    assert.deepStrictEqual(secs(rows({ dwin: 4 }), r => r.died === 1), [166, 168]);
    assert.strictEqual(Math.max(...rows({}).map(r => r.sec)), 168);
});

test('stand_hazard: which heroes count: side, position, range, step, from and until', () => {
    const pids = p => [...new Set(rows(p).map(r => r.pid))];
    assert.deepStrictEqual(pids({}), [5]);
    assert.deepStrictEqual(pids({ side: 'test' }), [0]);
    assert.deepStrictEqual(pids({ side: 'both' }), [0, 5]);
    assert.deepStrictEqual(pids({ pos: '5' }), [7]);
    assert.deepStrictEqual(pids({ pos: '1,3' }), [5]);
    // the ranged pos 3 sniper (range 550) is out under the default rg_max 350 and in under 600
    assert.deepStrictEqual(pids({ pos: '3' }), []);
    assert.deepStrictEqual(pids({ pos: '3', rg_max: 600 }), [6]);
    assert.deepStrictEqual(secs(rows({ step: 10, from: 100, until: 150 }), () => true), [100, 110, 120, 130, 140, 150]);
});

test('stand_hazard: cells group by band, partner, reach and HP, with the means and death rate', () => {
    const all = cells({});
    assert.strictEqual(all.reduce((n, c) => n + c.n, 0), 55);
    const cell = (band, partner, e_reach, hpb) => all.find(c => c.band === band && c.partner === partner && c.e_reach === e_reach && c.hpb === hpb);
    // seconds 110-118 beside pid 0: five, two of them with the 200 HP hero hit inside the window
    assert.deepStrictEqual({ ...cell('a <300', 1, 1, 'hi') }, { band: 'a <300', partner: 1, e_reach: 1, hpb: 'hi', n: 5, games: 1, heroes: 1,
        hpl_h: 80, hpl: 80, hit_share: 0.4, died: 0, died_k: 0 });
    // seconds 156-164 at the far band with no partner: 162 and 164 are followed by the death
    const d = cell('d 800+', 0, 1, 'mid');
    assert.deepStrictEqual([d.n, d.died, d.died_k], [5, 2, 400]);
    assert.deepStrictEqual([cell('d 800+', 0, 0, 'mid').n, cell('d 800+', 0, 0, 'mid').died], [5, 2]);
    assert.deepStrictEqual(all.map(c => c.band), [...all.map(c => c.band)].sort());
});

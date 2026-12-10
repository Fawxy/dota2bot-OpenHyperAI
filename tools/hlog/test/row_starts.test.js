'use strict';
// The situation fragment (queries/fragments/situation.sql) and the start view (queries/row_starts.sql) on synthetic logs.
// Radiant: pid 0 lion (pos 5, range 600) and pid 1 sven (pos 1) in the bot lane, pid 2 sniper alone in mid.
// Dire: pid 5 sven (pos 1) in the bot lane, pid 6 sniper (pos 2) in mid, pid 7 lich (pos 5) in the bot lane only at 165-174.
// Snapshots once a second at s + 0.2 from 55 to 215.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const HEROES = [[0, 'lion', 2, 5], [1, 'sven', 2, 1], [2, 'sniper', 2, 2], [5, 'sven', 3, 1], [6, 'sniper', 3, 2], [7, 'lich', 3, 5]];

/** Where each hero is, its HP, its attack target and the flags of a loss, at whole second s. */
function at(pid, s) {
    const st = { x: 0, y: 0, hp: 100, tid: '', hit: 0, hc: 0, lh: 0, dn: 0, alive: 1, deaths: 0 };
    if (pid === 0) Object.assign(st, { x: s >= 165 && s < 170 ? -3000 : 2000, y: -6200 });
    if (pid === 1) Object.assign(st, { x: 2300, y: -6200 });
    if (pid === 5) Object.assign(st, { x: 2650, y: -6200 });
    if (pid === 6) Object.assign(st, { x: s === 200 ? 2000 : 300, y: s === 200 ? -5300 : 300 });
    if (pid === 7) Object.assign(st, s >= 165 && s < 175 ? { x: 2500, y: -6000 } : { x: 7000, y: 6400 });
    // pid 0 attacks pid 5 at 151-154; pid 5 falls to 30%, hit by a hero. pid 6 loses HP to a hero at 160 in mid (another lane).
    if (pid === 0 && s >= 151 && s <= 154) st.tid = 'h5';
    if (pid === 5) Object.assign(st, { hp: s >= 151 && s <= 154 ? 100 - (s - 150) * 17 : s > 154 && s < 200 ? 32 : 100, hit: s >= 151 && s <= 154 ? 1 : 0 });
    if (pid === 6 && s === 160) Object.assign(st, { hp: 90, hit: 1 });
    // pid 0 loses 10 points to a hero at 170 and 5 more to a creep at 172; its counters move at 160.
    if (pid === 0) Object.assign(st, { hp: s >= 172 && s < 190 ? 85 : s >= 170 && s < 190 ? 90 : 100, hit: s === 170 ? 1 : 0, hc: s === 172 ? 1 : 0,
        lh: s >= 160 ? 4 : 2, dn: s >= 160 ? 1 : 0 });
    // pid 6 dies at 205 (HP 0 there, nothing logged until its respawn at 213 with the counter up).
    if (pid === 6 && s === 205) st.hp = 0;
    if (pid === 6 && s > 212) st.deaths = 1;
    return st;
}

function gameLines(extra) {
    const out = HEROES.map(([pid, hero, team, pos]) => line(-90, `bot pid=${pid} hero=${hero} team=${team} pos=${pos}`));
    for (let s = 55; s <= 215; s++) {
        for (const [pid] of HEROES) {
            if (pid === 6 && s > 205 && s <= 212) continue;
            const a = at(pid, s);
            out.push(line(s + 0.2, `snap pid=${pid} x=${a.x} y=${a.y} alive=${a.alive} hp=${a.hp} hv=${a.hp * 10} mode=laning deaths=${a.deaths} `
                + `kills=0 lh=${a.lh} dn=${a.dn} hit=${a.hit} hc=${a.hc} ht=0 ah=${a.hit} ac=${a.hc} an=0 at=0${a.tid ? ` tid=${a.tid}` : ''}`));
        }
        out.push(line(s + 0.1, 'front team=2 top=0.5 topx=-6000 topy=3000 mid=0.5 midx=0 midy=0 bot=0.5 botx=2400 boty=-6200'));
    }
    return out.concat(extra);
}

function load(games) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-starts-'));
    const store = new Store(':memory:');
    for (const [name, extra] of games) {
        const file = path.join(dir, `2026-12-02T00-00-00-${name}.log`);
        const t = l => Number(l.match(/t=(\S+)/)[1]);
        fs.writeFileSync(file, gameLines(extra).sort((x, y) => t(x) - t(y)).join('\n') + '\n');
        store.ingest(file);
    }
    store.refreshViews();
    return store;
}

const SIT = `WITH gm AS (SELECT game_id FROM games), sit_at AS (SELECT game_id, 0 AS pid, 200.2 AS t FROM games UNION ALL SELECT game_id, 2, 200.2 FROM games),
-- include: situation
SELECT * FROM situation ORDER BY pid`;

test('situation: reach by whose range and buffer, numbers near the hero and the front, the lane partner', () => {
    const store = load([['sit1_A_onrad_1', []]]);
    const read = p => store.query(SIT, { like: '%sit1%', reach_by: null, reach_buf: null, front_r: null, ...p }).map(r => ({ ...r }));
    const [lion, mid] = read({});
    // Lion (range 600 + 98) has Dire's sven at 650: in its reach; sniper at 900 is not, though within 900 (e_near).
    assert.deepStrictEqual([lion.lane, lion.home, lion.rg, lion.e_reach, lion.e_d, lion.e_near, lion.a_near], ['bot', 'bot', 600, 1, 650, 2, 1]);
    // Its front at (2400, -6200): 400 away; within 900 of it sven (250), not sniper (985); allies lion and sven (Radiant).
    assert.deepStrictEqual([lion.front_d, lion.e_front, lion.a_front], [400, 1, 2]);
    assert.deepStrictEqual([lion.p_n, lion.p_live, lion.p_d], [1, 1, 300]);
    assert.deepStrictEqual([mid.home, mid.p_n, mid.p_live, mid.p_d], ['mid', 0, 0, null]);
    // Their reach: sven 150 + 98 and sniper 550 + 98 reach nobody; either: lion's own reach again; no buffer: 600 < 650.
    assert.strictEqual(read({ reach_by: 'their' })[0].e_reach, 0);
    assert.strictEqual(read({ reach_by: 'either' })[0].e_reach, 1);
    assert.strictEqual(read({ reach_buf: 0 })[0].e_reach, 0);
    assert.strictEqual(read({ front_r: 1000 })[0].e_front, 2);
});

const SQL = fs.readFileSync(path.join(__dirname, '..', 'queries', 'row_starts.sql'), 'utf8');
const ON = [
    // The begin (a real start) and the creep row's own go line, which a game with begin lines does not read.
    line(150, 'choice pid=0 kind=decider held=creep win=farm hs=hard beg=creep btgt=creep:9 bway=deny'),
    line(152, 'choice pid=0 kind=creep go=1 want=1 src=own lane=3 slot=149 gat=1 wo=0.5 cid=9 who=o'),
    // Dire's shadows: a creep line written at 190 for a start at 160 + 2.5; a harass cycle from 170; a pull slot read at 180.
    line(190, 'choice pid=5 kind=creep go=0 want=1 why=off src=shadow lane=3 slot=160 wo=2.5 cid=12 who=t'),
    line(191, 'choice pid=5 kind=creep go=0 want=0 why=off src=shadow lane=3 slot=161 cid=13'),
    line(175, 'choice pid=6 kind=harass go=0 want=1 why=off src=shadow lane=2 slot=170 hep=2 hft=ok'),
    line(180, 'choice pid=6 kind=pull go=0 want=1 why=off src=shadow lane=2 slot=188'),
    // The farm loop's slot line, at the read that would begin a trip; a slot it did not want is no start.
    line(195, 'choice pid=6 kind=farm_loop go=0 want=1 why=off src=shadow lane=2 slot=180'),
    line(225, 'choice pid=6 kind=farm_loop go=0 want=0 why=off src=shadow lane=2 slot=210'),
];
// A build with no begin lines: the rows' own go lines are the real starts.
const OLD = [
    line(190, 'choice pid=0 kind=creep go=1 want=1 src=own lane=3 slot=140 gat=3 wo=1 cid=4 who=o'),
    line(120, 'choice pid=0 kind=pull go=1 want=1 src=own lane=3 slot=128'),
    line(121, 'choice pid=0 kind=pull go=0 want=1 why=late src=own lane=3 slot=188'),
];

test('row_starts: each row\'s start time by its definition, real and shadow; an older build\'s go lines', () => {
    const store = load([['sv1_A_onrad_1', ON], ['sv1_B_onrad_1', OLD]]);
    const rows = store.query(SQL, { like: '%sv1%' }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.lineup, r.pid, r.row, r.src, r.t, r.tgt, r.side]), [
        ['A', 0, 'creep', 'real', 150, 'creep:9', 'test'],
        ['A', 5, 'creep', 'shadow', 162.5, 'creep:12', 'opp'],
        ['A', 6, 'harass', 'shadow', 170, 'hero:2', 'opp'],
        ['A', 6, 'pull', 'shadow', 180, 'slot:188', 'opp'],
        ['A', 6, 'farm_loop', 'shadow', 195, 'slot:180', 'opp'],
        ['B', 0, 'pull', 'real', 120, 'slot:128', 'test'],
        ['B', 0, 'creep', 'real', 143, 'creep:4', 'test'],
    ]);
    assert.deepStrictEqual(rows.map(r => r.aim), ['deny', 'lh', null, null, null, null, 'deny']);
    assert.strictEqual(rows[0].way, 'deny');
    assert.deepStrictEqual(store.query(SQL, { like: '%sv1%', row: 'pull', src: 'shadow' }).map(r => r.t), [180]);
});

test('row_starts: what followed the start, over (t, t + win]', () => {
    const store = load([['sv1_A_onrad_1', ON]]);
    const rows = store.query(SQL, { like: '%sv1%' }).map(r => ({ ...r }));
    const real = rows.find(r => r.src === 'real');
    // Lion's begin at 150: its attacks on sven 151-154 (4 s, one attempt, not killed); sven's 68 points lost in bot (680 HP), not
    // sniper's 10 in mid; its counters +2 last hits, +1 deny; 100 HP lost to a hero at 170 and 50 to a creep at 172; its partner
    // (sven, Radiant) alone with Dire's sven and lich at 165-169: five seconds outnumbered.
    assert.deepStrictEqual([real.hp_dealt, real.atk_s, real.ka, real.ka_k, real.lh, real.dn, real.hp_lost, real.hp_lost_h, real.died, real.p_out_s],
        [680, 4, 1, 0, 2, 1, 150, 100, 0, 5]);
    // A shorter window: only 151-155 counts.
    const short = store.query(SQL, { like: '%sv1%', win: 5 }).map(r => ({ ...r })).find(r => r.src === 'real');
    assert.deepStrictEqual([short.atk_s, short.lh, short.hp_lost, short.p_out_s], [4, 0, 0, 0]);
    // Dire's sniper died at 204 (its last living moment): inside the pull shadow's window from 180, not the harass's from 170.
    assert.strictEqual(rows.find(r => r.row === 'pull').died, 1);
    assert.strictEqual(rows.find(r => r.row === 'harass').died, 0);
});

'use strict';
// @mid_missed_log_rows / @mid_missed_log (queries/mid_missed_log*.sql, fragment mml_rows): one row per enemy mid-lane creep a mid did not last-hit, linked
// success / take / position from the mid's snapshots, job lines and attack targets. A synthetic game, our sniper (pid 0, Radiant, pos 2, ranged, ar 550)
// against stock zuus (pid 5, Dire, pos 2, ar 365); every creep dies at the origin so a hero's distance is its x. The reach rule is ar + 98 (648 for sniper):
// C1 100  success  swing in the last 2 s (snap act 4 on u41), took by our tower        tower
// C2 130  take     600 away (inside 648), idle (a target set while the hero idles is no swing), the creep row refused (kind)
// C3 160  position 700 away (outside 648)                                              near
// C4 190  position 3000 away, nearest lane top                                         away top
// C5 220  lh       the sniper's own last hit
// C6 250  take     600 away, attacking zuus (h5): busy enemy_hero; the decider refused  decider_refused fight
// C7 280  success  no attack target logged, the creep row's job ordered its swing at T - 0.9; denied by zuus   job, begun
// C8 310  take     a job ran and never ordered a swing (so -1), creep killed by a creep  begun, idle
// C9 340  position the sniper is dead at tl                                            dead
// S1 100  stock zuus: in reach (300 of ar 365 + 98), no swing                          take idle
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const seen = (team, cid, type) => line(60, `unit_seen team=${team} cid=${cid} kind=lane type=${type} lane=mid x=0 y=0`);
const gone = (t, team, cid, by = 'none') => line(t, `unit_gone team=${team} cid=${cid} x=0 y=0 hp=0.1 by=${by}`);
const taker = (t, team, cid, by, tw = 0) => line(t, `creep_death team=${team} kind=melee x=0 y=0 hp=0.05 by=${by} tw=${tw} cid=${cid}`);
const melee = team => `creep_${team === 2 ? 'goodguys' : 'badguys'}_melee`;
const snap = (t, pid, x, o = {}) => line(t, `snap pid=${pid} x=${x} y=0 alive=${o.alive ?? 1} hp=90 ar=${pid === 0 ? 550 : 365} mode=laning ln=${o.ln ?? 'mid'} act=${o.act ?? 1}` +
    `${o.tid ? ` tid=${o.tid} tgt=${o.tgt ?? melee(3)}` : ''}`);
const offer = (t, cid, why) => line(t, `choice pid=0 kind=creep go=0 want=1 why=${why} lw=${why} src=own lane=2 slot=${t - 3} cid=${cid} ck=m who=t wo=0 wl=1 walk=0 due=1 dies=2 slk=1 hpp=1 ` +
    'mode=laning crhp=100 g2=0 g2r=0 pc=3 pd=63 ptw=0 eh=0 exs=0 en=2:800:550:52:1.27:0 kb=none md=60 ed=0 ein=0 atk=1');
const decider = (t, f) => line(t, `choice pid=0 kind=decider ${f}`);
const job = (t, phase, cid, extra = '') => line(t, `job pid=0 job=creep k=lh phase=${phase} cid=${cid} ${extra}`);
// four snapshots round a death at T, the mid at x
const around = (T, pid, x, o = {}) => [-2.5, -1.5, -0.5, 0.5].map((d, i) => snap(T + d, pid, x, { ...o, ...(o.at && o.at[i]) }));

function gameLines() {
    const L = [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=2'), line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        ...[101, 102, 103, 104, 105, 106, 107, 108, 109].map(c => seen(3, c, melee(3))), seen(2, 201, melee(2)),
    ];
    // the owner's unit_gone carries the owner's cid, the taker's creep_death the taker's own
    const kill = (T, cid, owner, by, tw = 0) => [gone(T, owner, owner === 3 ? 100 + ({ 41: 1, 12: 2, 13: 3, 14: 4, 15: 5, 46: 6, 47: 7, 48: 8, 49: 9 })[cid] : 201), taker(T, 5 - owner, cid, by, tw)];
    // C1: the sniper's attack target u41 (its own id for the creep) in the last 2 s
    L.push(...kill(100, 41, 3, 'none', 1), ...around(100, 0, 300, { at: [null, null, { act: 4, tid: 'u41' }] }));
    // C2
    L.push(...kill(130, 12, 3, 'none'), offer(130.3, 12, 'kind'), ...around(130, 0, 600, { at: [null, null, { act: 1, tid: 'u12' }] }));
    // C3, C4
    L.push(...kill(160, 13, 3, 'none'), ...around(160, 0, 700));
    L.push(...kill(190, 14, 3, 'none'), ...around(190, 0, 3000, { ln: 'top' }));
    // C5
    L.push(...kill(220, 15, 3, 0), ...around(220, 0, 200));
    // C6
    L.push(...kill(250, 46, 3, 'none'), ...around(250, 0, 600, { at: [null, { act: 4, tid: 'h5', tgt: 'npc_dota_hero_zuus' }, { act: 4, tid: 'h5', tgt: 'npc_dota_hero_zuus' }] }),
        offer(250.3, 46, 'kind'), decider(249.5, 'ref=creep btgt=creep:46 bfrom=attack why=fight'));
    // C7: a swing ordered 0.9 s before the death by the job (so is seconds from the start)
    L.push(...kill(280, 47, 3, 'deny'), ...around(280, 0, 200), job(278.2, 'start', 47), job(279.8, 'end', 47, 'why=taken_by_other so=0.9 ps=0.5'),
        decider(278.1, 'held=creep beg=creep btgt=creep:47 bfrom=laning bway=attack'), offer(280.3, 47, 'kind'));
    // C8: a job that waited and never ordered a swing
    L.push(...kill(310, 48, 3, 'none'), ...around(310, 0, 200), job(307.5, 'start', 48), job(309.9, 'end', 48, 'why=taken_by_other so=-1 ps=-1'), offer(310.3, 48, 'kind'));
    // C9: dead at tl
    L.push(...kill(340, 49, 3, 'none'), ...around(340, 0, 200, { alive: 0 }));
    // S1: the stock mid
    L.push(...kill(100, 51, 2, 'none'), ...around(100, 5, 300));
    return L;
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-mml-'));
    const file = path.join(dir, '2026-11-30T00-00-00-mml_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, gameLines().sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sqlOf = name => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');
const like = '%mml_A_offrad_1%';

test('mid_missed_log_rows: the link follows the swing evidence, then the reach at tl, then the mid\'s state', () => {
    const rows = load().query(sqlOf('mid_missed_log_rows'), { like, lh: 1 }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.arm, r.td, r.who, r.link, r.cause, r.detail, r.said, r.said_why, r.said_lw]), [
        ['ours', 100, 'tower', 'success', 'tower', 'snap', 'none', null, null],
        ['stock', 100, 'creep', 'take', 'idle', null, null, null, null],
        ['ours', 130, 'creep', 'take', 'idle', null, 'refused', 'kind', 'kind'],
        ['ours', 160, 'creep', 'position', 'near', null, 'none', null, null],
        ['ours', 190, 'creep', 'position', 'away', 'top', 'none', null, null],
        ['ours', 220, 'lh', 'lh', null, null, 'none', null, null],
        ['ours', 250, 'creep', 'take', 'busy', 'enemy_hero', 'decider_refused', 'fight', 'attack'],
        ['ours', 280, 'deny', 'success', 'deny', 'job', 'begun', 'taken_by_other', 'laning'],
        ['ours', 310, 'creep', 'take', 'idle', null, 'begun', 'taken_by_other', 'kind'],
        ['ours', 340, 'creep', 'position', 'dead', null, 'none', null, null],
    ]);
});

test('mid_missed_log: cells per arm; the lh link is not a miss', () => {
    const cells = Object.fromEntries(load().query(sqlOf('mid_missed_log'), { like }).map(r => [`${r.arm}.${r.cell}`, r.value]));
    assert.strictEqual(cells['ours.mid_games'], 1);
    assert.strictEqual(cells['ours.creeps_per_game'], 9);
    assert.strictEqual(cells['ours.lh_per_game'], 1);
    assert.strictEqual(cells['ours.take_per_game'], 3);
    assert.strictEqual(cells['ours.position_per_game'], 3);
    assert.strictEqual(cells['ours.success_per_game'], 2);
    assert.strictEqual(cells['ours.share_position_near'], 0.1111);
    assert.strictEqual(cells['stock.take_idle_per_game'], 1);
});

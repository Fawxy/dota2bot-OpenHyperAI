'use strict';
// pressure.js: pairing pressure_games rows on against off, and the paired read with its tripwire.
const test = require('node:test');
const assert = require('node:assert');
const { pairUp, summarise, text, withinUnits, summariseWithin, textWithin } = require('../pressure');

const ZERO = { hp: 0, hp_top: 0, hp_mid: 0, hp_bot: 0, hp_away: 0, hp_pct: 0, atk_p1: 0, atk_p2: 0, atk_p3: 0, atk_p4: 0, atk_p5: 0,
    ka: 0, ka_killed: 0, ka_p1: 0, ka_p2: 0, ka_p3: 0, ka_p4: 0, ka_p5: 0, ka_core: 0, ka_sup: 0, kills: 0 };
/** Both teams' rows of one game; `test` and `opp` are the seat's and the other team's measures (no seat: team 2 and 3). */
function game(batch, lineup, arm, seat, rep, test = {}, opp = {}) {
    const file = `${batch}_${lineup}_${arm}${seat === 2 ? 'rad' : seat === 3 ? 'dire' : ''}_${rep}.log`;
    const base = { file, batch, lineup, arm, seat_team: seat, rep };
    const t = seat ?? 2;
    return [{ ...base, ...ZERO, team: t, ...test }, { ...base, ...ZERO, team: 5 - t, ...opp }];
}
const O = { arm: null, ref: 'off', group: {}, rep: {} };

test('pairUp: by run, lineup, seat and rep; an off game with no seat is the reference of both seats', () => {
    const rows = [
        ...game('b1', 'A', 'on', 2, 1), ...game('b1', 'A', 'on', 3, 1), ...game('b1', 'A', 'off', null, 1),
        ...game('b1', 'B', 'on', 2, 1), ...game('b1', 'B', 'off', 3, 1),   // other seat: no pair
        ...game('b2', 'A', 'on', 2, 1),                                    // another run's reference is not this one's
    ];
    const { pairs, unpaired } = pairUp(rows, O);
    assert.deepStrictEqual(pairs.map(p => [p.on, p.off, p.seat]), [
        ['b1_A_onrad_1.log', 'b1_A_off_1.log', 2], ['b1_A_ondire_1.log', 'b1_A_off_1.log', 3],
    ]);
    assert.deepStrictEqual(unpaired, ['b1_B_onrad_1.log', 'b2_A_onrad_1.log']);
    // The test side of a seatless reference is the on game's seat: the Dire pair reads the off game's team 3.
    assert.strictEqual(pairs[1].offRows.test.team, 3);
});

test('pairUp: --group puts a run with another\'s references, --rep shifts its rep first', () => {
    const rows = [
        ...game('ck', 'B', 'off', 3, 8), ...game('ck', 'A', 'off', 3, 1),
        ...game('np', 'A', 'nopull', 3, 1), ...game('npt', 'B', 'nopull', 3, 1),
    ];
    const { pairs } = pairUp(rows, { ...O, group: { np: 'ck', npt: 'ck' }, rep: { npt: '+7' } });
    assert.deepStrictEqual(pairs.map(p => [p.on, p.off]), [['np_A_nopulldire_1.log', 'ck_A_offdire_1.log'], ['npt_B_nopulldire_1.log', 'ck_B_offdire_8.log']]);
});

test('pairUp: two references on one key is an error, not a silent pick', () => {
    const rows = [...game('ck', 'A', 'off', 3, 1), ...game('np', 'A', 'off', 3, 1), ...game('ck', 'A', 'on', 3, 1)];
    assert.throws(() => pairUp(rows, { ...O, group: { np: 'ck' } }), /two off games share/);
});

test('summarise: on minus off by seat and pooled, with the t interval; the tripwire reads the supports\' share of the reference', () => {
    // Supports' seconds (pos 4 + 5), on test side: Radiant pairs -10 and -20, Dire -30; off levels 100, 100, 60.
    const rows = [
        ...game('b', 'A', 'on', 2, 1, { atk_p4: 50, atk_p5: 40 }, { kills: 3 }), ...game('b', 'A', 'off', 2, 1, { atk_p4: 60, atk_p5: 40 }, { kills: 1 }),
        ...game('b', 'B', 'on', 2, 1, { atk_p4: 40, atk_p5: 40 }), ...game('b', 'B', 'off', 2, 1, { atk_p4: 50, atk_p5: 50 }),
        ...game('b', 'C', 'on', 3, 1, { atk_p4: 30, atk_p5: 0 }), ...game('b', 'C', 'off', 3, 1, { atk_p4: 30, atk_p5: 30 }),
    ];
    const [a] = summarise(pairUp(rows, O).pairs);
    const sup = a.rows.find(r => r.key === 'sup_atk');
    assert.deepStrictEqual([sup.rad.n, sup.rad.mean, sup.dire.n, sup.dire.mean, sup.test.n, sup.test.mean], [2, -15, 1, -30, 3, -20]);
    // sd of (-10, -20, -30) is 10; t(0.975, 2) = 4.303: 4.303 * 10 / sqrt 3.
    assert.ok(Math.abs(sup.test.ci - 4.303 * 10 / Math.sqrt(3)) < 1e-9);
    assert.ok(Number.isNaN(sup.dire.ci));
    assert.deepStrictEqual([sup.test.up, sup.test.down, Math.round(sup.test.ref * 100) / 100], [0, 3, 86.67]);
    // The other side is read too: their kills +2 in the one pair that moved.
    assert.strictEqual(a.rows.find(r => r.key === 'kills').opp.mean, 2 / 3);
    // Share kept (86.67 - 20) / 86.67 = 0.77: under the bar, and thin at 3 pairs.
    assert.deepStrictEqual([Math.round(a.tripwire.share * 100) / 100, a.tripwire.tripped, a.tripwire.thin], [0.77, true, true]);
    assert.strictEqual(summarise(pairUp(rows, O).pairs, 0.7)[0].tripwire.tripped, false);
});

test('summarise: no tripwire against a reference that is not the off arm; an HP of NULL drops that pair from the HP line only', () => {
    const rows = [
        ...game('b', 'A', 'on', 2, 1, { hp: null, atk_p4: 10 }), ...game('b', 'A', 'nopull', 2, 1, { hp: 500, atk_p4: 20 }),
        ...game('b', 'B', 'on', 2, 1, { hp: 400, atk_p4: 10 }), ...game('b', 'B', 'nopull', 2, 1, { hp: 500, atk_p4: 20 }),
    ];
    const [a] = summarise(pairUp(rows, { ...O, ref: 'nopull' }).pairs, undefined, 'nopull');
    assert.strictEqual(a.tripwire, null);
    assert.deepStrictEqual([a.rows.find(r => r.key === 'hp').test.n, a.rows.find(r => r.key === 'hp').test.mean], [1, -100]);
    assert.strictEqual(a.rows.find(r => r.key === 'atk_p4').test.n, 2);
});

test('summarise: the gain block pairs team and position measures like the pressure rows, and drops a pair with no value', () => {
    const rows = [
        ...game('b', 'A', 'on', 2, 1, { nw: 9000, lh: 80, lane_gold: 3000, nw_p2: 2000 }, { nw: 8000 }),
        ...game('b', 'A', 'off', 2, 1, { nw: 9500, lh: 70, lane_gold: 2800, nw_p2: 1500 }, { nw: 8200 }),
        ...game('b', 'B', 'on', 3, 1, { nw: 7000, lh: 60, lane_gold: null, nw_p2: null }), ...game('b', 'B', 'off', 3, 1, { nw: 7100, lh: 50, lane_gold: 2500, nw_p2: 1000 }),
    ];
    const [a] = summarise(pairUp(rows, O).pairs);
    const g = k => a.gain.find(r => r.key === k);
    assert.deepStrictEqual([g('nw').test.mean, g('lh').test.mean, g('nw').opp.n, g('nw').opp.mean], [-300, 10, 1, -200]);
    // Lane gold and the position row each have one usable pair.
    assert.deepStrictEqual([g('lane_gold').test.n, g('lane_gold').test.mean, g('nw_p2').test.n, g('nw_p2').test.mean], [1, 200, 1, 500]);
    // The pressure rows and tripwire are untouched by the gain block.
    assert.strictEqual(a.rows.some(r => r.key === 'nw'), false);
});

/** One on-arm game and three reference games in each of two cells (lineups A and B); B has only one reference. */
function pooled() {
    const nw = (arm, lineup, mine, theirs) => game('b', lineup, arm, 2, 1, { nw: mine, nw_p3: mine / 10, deaths_p4: mine / 1000 }, { nw: theirs });
    return [
        ...nw('on', 'A', 10000, 7000),
        ...nw('r1', 'A', 9000, 7000), ...nw('r2', 'A', 8000, 8000), ...nw('r3', 'A', 5000, 8000),
        ...nw('on', 'B', 6000, 6000), ...nw('r1', 'B', 9000, 6000),
    ];
}
const POOL = { ...O, ref: ['r1', 'r2', 'r3'] };

test('pairUp: a pooled reference holds every reference game of the cell; a cell short of --min-refs is dropped and counted', () => {
    const { pairs, unpaired, dropped } = pairUp(pooled(), POOL);
    assert.deepStrictEqual(pairs.map(p => [p.on, p.offs]), [['b_A_onrad_1.log', ['b_A_r1rad_1.log', 'b_A_r2rad_1.log', 'b_A_r3rad_1.log']]]);
    assert.deepStrictEqual([unpaired, dropped], [[], ['b_B_onrad_1.log']]);
    // Lowering the minimum to 1 brings the one-reference cell back; raising it to 3 is the same as the default here.
    assert.deepStrictEqual(pairUp(pooled(), { ...POOL, minRefs: 1 }).pairs.map(p => p.offs.length), [3, 1]);
    assert.strictEqual(pairUp(pooled(), { ...POOL, minRefs: 4 }).pairs.length, 0);
});

test('summarise: against a pooled reference the on game reads minus the mean of the reference games, not any one of them', () => {
    const [a] = summarise(pairUp(pooled(), { ...POOL, minRefs: 1 }).pairs, undefined, 'r1,r2,r3');
    const g = k => a.gain.find(r => r.key === k);
    // Cell A: 10000 - mean(9000, 8000, 5000) = 10000 - 7333.33; cell B has the one reference 9000: 6000 - 9000.
    assert.ok(Math.abs(g('nw').test.mean - ((10000 - 22000 / 3) + (6000 - 9000)) / 2) < 1e-9);
    assert.ok(Math.abs(g('nw').test.ref - (22000 / 3 + 9000) / 2) < 1e-9);
    // The other side: 7000 less mean(7000, 8000, 8000) in A, 6000 less 6000 in B.
    assert.ok(Math.abs(g('nw').opp.mean - (7000 - 23000 / 3) / 2) < 1e-9);
    assert.strictEqual(a.tripwire, null);
});

test('summarise: a single reference arm reads as before (pooling of one is that game)', () => {
    const rows = pooled();
    const one = summarise(pairUp(rows, { ...O, ref: 'r1' }).pairs, undefined, 'r1')[0];
    const list = summarise(pairUp(rows, { ...O, ref: ['r1'] }).pairs, undefined, 'r1')[0];
    assert.deepStrictEqual(one, list);
    assert.deepStrictEqual(one.gain.find(r => r.key === 'nw').test.mean, ((10000 - 9000) + (6000 - 9000)) / 2);
});

test('summarise: net worth lead is the team less the other team, read in the test cell only; deaths and nw by position carry their own values', () => {
    const [a] = summarise(pairUp(pooled(), POOL).pairs, undefined, 'r1,r2,r3');
    const g = k => a.gain.find(r => r.key === k);
    // Lead on: 10000 - 7000 = 3000. References: 2000, 0, -3000, mean -333.33.
    assert.ok(Math.abs(g('nw_lead').test.mean - (3000 + 1000 / 3)) < 1e-9);
    assert.ok(Math.abs(g('nw_lead').test.ref + 1000 / 3) < 1e-9);
    assert.strictEqual(g('nw_lead').opp.n, 0);
    assert.ok(Math.abs(g('deaths_p4').test.mean - (10 - 22 / 3)) < 1e-9);
    assert.ok(Math.abs(g('nw_p3').test.mean - (1000 - 2200 / 3)) < 1e-9);
});

test('within: the test side less the other side of the same game, a unit holding both seats so a seat effect cancels', () => {
    // Radiant attacks 30 s longer than Dire whoever plays it; the test side attacks 10 s less than stock in the same seat.
    const unit = (lineup, rep, shift = 0) => [
        ...game('b', lineup, 'on', 2, rep, { atk_p1: 90 + shift, lh: 100 }, { atk_p1: 70, lh: 80 }),
        ...game('b', lineup, 'on', 3, rep, { atk_p1: 60 + shift, lh: 60 }, { atk_p1: 100, lh: 120 }),
    ];
    const rows = [
        ...unit('A', 1), ...unit('B', 1, -6),
        ...game('b', 'C', 'on', 2, 1, { atk_p1: 500 }),          // one seat only: its seat effect would read as the arm's
        ...game('b', 'A', 'off', null, 1, { atk_p1: 999 }),      // no seat: no test side
    ];
    const { units, oneSeat } = withinUnits(rows, { arm: null, group: {}, rep: {} });
    assert.deepStrictEqual([units.map(u => u.key), oneSeat], [['on|b|A|1', 'on|b|B|1'], ['b_C_onrad_1.log']]);
    const [a] = summariseWithin(units);
    const core = a.rows.find(r => r.key === 'core_atk');
    // Unit A: mean(90 - 70, 60 - 100) = -10; unit B: -16. A single game of A alone would have read +20 or -40.
    assert.deepStrictEqual([a.units, core.n, core.mean, core.test, core.stock], [2, 2, -13, 72, 85]);
    assert.ok(Math.abs(core.ci - 12.706 * Math.sqrt(18) / Math.sqrt(2)) < 1e-3);
    assert.ok(Math.abs(core.ratio - 72 / 85) < 1e-9);
    // A gain measure reads the same way: last hits 80 against 100 a game.
    assert.deepStrictEqual([a.rows.find(r => r.key === 'lh').mean, a.rows.find(r => r.key === 'lh').ratio], [-20, 0.8]);
    assert.strictEqual(a.rows.some(r => r.key === 'nw_lead'), false);
    assert.match(textWithin([a], { runs: ['b'], from: 0, to: 600, oneSeat: 1 }), /cores' seconds attacking a hero +\| +-13 ± 38 \(0\/2\) \| +72 \| +85 \| +0\.85/);
});

test('within: two games on one cell and seat is an error; --arm keeps one arm; a unit with no value drops from that measure only', () => {
    const rows = [...game('b', 'A', 'on', 2, 1), ...game('c', 'A', 'on', 2, 1)];
    assert.throws(() => withinUnits(rows, { arm: null, group: { c: 'b' }, rep: {} }), /two games share on\|b\|A\|1 on seat 2/);
    const two = [
        ...game('b', 'A', 'on', 2, 1, { hp: null, ka: 4 }, { hp: 300, ka: 2 }), ...game('b', 'A', 'on', 3, 1, { hp: null, ka: 2 }, { hp: 300, ka: 2 }),
        ...game('b', 'A', 'other', 2, 1), ...game('b', 'A', 'other', 3, 1),
    ];
    const got = summariseWithin(withinUnits(two, { arm: 'on', group: {}, rep: {} }).units);
    assert.deepStrictEqual(got.map(a => a.arm), ['on']);
    assert.deepStrictEqual([got[0].rows.find(r => r.key === 'hp').n, got[0].rows.find(r => r.key === 'ka').mean], [0, 1]);
});

test('within --towers: a per-switch unit (arms rad and dire, no arm word) reads the tower rows; a read without them shows none', () => {
    // With the switch on, Radiant's side takes 2,000 more tower HP than Dire's in its game; Dire's side 1,000 more in its own.
    const rows = [
        ...game('pf', 'A', '', 2, 1, { tw_lost: 5000, tw_near: 4000, tw_fallen: 2 }, { tw_lost: 3000, tw_near: 1000, tw_fallen: 1 }),
        ...game('pf', 'A', '', 3, 1, { tw_lost: 3500, tw_near: 3000, tw_fallen: 2 }, { tw_lost: 2500, tw_near: 2000, tw_fallen: 2 }),
    ];
    const [a] = summariseWithin(withinUnits(rows, { arm: null, group: {}, rep: {} }).units);
    const tw = k => a.rows.find(r => r.key === k);
    assert.deepStrictEqual([a.units, tw('tw_lost').mean, tw('tw_near').mean, tw('tw_fallen').mean], [1, 1500, 2000, 0.5]);
    const [plain] = summariseWithin(withinUnits([...game('pf', 'A', '', 2, 1), ...game('pf', 'A', '', 3, 1)], { arm: null, group: {}, rep: {} }).units);
    assert.strictEqual(plain.rows.some(r => r.key.startsWith('tw_')), false);
});

test('text: the header names the reference arms and the cells dropped', () => {
    const { pairs, dropped } = pairUp(pooled(), POOL);
    const out = text(summarise(pairs, undefined, 'r1,r2,r3'), { runs: ['b'], from: 0, to: 600, ref: 'r1,r2,r3', minRefs: 2, dropped: dropped.length });
    assert.match(out, /reference arms r1,r2,r3, a cell needing 2 of 3: 1 cells dropped for too few/);
    assert.match(out, /net worth lead\s+\| \+3333 ± - \(1\/1\)\s+\|/);
});

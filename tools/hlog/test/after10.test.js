'use strict';
// after10.js: the paired read over after10_line rows. Two pairs (lineups A and B, Radiant seat). Lineup B's off game has no creep log for
// the window (n_lh NULL), so the neutral line reads one pair and the snapshot measures two; the other team's row is read for `opp`.
const test = require('node:test');
const assert = require('node:assert');
const { pairUp } = require('../pressure');
const { summarise, text } = require('../after10');

const row = (lineup, arm, team, v) => ({ file: `x-a10_${lineup}_${arm}rad_1.log`, batch: 'a10', lineup, arm, seat_team: 2, rep: 1, team, assists: null, ...v });
const rows = [
    row('A', 'on', 2, { n_lh: 60, kills: 9, trips: 20, trips_cleared: 12, trips_lane: 1, trip_lh: 40 }), row('A', 'on', 3, { n_lh: 30, kills: 5 }),
    row('A', 'off', 2, { n_lh: 35, kills: 8 }), row('A', 'off', 3, { n_lh: 33, kills: 9 }),
    row('B', 'on', 2, { n_lh: 70, kills: 12, trips: 24, trips_cleared: 15, trips_lane: 0, trip_lh: 50 }), row('B', 'on', 3, { n_lh: 28, kills: 6 }),
    row('B', 'off', 2, { n_lh: null, kills: 7 }), row('B', 'off', 3, { n_lh: null, kills: 8 }),
];

test('after10: on minus off by cell; a measure one game cannot give drops that pair only; the other team; the trips', () => {
    const { pairs } = pairUp(rows, { arm: null, ref: ['off'], group: {}, rep: {} });
    const [a] = summarise(pairs);
    assert.deepStrictEqual(a.cells.map(c => [c.name, c.pairs]), [['pooled', 2], ['Radiant', 2], ['run a10', 2], ['lineup A', 1], ['lineup B', 1]]);
    const m = Object.fromEntries(a.cells[0].rows.map(r => [r.key, r]));
    assert.deepStrictEqual([m.n_lh.n, m.n_lh.mean, m.n_lh.on, m.n_lh.off], [1, 25, 60, 35]);
    assert.deepStrictEqual([m.kills.n, m.kills.mean, m.kills.up], [2, 3, 2]);
    assert.deepStrictEqual([m.opp_kills.n, m.opp_kills.mean], [2, -3]);
    assert.strictEqual(m.assists.n, 0);
    assert.deepStrictEqual(a.trips, { games: 2, trips: 44, cleared: 27, lane: 1, lh: 90 });
    const out = text([a], { runs: ['a10'], from: 600, to: 1200, ref: 'off' });
    assert.ok(!/assists/.test(out), 'a measure no pair has is not printed');
    assert.match(out, /44 camp trips \(22\.0 a game\), 27 cleared, 1 from a lane front, 90 last hits/);
});

'use strict';
// heroRoles (replay_roles.js): lane from 1:00-5:00, position from net worth within the lane, and the swap mark. Lines are unittruth's, by hand.
const test = require('node:test');
const assert = require('node:assert');
const { heroRoles } = require('../replay_roles');

const SPOT = { top: [-6501, -872], mid: [-1544, -1408], bot: [4860, -6379], base: [-6850, -6461] };
const dire = { top: [-5275, 6036], mid: [0, 0], bot: [6400, 384] };

// seat: [team, lane, gold by 10:00, where it stood 1:00-5:00 if not its lane]
function game(seats) {
    const players = seats.map(([team], pid) => ({ pid, team, hero: `npc_dota_hero_h${pid}` }));
    const lines = [{ k: 'meta', players }];
    for (const t of [90, 150, 210]) {
        lines.push({ k: 'hs', t, h: seats.map(([team, lane, , at], pid) => {
            const p = (at ?? lane) && (team === 2 ? SPOT : dire)[at ?? lane];
            return [pid, p[0], p[1], 500, 500, 100, 100, 3, 0, 1, 0, 0, 0];
        }) });
    }
    seats.forEach(([, , gold], pid) => lines.push({ k: 'gold', pid, t: 300, v: gold, r: 13 }));
    return heroRoles(lines);
}

const radiant = [[2, 'bot', 2000], [2, 'bot', 900], [2, 'mid', 2500], [2, 'top', 800], [2, 'top', 1700]];

test('position follows net worth within the lane: the richer safe-lane hero is 1, the poorer 5; off lane richer 3; mid 2', () => {
    const { heroes, swap } = game([...radiant, [3, 'top', 1500], [3, 'top', 3000], [3, 'mid', 2000], [3, 'bot', 600], [3, 'bot', 2600]]);
    assert.strictEqual(swap, false);
    assert.deepStrictEqual(heroes.slice(0, 5).map(h => [h.lane, h.pos]), [['bot', 1], ['bot', 5], ['mid', 2], ['top', 4], ['top', 3]]);
    // Dire's safe lane is top: pid 6 (3000) is its 1, pid 5 its 5; its off lane is bottom
    assert.deepStrictEqual(heroes.slice(5).map(h => h.pos), [5, 1, 2, 4, 3]);
});

test('a team that does not hold 2-1-2 gets no positions and marks the game swap; the other team keeps its own', () => {
    const { heroes, swap } = game([[2, 'bot', 2000], [2, 'bot', 900], [2, 'bot', 800], [2, 'mid', 2500], [2, 'top', 700],
        [3, 'top', 1500], [3, 'top', 3000], [3, 'mid', 2000], [3, 'bot', 600], [3, 'bot', 2600]]);
    assert.strictEqual(swap, true);
    assert.deepStrictEqual(heroes.slice(0, 5).map(h => h.pos), [null, null, null, null, null]);
    assert.deepStrictEqual(heroes.slice(5).map(h => h.pos), [5, 1, 2, 4, 3]);
});

test('seconds in the fountain or river do not count toward a hero\'s lane', () => {
    const lines = [{ k: 'meta', players: [{ pid: 0, team: 2, hero: 'npc_dota_hero_a' }] }];
    for (const t of [70, 80, 90, 100]) lines.push({ k: 'hs', t, h: [[0, ...SPOT.base, 500, 500, 0, 0, 1, 0, 1, 0, 0, 0]] });
    lines.push({ k: 'hs', t: 110, h: [[0, ...SPOT.top, 500, 500, 0, 0, 1, 0, 1, 0, 0, 0]] });
    assert.strictEqual(heroRoles(lines).heroes[0].lane, 'top');
});

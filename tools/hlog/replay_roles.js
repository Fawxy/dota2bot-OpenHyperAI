'use strict';
// Each hero's lane and position 1-5 for a replay with no log (proposal 2026-11-30-pro-replays.md s4 item 3), from unittruth --full lines.
// Lane: the lane the hero stood in most of 1:00-5:00 alive (dynamic.js laneLabel; base and other ignored, a tie to the lane seen first), as
// @dynamic_heroes `home`. Position: net worth rank within the team at 10:00 (gold gained by then: the passive income is the same for all),
// by lane: mid is 2, in the safe lane (Radiant bottom, Dire top) the richer is 1 and the other 5, in the off lane the richer 3 and the other 4.
// A team whose lanes do not hold 2-1-2 gets no position, and the game is `swap`: leave it out of lane queries.
const { laneLabel } = require('./dynamic');

const LANE_FROM = 60;
const LANE_TO = 300;
const NW_AT = 600;
const SAFE = { 2: 'bot', 3: 'top' };

/** @returns {{ heroes: {pid, hero, team, lane, pos, nw10}[], swap: boolean }} */
function heroRoles(lines) {
    const meta = lines.find(l => l.k === 'meta');
    const seen = new Map(); // pid -> Map lane -> {n, first}
    for (const l of lines) {
        if (l.k !== 'hs' || l.t < LANE_FROM || l.t >= LANE_TO) continue;
        for (const h of l.h) {
            if (!h[9]) continue;
            const lane = laneLabel([h[1], h[2]]);
            if (lane === 'base' || lane === 'other') continue;
            if (!seen.has(h[0])) seen.set(h[0], new Map());
            const m = seen.get(h[0]);
            if (!m.has(lane)) m.set(lane, { n: 0, first: l.t });
            m.get(lane).n++;
        }
    }
    const gold = new Map();
    for (const l of lines) if (l.k === 'gold' && l.t <= NW_AT) gold.set(l.pid, (gold.get(l.pid) ?? 0) + l.v);
    const heroes = meta.players.map(p => {
        const best = [...(seen.get(p.pid) ?? [])].sort((a, b) => b[1].n - a[1].n || a[1].first - b[1].first)[0];
        return { pid: p.pid, hero: p.hero.replace(/^npc_dota_hero_/, ''), team: p.team, lane: best?.[0] ?? null, pos: null, nw10: gold.get(p.pid) ?? 0 };
    });
    let swap = false;
    for (const team of [2, 3]) {
        const mine = heroes.filter(h => h.team === team);
        const inLane = lane => mine.filter(h => h.lane === lane).sort((a, b) => b.nw10 - a.nw10 || a.pid - b.pid);
        const safe = inLane(SAFE[team]);
        const off = inLane(SAFE[team] === 'bot' ? 'top' : 'bot');
        const mid = inLane('mid');
        if (safe.length !== 2 || off.length !== 2 || mid.length !== 1) { swap = true; continue; }
        [[mid[0], 2], [safe[0], 1], [safe[1], 5], [off[0], 3], [off[1], 4]].forEach(([h, pos]) => { h.pos = pos; });
    }
    return { heroes, swap };
}

module.exports = { heroRoles };

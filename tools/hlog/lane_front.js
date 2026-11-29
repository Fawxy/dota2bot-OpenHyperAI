'use strict';
// The lane creep front, one definition for replay_world.js (the danger read) and replay_sec.js (the per-second rows): of a team's lane creeps in
// a lane, the one nearest the enemy base. "Past" a front is measured towards that base point (docs/proposals/2026-11-30-pro-replays.md s6, s10).
const fs = require('fs');
const path = require('path');

const TOWERS = JSON.parse(fs.readFileSync(path.join(__dirname, 'map_towers.json'), 'utf8'));
// The enemy base a team pushes towards, for ordering creeps along a lane: the midpoint of the enemy's two last towers.
const BASE = {};
for (const team of [2, 3]) {
    const t = TOWERS[team === 2 ? 3 : 2].filter(x => x.i === 9 || x.i === 10);
    BASE[team] = { x: (t[0].x + t[1].x) / 2, y: (t[0].y + t[1].y) / 2 };
}
const LANES = ['top', 'mid', 'bot'];
const other = team => (team === 2 ? 3 : 2);

/**
 * `creeps[s]` is the lane creeps alive at second s, each `[x, y, team, lane, ...]`. Returns `front[s][team][lane] = [x, y, distance to the
 * enemy base]` of the team's creep nearest that base; a lane with no creep of the team has no entry.
 */
function computeFronts(creeps) {
    return creeps.map(list => {
        const f = { 2: {}, 3: {} };
        for (const [x, y, team, lane] of list) {
            if (!LANES.includes(lane)) continue;
            const b = BASE[team];
            const d = Math.hypot(x - b.x, y - b.y);
            const cur = f[team][lane];
            if (!cur || d < cur[2]) f[team][lane] = [x, y, d];
        }
        return f;
    });
}

module.exports = { TOWERS, BASE, LANES, other, computeFronts };

// Validity check for a dotactl batch manifest (WO-016 rule, WO-021): per game, the lineup (heroes and positions per team,
// master docs/team/lineups.md), the build stamp, every --set key of the game's arm, that the arm's state layer ran or did not,
// and that the game reached --until. The arm's --set keys must match exactly (none missing, none extra). Prints ok or the problems per game; exit 1 if any game has a problem.
// Usage: node lineup_check.js <manifest> <build> [--lineups <json>] [--arms <json>] [--until 1200]
'use strict';

const fs = require('fs');
const { readManifest } = require('./manifest');

// Lineups A/B/C (seeds 30, 8, 25): heroes by position 1-5, Radiant (2) and Dire (3).
const LINEUPS = {
    A: { 2: ['luna', 'sniper', 'pudge', 'earthshaker', 'jakiro'], 3: ['dragon_knight', 'zuus', 'sand_king', 'bounty_hunter', 'lich'] },
    B: { 2: ['sven', 'lion', 'tiny', 'warlock', 'witch_doctor'], 3: ['skeleton_king', 'oracle', 'bristleback', 'lich', 'omniknight'] },
    C: { 2: ['nevermore', 'necrolyte', 'windrunner', 'lich', 'lion'], 3: ['skeleton_king', 'dragon_knight', 'axe', 'bane', 'witch_doctor'] },
};
// Seeds that give each lineup in `--mode bots` (lineups.md).
const SEEDS = { A: 30, B: 8, C: 25 };
// Spare seeds (lineups.md "Spares"), named in a spec as "s24": usable by the selection rule, but their heroes were never recorded,
// so checkGame cannot name them (it checks the ten bots, a full 1-5 position set per team and the rest as for A/B/C).
const SPARE_SEEDS = { s24: 24, s22: 22, s27: 27, s12: 12 };
const seedOf = lineup => SEEDS[lineup] ?? SPARE_SEEDS[lineup];
const isSpare = lineup => Object.prototype.hasOwnProperty.call(SPARE_SEEDS, lineup);
const SPARE_NOTE = 'spare lineup (no recorded heroes): hero identity not checked, only that each team holds positions 1-5; games of one spare must show the same ten heroes';

/** The ten heroes of a log as "team:pos=hero" (last ev=bot line per pid), sorted: a spare's identity across its games. */
function heroSignature(text) {
    const pos = {};
    for (const m of text.matchAll(/ev=bot pid=(\d+) hero=(\w+) team=(\d) .*?pos=(\d)/g)) pos[m[1]] = `${m[3]}:${m[4]}=${m[2]}`;
    return Object.values(pos).sort().join(' ');
}
// Per arm: every --set the arm passes, whether ev=state lines (the state layer) must appear, and optionally `ours`: Ours
// switch values every bot's ev=bot `ours` field must show ({ "CoreLastHit": false }); a remote arm, which takes no --set, is
// told apart only by them. A value naming a team ({ "FarmLoop": "radiant" }) expects :1 on that team's five and :0 on the
// other's: the per-switch head-to-head (`Ours.FarmLoop=radiant`), and an Ours.Team arm, whose other team shows every switch 0.
const ARMS = {
    off: { set: ['Humaniser.Enable=false', 'Humaniser.States.Enable=false'], states: false },
    on: { set: ['Humaniser.States.Teams=all'], states: true },
};

/** An `ours` value naming a team ("radiant" or "dire", any case) as its number, else undefined (as ours.ts reads a switch). */
function teamOf(v) {
    const name = typeof v === 'string' ? v.toLowerCase() : '';
    return name === 'radiant' ? 2 : name === 'dire' ? 3 : undefined;
}

/** Problems with one game's log text (empty when valid). */
function checkGame(text, { lineup, arm, build, until = 1200, lineups = LINEUPS, arms = ARMS }) {
    const p = [];
    const pos = {}; // last ev=bot line per pid wins (a role change re-emits it)
    for (const m of text.matchAll(/ev=bot pid=(\d+) hero=(\w+) team=(\d) .*?build=(\S+) pos=(\d)([^\n]*)/g)) {
        pos[m[1]] = { hero: m[2], team: Number(m[3]), build: m[4], pos: Number(m[5]), ours: ((m[6] || '').match(/ ours=(\S+)/) || [])[1] };
    }
    const bots = Object.values(pos);
    if (bots.length !== 10) p.push(`${bots.length} bots`);
    const want = lineups[lineup];
    // An arm may carry its own build stamp (a remote arm is its own commit, batch.js "remote").
    const wantBuild = (arms[arm] && arms[arm].build) || build;
    if (!want && !isSpare(lineup)) p.push(`unknown lineup ${lineup}`);
    if (isSpare(lineup)) {
        for (const team of [2, 3]) {
            const got = bots.filter(b => b.team === team).map(b => b.pos).sort().join('');
            if (bots.length === 10 && got !== '12345') p.push(`team ${team} positions ${got}, not 1-5 once each`);
        }
    }
    for (const b of bots) {
        if (want && want[b.team][b.pos - 1] !== b.hero) p.push(`${b.hero} team ${b.team} pos ${b.pos}`);
        if (!b.build.startsWith(wantBuild)) p.push(`build ${b.build}`);
    }
    const spec = arms[arm];
    const set = (text.match(/ev=start [^\n]*?set="([^"]*)"/) || [, ''])[1];
    const states = (text.match(/ ev=state /g) || []).length;
    if (!spec) p.push(`unknown arm ${arm}`);
    else {
        // Split only before the next Key=: a value may hold commas itself (Overrides.ForceShove=r:bot,d:top, lctl2shove).
        const given = set.split(/[,\s]+(?=[A-Za-z_][\w.]*=)/).filter(Boolean);
        const wantSet = spec.set || [];
        const missing = wantSet.filter(k => !given.includes(k));
        if (missing.length) p.push(`${arm} arm: --set lacks ${missing.join(', ')} (set="${set}")`);
        // The arm's --set line exactly (WO-016): an extra key, such as an Enable=false on ON, is a different arm.
        const extra = given.filter(k => !wantSet.includes(k));
        if (extra.length) p.push(`${arm} arm: --set has extra ${extra.join(', ')} (set="${set}")`);
        if (spec.states !== states > 0) p.push(`${arm} arm: ev=state ${states}`);
        for (const [k, v] of Object.entries(spec.ours || {})) {
            const team = teamOf(v);
            for (const t of team ? [2, 3] : [null]) {
                const flag = `${k}:${(team ? t === team : v) ? 1 : 0}`;
                const wrong = bots.filter(b => (t === null || b.team === t) && !(b.ours || '').split(',').includes(flag));
                const who = t === null ? 'bots' : `bots of team ${t}`;
                if (wrong.length) p.push(`${arm} arm: ${wrong.length} ${who} lack ours ${flag} (${wrong[0].ours || 'no ours field'})`);
            }
        }
    }
    const stop = text.match(/\[DOTACTL\] t=([\d.]+) ev=stop/);
    if (!stop || Number(stop[1]) < until) p.push(`stopped at t=${stop ? stop[1] : '?'}`);
    return [...new Set(p)];
}

/** A problem when a spare lineup's ten heroes differ from the first game of that lineup seen (`sigs` carries them between calls). */
function spareDrift(sigs, lineup, text) {
    if (!isSpare(lineup)) return undefined;
    const sig = heroSignature(text);
    if (sigs[lineup] === undefined) { sigs[lineup] = sig; return undefined; }
    return sigs[lineup] === sig ? undefined : `heroes differ from the first ${lineup} game of this batch`;
}

function main(argv) {
    const opt = k => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : undefined);
    const [manifest, build] = argv;
    if (!manifest || !build) {
        console.error('usage: node lineup_check.js <manifest> <build> [--lineups <json>] [--arms <json>] [--until 1200]');
        process.exit(2);
    }
    const lineups = opt('lineups') ? JSON.parse(fs.readFileSync(opt('lineups'), 'utf8')) : LINEUPS;
    const arms = opt('arms') ? JSON.parse(fs.readFileSync(opt('arms'), 'utf8')) : ARMS;
    const until = Number(opt('until') || 1200);
    let bad = 0;
    const sigs = {};
    for (const g of readManifest(manifest)) {
        const text = fs.readFileSync(g.log, 'utf8');
        const p = checkGame(text, { lineup: g.lineup, arm: g.arm, build, until, lineups, arms });
        const drift = spareDrift(sigs, g.lineup, text);
        if (drift) p.push(drift);
        if (isSpare(g.lineup) && !sigs.noted) { console.log(`note: ${g.lineup}: ${SPARE_NOTE}`); sigs.noted = true; }
        console.log(`${g.label.padEnd(14)} ${p.length ? p.join('; ') : 'ok'}`);
        if (p.length) bad++;
    }
    process.exit(bad ? 1 : 0);
}

if (require.main === module) main(process.argv.slice(2));

module.exports = { checkGame, LINEUPS, SEEDS, SPARE_SEEDS, SPARE_NOTE, seedOf, isSpare, spareDrift, ARMS };

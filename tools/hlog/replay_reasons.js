'use strict';
// The gold and XP reason codes of the combat log (`hero_gain.reason`), named from what each code lines up with in a game's other rows, not from
// memory of Valve's enum (proposal 2026-11-30-pro-replays.md s4 item 5). `node hlog.js schema reasons` prints REASONS; `node replay_reasons.js
// <store> <game label | id>...` recounts the evidence (reasonEvidence) in games the store holds, from rp_unit deaths and hero deaths.
//
// An entry is matched, in this order, to: a lane creep death by the same pid within 0.35 s (rp_unit; `deny` when the killer was the creep's own
// team), a neutral death likewise, the pid's own hero dying within 1 s (its last hero_pos row), an enemy hero dying within 1 s while the pid
// was its last attacker (unit_hit; `kill`) or not (`assist`), a lane or neutral creep dying within 0.35 s whoever killed it (`creep_near`: XP
// goes to every hero near), else `none`. `team` counts entries that three or more heroes got at one instant (a rune or a building: those
// are not in rp_unit, so they can only be told by their shape and place). Status: measured = at least 80% of a code's entries (over the games
// counted) match the row its name says; unverified = the name rests on shape or place, or the code is unexplained.
const fs = require('fs');

const MATCH_S = 0.35;
const HERO_S = 1;
const COLS = ['n', 'sum', 'neg', 'lane', 'neutral', 'deny', 'own_death', 'kill', 'assist', 'creep_near', 'team', 'none'];

/** The named codes, from the first 12:00 of 10 pro games (and one public game for code 23) (`node replay_reasons.js <store> <labels>` recounts them). `count` is what the evidence column says. */
const REASONS = [
    { kind: 'gold', code: 1, name: 'death', status: 'measured', evidence: 'negative; 120 of 122 at the pid\'s own hero death (98%). Not in OpenDota\'s gold_t' },
    { kind: 'gold', code: 12, name: 'hero_kill_or_assist', status: 'measured', evidence: '408 of 412 within 1 s of a hero death (99%): 217 by the victim\'s last attacker (kill), 182 by others (assist), 9 the pid\'s own death' },
    { kind: 'gold', code: 13, name: 'lane_creep', status: 'measured', evidence: '3851 of 4150 at a lane creep death by the same pid (93%), 34-40 gold each; 276 more at a creep death by another unit (a summon\'s or a denier\'s kill)' },
    { kind: 'gold', code: 14, name: 'neutral', status: 'measured', evidence: '1379 of 1529 at a neutral death by the same pid (90%)' },
    { kind: 'gold', code: 23, name: 'midas_creep', status: 'unverified', evidence: '9 of 9 at a creep death by the same pid, always 160: the bonus of a Hand of Midas use; one hero in one public game, none in the pro ten' },
    { kind: 'gold', code: 6, name: 'sell', status: 'unverified', evidence: 'values 15-500, never at a kill; left out of OpenDota\'s gold_t (the error of the heroes that have it falls from 29% to 11% when dropped); no ITEM sell entry to match' },
    { kind: 'gold', code: 17, name: 'bounty_rune', status: 'unverified', evidence: 'the whole team at one instant, 40 at 0:00 rising to 52 by 10:00, at rune spots; no rune table to match' },
    { kind: 'gold', code: 11, name: 'building', status: 'unverified', evidence: 'the whole team at one instant, 37-175 rising with time; buildings are not in rp_unit' },
    { kind: 'gold', code: 16, name: 'unexplained', status: 'unverified', evidence: '25-65, four heroes at one instant, with code 21 for a fifth, at a Wisdom shrine in two of the games' },
    { kind: 'gold', code: 21, name: 'unexplained', status: 'unverified', evidence: 'as 16: the fifth hero of the instant' },
    { kind: 'gold', code: 0, name: 'unspecified', status: 'unverified', evidence: '10-34, a few a game, with an xp 0 or 10 at the same instant' },
    { kind: 'gold', code: 19, name: 'unexplained', status: 'unverified', evidence: '-22 to 50, near the fountain' },
    { kind: 'gold', code: 20, name: 'unexplained', status: 'unverified', evidence: '100-145, a few a game, centre of the map' },
    { kind: 'gold', code: 22, name: 'unexplained', status: 'unverified', evidence: '5-100, on lanes; 2 of 21 at a hero kill' },
    { kind: 'xp', code: 1, name: 'hero_kill', status: 'measured', evidence: '253 of 256 within 1 s of a hero death (99%)' },
    { kind: 'xp', code: 2, name: 'creep', status: 'measured', evidence: '9190 of 9316 (99%) at a lane or neutral creep death within 0.35 s: 5011 by the same pid, 4164 by another unit' },
    { kind: 'xp', code: 4, name: 'wisdom_shrine', status: 'unverified', evidence: 'always 200, in pairs of heroes at about 7:00 and 7:30, at (-8000, 1000) and (8000, -1000)' },
    { kind: 'xp', code: 0, name: 'unspecified', status: 'unverified', evidence: 'mostly 0' },
    { kind: 'xp', code: 7, name: 'unexplained', status: 'unverified', evidence: '24-37, one hero every 90 s or so' },
    { kind: 'xp', code: 8, name: 'unexplained', status: 'unverified', evidence: '16-98, near creeps on lanes' },
];

function reasonEvidence(db, gameId, until = 720) {
    const num = v => (typeof v === 'bigint' ? Number(v) : v);
    const rows = sql => db.prepare(sql).all(gameId).map(r => Object.fromEntries(Object.entries(r).map(([k, v]) => [k, num(v)])));
    const gains = rows(`SELECT t, pid, kind, v, reason FROM hero_gain WHERE game_id = ? AND t <= ${until} ORDER BY t`);
    const kills = rows("SELECT t1 AS t, by_pid AS pid, kind, by_kind FROM rp_unit WHERE game_id = ? AND end = 'death' AND by_pid IS NOT NULL");
    const teams = new Map(rows('SELECT pid, team FROM rp_hero WHERE game_id = ?').map(r => [r.pid, r.team]));
    for (const r of rows('SELECT DISTINCT pid, team FROM ev_bot WHERE game_id = ?')) if (!teams.has(r.pid)) teams.set(r.pid, r.team);
    // hero_pos has no row while a hero is dead: a death is a row with no successor within 0.3 s (the index (game_id, pid, t) serves the probe)
    const last = db.prepare('SELECT max(t) AS t FROM hero_pos WHERE game_id = ?').get(gameId).t;
    const died = db.prepare(`SELECT a.pid AS victim, a.t AS t FROM hero_pos a WHERE a.game_id = ? AND a.t < ?
        AND NOT EXISTS (SELECT 1 FROM hero_pos b WHERE b.game_id = a.game_id AND b.pid = a.pid AND b.t > a.t AND b.t < a.t + 0.3)`)
        .all(gameId, last - 0.5).map(r => ({ victim: num(r.victim), t: num(r.t) }));
    const hits = rows("SELECT t, ap, tp FROM unit_hit WHERE game_id = ? AND tk = 'hero' AND ak = 'hero'");
    const lastBy = died.map(d => ({ ...d, by: hits.filter(h => h.tp === d.victim && h.t <= d.t + 0.3 && h.t >= d.t - 3).sort((a, b) => b.t - a.t)[0]?.ap }));
    const allDeaths = rows("SELECT t1 AS t FROM rp_unit WHERE game_id = ? AND end = 'death'").map(r => r.t);
    const out = {};
    for (const g of gains) {
        const o = out[`${g.kind}:${g.reason}`] ??= { kind: g.kind, code: g.reason, n: 0, sum: 0, neg: 0, lane: 0, neutral: 0, deny: 0, own_death: 0, kill: 0, assist: 0, creep_near: 0, team: 0, none: 0 };
        o.n++; o.sum += g.v; if (g.v < 0) o.neg++;
        const k = kills.find(x => x.pid === g.pid && Math.abs(x.t - g.t) <= MATCH_S);
        const own = died.some(d => d.victim === g.pid && Math.abs(d.t - g.t) <= HERO_S);
        const foe = lastBy.filter(d => teams.get(d.victim) !== teams.get(g.pid) && Math.abs(d.t - g.t) <= HERO_S);
        if (k) o[k.by_kind === 'deny' ? 'deny' : k.kind === 'lane' ? 'lane' : 'neutral']++;
        else if (own) o.own_death++;
        else if (foe.some(d => d.by === g.pid)) o.kill++;
        else if (foe.length) o.assist++;
        else if (kills.some(x => Math.abs(x.t - g.t) <= MATCH_S) || allDeaths.some(t => Math.abs(t - g.t) <= MATCH_S)) o.creep_near++;
        else o.none++;
        if (gains.filter(x => x.kind === g.kind && x.reason === g.reason && Math.abs(x.t - g.t) < 0.05).length >= 3) o.team++;
    }
    return Object.values(out).sort((a, b) => (a.kind === b.kind ? a.code - b.code : a.kind < b.kind ? -1 : 1));
}

if (require.main === module) {
    const { Store } = require('./store');
    const [file, ...games] = process.argv.slice(2);
    const store = new Store(file);
    const tot = new Map();
    for (const label of games) {
        const id = /^\d+$/.test(label) ? Number(label) : store.query('SELECT game_id FROM games WHERE label = ?', label)[0].game_id;
        for (const o of reasonEvidence(store.db, id)) {
            const t = tot.get(`${o.kind}:${o.code}`) ?? { ...o, ...Object.fromEntries(COLS.map(k => [k, 0])) };
            for (const k of COLS) t[k] += o[k];
            tot.set(`${o.kind}:${o.code}`, t);
        }
    }
    console.log(['kind', 'code', ...COLS].join('\t'));
    for (const t of [...tot.values()].sort((a, b) => (a.kind === b.kind ? a.code - b.code : a.kind < b.kind ? -1 : 1))) console.log(Object.values(t).join('\t'));
    store.close();
}

module.exports = { REASONS, reasonEvidence };

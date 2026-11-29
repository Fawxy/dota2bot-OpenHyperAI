'use strict';
// The gold and XP reason codes of the combat log (`hero_gain.reason`), named from what each code lines up with in a game's other rows, not from
// memory of Valve's enum (proposal 2026-11-30-pro-replays.md s4 item 5). `node hlog.js schema reasons` prints REASONS; `node replay_reasons.js
// <store> <game label | id>...` recounts the evidence (reasonEvidence) in games the store holds, from rp_unit deaths and hero deaths.
//
// An entry is matched, in this order, to: a lane creep death by the same pid within 0.35 s (rp_unit; `deny` when the killer was the creep's own
// team), a neutral death likewise, the pid's own hero dying within 1 s (hero_pos alive 1 to 0), an enemy hero dying within 1 s while the pid
// was its last attacker (unit_hit; `kill`) or not (`assist`), else `none`. Buildings are not in rp_unit, so a tower or barracks bounty can only
// be told by its shape (the whole team at one instant, one value).
const fs = require('fs');

const MATCH_S = 0.35;
const HERO_S = 1;

/** name, status (measured: at least 80% of its entries match the row its name says, over the games counted; unverified: the name rests on shape or is unexplained) and the evidence in words. */
const REASONS = [
    { kind: 'gold', code: 1, name: 'death', status: 'measured', evidence: 'negative; at the pid\'s own hero death (loss of unreliable gold)' },
    { kind: 'gold', code: 12, name: 'hero_kill', status: 'unverified', evidence: 'positive; at an enemy hero death; the killer\'s share matches its last attacker, the rest (assists) do not: see the counts' },
    { kind: 'gold', code: 13, name: 'lane_creep', status: 'measured', evidence: 'at a lane creep death by the same pid, 34-40 each: last hits' },
    { kind: 'gold', code: 14, name: 'neutral', status: 'measured', evidence: 'at a neutral death by the same pid' },
];

function reasonEvidence(db, gameId, until = 720) {
    const num = v => (typeof v === 'bigint' ? Number(v) : v);
    const rows = sql => db.prepare(sql).all(gameId).map(r => Object.fromEntries(Object.entries(r).map(([k, v]) => [k, num(v)])));
    const gains = rows(`SELECT t, pid, kind, v, reason FROM hero_gain WHERE game_id = ? AND t <= ${until} ORDER BY t`);
    const kills = rows("SELECT t1 AS t, by_pid AS pid, kind, by_kind FROM rp_unit WHERE game_id = ? AND end = 'death' AND by_pid IS NOT NULL");
    const teams = new Map(rows('SELECT pid, team FROM rp_hero WHERE game_id = ?').map(r => [r.pid, r.team]));
    for (const r of rows('SELECT DISTINCT pid, team FROM ev_bot WHERE game_id = ?')) if (!teams.has(r.pid)) teams.set(r.pid, r.team);
    const died = rows(`SELECT a.pid AS victim, a.t FROM hero_pos a JOIN hero_pos b ON b.game_id = a.game_id AND b.pid = a.pid AND abs(b.t - a.t + 0.2) < 0.01
        WHERE a.game_id = ? AND a.alive = 0 AND b.alive = 1`);
    const hits = rows("SELECT t, ap, tp FROM unit_hit WHERE game_id = ? AND tk = 'hero' AND ak = 'hero'");
    const lastBy = died.map(d => ({ ...d, by: hits.filter(h => h.tp === d.victim && h.t <= d.t + 0.3 && h.t >= d.t - 3).sort((a, b) => b.t - a.t)[0]?.ap }));
    const out = {};
    for (const g of gains) {
        const o = out[`${g.kind}:${g.reason}`] ??= { kind: g.kind, code: g.reason, n: 0, sum: 0, neg: 0, lane: 0, neutral: 0, deny: 0, own_death: 0, kill: 0, assist: 0, none: 0 };
        o.n++; o.sum += g.v; if (g.v < 0) o.neg++;
        const k = kills.find(x => x.pid === g.pid && Math.abs(x.t - g.t) <= MATCH_S);
        const own = died.some(d => d.victim === g.pid && Math.abs(d.t - g.t) <= HERO_S);
        const foe = lastBy.filter(d => teams.get(d.victim) !== teams.get(g.pid) && Math.abs(d.t - g.t) <= HERO_S);
        if (k) o[k.by_kind === 'deny' ? 'deny' : k.kind === 'lane' ? 'lane' : 'neutral']++;
        else if (own) o.own_death++;
        else if (foe.some(d => d.by === g.pid)) o.kill++;
        else if (foe.length) o.assist++;
        else o.none++;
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
            const t = tot.get(`${o.kind}:${o.code}`) ?? { ...o, n: 0, sum: 0, neg: 0, lane: 0, neutral: 0, deny: 0, own_death: 0, kill: 0, assist: 0, none: 0 };
            for (const k of ['n', 'sum', 'neg', 'lane', 'neutral', 'deny', 'own_death', 'kill', 'assist', 'none']) t[k] += o[k];
            tot.set(`${o.kind}:${o.code}`, t);
        }
    }
    console.log(['kind', 'code', 'n', 'sum', 'neg', 'lane', 'neutral', 'deny', 'own_death', 'kill', 'assist', 'none'].join('\t'));
    for (const t of [...tot.values()].sort((a, b) => (a.kind === b.kind ? a.code - b.code : a.kind < b.kind ? -1 : 1))) console.log(Object.values(t).join('\t'));
    store.close();
}

module.exports = { REASONS, reasonEvidence };

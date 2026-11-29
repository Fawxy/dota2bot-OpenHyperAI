#!/usr/bin/env node
'use strict';
// Grades damage_proxy.js against the game's own value: for each sampled ev=cut line of a recorded game (log + its replay in the store),
// every visible enemy hero's `e3`/`e6` (the bot's SpellReady.DamageOn on the cut's bot over 3 and 6 s) against the proxy at the same second.
//   node proxy_grade.js --db <store> --log <log> [--log <log> ...] [--per-game 300] [--json] [--pairs <out.ndjson>]
// Rows with a real value of 0 are counted apart (a relative error needs a denominator). The pairs file holds numbers only.
const fs = require('fs');
const { readGames } = require('./cut');
const { openStore, loadGame, damageOn } = require('./replay_world');
const { setSpellClasses } = require('./damage_proxy');

const argv = process.argv.slice(2);
const opt = (k, d) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : d; };
const logs = argv.flatMap((a, i) => (a === '--log' ? [argv[i + 1]] : []));
const perGame = Number(opt('--per-game', 300));
const db = openStore(opt('--db'));

const q = (a, p) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : NaN; };

const pairs = [];
for (const log of logs) {
    const games = readGames(fs.readFileSync(log, 'utf8'));
    const row = db.prepare('SELECT game_id FROM games WHERE file = ? ORDER BY game DESC LIMIT 1').get(log);
    if (!row) { console.error(`${log} is not in the store`); continue; }
    const g = games[games.length - 1];
    const cuts = g.cuts.filter(c => c.he !== undefined && c.he !== '' && Number(c.t) > 0 && Number(c.t) < 700);
    const G = loadGame(db, row.game_id, 700);
    const step = Math.max(1, Math.floor(cuts.length / perGame));
    for (let i = 0; i < cuts.length; i += step) {
        const c = cuts[i];
        const t = Number(c.t), bot = Number(c.pid);
        for (const r of c.he.split(';')) {
            const [pid, , , , , , , , , e3, e6, ill] = r.split(',').map(Number);
            if (ill) continue;
            const p3 = damageOn(G, pid, bot, t, 3), p6 = damageOn(G, pid, bot, t, 6);
            if (p3 === undefined) continue;
            setSpellClasses(['counted', 'left_out', 'unknown']);
            const s3 = damageOn(G, pid, bot, t, 3), s6 = damageOn(G, pid, bot, t, 6);
            setSpellClasses([]);
            pairs.push({ g: row.game_id, t, bot, e: pid, r3: e3, r6: e6, p3: Math.round(p3), p6: Math.round(p6), s3: Math.round(s3), s6: Math.round(s6) });
        }
    }
}

function grade(real, prox) {
    const used = pairs.filter(p => p[real] > 0);
    const rel = used.map(p => Math.abs(p[prox] - p[real]) / p[real]);
    const abs = used.map(p => Math.abs(p[prox] - p[real]));
    const bias = used.map(p => p[prox] - p[real]);
    return {
        pairs: pairs.length, real_zero: pairs.length - used.length, n: used.length,
        rel_median: q(rel, 0.5), rel_p90: q(rel, 0.9), abs_median: q(abs, 0.5), abs_p90: q(abs, 0.9), bias_median: q(bias, 0.5),
        real_median: q(used.map(p => p[real]), 0.5),
    };
}
const out = { attacks_e3: grade('r3', 'p3'), attacks_e6: grade('r6', 'p6'), with_spells_e3: grade('r3', 's3'), with_spells_e6: grade('r6', 's6') };
if (opt('--pairs')) fs.writeFileSync(opt('--pairs'), pairs.map(p => JSON.stringify(p)).join('\n') + '\n');
console.log(JSON.stringify(out, (k, v) => (typeof v === 'number' ? Math.round(v * 1000) / 1000 : v), 1));

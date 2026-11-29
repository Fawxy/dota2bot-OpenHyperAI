#!/usr/bin/env node
'use strict';
// Checks replay_world.js against what the bot logged: for each start gate of a recorded game (an ev=cut kind=gate line with its ev=threat beside
// it, the threat read Danger.At wraps), Danger.At on a world built from the replay frame at the same second, and on the log's own cut world,
// against the logged reach (heroes in reach, = dn), burst (= dbu), ally (= dal) and tower (= dtw). The logs of the recorded games hold no danger
// parts (`dre`, `dbu` on a begin line: the shadow is from 27/11/2026, the recorded games from 18/11/2026 and before).
//   node adapter_check.js --db <store> --log <log> [--log <log> ...] [--max 400] [--json]
// The walk of a gate starts at its `from`, which can differ from where the hero stands: the world's hero is put there.
const fs = require('fs');
const { readGames, worldOf, replay } = require('./cut');
const { openStore, loadGame, worldAt } = require('./replay_world');

const argv = process.argv.slice(2);
const opt = (k, d) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : d; };
const logs = argv.flatMap((a, i) => (a === '--log' ? [argv[i + 1]] : []));
const db = openStore(opt('--db'));
const max = Number(opt('--max', 400));

const tally = () => ({ n: 0, dn: 0, dbu_close: 0, dbu_abs: [], dal: 0, dtw: 0, pids: 0 });
const T = { replay: tally(), cut: tally() };

function compare(t, parts, th) {
    t.n++;
    const logged = { dn: Number(th.reach), dbu: Number(th.burst), dal: Number(th.ally), dtw: th.tower === 'true' || th.tower === '1' ? 1 : 0 };
    if (parts.dn === logged.dn) t.dn++;
    if (Math.abs(parts.dbu - logged.dbu) <= 0.05) t.dbu_close++;
    t.dbu_abs.push(Math.abs(parts.dbu - logged.dbu));
    if (parts.dal === logged.dal) t.dal++;
    if (parts.dtw === logged.dtw) t.dtw++;
    const a = parts.reach.map(r => r.pid).sort((x, y) => x - y).join(','), b = (th.rpid || '').split(',').filter(Boolean).map(Number).sort((x, y) => x - y).join(',');
    if (a === b) t.pids++;
}

let used = 0;
for (const log of logs) {
    const games = readGames(fs.readFileSync(log, 'utf8'));
    const row = db.prepare('SELECT game_id FROM games WHERE file = ? ORDER BY game DESC LIMIT 1').get(log);
    if (!row) continue;
    const game = games[games.length - 1];
    const G = loadGame(db, row.game_id, 700);
    const gates = game.cuts.filter(c => c.kind === 'gate' && game.threats.has(`${c.pid}@${c.t}@${c.who}`) && Number(c.t) > 0 && Number(c.t) < 700);
    const step = Math.max(1, Math.floor(gates.length / (max / logs.length)));
    for (let i = 0; i < gates.length; i += step) {
        const c = gates[i];
        const th = game.threats.get(`${c.pid}@${c.t}@${c.who}`);
        const lw = worldOf(game, c);
        const [fx, fy] = c.fm.split(',').map(Number), [px, py] = c.pl.split(',').map(Number);
        lw.bot.x = fx; lw.bot.y = fy;
        lw.place = { x: px, y: py }; lw.secs = Number(th.hz);
        const rw = worldAt(G, Number(c.pid), Number(c.t));
        if (!rw) continue;
        rw.bot.x = fx; rw.bot.y = fy;
        rw.place = lw.place; rw.secs = lw.secs;
        compare(T.cut, replay('danger_at', lw).parts, th);
        compare(T.replay, replay('danger_at', rw).parts, th);
        used++;
    }
}

const q = (a, p) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : NaN; };
const res = {};
for (const [k, t] of Object.entries(T)) {
    res[k] = { n: t.n, dn_match: t.dn / t.n, reach_pids_match: t.pids / t.n, dbu_within_0_05: t.dbu_close / t.n, dbu_abs_median: q(t.dbu_abs, 0.5), dbu_abs_p90: q(t.dbu_abs, 0.9), dal_match: t.dal / t.n, dtw_match: t.dtw / t.n };
}
console.log(JSON.stringify(res, (k, v) => (typeof v === 'number' ? Math.round(v * 1000) / 1000 : v), 1));

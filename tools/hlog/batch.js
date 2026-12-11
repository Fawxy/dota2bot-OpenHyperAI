// One batch of paired games from a JSON spec: one-shot `dotactl run` per game, arms interleaved, then lineup_check, the log
// bank and the tripwires. Run it as a background shell job (skill eval-run); it never holds the client between games.
// Usage: node batch.js <spec.json> [--dry-run]
//        node batch.js --stop <name> [--at-rep]     ask the running batch <name> to stop (below)
// A spec's Ours values (set "Ours.K=v", ours) that the bot would read as off (a misspelt team, `on`) are a usage error before any game.
//
// Spec (paths relative to the master root unless absolute):
//   { "name": "s1", "commit": "b2d2ba9",                          the bot commit every arm runs (dotactl --commit: its snapshot)
//     "lineups": ["A", "B", "C", "A", "B"],                       one rep per entry; a spare seed is "s24" (also s22, s27, s12):
//                                                                 seed 24, label <name>_s24_<arm>_<rep>, hero identity not checked
//     "arms": { "on":  { "set": [], "states": true },             arm order rotates by one each rep; an arm may name
//                                                                 its own "commit" (two builds compared) and "build"
//               "off": { "set": ["Humaniser.Enable=false", "Humaniser.States.Enable=false"], "states": false } },
//     "until": "20:00", "timescale": 8, "mode": "bots", "args": [],   args: extra dotactl run arguments
//     "validUntil": 600, "note": "...",                           optional, copied into the bank entries
//     "er": "tools/hlog/bars/er-ER-nnn.json", "look": 9, "n": 5 }   optional: stop when decided (below)
//
// Stop when decided (GOVERNANCE.md s5): with `er` (an ER spec, relative to this repo's root unless absolute) the batch judges
// the spec's bars after each game (decide.js; `look` = games per arm at the interim look, `n` = games per seed for the
// MDE, default 5) and stops once no remaining game can change a bar, printing `decide: <reason>` after every game.
//
// Remote (dotactl serve on another machine, REQUESTS D7): "remote": true reads { host, token, client } from
//   ~/.dotactl/remote-client.json; each arm names a pushed commit instead of --set (remote jobs take none):
//   "arms": { "on": { "branch": "remote/<client>/x-on", "sha": "<40 hex>", "states": true, "ours": { "X": true } }, ... }.
//   No commit. The host stamps an arm with its sha's first 8 characters, which is the build lineup_check expects unless
//   the arm or the spec names a `build` (for an arm whose commit carries its own bots/FunLib/humaniser/build_info.lua). A game's game.log is saved to ~/.dotactl/logs/<time>-<label>.log
//   so hlog ingests it; a failed job is retried once like a local run. "record": true asks the host to keep the SourceTV
//   replay and saves it beside the log as <time>-<label>.dem (also in the host's job directory, which keeps the newest jobs). `ours` is checked by lineup_check (ev=bot ours); a value naming a team ("radiant", "dire") expects that team on and the other off.
//   `"drill": "<name>"` runs a drill the host's recipes.json knows (the job carries only the name; its steps are the host's; a local run gets `--drill`). `until` is still required and replaces the drill's default.
//
// Manifest: ~/.dotactl/batches/<name>.manifest, one `status=ok|fail label=... seed= arm= lineup= log=...` line per game.
// Local commits: each arm's commit (its own, else the spec's) is resolved to a full sha once when the batch starts and printed,
// and every game passes `--commit <sha>`; name a sha, not a branch, so a resumed batch runs what it began with. The build
// stamp lineup_check expects is the arm's own `build`, else the spec's, else the commit's first 8 characters (the snapshot's stamp).
//
// Stopping cleanly (local and remote alike): `node batch.js --stop <name>` writes ~/.dotactl/batches/<name>.stop and exits 0; the
// running batch looks for it before queueing each game, never during one. `--stop <name> --at-rep` asks it to finish the current
// rep first (the games left in the rep of the last game run, so every arm has the same games), then stop. A stop prints
// `stopped: <reason>` with the games done and left, runs the normal end (lineup_check, bank, tripwires) on what finished, deletes the
// stop file and exits 5 (1 or 4 instead when lineup_check or a tripwire failed; the `stopped:` line is printed either way).
// A stop file found when a batch starts is stale: it is deleted with a note and the batch runs. Run the same spec again to resume.
//
// Resumable: a label already `status=ok` is skipped. A failed game is retried once, then the batch stops (exit 1). The curfew stops it (exit 3); a
// usage error is exit 2; a requested stop is exit 5. Labels are <name>_<lineup>_<arm>_<rep>.
//
// Tripwires (checks.js TRIPWIRES): run on every finished game of the batch, whether lineup_check passed it or not; only
// failures print. They keep no game out of the bank; a batch with one exits 4 (1 when lineup_check failed a game too).
// A drill batch has none: its heroes are placed, so a full game's outcomes are not owed.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const { readManifest } = require('./manifest');
const { checkGame, SEEDS, seedOf, isSpare, spareDrift, SPARE_NOTE } = require('./lineup_check');
const bank = require('./bank');
const { decide } = require('./decide');
const { tripReport } = require('./checks');

const MASTER = path.resolve(__dirname, '../../../..');
const BATCHES = path.join(os.homedir(), '.dotactl', 'batches');

function seconds(until) {
    const m = String(until).match(/^(\d+):(\d\d)$/);
    return m ? Number(m[1]) * 60 + Number(m[2]) : Number(until);
}

const TEAM_NAMES = ['radiant', 'dire'];

/** Whether an Ours value is one the bot reads (ours.ts): a boolean or a team (Ours.Team also takes false, not true). */
function validOursValue(key, v) {
    const isTeam = (typeof v === 'string' && TEAM_NAMES.includes(v.toLowerCase())) || v === 2 || v === 3;
    return isTeam || (key === 'Team' ? v === false : typeof v === 'boolean');
}

/**
 * Every problem in a spec's Ours values, as messages: a `set` entry Ours.<Key>=<value> (parsed as dotactl's parseSet does:
 * digits a number, true and false booleans, else a string) or an `ours` value that the bot would silently read as off.
 */
function oursProblems(spec) {
    const out = [];
    for (const [arm, a] of Object.entries(spec.arms || {})) {
        for (const entry of a.set || []) {
            const m = String(entry).match(/^Ours\.(\w+)=(.*)$/);
            if (!m) continue;
            const raw = m[2];
            const v = /^-?\d+(\.\d+)?$/.test(raw) ? Number(raw) : raw === 'true' ? true : raw === 'false' ? false : raw;
            if (!validOursValue(m[1], v)) out.push(`arm ${arm}: set "${entry}": Ours.${m[1]} takes ${m[1] === 'Team' ? 'false' : 'true, false'}, radiant, dire, 2 or 3, not ${JSON.stringify(raw)}`);
        }
        for (const [k, v] of Object.entries(a.ours || {})) {
            if (typeof v !== 'boolean' && !(typeof v === 'string' && TEAM_NAMES.includes(v.toLowerCase()))) out.push(`arm ${arm}: ours.${k} is ${JSON.stringify(v)}, not a boolean or a team name (radiant, dire)`);
        }
    }
    return out;
}

/** The games of a spec in run order: { label, rep, lineup, seed, arm, set, commit }. */
function plan(spec) {
    const arms = Object.keys(spec.arms);
    const games = [];
    spec.lineups.forEach((lineup, i) => {
        const rep = i + 1;
        const order = arms.map((_, k) => arms[(k + i) % arms.length]);
        for (const arm of order) {
            games.push({ label: `${spec.name}_${lineup}_${arm}_${rep}`, rep, lineup, seed: seedOf(lineup), arm, set: spec.arms[arm].set || [], commit: spec.arms[arm].commit || spec.commit });
        }
    });
    return games;
}

const stopPath = name => path.join(BATCHES, `${name}.stop`);

/** The stop request for a batch, { atRep }, or undefined when none is pending. */
function readStop(name) {
    let text;
    try { text = fs.readFileSync(stopPath(name), 'utf8'); } catch (e) { return undefined; }
    try { return { atRep: JSON.parse(text).atRep === true }; } catch (e) { return { atRep: false }; }
}

/**
 * Why the batch stops before games[i], or undefined to run it. A plain request stops at once. An at-rep request lets the rep of
 * the game before games[i] finish (the plan lists a rep's games together), so it stops only when games[i] opens a rep; a resumed
 * batch starting mid-rep therefore finishes that rep. `done` is the count of ok games, for the message.
 */
function stopReason(req, games, i, done) {
    if (!req) return undefined;
    const left = games.length - done;
    if (!req.atRep) return `stop requested; ${done} games done, ${left} left`;
    if (i > 0 && games[i - 1].rep === games[i].rep) return undefined;
    return `stop requested at the end of rep ${i > 0 ? games[i - 1].rep : 0}; ${done} games done, ${left} left`;
}

/** `--stop <name> [--at-rep]`: writes the stop file; exit code. */
function requestStop(argv) {
    const name = argv[argv.indexOf('--stop') + 1];
    if (!name || name.startsWith('--') || !/^[\w.-]+$/.test(name)) {
        console.error('usage: node batch.js --stop <name> [--at-rep]');
        return 2;
    }
    const atRep = argv.includes('--at-rep');
    fs.mkdirSync(BATCHES, { recursive: true });
    fs.writeFileSync(stopPath(name), JSON.stringify({ atRep, at: new Date().toISOString() }));
    console.log(`stop requested for ${name}${atRep ? ' at the end of the current rep' : ' before its next game'}: ${stopPath(name)}`);
    return 0;
}

/** One line naming the arms and the game count, so a 5+5 spec is seen before it queues. */
function planSummary(spec, games) {
    const arms = Object.keys(spec.arms);
    return `${games.length} games: ${spec.lineups.length} reps x ${arms.length} arm${arms.length === 1 ? '' : 's'} (${arms.join(', ')})`;
}

/** git in this checkout (any checkout of the bot repo shares its commits). */
function git(args) {
    return spawnSync('git', ['-C', path.resolve(__dirname, '../..'), ...args], { encoding: 'utf8' });
}

/** The commit's full sha and short sha (the build stamp its snapshot carries), or undefined when the repo has no such commit. */
function revParse(rev) {
    const r = git(['rev-parse', '--verify', '--quiet', '--end-of-options', `${rev}^{commit}`]);
    if (r.status !== 0) return undefined;
    const sha = r.stdout.trim();
    return { sha, short: sha.slice(0, 8) };
}

/**
 * A local spec with every arm's commit resolved to a full sha and its expected build stamp filled in (see the header).
 * Throws on a commit the repo lacks. `resolve` is for tests.
 */
function pinCommits(spec, resolve = revParse) {
    const arms = {};
    for (const [name, arm] of Object.entries(spec.arms)) {
        const rev = arm.commit || spec.commit;
        if (!rev) throw new Error(`arm ${name} has no commit (spec "commit" or the arm's own)`);
        const c = resolve(rev);
        if (!c) throw new Error(`arm ${name}: no commit ${rev} in the bot repo`);
        arms[name] = { ...arm, commit: c.sha, build: arm.build || spec.build || c.short };
    }
    return { ...spec, arms };
}

/** A remote spec with every arm's expected build stamp filled in: its own, else the spec's, else what the host stamps its commit with. */
function pinRemote(spec) {
    const arms = {};
    for (const [name, arm] of Object.entries(spec.arms)) {
        if (!/^[0-9a-f]{40}$/.test(arm.sha || '')) throw new Error(`arm ${name} needs a full "sha" (the pushed commit)`);
        arms[name] = { ...arm, build: arm.build || spec.build || arm.sha.slice(0, 8) };
    }
    return { ...spec, arms };
}

/** dotactl run arguments for one game. */
function runArgs(spec, game) {
    const args = ['run', '--commit', game.commit];
    args.push('--mode', spec.mode || 'bots', '--seed', String(game.seed), '--timescale', String(spec.timescale || 8),
        '--until', String(spec.until), '--no-analyse', '--label', game.label);
    if (spec.drill) args.push('--drill', spec.drill);
    for (const s of game.set) args.push('--set', s);
    return args.concat(spec.args || []);
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

/** "M:SS" for the server (it accepts no bare seconds). */
function clock(until) {
    const t = seconds(until);
    return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`;
}

/** The remote job body for one game: the arm's pushed commit, the lineup seed and the spec's clock. */
function remoteJob(spec, game) {
    const arm = spec.arms[game.arm];
    const job = { branch: arm.branch, sha: arm.sha, until: clock(spec.until), seed: game.seed, timescale: spec.timescale || 8, label: game.label };
    if (spec.record === true) job.record = true;
    if (spec.drill) job.drill = spec.drill;
    return job;
}

/** A curfew on the host ends the job failed with dotactl's own wording (dotactl.js curfewError). */
const CURFEW = /closed by the user/i;

/**
 * Runs one game on the remote host; resolves to { ok, log, out, curfew }. Polls every `poll` ms (the server cannot
 * notify); `maxBadPolls` answers in a row without a job state (an HTTP error, an unreachable host) give up on the game.
 * `fetchFn`/`sleepFn` are for tests.
 */
async function runRemote(cfg, spec, game, { poll = 30000, maxBadPolls = 20, fetchFn = fetch, sleepFn = sleep, logs = path.join(os.homedir(), '.dotactl', 'logs') } = {}) {
    const H = { Authorization: `Bearer ${cfg.token}`, 'Content-Type': 'application/json' };
    const json = async r => { try { return await r.json(); } catch (e) { return {}; } };
    let r, job;
    try {
        r = await fetchFn(`${cfg.host}/jobs`, { method: 'POST', headers: H, body: JSON.stringify(remoteJob(spec, game)) });
        job = await json(r);
    } catch (e) {
        return { ok: false, out: `submit failed: ${e.message}` };
    }
    if (!r.ok || !job.id) return { ok: false, out: `submit ${r.status} ${job.error || ''}`.trim() };
    let j = job, bad = 0;
    while (!['done', 'failed', 'cancelled'].includes(j.state)) {
        await sleepFn(poll);
        try {
            const q = await fetchFn(`${cfg.host}/jobs/${job.id}`, { headers: H });
            const v = await json(q);
            if (q.ok && v.state) { j = v; bad = 0; continue; }
        } catch (e) { /* counted below */ }
        if (++bad >= maxBadPolls) return { ok: false, out: `job ${job.id}: no state in ${bad} polls` };
    }
    const out = `job ${job.id} ${j.state} ${j.reason || ''}`.trim();
    if (j.state !== 'done') return { ok: false, out, curfew: CURFEW.test(j.reason || '') };
    const g = await fetchFn(`${cfg.host}/jobs/${job.id}/files/game.log`, { headers: H });
    if (!g.ok) return { ok: false, out: `${out}; game.log ${g.status}` };
    const stamp = new Date().toISOString().replace(/:/g, '-').replace(/\..*/, '');
    fs.mkdirSync(logs, { recursive: true });
    const log = path.join(logs, `${stamp}-${game.label}.log`);
    fs.writeFileSync(log, Buffer.from(await g.arrayBuffer()));
    if (spec.record !== true) return { ok: true, log, out };
    // The host keeps its copy in the job's directory too; a missing demo does not fail the game.
    const d = await fetchFn(`${cfg.host}/jobs/${job.id}/files/replay.dem`, { headers: H });
    if (!d.ok) return { ok: true, log, out: `${out}; replay.dem ${d.status}` };
    const replay = log.replace(/\.log$/, '.dem');
    fs.writeFileSync(replay, Buffer.from(await d.arrayBuffer()));
    return { ok: true, log, replay, out: `${out}; replay ${replay}` };
}

const erPath = spec => (path.isAbsolute(spec.er) ? spec.er : path.resolve(__dirname, '../..', spec.er));

/** decide.js on the manifest so far: the ER spec's bars on the valid games, against the look and the maximum N. */
function judge(spec, manifest, games) {
    const { loadGames, validGames, barResults } = require('./er');
    const { noiseTable } = require('./nf');
    const er = JSON.parse(fs.readFileSync(erPath(spec), 'utf8'));
    const all = loadGames(manifest);
    const { used } = validGames(all, er);
    const count = arm => all.filter(g => g.arm === arm).length;
    const table = used.some(g => g.arm === 'on') && used.some(g => g.arm === 'off') ? noiseTable(used, spec.n || 5) : undefined;
    const max = games.filter(g => g.arm === 'on').length;
    return decide(barResults(er, used, table), { on: count('on'), off: count('off'), look: spec.look, max });
}

/**
 * Whether the batch stops before its next game. Judged once both arms have a game; an error while judging is printed and the
 * batch goes on, since judging must never be what stops a batch (review 2026-10-30 eval-cost cc9740e M2).
 */
function decided(spec, manifest, games, judgeFn = judge) {
    const ok = readManifest(manifest);
    if (!spec.er || !ok.some(g => g.arm === 'on') || !ok.some(g => g.arm === 'off')) return false;
    let d;
    try { d = judgeFn(spec, manifest, games); } catch (e) {
        console.log(`decide: error ${e.message}; going on`);
        return false;
    }
    console.log(`decide: ${d.reason}`);
    return d.stop;
}

function manifestLine(status, game, extra) {
    return `status=${status} label="${game.label}" seed=${game.seed} arm=${game.arm} lineup=${game.lineup} ${extra}`;
}

async function main(argv) {
    if (argv[0] === '--stop') process.exit(requestStop(argv));
    const specFile = argv[0];
    if (!specFile) {
        console.error('usage: node batch.js <spec.json> [--dry-run]');
        process.exit(2);
    }
    let spec = JSON.parse(fs.readFileSync(specFile, 'utf8'));
    if (spec.worktree !== undefined) {
        console.error('spec "worktree" is gone: games run from a commit\'s snapshot; name it as "commit" (see --help)');
        process.exit(2);
    }
    for (const k of ['name', 'lineups', 'arms', 'until']) {
        if (spec[k] === undefined) {
            console.error(`spec lacks ${k}`);
            process.exit(2);
        }
    }
    const unknown = [...new Set(spec.lineups)].filter(l => seedOf(l) === undefined);
    if (unknown.length) {
        console.error(`spec: unknown lineup ${unknown.join(', ')} (A, B, C or a spare: s24, s22, s27, s12)`);
        process.exit(2);
    }
    const oursBad = oursProblems(spec);
    if (oursBad.length) {
        for (const b of oursBad) console.error(`spec: ${b}`);
        process.exit(2);
    }
    if (spec.er !== undefined) {
        // A wrong ER spec path would otherwise surface only after the first pair of games.
        try { JSON.parse(fs.readFileSync(erPath(spec), 'utf8')); } catch (e) {
            console.error(`spec er: ${erPath(spec)} is missing or not JSON (relative to the bot repo root)`);
            process.exit(2);
        }
    }
    const dotactl = path.resolve(MASTER, spec.dotactl || 'repos/dotactl/dotactl.js');
    const manifest = path.join(BATCHES, `${spec.name}.manifest`);
    try { spec = spec.remote ? pinRemote(spec) : pinCommits(spec); } catch (e) {
        console.error(`spec: ${e.message}`);
        process.exit(2);
    }
    for (const [name, arm] of Object.entries(spec.arms)) console.log(`arm ${name}: commit ${arm.commit || arm.sha} (build ${arm.build})`);
    const games = plan(spec);
    console.log(planSummary(spec, games));
    if (argv.includes('--dry-run')) {
        games.forEach(g => console.log(`${g.label.padEnd(14)} ${spec.remote ? `POST /jobs ${JSON.stringify(remoteJob(spec, g))}` : `node dotactl.js ${runArgs(spec, g).join(' ')}`}`));
        return;
    }
    let cfg;
    if (spec.remote) {
        // A parse error would quote the file (the token) on stderr: report only that it is not JSON.
        try { cfg = JSON.parse(fs.readFileSync(path.join(os.homedir(), '.dotactl', 'remote-client.json'), 'utf8')); } catch (e) {
            console.error('~/.dotactl/remote-client.json is missing or not JSON ({ "host", "token", "client" })');
            process.exit(2);
        }
    }
    fs.mkdirSync(BATCHES, { recursive: true });
    if (!fs.existsSync(manifest)) fs.writeFileSync(manifest, '');
    const done = () => new Set(readManifest(manifest).map(g => g.label));
    if (readStop(spec.name)) {
        fs.unlinkSync(stopPath(spec.name));
        console.log(`note: removed a stale stop file for ${spec.name} (left from an earlier run); running`);
    }
    let stopped;
    for (const [i, game] of games.entries()) {
        if (done().has(game.label)) continue;
        // Before every game, local or remote, beside the curfew: a game under way is never touched.
        stopped = stopReason(readStop(spec.name), games, i, games.filter(g => done().has(g.label)).length);
        if (stopped) break;
        // On resume and after every game; a look is only checked when the arms are level, so mid-pair it never stops.
        if (decided(spec, manifest, games)) break;
        for (let attempt = 1; ; attempt++) {
            if (cfg) {
                const rr = await runRemote(cfg, spec, game);
                fs.writeFileSync(path.join(BATCHES, `${spec.name}-last.out`), rr.out);
                if (rr.ok) {
                    fs.appendFileSync(manifest, manifestLine('ok', game, `log="${rr.log}"`) + '\n');
                    console.log(`ok ${game.label} ${rr.out}`);
                    break;
                }
                if (rr.curfew) {
                    console.log('curfew: stopping');
                    process.exit(3);
                }
                fs.appendFileSync(manifest, manifestLine('fail', game, `remote="${rr.out.replace(/"/g, "'")}" attempt=${attempt}`) + '\n');
                console.log(`fail ${game.label} ${rr.out} attempt ${attempt}`);
                if (attempt >= 2) process.exit(1);
                continue;
            }
            const r = spawnSync(process.execPath, [dotactl, ...runArgs(spec, game)], { cwd: MASTER, encoding: 'utf8', maxBuffer: 1 << 26 });
            const out = `${r.stdout || ''}${r.stderr || ''}`;
            fs.writeFileSync(path.join(BATCHES, `${spec.name}-last.out`), out);
            if (/closed by the user/i.test(out)) {
                console.log('curfew: stopping');
                process.exit(3);
            }
            const log = ((out.match(/^log: (.+)$/m) || [])[1] || '').trim().replace(/\\/g, '/');
            if (r.status === 0 && log) {
                fs.appendFileSync(manifest, manifestLine('ok', game, `log="${log}"`) + '\n');
                console.log(`ok ${game.label} ${(out.match(/lineup: .*/) || [''])[0].slice(0, 120)}`);
                break;
            }
            fs.appendFileSync(manifest, manifestLine('fail', game, `rc=${r.status} attempt=${attempt} log="${log}"`) + '\n');
            console.log(`fail ${game.label} rc=${r.status} attempt ${attempt}`);
            if (attempt >= 2) process.exit(1);
        }
    }
    // Validity, then the bank: only games that pass lineup_check are banked.
    const ok = [];
    let bad = 0;
    const sigs = {};
    for (const g of readManifest(manifest)) {
        const text = fs.readFileSync(g.log, 'utf8');
        const p = checkGame(text, { lineup: g.lineup, arm: g.arm, build: spec.build, until: seconds(spec.until), arms: spec.arms });
        const drift = spareDrift(sigs, g.lineup, text);
        if (drift) p.push(drift);
        if (isSpare(g.lineup) && !sigs.noted) { console.log(`note: ${g.lineup}: ${SPARE_NOTE}`); sigs.noted = true; }
        console.log(`check ${g.label.padEnd(14)} ${p.length ? p.join('; ') : 'ok'}`);
        if (p.length) bad++;
        else ok.push(g.label);
    }
    const entries = bank.entriesFor(manifest, { validUntil: spec.validUntil, note: spec.note }).filter(e => ok.includes(e.label));
    bank.add(entries);
    console.log(`banked ${entries.length}; ${bad} failed lineup_check`);
    const trips = spec.drill ? { failures: 0, lines: [] } : tripReport(readManifest(manifest));
    for (const line of trips.lines) console.log(line);
    // Also a request made during the last game: the batch ended on its own, so the request is spent.
    if (readStop(spec.name)) fs.unlinkSync(stopPath(spec.name));
    if (stopped) console.log(`stopped: ${stopped}`);
    console.log('done');
    process.exit(bad ? 1 : trips.failures ? 4 : stopped ? 5 : 0);
}

// `--help`: the comment block that opens this file.
function printHelp() {
    const lines = fs.readFileSync(__filename, 'utf8').split('\n');
    const head = lines.slice(lines[0].startsWith('#!') ? 1 : 0).filter(l => l !== "'use strict';");
    const block = [];
    for (const l of head) { if (!l.startsWith('//')) break; block.push(l.replace(/^\/\/ ?/, '')); }
    console.log(block.join('\n'));
}

if (require.main === module && (process.argv.includes('--help') || process.argv.includes('-h'))) printHelp();
else if (require.main === module) main(process.argv.slice(2)).catch(e => { console.error(e); process.exit(1); });

module.exports = { stopReason, readStop, oursProblems, plan, planSummary, runArgs, pinCommits, pinRemote, seconds, remoteJob, runRemote, judge, decided };

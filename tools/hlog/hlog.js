// Query layer over the test logs (store.js). Every command first brings the store up to date with the default log
// directory (cheap when nothing changed: size and mtime per file) unless --no-ingest is given.
// Usage:
//   node hlog.js ingest [log | dir | manifest ...]      ingest (default ~/.dotactl/logs and remote/jobs) and prune gone logs
//   node hlog.js q "<sql>" | @<name> [--p k=v ...]       run SQL, or queries/<name>.sql with named params (:k)
//   (table hero_sec: one row per hero and whole second, indexed on game_id, pid, sec; SQL naming it fills the games --p like
//    names first, used in the SQL or not; `q @hero_seconds` reads it)
//   node hlog.js digest <log> [--game N]                 one game in a few lines: run facts, event counts, errors, marks
//   node hlog.js events <log> --pid N|--hero h [--from t --to t --ev a,b --all --game N]  one hero's events in a window, oldest first
//   node hlog.js timeline <log | label> [--lane top|mid|bot --hero h --pid N --from t --to t --kind a,b --game N]
//                                                        what happened, oldest first: episodes, our decisions, modes, casts, creep deaths (@timeline)
//   node hlog.js timeline <batch> --count [--ref arm --pos 1-3 --lane l --from t --to t]
//                                                        the batch's arms compared on counted measures, with the reference arm's noise floor (summary.js)
//   node hlog.js scene <log | label> --at T | --from T --to T  --hero h | --pid N | --lane top|mid|bot | --xy x,y  [--r 1600 --every 5 --game N]
//                                                        who was where and what happened at a place and time: frames of heroes, fronts, towers, then timeline rows and creep deaths; in a game with a replay (hlog.js replay): unit paths and hits too (scene.js)
//   node hlog.js replay <dem | log | label>... [--game N] [--until S] [--arm pro|pub] [--force] | --all
//                                                        reads the game's SourceTV replay (the .dem beside its log; master unittruth) into the store: its units, their paths and hits.
//                                                        Then @unit_life reads the replay's units, scene shows paths and hits, @unit_grade grades the log's against them (replay.js). --all: every .dem in the logs folder
//                                                        A .dem or .dem.zst with no log (a public or pro replay, from replay_fetch.js) gets a stub game labelled <arm>_<match id>: --arm, default its folder (replays/pro, replays/pub). A replay already in the store as it is (size, mtime, until) is skipped unless --force
//   node hlog.js list [word]                             named queries and views: params and first sentence (word filters)
//   node hlog.js schema [ev | table | reasons]           tables (the replay's too: rp_*, unit_*, hero_*), rows and columns (kind, non-null count, an example); `reasons`: the named gold and XP reason codes of hero_gain (replay_reasons.js)
//   node hlog.js prune                                   drop logs whose file is gone
// Options: --db <file> (default ~/.dotactl/hlog-<ingest version>.sqlite), --logs <dir>, --json, --wide (no cell truncation), --no-ingest.
'use strict';

const fs = require('fs');
const path = require('path');
const { Store, REPLAY_FULL, DB, LOGS, JOBS, q } = require('./store');

const QUERIES = path.join(__dirname, 'queries');
const CELL = 48;

// Layer 1 of the entry point (scene-and-unit-lives proposal s6): the five questions, first in the usage, in this order.
const QUESTIONS = [
    ['one game in brief', 'node hlog.js digest <log>'],
    ['a place and time', 'node hlog.js scene <log> --at 5:40 --hero <H>   (or --from T --to T; --pid, --lane, --xy)'],
    ["one unit's life", 'node hlog.js q @unit --p like=<label> --p uid=<uid>   (a uid is in the foot of a scene, or q @unit_life)'],
    ['counts across a batch', 'node hlog.js timeline <batch> --count'],
    ['everything else', 'node hlog.js list [word]   (docs/team/LOGGING.md in the master repo)'],
];

/** The usage: the five questions, then each subcommand's synopsis (the header comment's lines, without their descriptions; `list` has them). */
function usage() {
    const head = fs.readFileSync(__filename, 'utf8').split('\n').filter(l => l.startsWith('//')).map(l => l.slice(3));
    const synopsis = head.filter(l => /^ {2}node hlog\.js /.test(l) || l.startsWith('Options:')).map(l => l.split(/ {3,}/)[0].replace(/\s+$/, ''));
    const width = Math.max(...QUESTIONS.map(([k]) => k.length));
    return ['Ask the game logs. The five questions:', ...QUESTIONS.map(([k, c]) => `  ${(k + ':').padEnd(width + 2)}${c}`),
        '', 'All commands (node hlog.js list [word] says what each query and view is):', ...synopsis].join('\n');
}

function fmt(v, wide) {
    if (v === null || v === undefined) return '';
    const s = typeof v === 'number' && !Number.isInteger(v) ? String(Math.round(v * 1000) / 1000) : String(v);
    return wide || s.length <= CELL ? s : `${s.slice(0, CELL - 1)}…`;
}

/** Rows as an aligned text table; numbers right-aligned. */
function table(rows, wide) {
    if (!rows.length) return '(0 rows)';
    const cols = Object.keys(rows[0]);
    const cells = rows.map(r => cols.map(c => fmt(r[c], wide)));
    const w = cols.map((c, i) => Math.max(c.length, ...cells.map(r => r[i].length)));
    const num = cols.map(c => rows.every(r => r[c] === null || typeof r[c] === 'number'));
    const line = r => r.map((s, i) => (num[i] ? s.padStart(w[i]) : s.padEnd(w[i]))).join('  ').trimEnd();
    return [line(cols), ...cells.map(line), `(${rows.length} rows)`].join('\n');
}

// Params that are game times: `--p from=5:00` is 300, as `--from 5:00` is.
const TIME_PARAMS = new Set(['from', 'to', 't', 'until', 'at']);
// A unit's uid is text even when it reads as a number (`1349.0`).
const TEXT_PARAMS = new Set(['uid']);

function params(argv) {
    const out = {};
    argv.forEach((a, i) => {
        if (a !== '--p') return;
        const [k, ...v] = argv[i + 1].split('=');
        const s = v.join('=');
        out[k] = TIME_PARAMS.has(k) && s !== '' ? secs(s) : TEXT_PARAMS.has(k) ? s : /^-?\d+(\.\d+)?$/.test(s) ? Number(s) : s;
    });
    return out;
}

/**
 * A `like` or `file` param naming a run label (games.label) instead of a log path becomes that log's path, so
 * `--p like=%h2hX_C_dire_3%` works as well as a path fragment. A label in several logs is an error naming them. A `like`
 * with no % that is no label is read as a fragment (%like%), and one matching nothing says so.
 */
function labelToFile(store, p) {
    for (const k of ['like', 'file']) {
        if (typeof p[k] !== 'string') continue;
        const op = k === 'like' ? 'LIKE' : '=';
        if (store.query(`SELECT 1 FROM games WHERE file ${op} :v LIMIT 1`, { v: p[k] }).length) continue;
        const files = store.query('SELECT DISTINCT file FROM games WHERE label LIKE :v', { v: p[k] }).map(r => r.file);
        if (files.length > 1) throw new Error(`${k}=${p[k]} matches the labels of ${files.length} logs; name one label, or a path fragment (SELECT file, label FROM games WHERE label LIKE '...')`);
        if (files.length === 1) { console.error(`${k}=${p[k]} is a label: using ${files[0]}`); p[k] = files[0]; }
        // A fragment with no wildcard matches nothing as a LIKE pattern and says nothing: read it as %fragment%.
        else if (k === 'like' && !p[k].includes('%')) {
            const n = store.query('SELECT count(DISTINCT file) AS n FROM games WHERE file LIKE :v', { v: `%${p[k]}%` })[0].n;
            if (n) { console.error(`like=${p[k]} has no %: using %${p[k]}% (${n} logs)`); p[k] = `%${p[k]}%`; }
            else console.error(`like=${p[k]} matches no log, as a path fragment or a label`);
        }
    }
    return p;
}

/**
 * Every named query (`@name`, run with `q @name`) and view (a table name for `q "<sql>"`): its header's first sentence and the
 * params its SQL reads (`:k`, set with `--p k=v`). With a word, only those whose name or first sentence holds it.
 */
function list(word) {
    const rows = [];
    for (const [dir, kind] of [[QUERIES, 'query'], [path.join(__dirname, 'views'), 'view']]) {
        for (const f of fs.readdirSync(dir).filter(n => n.endsWith('.sql')).sort()) {
            const text = fs.readFileSync(path.join(dir, f), 'utf8');
            const header = text.split(/\r?\n/).filter(l => l.startsWith('--')).map(l => l.replace(/^--\s?/, ''));
            const parts = [text, ...[...text.matchAll(/^-- include: (\w+)/gm)]
                .map(m => path.join(QUERIES, 'fragments', `${m[1]}.sql`)).filter(fs.existsSync).map(p => fs.readFileSync(p, 'utf8'))];
            const body = parts.join('\n').split(/\r?\n/).filter(l => !l.trim().startsWith('--')).join('\n');
            const name = (kind === 'query' ? '@' : '') + f.replace(/\.sql$/, '');
            const prose = header.filter(l => !/^(ensure|needs|include):/.test(l)).join(' ');
            const about = (prose.match(/^.*?[.;](\s|$)/) || [prose])[0].trim();
            if (word && !`${name} ${about}`.toLowerCase().includes(word.toLowerCase())) continue;
            const params = kind === 'view' ? '' : [...new Set([...body.matchAll(/(?<![:\w]):([a-z_]\w*)/gi)].map(m => m[1]))].join(' ');
            rows.push({ name, kind, params, about: about.length > 110 ? `${about.slice(0, 109)}…` : about });
        }
    }
    return rows;
}

/** `--p rows=1` on a query with a sibling `<name>_rows.sql` runs that one (a query's summary and its rows have different columns); `rows` is then no param of it.
 *  `--p rows=b` runs `<name>_rows_b.sql` when it exists (a query with more than one kind of row). */
function sqlOf(arg, p) {
    if (!arg.startsWith('@')) return arg;
    let file = path.join(QUERIES, `${arg.slice(1)}.sql`);
    const rowsFile = path.join(QUERIES, `${arg.slice(1)}_rows.sql`);
    const partFile = p && p.rows !== undefined && String(p.rows) !== '1' ? path.join(QUERIES, `${arg.slice(1)}_rows_${p.rows}.sql`) : null;
    if (partFile && fs.existsSync(partFile)) { file = partFile; delete p.rows; }
    else if (p && p.rows !== undefined && fs.existsSync(rowsFile)) { file = rowsFile; delete p.rows; }
    else if (p && arg.endsWith('_rows')) delete p.rows;
    if (!fs.existsSync(file)) throw new Error(`no query ${arg}; have: ${fs.readdirSync(QUERIES).filter(f => f.endsWith('.sql')).map(f => '@' + f.replace(/\.sql$/, '')).join(' ')}`);
    return fs.readFileSync(file, 'utf8');
}

function digest(store, file, gameNo) {
    store.ingest(file);
    const games = store.query('SELECT * FROM games WHERE file = ? ORDER BY game', path.resolve(file));
    const out = [];
    for (const g of games.filter(g => gameNo === undefined || g.game === gameNo)) {
        out.push(`${path.basename(g.file)} game ${g.game}: build=${g.build ?? '?'} mode=${g.mode ?? '?'} seed=${g.seed ?? '?'} ` +
            `set=${g.set || '-'} scenario=${g.scenario || '-'} t=${fmt(g.min_t)}..${fmt(g.max_t)} stop=${fmt(g.stop_t) || '-'} game_end=${g.ended ? 'yes' : 'no'}`);
        out.push(`  lineup: ${g.lineup || '?'} human=${g.human ?? '?'} pos=${g.human_pos ?? '-'} bots=${g.bots}`);
        if (g.label) out.push(`  label: ${g.label}`);
        // The lineup is not in pid order and queries take a pid, so each pid's hero (its last ev=bot line).
        if (store.tables().includes('ev_bot')) {
            const team = n => (n === 2 ? 'rad' : n === 3 ? 'dire' : '?');
            const heroes = store.query(`SELECT pid, hero, team, pos FROM (SELECT pid, hero, team, pos,
                row_number() OVER (PARTITION BY pid ORDER BY seq DESC) AS rn FROM ev_bot WHERE game_id = ? AND pid IS NOT NULL)
                WHERE rn = 1 ORDER BY pid`, g.game_id);
            if (heroes.length) out.push(`  pids: ${heroes.map(b => `${b.pid}=${b.hero}(${team(b.team)}${b.pos ? ` pos${b.pos}` : ''})`).join(' ')}`);
        }
        const counts = store.tables().filter(t => t.startsWith('ev_'))
            .map(t => [t.slice(3), store.query(`SELECT count(*) AS n FROM ${q(t)} WHERE game_id = ?`, g.game_id)[0].n])
            .filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]);
        out.push(`  events ${g.events}: ${counts.map(([e, n]) => `${e}=${n}`).join(' ')}`);
        out.push(`  errors ${g.errors}, squelches ${g.squelches}`);
        for (const e of store.query('SELECT t, text FROM errors WHERE game_id = ? LIMIT 5', g.game_id)) out.push(`    t=${fmt(e.t)} ${fmt(e.text)}`);
        if (counts.some(([e]) => e === 'mark')) {
            for (const m of store.query('SELECT * FROM ev_mark WHERE game_id = ? ORDER BY seq', g.game_id)) out.push(`  mark t=${fmt(m.t)} ${m.by ?? ''}: ${m.text ?? ''}`);
        }
    }
    return out.join('\n') || `no game in ${file}`;
}

function schema(store, ev) {
    if (ev === 'reasons') return require('./replay_reasons').REASONS;
    const rows = [];
    const replay = ['rp_game', 'rp_unit', 'unit_pos', 'unit_hit', ...REPLAY_FULL].filter(t => store.hasTable(t));
    for (const t of [...store.tables(), ...replay].filter(t => ev === undefined || t === `ev_${ev}` || t === `dx_${ev}` || t === ev)) {
        const n = store.query(`SELECT count(*) AS n FROM ${q(t)}`)[0].n;
        if (ev === undefined) {
            rows.push({ table: t, rows: n, columns: replay.includes(t) ? store.query(`PRAGMA table_info(${q(t)})`).length : store.colsOf(t).size });
            continue;
        }
        const cols = replay.includes(t) ? store.query(`PRAGMA table_info(${q(t)})`).map(c => [c.name, '']) : store.colsOf(t);
        for (const [col, kind] of cols) {
            const r = store.query(`SELECT count(${q(col)}) AS n, (SELECT ${q(col)} FROM ${q(t)} WHERE ${q(col)} IS NOT NULL LIMIT 1) AS ex FROM ${q(t)}`)[0];
            rows.push({ table: t, column: col, kind, non_null: r.n, of: n, example: r.ex });
        }
    }
    return rows;
}

/** A game time given as seconds or m:ss, as seconds. */
function secs(v) {
    if (v === undefined) return undefined;
    const m = String(v).match(/^(-)?(\d+):(\d+(?:\.\d+)?)$/);
    const n = m ? (m[1] ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3])) : Number(v);
    if (Number.isNaN(n)) throw new Error(`${v} is no game time (seconds or m:ss)`);
    return n;
}

const clock = t => `${t < 0 ? '-' : ''}${Math.floor(Math.abs(t) / 60)}:${String(Math.floor(Math.abs(t) % 60)).padStart(2, '0')}`;
const TIMELINE_KINDS = ['death', 'retreat', 'exchange', 'kill_try', 'job', 'visit', 'decision', 'mode', 'cast', 'creep', 'state'];
const TIMELINE_LANES = ['top', 'mid', 'bot', 'base', 'other'];

/** The log a timeline is asked for: a path, else the one log whose run label it is. */
function logOf(store, target) {
    if (fs.existsSync(target)) return path.resolve(target);
    const files = store.query('SELECT DISTINCT file FROM games WHERE label = ?', target).map(r => r.file);
    if (files.length !== 1) throw new Error(`${target} is no log and the label of ${files.length} logs: give a path, or one game's whole label`);
    return files[0];
}

/**
 * The text view of @timeline for one game: `time [side][pos] hero kind detail`, oldest first, what the log lacks on top.
 * o: game (default the log's last), lane, hero (either party), pid, from and to (s or m:ss), kind (comma separated).
 * A misspelt filter is an error: an empty answer would read as nothing happened.
 */
function timelineRows(store, file, o) {
    const game = o.game === undefined ? null : Number(o.game);
    const g = store.query('SELECT game_id FROM games WHERE file = :file AND (:game IS NULL OR game = :game) ORDER BY game DESC LIMIT 1', { file, game })[0];
    if (!g) throw new Error(`no game ${o.game ?? ''} in ${file}`);
    if (o.lane !== undefined && !TIMELINE_LANES.includes(o.lane)) throw new Error(`no lane ${o.lane}; one of: ${TIMELINE_LANES.join(' ')}`);
    const bad = (o.kind ? o.kind.split(',') : []).filter(k => !TIMELINE_KINDS.includes(k));
    if (bad.length) throw new Error(`no kind ${bad.join(', ')}; of: ${TIMELINE_KINDS.join(' ')}`);
    if (o.hero !== undefined) {
        const names = store.query('SELECT hero FROM hero_names WHERE game_id = ?', g.game_id).map(r => r.hero);
        if (!names.includes(o.hero)) throw new Error(`no hero ${o.hero} in that game; of: ${names.join(' ')}`);
    }
    return store.query(sqlOf('@timeline'), {
        like: file, game, lane: o.lane ?? null, hero: o.hero ?? null, kind: o.kind ?? null,
        pid: o.pid === undefined ? null : Number(o.pid), from: secs(o.from) ?? null, to: secs(o.to) ?? null,
    });
}

function timelineText(rows, o) {
    const seat = r => `${r.team === 2 ? 'R' : r.team === 3 ? 'D' : '?'}${r.pos ?? ''}`;
    const events = rows.filter(r => r.t !== null);
    const hero = r => r.hero ?? '-';
    const width = Math.max(0, ...events.map(r => String(hero(r)).length));
    const out = rows.filter(r => r.t === null).map(r => `not logged: ${r.detail}`);
    for (const r of events) {
        const when = r.t1 === null || r.t1 === r.t ? clock(r.t) : `${clock(r.t)}-${clock(r.t1)}`;
        const place = o.lane ? '' : `${r.lane.padEnd(6)}`;
        out.push(`${when.padEnd(12)}${place}${seat(r).padEnd(3)}${String(hero(r)).padEnd(width + 1)}${r.kind.padEnd(9)}${r.detail}`);
    }
    if (!events.length) out.push('(nothing in that window)');
    return out.join('\n');
}

// Per-frame or per-second lines that drown a window; `events --all` keeps them, `--ev` names any of them back in.
const NOISY = ['lane_pos', 'lane_read', 'notice', 'inv', 'lanefight_watch', 'intent_cadence'];
// A snapshot in `events` prints these fields only (`@hero_at` gives the whole one).
const SNAP_SHORT = ['hp', 'mp', 'x', 'y', 'mode', 'by', 'act', 'tid', 'lh', 'deaths'];

/**
 * One hero's story in a window: every logged event with its pid, oldest first, as `t ev k=v ...`, from the store.
 * o: game (default the log's last game, the bots game of a remote job), pid or hero, from and to (s or m:ss), ev (names, comma
 * separated: only those, and an event with no pid column is then included for every pid), all (keep the noisy events).
 */
function events(store, file, o) {
    const games = store.query('SELECT game_id, game FROM games WHERE file = ? ORDER BY game', path.resolve(file));
    const g = o.game === undefined ? games[games.length - 1] : games.find(r => r.game === Number(o.game));
    if (!g) throw new Error(`no game ${o.game ?? ''} in ${file}`);
    let pid = o.pid === undefined ? undefined : Number(o.pid);
    if (pid === undefined && o.hero !== undefined && store.tables().includes('ev_bot')) {
        pid = (store.query('SELECT pid FROM ev_bot WHERE game_id = ? AND hero = ? LIMIT 1', g.game_id, o.hero)[0] || {}).pid;
    }
    if (pid === undefined) throw new Error('events needs --pid or --hero (a name as in the digest pids line)');
    const from = secs(o.from) ?? -Infinity;
    const to = secs(o.to) ?? Infinity;
    const only = o.ev ? o.ev.split(',') : undefined;
    const out = [];
    for (const t of store.tables().filter(n => n.startsWith('ev_'))) {
        const ev = t.slice(3);
        if (only ? !only.includes(ev) : !o.all && NOISY.includes(ev)) continue;
        const cols = store.query(`PRAGMA table_info(${q(t)})`).map(c => c.name);
        if (!cols.includes('pid') && !only) continue;
        const where = cols.includes('pid') ? ' AND pid = ?' : '';
        const rows = store.query(`SELECT * FROM ${q(t)} WHERE game_id = ? AND t >= ? AND t <= ?${where}`,
            g.game_id, from === -Infinity ? -1e9 : from, to === Infinity ? 1e9 : to, ...(where ? [pid] : []));
        for (const r of rows) {
            const keys = Object.keys(r).filter(k => !['game_id', 'seq', 't', 'pid'].includes(k) && r[k] !== null)
                .filter(k => ev !== 'snap' || o.all || SNAP_SHORT.includes(k));
            out.push({ t: r.t, seq: r.seq, line: `t=${fmt(r.t, true)} ${ev} ${keys.map(k => `${k}=${/\s/.test(String(r[k])) ? JSON.stringify(String(r[k])) : r[k]}`).join(' ')}` });
        }
    }
    return out.sort((a, b) => a.t - b.t || a.seq - b.seq).map(r => r.line).join('\n') || '(no events)';
}

async function main(argv) {
    const opt = k => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : undefined);
    const valued = new Set(['--db', '--logs', '--p', '--game', '--pid', '--hero', '--from', '--to', '--ev', '--lane', '--kind', '--ref', '--pos', '--at', '--r', '--every', '--xy', '--until', '--arm']);
    const flags = new Set([...valued, '--json', '--wide', '--no-ingest', '--all', '--count', '--force']);
    const pos = argv.filter((a, i) => !a.startsWith('--') && !valued.has(argv[i - 1]));
    const [cmd, ...rest] = pos;
    let store;
    const logs = opt('logs') || LOGS;
    const say = (rows, text) => console.log(argv.includes('--json') ? JSON.stringify(rows, null, 1) : text || table(rows, argv.includes('--wide')));
    // A carriage-return progress line is noise in a captured log, so it prints on a terminal only.
    const progress = process.stderr.isTTY ? (f, n) => process.stderr.write(`\ringested ${n}: ${path.basename(f)}   `) : undefined;
    const sync = () => {
        if (argv.includes('--no-ingest')) return;
        const dirs = [logs, ...(opt('logs') ? [] : [JOBS])].filter(d => fs.existsSync(d));
        if (dirs.length) report(store.ingestAll(dirs, progress));
    };
    const report = r => {
        if (r.wrote && process.stderr.isTTY) process.stderr.write('\n');
        for (const f of r.failed) console.error(`skipped ${f.file}: ${f.error}`);
        return r;
    };
    try {
        // An option that is misspelt or has no value would otherwise be ignored, and the answer read as the one asked for.
        if (argv.includes('--help') || argv.includes('-h')) { console.log(usage()); return; }
        argv.forEach((a, i) => {
            if (!a.startsWith('--')) return;
            if (!flags.has(a)) throw new Error(`no option ${a}; see the usage (run with no command)`);
            if (valued.has(a) && (argv[i + 1] === undefined || argv[i + 1].startsWith('--'))) throw new Error(`${a} needs a value`);
        });
        for (const k of ['game', 'pid']) if (opt(k) !== undefined && !/^\d+$/.test(opt(k))) throw new Error(`--${k} ${opt(k)} is no number`);
        store = new Store(opt('db') || DB);
        if (cmd === 'ingest') {
            const r = report(store.ingestAll(rest.length ? rest : [logs, ...(opt('logs') ? [] : [JOBS])].filter(d => fs.existsSync(d)), progress));
            console.error(`ingested ${r.wrote}, pruned ${r.pruned.length}, failed ${r.failed.length}`);
        } else if (cmd === 'list') {
            say(list(rest[0]), argv.includes('--json') ? undefined : table(list(rest[0]), true));
        } else if (cmd === 'q' && rest[0]) {
            sync();
            const logsIn = store.query('SELECT count(*) AS n FROM logs')[0].n;
            if (!logsIn) console.error(`the store ${path.basename(opt("db") || DB)} has no logs (a new ingest version starts empty): run without --no-ingest, or hlog.js ingest <log>`);
            const p = labelToFile(store, params(argv));
            say(store.query(sqlOf(rest[0], p), p));
        } else if (cmd === 'events' && rest[0]) {
            store.ingest(rest[0]);
            console.log(events(store, rest[0], { game: opt('game'), pid: opt('pid'), hero: opt('hero'), from: opt('from'), to: opt('to'), ev: opt('ev'), all: argv.includes('--all') }));
        } else if (cmd === 'timeline' && rest[0] && argv.includes('--count')) {
            sync();
            store.refreshViews();
            const { countBatch, text, parsePos } = require('./summary');
            const lane = opt('lane');
            if (lane !== undefined && !TIMELINE_LANES.includes(lane)) throw new Error(`no lane ${lane}; one of: ${TIMELINE_LANES.join(' ')}`);
            const o = { ref: opt('ref') ?? 'off', from: secs(opt('from')) ?? 0, to: secs(opt('to')) ?? 600, pos: parsePos(opt('pos')), lane };
            const s = countBatch(store, rest[0], o);
            say(s, text(s, { ...o, batch: rest[0], fromText: clock(o.from), toText: clock(o.to) }));
        } else if (cmd === 'timeline' && rest[0]) {
            // A path needs only its own log; a label has to be looked up among all of them.
            if (fs.existsSync(rest[0])) store.ingest(rest[0]);
            else sync();
            store.refreshViews();
            const o = Object.fromEntries(['game', 'lane', 'hero', 'pid', 'from', 'to', 'kind'].map(k => [k, opt(k)]));
            const rows = timelineRows(store, logOf(store, rest[0]), o);
            say(rows, timelineText(rows, o));
        } else if (cmd === 'scene' && rest[0]) {
            if (fs.existsSync(rest[0])) store.ingest(rest[0]);
            else sync();
            store.refreshViews();
            const { scene } = require('./scene');
            const o = Object.fromEntries(['game', 'at', 'from', 'to', 'hero', 'pid', 'lane', 'xy', 'r', 'every'].map(k => [k, opt(k)]));
            const r = scene(store, logOf(store, rest[0]), o, { secs, timelineRows, target: rest[0] });
            console.log(argv.includes('--json') ? JSON.stringify({ header: r.header, rows: r.rows, next: r.next }, null, 1) : r.lines.join('\n'));
        } else if (cmd === 'replay' && (rest[0] || argv.includes('--all'))) {
            const { replayDem, demOf } = require('./replay');
            const dems = argv.includes('--all') ? fs.readdirSync(logs).filter(f => f.endsWith('.dem')).sort().map(f => path.join(logs, f))
                : rest.map(a => (/\.dem(\.zst)?$|\.log$/.test(a) ? demOf(store, a, logOf) : (sync(), demOf(store, a, logOf))));
            for (const dem of dems) {
                try { console.log(await replayDem(store, dem, { game: opt('game'), until: opt('until') === undefined ? undefined : secs(opt('until')), arm: opt('arm'), force: argv.includes('--force') })); }
                catch (e) { if (dems.length === 1) throw e; console.error(`skipped ${path.basename(dem)}: ${e.message}`); }
            }
        } else if (cmd === 'digest' && rest[0]) {
            console.log(digest(store, rest[0], opt('game') === undefined ? undefined : Number(opt('game'))));
        } else if (cmd === 'schema') {
            sync();
            say(schema(store, rest[0]));
        } else if (cmd === 'prune') {
            const gone = store.prune();
            console.error(`pruned ${gone.length}`);
        } else {
            console.error(usage());
            process.exitCode = 2;
        }
    } catch (e) {
        const unknown = (e.message.match(/Unknown named parameter '(\w+)'/) || [])[1];
        const named = unknown && cmd === 'q' && rest[0].startsWith('@') && list().find(r => r.name === rest[0]);
        if (named) e.message = `${rest[0]} has no param ${unknown}; it takes: ${named.params || 'none'}`;
        const view = (e.message.match(/no such table: (\w+)/) || [])[1];
        const file = view && path.join(__dirname, 'views', `${view}.sql`);
        if (file && fs.existsSync(file)) {
            const needs = [...fs.readFileSync(file, 'utf8').matchAll(/^-- needs: (\w+)/gm)].map(m => m[1]);
            console.error(`view ${view} is not open: no ingested log has ${needs.join(', ')}`);
        } else console.error(e.message);
        process.exitCode = 1;
    } finally {
        if (store) store.close();
    }
}

if (require.main === module) main(process.argv.slice(2));

module.exports = { usage, QUESTIONS, table, digest, schema, list, events, secs, timelineRows, timelineText };

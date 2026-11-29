'use strict';
// `node replay_fetch.js pro|pub [--n 10] [--patch 61] [--pages 5] [--tier premium[,professional]] [--dir <folder>]`: lists public replays on OpenDota, keeps the ones the
// pro-replays proposal (docs/proposals/2026-11-30-pro-replays.md s3) asks for, and downloads them to ~/.dotactl/replays/<pro|pub>/<match id>.dem.zst
// for `hlog.js replay` (which names the game `<arm>_<match id>` from the folder and file and reads it through `zstd -dc`; no decoded copy is kept).
// A match whose .dem.zst or .json is on disk is not fetched again, and every OpenDota answer is kept, cut down to the fields used (no names,
// no account ids), under ~/.dotactl/replays/cache/ (lists three hours, a match for good once parsed), so a second run makes no repeat call.
//   pro: /proMatches in a league of the wanted tier (/leagues tier; default `premium`, `--tier premium,professional` to take the next tier too), longer than 12:00, whose /matches/{id} patch is the wanted one (default: the
//        latest of /constants/patch, which is the patch our bots play) and that has a replay_url.
//   pub: /publicMatches?min_rank=80, ranked all pick (lobby_type 7, game_mode 22), longer than 12:00, same patch, and an average rank
//        tier of the ten players of 80 or more (the listing's own average read 75 on the ones looked at).
// Beside each .dem a `<match id>.json` keeps what hlog's checks compare against: patch, league, duration and per hero (by player slot) the
// OpenDota hero id, lh_t[10], gold_t[10] and xp_t[10]. Nothing that names a person is read into a file: no account id, no player or team name.
// Requests carry the client name `replay-research` and nothing else; OpenDota calls are 1.1 s apart and back off on HTTP 429.
// The replay is zstd (the `.bz2` in its name is wrong) and kept as it came; a bzip2 one is recompressed with the system `bzip2` and `zstd`.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const API = 'https://api.opendota.com/api';
const AGENT = 'replay-research';
const GAP_MS = 1100;
const MIN_DURATION = 720;
const ROOT = path.join(os.homedir(), '.dotactl', 'replays');

const sleep = ms => new Promise(r => setTimeout(r, ms));
let last = 0;

const CACHE = path.join(ROOT, 'cache');
const LIST_TTL_MS = 3 * 3600 * 1000;

/** One GET of the OpenDota API, parsed and cut down by `reduce` (which keeps nothing that names a person); the reduced answer is kept on disk
 *  for `ttl` ms (Infinity: for good). Calls are spaced from the one before and retried with growing waits on 429. */
async function get(p, reduce = x => x, ttl = LIST_TTL_MS) {
    const file = path.join(CACHE, `${p.replace(/[^\w.-]+/g, '_')}.json`);
    try {
        if (Date.now() - fs.statSync(file).mtimeMs < ttl) return JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch { /* not cached */ }
    for (let k = 0; ; k++) {
        const wait = last + GAP_MS - Date.now();
        if (wait > 0) await sleep(wait);
        last = Date.now();
        const res = await fetch(`${API}${p}`, { headers: { 'User-Agent': AGENT } });
        if (res.status === 429 && k < 5) {
            const after = Number(res.headers.get('retry-after'));
            await sleep((after > 0 ? after : 5 * 2 ** k) * 1000);
            continue;
        }
        if (!res.ok) throw new Error(`${p}: HTTP ${res.status}`);
        const out = reduce(await res.json());
        fs.mkdirSync(CACHE, { recursive: true });
        fs.writeFileSync(file, JSON.stringify(out));
        return out;
    }
}

/** The part of /matches/{id} the checks use, with nothing that names a person. */
function truthOf(m) {
    return {
        match_id: m.match_id, patch: m.patch, leagueid: m.leagueid, duration: m.duration, lobby_type: m.lobby_type, game_mode: m.game_mode,
        radiant_win: m.radiant_win,
        rank_mean: meanRank(m),
        heroes: m.players.map(p => ({ slot: p.player_slot, hero_id: p.hero_id,
            lh10: p.lh_t?.[10] ?? null, gold10: p.gold_t?.[10] ?? null, xp10: p.xp_t?.[10] ?? null })),
    };
}

/** The mean of the players' rank tiers (80 = Divine 0), those that report one. */
function meanRank(m) {
    const r = m.players.map(p => p.rank_tier).filter(Number.isFinite);
    return r.length ? r.reduce((a, b) => a + b, 0) / r.length : 0;
}

function download(url, dest) {
    const part = `${dest}.part`;
    const c = spawnSync('curl', ['-sSfL', '-A', AGENT, '--max-time', '300', '-o', part, url], { encoding: 'utf8' });
    if (c.status !== 0) throw new Error(`download failed: ${c.stderr.trim()}`);
    const head = fs.readFileSync(part).subarray(0, 4);
    if (head[0] === 0x28 && head[1] === 0xb5) fs.renameSync(part, dest);
    else if (head.subarray(0, 3).toString() === 'BZh') {
        const d = spawnSync('sh', ['-c', `bzip2 -dc "${part}" | zstd -q -f -o "${dest}"`]);
        fs.rmSync(part, { force: true });
        if (d.status !== 0) { fs.rmSync(dest, { force: true }); throw new Error(`recompress failed: ${String(d.stderr).trim()}`); }
    } else {
        fs.rmSync(part, { force: true });
        throw new Error('the download is neither zstd nor bzip2');
    }
}

async function candidates(arm, pages, tiers) {
    if (arm === 'pro') {
        const premium = new Map(Object.entries(await get('/leagues', ls => Object.fromEntries(ls.filter(l => ['premium', 'professional'].includes(l.tier)).map(l => [l.leagueid, l.tier])))).filter(([, t]) => tiers.includes(t)).map(([id, t]) => [Number(id), t]));
        return async function* () {
            let before = '';
            for (let i = 0; i < pages; i++) {
                const list = await get(`/proMatches${before}`, ms => ms.map(m => ({ match_id: m.match_id, leagueid: m.leagueid, duration: m.duration })));
                if (!list.length) return;
                for (const m of list) if (premium.has(m.leagueid) && m.duration > MIN_DURATION) yield { id: m.match_id, tier: premium.get(m.leagueid) };
                before = `?less_than_match_id=${list[list.length - 1].match_id}`;
            }
        };
    }
    return async function* () {
        let before = '';
        for (let i = 0; i < pages; i++) {
            const list = await get(`/publicMatches?min_rank=80${before ? '&' + before.slice(1) : ''}`, ms => ms.map(m => ({ match_id: m.match_id, lobby_type: m.lobby_type, game_mode: m.game_mode, duration: m.duration })));
            if (!list.length) return;
            for (const m of list) if (m.lobby_type === 7 && m.game_mode === 22 && m.duration > MIN_DURATION) yield { id: m.match_id };
            before = `?less_than_match_id=${list[list.length - 1].match_id}`;
        }
    };
}

async function main(argv) {
    const arm = argv[0];
    const opt = (k, d) => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : d);
    if (!['pro', 'pub'].includes(arm)) throw new Error('usage: node replay_fetch.js pro|pub [--n 10] [--patch 61] [--pages 5] [--tier premium[,professional]] [--dir <folder>]');
    const want = Number(opt('n', 10));
    const dir = opt('dir', path.join(ROOT, arm));
    fs.mkdirSync(dir, { recursive: true });
    const patch = opt('patch') === undefined ? (await get('/constants/patch', ps => [ps[ps.length - 1]])).pop().id : Number(opt('patch'));
    const next = await candidates(arm, Number(opt('pages', 5)), opt('tier', 'premium').split(','));
    let got = 0;
    let seen = 0;
    for await (const { id, tier } of next()) {
        if (got >= want) break;
        const dem = path.join(dir, `${id}.dem.zst`);
        const side = path.join(dir, `${id}.json`);
        if (fs.existsSync(dem) || fs.existsSync(side)) { got++; console.log(`${id}: on disk`); continue; }
        seen++;
        const m = await get(`/matches/${id}`, x => ({ truth: truthOf(x), replay_url: x.replay_url ?? null, rank: meanRank(x) }), Infinity);
        if (m.truth.patch !== patch || !m.replay_url) { console.log(`${id}: skipped (patch ${m.truth.patch}${m.replay_url ? '' : ', no replay url'})`); continue; }
        if (arm === 'pub' && m.rank < 80) { console.log(`${id}: skipped (mean rank ${m.rank.toFixed(1)})`); continue; }
        try { download(m.replay_url, dem); } catch (e) { console.log(`${id}: ${e.message}`); continue; }
        fs.writeFileSync(side, JSON.stringify({ ...m.truth, tier }) + '\n');
        got++;
        console.log(`${id}: ${(fs.statSync(dem).size / 1e6).toFixed(0)} MB`);
    }
    console.log(`${got} of ${want} ${arm} replays in ${dir} (patch ${patch}; ${seen} matches looked at)`);
}

if (require.main === module) main(process.argv.slice(2)).catch(e => { console.error(e.message); process.exitCode = 1; });

module.exports = { truthOf, meanRank };

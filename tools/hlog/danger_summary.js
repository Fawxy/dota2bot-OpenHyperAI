'use strict';
// The summary table of danger_moments.js rows: each part's distribution in harmed against unharmed walk-ins (and the controls), and the share
// the read calls dangerous at the bars the bot code uses today.
// Today's bars (typescript/bots/FunLib/humaniser/safe.ts, `Safe.Decide`, for a fresh place a trip walks away to): the kill rule says deadly
// when hp / (the reachers' damage) is under `Line(pressed) x (1 + BARS.slack)`: `Line` is BARS.stay 1.25 when a hero hit the hero within
// SafeGather.SETTINGS.PressWindow (3 s), else min(stay, BARS.idle 1.0); slack 0.15. With dbu = damage / hp, deadly is dbu over 1 / 1.4375 (0.696)
// pressed and over 1 / 1.15 (0.870) not pressed. The tower rule: a fresh place in a live enemy tower's reach is deadly (dtw). The unknown rule
// (unseen weight over Threat.SETTINGS.MissingRefuse) is not a part of Danger.At and is not read here.
const BARS = { stay: 1.25, idle: 1.0, slack: 0.15 };
const burstBar = pressed => 1 / (Math.min(BARS.stay, pressed ? BARS.stay : BARS.idle) * (1 + BARS.slack));

const q = (a, p) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : NaN; };
const f = (v, d = 2) => (Number.isFinite(v) ? String(Math.round(v * 10 ** d) / 10 ** d) : '-');
const share = (rows, fn) => (rows.length ? rows.filter(fn).length / rows.length : NaN);

function dangerous(r) {
    return { kill: r.dbu >= burstBar(r.pressed === 1), tower: r.dtw === 1 };
}

function print(rows, info) {
    const out = [];
    const say = s => out.push(s);
    const kinds = ['walkin', 'control'];
    say(`games ${info.games}, basis ${info.basis}, rows ${rows.length}; moments after a building gold entry in the game: ${rows.filter(r => r.after_building).length}`);
    for (const kind of kinds) {
        const k = rows.filter(r => r.kind === kind);
        const heroes = new Set(k.map(r => `${r.game}/${r.pid}`)).size;
        say(`\n${kind}: ${k.length} rows, ${heroes} heroes, harmed ${k.filter(r => r.harmed).length} (${f(share(k, r => r.harmed === 1) * 100, 1)}%), died ${k.filter(r => r.died).length}, ${f(share(k, r => r.pressed === 1) * 100, 1)}% pressed`);
        const groups = [['harmed', k.filter(r => r.harmed)], ['unharmed', k.filter(r => !r.harmed)]];
        say('part'.padEnd(12) + groups.map(([n, g]) => `${n} (n=${g.length})`.padEnd(40)).join(''));
        const dist = (name, fn) => say(name.padEnd(12) + groups.map(([, g]) => {
            const v = g.map(fn);
            return `p25 ${f(q(v, 0.25))} p50 ${f(q(v, 0.5))} p75 ${f(q(v, 0.75))} p90 ${f(q(v, 0.9))} >0 ${f(share(g, r => fn(r) > 0) * 100, 0)}%`.padEnd(40);
        }).join(''));
        dist('dn', r => r.dn);
        dist('dbu', r => r.dbu);
        dist('dal', r => r.dal);
        say('dtw'.padEnd(12) + groups.map(([, g]) => `share ${f(share(g, r => r.dtw === 1) * 100, 1)}%`.padEnd(40)).join(''));
        dist('exp_sum', r => r.exp_sum);
        dist('dmg_max', r => r.dmg_max);
        dist('away_near', r => r.away_near);
        dist('nos', r => r.nos);
        const kill = k.filter(r => dangerous(r).kill), tow = k.filter(r => dangerous(r).tower), any = k.filter(r => dangerous(r).kill || dangerous(r).tower);
        say(`called dangerous at today's bars: kill rule ${f(100 * kill.length / (k.length || 1), 1)}%, tower rule ${f(100 * tow.length / (k.length || 1), 1)}%, either ${f(100 * any.length / (k.length || 1), 1)}% (n ${any.length} of ${k.length})`);
        const hk = k.filter(r => r.harmed);
        say(`  of the harmed: ${f(100 * share(hk, r => dangerous(r).kill || dangerous(r).tower), 1)}% called dangerous; of the unharmed: ${f(100 * share(k.filter(r => !r.harmed), r => dangerous(r).kill || dangerous(r).tower), 1)}%`);
    }
    const t = info.timing;
    const w = rows.filter(r => r.kind === 'walkin');
    say('\nwalk-ins by how far the target stood past the front (units): n, harmed share, called dangerous (either rule), mean dbu');
    for (const [lo, hi] of [[0, 600], [600, 1200], [1200, 1e9]]) {
        const b = w.filter(r => r.past > lo && r.past <= hi);
        say(`  ${lo}-${hi >= 1e9 ? 'up' : hi}: n ${b.length}, harmed ${f(100 * share(b, r => r.harmed === 1), 1)}%, dangerous ${f(100 * share(b, r => dangerous(r).kill || dangerous(r).tower), 1)}%, mean dbu ${f(b.reduce((a, r) => a + r.dbu, 0) / (b.length || 1))}`);
    }
    const nb = w.filter(r => !r.after_building);
    say(`walk-ins before the game's first building gold entry: ${nb.length}, tower rule ${f(100 * share(nb, r => r.dtw === 1), 1)}%`);
    const each = t.each.slice().sort((a, b) => a - b);
    say(`\ntiming: ${f(t.total / 1000, 1)} s wall on ${t.jobs ?? 1} workers, ${f(t.load / 1000, 1)} s of loading ${info.games} games (summed over workers), ${t.reads} reads: world ${f(t.build / (t.reads || 1), 2)} ms mean; read p50 ${f(each[Math.floor(each.length / 2)], 1)} ms, p95 ${f(each[Math.floor(each.length * 0.95)], 1)} ms, worst ${f(t.worst, 0)} ms (the first read of a worker loads the bot's Lua)`);
    console.log(out.join('\n'));
}

module.exports = { print, burstBar, dangerous };

-- The camp-clear rig's read (drill `camp-clear`, bot humaniser/camp_clear_rig.ts): the clear model against real clears, and a right-click clear
-- (`n3`) against one with the hero's own ability use released (`n3s`). Games whose file matches :like (default all). One row per rep and cast
-- hero (`ev=camp_clear ph=result`, with the model and inputs of its `ph=start`), or with by=kind a summary per hero, kind, level at release and `n0` (three- and four-neutral camps are different clears).
--   Row: kind, n0 the neutrals at release, `nhp` their summed HP, the model's live path (`mls` secs, `mlh` share of max HP) and table path
--   (`mts`, `mth`), the result: `secs` first attack to end, `hpl` net and `hpg` gross share of max HP lost over it, `casts` of the hero's own
--   (`cl` which, `abl` its ability levels at release as slot:level), `mp0` and `mp1` its mana share at release and end, `end`, and `dirty` (1
--   when `strays` (lane creeps within 1,500 that the kind did not set: any for n3, n3k, n3s; the enemy's and its own outside 700 of the box centre for n3w) is above 0 or the camp held more than at release: the clear is not of the kind it names. Logs without `strays`: n3w is dirty when `lanes` > `wv1`, other kinds when `lanes` > 0).
--   Summary: n reps, `cleared` / `hp` / `timeout` ends, `dirty`; medians of `tdead` (seconds from release to the last neutral's death, so a cast that opens the clear counts; `secs` starts at the first right-click), `secs`, `nrps` (neutral HP removed a second), `hpl`, `hpg`,
--   `hp1k` (the hero's gross HP lost per 1,000 neutral HP removed) and `hp1kn` (the same net of regen) over the reps that attacked; `casts` the
--   mean casts a clear; `mp0` and `mp1` mean mana shares; each model path's median and the ratios actual over predicted (`r_ls`, `r_lh` live;
--   `r_ts`, `r_th` table): above 1 the model under-prices the clear.
--   Kinds n3k (stepping away between attacks) and n3w (own lane creeps beside the camp) log, from the first attack to the last neutral's death: `nh` neutral hits taken (frames with an HP drop), `hsec`
--   and `hshare` the seconds of the clear with a hit and their share of its seconds, `mov` the distance moved, `na` attacks fired, `stp` steps away, `lh` last hits, `wv0` and `wv1` own lane creeps near the camp at start and end.
--   Summary adds medians of `hitps` (hits a second), `hshare`, `mov` and `nas` (attacks a second), the mean `stp` and `lh`, and the mean `wv0` and `wv1`.
--   Params: like; by=kind; a truthy nolvl (1; 0 does not) pools the levels (XP from the clears raises the hero a level or two over a game); clean=1 leaves out the dirty reps and those that did not end `cleared` or `hp`.
-- ensure: ev_camp_clear(ph, pid, team, hero, rep, kind, lvl, n0, mls, mlh, mln, mts, mth, atk, spa, arm, mhp, end, secs, hpl, killed, maxn, lanes, lvl1, nhp, abl, mp0, nhp1, hpg, mp1, casts, cl, strays, nh, hsec, hshare, mov, na, stp, lh, wv0, wv1)
WITH
gm AS MATERIALIZED (SELECT game_id, file FROM games WHERE file LIKE coalesce(:like, '%')),
rows AS (
    SELECT gm.file, r.game_id, r.team, r.hero, r.rep, r.kind, CASE WHEN :nolvl IS NULL OR cast(:nolvl AS text) IN ('0', '', 'false') THEN r.lvl ELSE 0 END AS lvl, r.n0, r.mln, r.mls, r.mlh, r.mts, r.mth, r.atk, r.spa, r.arm, r.mhp,
        r.secs, r.tdead, r.hpl, r.hpg, r.killed, r.end, r.maxn, r.lanes, r.lvl1, r.nhp, r.nhp1, r.abl, r.mp0, r.mp1, r.casts, r.cl, r.strays, r.nh, r.hshare, r.mov, r.na, r.stp, r.lh, r.wv0, r.wv1,
        CASE WHEN r.maxn > r.n0 THEN 1
             WHEN r.strays IS NOT NULL THEN CASE WHEN r.strays > 0 THEN 1 ELSE 0 END
             WHEN r.kind = 'n3w' THEN CASE WHEN r.lanes > coalesce(r.wv1, 0) THEN 1 ELSE 0 END
             ELSE CASE WHEN r.lanes > 0 THEN 1 ELSE 0 END END AS dirty
    FROM ev_camp_clear r JOIN gm USING (game_id)
    WHERE r.ph = 'result'
),
kept AS (SELECT * FROM rows WHERE :clean IS NULL OR (dirty = 0 AND "end" IN ('cleared', 'hp'))),
rem AS (
    SELECT *, (nhp - nhp1) AS nrem FROM kept WHERE secs IS NOT NULL
),
vals AS (
    SELECT hero, kind, lvl, n0, 'secs' AS m, secs AS v FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'tdead', tdead FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'hpl', hpl FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'hpg', hpg FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'mls', mls FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'mlh', mlh FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'mts', mts FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'mth', mth FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'nrps', nrem * 1.0 / secs FROM rem WHERE secs > 0
    UNION ALL SELECT hero, kind, lvl, n0, 'hp1k', hpg * mhp * 1000.0 / nrem FROM rem WHERE nrem > 0
    UNION ALL SELECT hero, kind, lvl, n0, 'hp1kn', hpl * mhp * 1000.0 / nrem FROM rem WHERE nrem > 0
    UNION ALL SELECT hero, kind, lvl, n0, 'hitps', nh * 1.0 / secs FROM rem WHERE secs > 0
    UNION ALL SELECT hero, kind, lvl, n0, 'hshare', hshare FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'mov', mov FROM rem
    UNION ALL SELECT hero, kind, lvl, n0, 'nas', na * 1.0 / secs FROM rem WHERE secs > 0
),
ranked AS (
    SELECT hero, kind, lvl, n0, m, v,
        row_number() OVER (PARTITION BY hero, kind, lvl, n0, m ORDER BY v) AS rk, count(*) OVER (PARTITION BY hero, kind, lvl, n0, m) AS n
    FROM vals WHERE v IS NOT NULL
),
med AS (
    SELECT hero, kind, lvl, n0,
        avg(CASE WHEN m = 'tdead' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS tdead,
        avg(CASE WHEN m = 'secs' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS secs,
        avg(CASE WHEN m = 'hpl' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hpl,
        avg(CASE WHEN m = 'hpg' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hpg,
        avg(CASE WHEN m = 'mls' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS mls,
        avg(CASE WHEN m = 'mlh' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS mlh,
        avg(CASE WHEN m = 'mts' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS mts,
        avg(CASE WHEN m = 'mth' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS mth,
        avg(CASE WHEN m = 'nrps' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS nrps,
        avg(CASE WHEN m = 'hp1k' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hp1k,
        avg(CASE WHEN m = 'hp1kn' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hp1kn,
        avg(CASE WHEN m = 'hitps' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hitps,
        avg(CASE WHEN m = 'hshare' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS hshare,
        avg(CASE WHEN m = 'mov' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS mov,
        avg(CASE WHEN m = 'nas' AND rk IN ((n + 1) / 2, (n + 2) / 2) THEN v END) AS nas
    FROM ranked GROUP BY hero, kind, lvl, n0
),
cnt AS (
    SELECT hero, kind, lvl, n0, min(team) AS team, count(*) AS n, sum("end" = 'cleared') AS cleared, sum("end" = 'hp') AS hp,
        sum("end" = 'timeout') AS timeout, sum(dirty) AS dirty, avg(casts) AS casts, avg(mp0) AS mp0, avg(mp1) AS mp1,
        avg(stp) AS stp, avg(lh) AS lh, avg(wv0) AS wv0, avg(wv1) AS wv1
    FROM kept GROUP BY hero, kind, lvl, n0
)
SELECT cnt.team, cnt.hero, cnt.kind, cnt.lvl, cnt.n0, cnt.n, cnt.cleared, cnt.hp, cnt.timeout, cnt.dirty,
    round(med.tdead, 1) AS tdead, round(med.secs, 1) AS secs, round(med.nrps, 1) AS nrps, round(med.hpl, 2) AS hpl, round(med.hpg, 2) AS hpg,
    round(med.hp1k, 1) AS hp1k, round(med.hp1kn, 1) AS hp1kn, round(cnt.casts, 1) AS casts, round(cnt.mp0, 2) AS mp0, round(cnt.mp1, 2) AS mp1,
    round(med.mls, 1) AS mls, round(med.mlh, 2) AS mlh, round(med.mts, 1) AS mts, round(med.mth, 2) AS mth,
    round(med.secs / med.mls, 2) AS r_ls, round(med.hpl / med.mlh, 2) AS r_lh, round(med.secs / med.mts, 2) AS r_ts, round(med.hpl / med.mth, 2) AS r_th,
    NULL AS rep, NULL AS abl, NULL AS cl,
    round(med.hitps, 2) AS hitps, round(med.hshare, 2) AS hshare, round(med.mov, 0) AS mov, round(med.nas, 2) AS nas,
    round(cnt.stp, 1) AS stp, round(cnt.lh, 1) AS lh, round(cnt.wv0, 1) AS wv0, round(cnt.wv1, 1) AS wv1
FROM cnt LEFT JOIN med USING (hero, kind, lvl, n0)
WHERE :by = 'kind'
UNION ALL
SELECT team, hero, kind, lvl, n0, NULL, NULL, NULL, NULL, dirty, tdead, secs,
    CASE WHEN secs > 0 THEN round((nhp - nhp1) * 1.0 / secs, 1) END, hpl, hpg,
    CASE WHEN nhp > nhp1 THEN round(hpg * mhp * 1000.0 / (nhp - nhp1), 1) END, CASE WHEN nhp > nhp1 THEN round(hpl * mhp * 1000.0 / (nhp - nhp1), 1) END,
    casts, mp0, mp1, mls, mlh, mts, mth, NULL, NULL, NULL, NULL, rep, abl, cl,
    CASE WHEN secs > 0 THEN round(nh * 1.0 / secs, 2) END, hshare, mov, CASE WHEN secs > 0 THEN round(na * 1.0 / secs, 2) END, stp, lh, wv0, wv1
FROM kept WHERE coalesce(:by, '') <> 'kind'
ORDER BY 1, 2, 3, 4, 5

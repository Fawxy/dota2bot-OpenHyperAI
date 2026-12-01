-- The camp-clear rig's read (drill `camp-clear`, bot humaniser/camp_clear_rig.ts): the clear model against real clears. Games whose file
-- matches :like (default all). One row per rep and cast hero (`ev=camp_clear ph=result`, with the model and inputs of its `ph=start`), or with
-- by=kind a summary per kind, side (`team` 2 Radiant, 3 Dire) and level at release.
--   Row: kind (`n3` a plain camp, `n6` stacked once), n0 the neutrals at release, the model's live path (`mls` secs, `mlh` share of max HP,
--   over `mln` neutrals) and table path (`mts`, `mth`), the inputs (`atk` attack damage, `spa` seconds per attack, `arm` armour, `mhp`), the
--   result: `secs` first attack to end, `hpl` share of max HP lost over it, `killed`, `end`, and `dirty` (1 when a lane creep came within 1,500
--   or the camp held more than at release: the clear is not of the kind it names).
--   Summary: n reps, `cleared` / `hp` / `timeout` ends, `dirty`; medians of the actual `secs` and `hpl` over the reps that attacked, of each
--   path's prediction, and the ratios actual over predicted (`r_ls`, `r_lh` live; `r_ts`, `r_th` table): above 1 the model under-prices the clear.
--   Params: like; by=kind; clean=1 leaves out the dirty reps and those that did not end `cleared` or `hp`.
-- ensure: ev_camp_clear(ph, pid, team, hero, rep, kind, lvl, n0, mls, mlh, mln, mts, mth, atk, spa, arm, mhp, end, secs, hpl, killed, maxn, lanes, lvl1)
WITH
gm AS MATERIALIZED (SELECT game_id, file FROM games WHERE file LIKE coalesce(:like, '%')),
rows AS (
    SELECT gm.file, r.game_id, r.team, r.hero, r.rep, r.kind, r.lvl, r.n0, r.mln, r.mls, r.mlh, r.mts, r.mth, r.atk, r.spa, r.arm, r.mhp,
        r.secs, r.hpl, r.killed, r.end, r.maxn, r.lanes, r.lvl1,
        CASE WHEN r.lanes > 0 OR r.maxn > r.n0 THEN 1 ELSE 0 END AS dirty
    FROM ev_camp_clear r JOIN gm USING (game_id)
    WHERE r.ph = 'result'
),
kept AS (SELECT * FROM rows WHERE :clean IS NULL OR (dirty = 0 AND "end" IN ('cleared', 'hp'))),
ranked AS (
    SELECT team, kind, lvl, secs, hpl, mls, mlh, mts, mth,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY secs) AS rs, count(secs) OVER (PARTITION BY team, kind, lvl) AS ns,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY hpl) AS rh, count(hpl) OVER (PARTITION BY team, kind, lvl) AS nh,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY mls) AS rls, count(mls) OVER (PARTITION BY team, kind, lvl) AS nls,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY mlh) AS rlh, count(mlh) OVER (PARTITION BY team, kind, lvl) AS nlh,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY mts) AS rts, count(mts) OVER (PARTITION BY team, kind, lvl) AS nts,
        row_number() OVER (PARTITION BY team, kind, lvl ORDER BY mth) AS rth, count(mth) OVER (PARTITION BY team, kind, lvl) AS nth
    FROM kept WHERE secs IS NOT NULL
),
med AS (
    SELECT team, kind, lvl,
        avg(CASE WHEN rs IN ((ns + 1) / 2, (ns + 2) / 2) THEN secs END) AS secs,
        avg(CASE WHEN rh IN ((nh + 1) / 2, (nh + 2) / 2) THEN hpl END) AS hpl,
        avg(CASE WHEN rls IN ((nls + 1) / 2, (nls + 2) / 2) THEN mls END) AS mls,
        avg(CASE WHEN rlh IN ((nlh + 1) / 2, (nlh + 2) / 2) THEN mlh END) AS mlh,
        avg(CASE WHEN rts IN ((nts + 1) / 2, (nts + 2) / 2) THEN mts END) AS mts,
        avg(CASE WHEN rth IN ((nth + 1) / 2, (nth + 2) / 2) THEN mth END) AS mth
    FROM ranked GROUP BY team, kind, lvl
),
cnt AS (
    SELECT team, kind, lvl, count(*) AS n, sum("end" = 'cleared') AS cleared, sum("end" = 'hp') AS hp, sum("end" = 'timeout') AS timeout, sum(dirty) AS dirty
    FROM kept GROUP BY team, kind, lvl
)
SELECT cnt.team, cnt.kind, cnt.lvl, cnt.n, cnt.cleared, cnt.hp, cnt.timeout, cnt.dirty,
    round(med.secs, 1) AS secs, round(med.hpl, 2) AS hpl, round(med.mls, 1) AS mls, round(med.mlh, 2) AS mlh, round(med.mts, 1) AS mts, round(med.mth, 2) AS mth,
    round(med.secs / med.mls, 2) AS r_ls, round(med.hpl / med.mlh, 2) AS r_lh, round(med.secs / med.mts, 2) AS r_ts, round(med.hpl / med.mth, 2) AS r_th
FROM cnt LEFT JOIN med USING (team, kind, lvl)
WHERE :by = 'kind'
UNION ALL
SELECT team, kind, lvl, n0, NULL, NULL, NULL, dirty, secs, hpl, mls, mlh, mts, mth, NULL, NULL, NULL, NULL
FROM kept WHERE coalesce(:by, '') <> 'kind'
ORDER BY 1, 2, 3

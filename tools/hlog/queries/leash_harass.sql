-- The leash shadow on the harass (leash_shadow.ts, design 2026-12-11-leash-read.md s7 Q2): `ev=leash use=harass ph=offer` (a go decision:
-- `own` where the row began it, `shadow` for the shadow's cycle, told apart by the attempt id) and `use=swing` (each swing in the harass
-- window, the row's). Per arm and source: the starts, those with a band narrower than what the binding enemy closes while we swing
-- (`bw < mb`, over the starts with a band read; `narrow_s`: `bws < mb`, the band against counted spells alone, over the starts where an enemy has one), and for the swings the share the leash would end early (`ebd`; `ebs`: the hero is inside a counted spell's reach), would step back (`sbk`),
-- of those whose step would delay the next attack (`sdl`) and leave the target beyond Valve's attack gate (`sgt`). Q2's guard: build the
-- kiting only if `sgt` is under 10% of `sbk`.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), until (default 600; the line's t).
-- ensure: ev_leash(use, ph, aid, bw, mb, bws, ebd, ebs, sbk, sdl, sgt)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
l AS (
    SELECT gm.arm, CASE WHEN e.aid IS NULL THEN 'shadow' ELSE 'own' END AS src, e.*
    FROM ev_leash e JOIN gm USING (game_id)
    WHERE e.use IN ('harass', 'swing') AND e.t < coalesce(:until, 600)
),
starts AS (
    SELECT arm, src, count(*) AS starts, sum(bw IS NOT NULL) AS banded, sum(bw < mb) AS narrow,
        sum(bws IS NOT NULL) AS spelled, sum(bws < mb) AS narrow_s
    FROM l WHERE use = 'harass' AND ph = 'offer' GROUP BY arm, src
),
swings AS (
    SELECT arm, src, count(*) AS swings, sum(ebd = 1) AS ebd, sum(ebs = 1) AS ebs, sum(sbk = 1) AS sbk,
        sum(sbk = 1 AND sdl = 1) AS sdl, sum(sbk = 1 AND sgt = 1) AS sgt
    FROM l WHERE use = 'swing' GROUP BY arm, src
)
SELECT coalesce(s.arm, w.arm) AS arm, coalesce(s.src, w.src) AS src,
    coalesce(s.starts, 0) AS starts, coalesce(s.banded, 0) AS banded, coalesce(s.narrow, 0) AS narrow,
    round(coalesce(s.narrow, 0) * 1.0 / max(1, coalesce(s.banded, 0)), 3) AS narrow_share,
    coalesce(s.spelled, 0) AS spelled, coalesce(s.narrow_s, 0) AS narrow_s,
    round(coalesce(s.narrow_s, 0) * 1.0 / max(1, coalesce(s.spelled, 0)), 3) AS narrow_s_share,
    coalesce(w.swings, 0) AS swings, coalesce(w.ebd, 0) AS ebd,
    round(coalesce(w.ebd, 0) * 1.0 / max(1, coalesce(w.swings, 0)), 3) AS ebd_share,
    coalesce(w.ebs, 0) AS ebs, round(coalesce(w.ebs, 0) * 1.0 / max(1, coalesce(w.swings, 0)), 3) AS ebs_share,
    coalesce(w.sbk, 0) AS sbk, coalesce(w.sdl, 0) AS sdl, coalesce(w.sgt, 0) AS sgt,
    round(coalesce(w.sgt, 0) * 1.0 / max(1, coalesce(w.sbk, 0)), 3) AS sgt_share
FROM starts s LEFT JOIN swings w ON w.arm = s.arm AND w.src = s.src
UNION ALL
SELECT w.arm, w.src, 0, 0, 0, 0.0, 0, 0, 0.0, w.swings, w.ebd, round(w.ebd * 1.0 / max(1, w.swings), 3), w.ebs, round(w.ebs * 1.0 / max(1, w.swings), 3), w.sbk, w.sdl, w.sgt, round(w.sgt * 1.0 / max(1, w.sbk), 3)
FROM swings w WHERE NOT EXISTS (SELECT 1 FROM starts s WHERE s.arm = w.arm AND s.src = w.src)
ORDER BY 1, 2;

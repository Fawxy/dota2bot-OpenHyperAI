-- The cast with a walk (slice oha-cast-walk, Ours.CastWalk): per arm, hero position and spell, their creeps where the creep row's cast
-- pass found no cast from where the hero stood and weighed one with a walk (`wk` on the creep's line), with the creep's fate. The rows,
-- the join to the creep's death and the params are `q @creep_offers`'s (fragment creep_offer_rows); only `who=t` lines with a joined
-- death count. With the switch off `wk` is the shadow and nothing walks, so `went` is 0 and `us` is what our team got without it.
-- Columns: arm, pos, spell (`wn`; `-` where no walk passed), games, n (lines weighed), pass (`wk=1`: the pick with walks allowed needs a
-- walk), lined (of pass, the stand chosen to also hit an enemy hero: `wb=1`), over (of pass, a cast from where the hero stood passed too,
-- so the walk was taken for the hero hit: `wp=1`), went (of pass, the cast's attempt began: `cg=1`), cast (of went, a cast was
-- ordered: the end line's `ax` 0 or more), hero (of cast, it was to hit an enemy hero when ordered: `av` above 0), mine (of went, the
-- caster's last hit), us (of pass, paid to our team), walk (mean seconds of the walk on pass lines), cover (of pass, an enemy hero's range
-- on the stand: `wc` above 0), then where no walk passed (`wk=0`) the reason: wfar, wcov, wtower, wgiven, other (a later gate: reserve,
-- key, aim, aimoff, or `walk` for an answer with no stand), and lost (of `wk=0`, not paid to our team). The walk's end where no cast was
-- ordered is the job end line's `msg` (`walk=dead`, `walk=mate`, `walk=nokill`, `walk=time`, `walk=key`, `walk=aim`): `q @decisions`.
-- Params: as @creep_offers (like or batch required; from, until, back, fwd; comma lists ck, pid, hero).
-- ensure: ev_choice(aid, cg, cw, wk, wf, ww, wg, wz, wb, wn, wc, wp)
-- ensure: ev_job(pid, job, k, aid, phase, why, msg, ax, av)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_offer_rows
cw AS (
    SELECT o.*, r.arm, c.aid, c.cg, c.wk, c.ww, c.wg, c.wz, c.wb, c.wn, c.wc, c.wp
    FROM creep_offer_rows o
    JOIN ev_choice c ON c.game_id = o.game_id AND c.seq = o.seq
    LEFT JOIN run_label r ON r.game_id = o.game_id
    WHERE o.who = 't' AND o.matched = 1 AND c.wk IS NOT NULL
),
je AS MATERIALIZED (
    SELECT j.game_id, j.pid, j.aid, j.ax, j.av FROM ev_job j
    WHERE j.game_id IN (SELECT game_id FROM gm) AND j.job = 'creep' AND j.k = 'sp' AND j.phase = 'end'
),
w AS (
    SELECT cw.*, e.ax, e.av, cw.wk = 1 AND coalesce(cw.cg, 0) = 1 AS went
    FROM cw LEFT JOIN je e ON e.game_id = cw.game_id AND e.pid = cw.pid AND e.aid = cw.aid AND coalesce(cw.cg, 0) = 1
)
SELECT arm, pos, coalesce(wn, '-') AS spell, count(DISTINCT game_id) AS games, count(*) AS n,
    sum(wk = 1) AS pass, sum(wk = 1 AND wb = 1) AS lined, sum(wk = 1 AND wp = 1) AS over, sum(went) AS went,
    sum(went AND coalesce(ax, -1) >= 0) AS "cast", sum(went AND coalesce(ax, -1) >= 0 AND coalesce(av, 0) > 0) AS hero,
    sum(went AND mine) AS mine, sum(wk = 1 AND paid = 'us') AS us,
    round(avg(CASE WHEN wk = 1 THEN wg END), 2) AS walk, sum(wk = 1 AND coalesce(wc, 0) > 0) AS cover,
    sum(wk = 0 AND ww = 'wfar') AS wfar, sum(wk = 0 AND ww = 'wcov') AS wcov, sum(wk = 0 AND ww = 'wtower') AS wtower,
    sum(wk = 0 AND ww = 'wgiven') AS wgiven, sum(wk = 0 AND ww NOT IN ('wfar', 'wcov', 'wtower', 'wgiven')) AS other,
    sum(wk = 0 AND coalesce(paid, '') <> 'us') AS lost
FROM w
GROUP BY arm, pos, coalesce(wn, '-')
ORDER BY arm, pos, n DESC

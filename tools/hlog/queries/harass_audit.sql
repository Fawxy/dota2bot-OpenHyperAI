-- The harass small-row audit (slice oha-harass, plan s5 small row): every opening (`ev=harass_window`, a stage-1 pass with none of the
-- hero's open: the row's read where it is on, `src=own`, the shadow's where it is off, `src=shadow`), per arm and position, :from to
-- :until (default 60-600). Per opening: begun (a harass job started by the hero within 0.5 s of it), attacked (its end with an attack
-- begun after the prime: our own act, not the target's fate), drew (their creeps named the hero after the prime), the hero's HP lost over a begun attempt, their hero's HP lost
-- over the 4 s window (share of its max), and their hero's last hits over it, from its own team's snapshots (`ev=snap lh`; the API
-- reads 0 for an enemy's own count). The shadow's rows are the reference: the same openings with stock playing. `kills`: their hero died in the window; `unseen`: out of sight at its end (its HP the last seen).
-- Params: like (LIKE pattern on games.file), from, until.
-- ensure: ev_harass_window(pid, src, epid, slot, ehp0, ehp1, ehm, edead, eunseen)
-- ensure: ev_job(pid, job, aid, phase, why, xat, xag, hp0, hp1)
-- ensure: ev_snap(pid, lh)
-- ensure: ev_bot(pid, pos)
WITH
gm AS MATERIALIZED (SELECT game_id FROM games WHERE file LIKE coalesce(:like, '%')),
pos AS MATERIALIZED (SELECT b.game_id, b.pid, max(b.pos) AS pos FROM ev_bot b JOIN gm USING (game_id) GROUP BY 1, 2),
w AS MATERIALIZED (
    SELECT w.* FROM ev_harass_window w JOIN gm USING (game_id)
    WHERE w.slot >= coalesce(:from, 60) AND w.slot <= coalesce(:until, 600)
),
o AS MATERIALIZED (
    SELECT w.game_id, w.pid, w.src, w.slot, w.edead, w.eunseen,
        CASE WHEN w.ehm > 0 THEN 100.0 * (w.ehp0 - w.ehp1) / w.ehm END AS ehp,
        (SELECT j.aid FROM ev_job j WHERE j.game_id = w.game_id AND j.pid = w.pid AND j.job = 'harass' AND j.phase = 'start'
            AND j.t >= w.slot - 0.05 AND j.t <= w.slot + 0.5 ORDER BY j.t LIMIT 1) AS aid,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.epid AND s.t >= w.slot + 4 ORDER BY s.t LIMIT 1)
            - (SELECT s.lh FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.epid AND s.t <= w.slot ORDER BY s.t DESC LIMIT 1) AS elh
    FROM w
),
r AS (
    SELECT o.*, e.xat, e.xag, e.hp0 - e.hp1 AS hpl
    FROM o LEFT JOIN ev_job e ON e.game_id = o.game_id AND e.pid = o.pid AND e.job = 'harass' AND e.aid = o.aid AND e.phase = 'end'
)
SELECT r.src, p.pos, count(*) AS openings, count(DISTINCT r.game_id) AS games,
    sum(r.aid IS NOT NULL) AS begun, sum(coalesce(r.xat, 0) > 0) AS attacked, sum(coalesce(r.xag, 0) > 0) AS drew,
    round(avg(r.hpl), 1) AS our_hp_lost, round(avg(r.ehp), 2) AS their_hp_pct, round(avg(r.elh), 3) AS their_lh,
    sum(r.edead) AS kills, sum(r.eunseen) AS unseen
FROM r JOIN pos p USING (game_id, pid)
GROUP BY r.src, p.pos
ORDER BY r.src, p.pos;

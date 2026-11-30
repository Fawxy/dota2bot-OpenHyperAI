-- One row per enemy lane creep of a side-lane core's lane that died before 10:00 and that the core did not last-hit, from the bot logs (the log twin of @side_missed's rows; @side_missed_log is the summary).
-- Definitions, the swing evidence and every assumption: fragments/sml_rows.sql (a copy of mml_rows; read it and @mid_missed_log_rows). Columns: game (label), arm (ours: the label's seat; oha: the other team), sw (the label's arm part: on, off),
-- pid, hero, pos (1 safe lane, 3 off lane), lane, td (s), minute, uid (the owner's team:cid), kind (creep type), who (got it: deny, ally_lane, ally_other, tower, creep = nobody logged; lh with lh=1), link (success, take, position), cause,
-- detail (success: the swing's evidence job, snap or both; take busy: what; position away: where), said / said_why / said_lw (ours only: none, refused, decider_refused, begun, went_unbegun; the row's or decider's why; its lw or the
-- mode Valve held), chance (died within the core's attack range + 300 at td), d_own (the death place to the core's own tier-1 tower of the lane) and in_tw (d_own <= 860), tl_d (the core's distance to the place when a swing could
-- still land), d_b2, hp_b2 (percent), ed_b2 (nearest visible enemy hero, NULL none within 1,200), mode_b2 (snapshot mode) and held_b2 (ours: the decider's row) at td - 2, offer_walk (the offer line's walk, s),
-- cd (1: a taker's creep_death line paired to this creep), mapped (1: the core's own cid for the creep is known, so its lines and attack target join), hp_gone (the creep's hp on the owner's gone line), and the XP share: xs (the core
-- within 1500 of the death place), xn (other allies within 1500), xp (a lane partner within 1500).
-- Params: like (a path fragment or run label) or batch (run names, comma-joined), one is required; pid, arm (ours, oha), chance, reach (1: inside 860 of the core's own tier-1), lh (1 adds the core's own last hits, link lh), until (default 600).
-- Known differences from @side_missed: as @side_missed_log.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, label, CASE run_label_part(label, 'seat') WHEN 'rad' THEN 2 WHEN 'dire' THEN 3 END AS seat_team,
        run_label_part(label, 'batch') AS bat, run_label_part(label, 'arm') AS sw FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR instr(',' || coalesce(:batch, '') || ',', ',' || run_label_part(label, 'batch') || ',') > 0)),
-- include: sml_rows
z AS (SELECT 1)
SELECT (SELECT label FROM gm WHERE game_id = m.game_id) AS game, m.arm, m.sw, m.pid, m.hero, m.pos, m.lane, round(m.td, 2) AS td, m.minute, m.uid, m.type AS kind, m.who, m.link, m.cause, m.detail,
    m.said, m.said_why, m.said_lw, m.chance, round(m.d_own) AS d_own, m.in_tw, m.tl_d, m.d_b2, round(m.hp_b2) AS hp_b2, m.ed_b2, m.mode_b2, m.held_b2, round(m.offer_walk, 2) AS offer_walk,
    m.cd, m.mapped, round(m.hp_gone, 2) AS hp_gone, x.xs, x.xn, x.xp
FROM mm m LEFT JOIN sx x ON x.game_id = m.game_id AND x.pid = m.pid AND x.uid = m.uid WHERE m.link <> 'lh' OR :lh = 1
ORDER BY m.game_id, m.td, m.pid

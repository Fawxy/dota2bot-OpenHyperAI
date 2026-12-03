-- The assist shadow's lines, one row each (assist_offer.ts `ev=choice kind=assist`): a hero H with an allied hero P attacking an
-- enemy hero E within H's reach, the spell H could add, and what happened next. Counted per game by @assist_shadow; the columns are
-- fragment assist_rows's (read its header).
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; pid.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: assist_rows
SELECT gm.file, gm.game, a.team, a.pid, a.pos, a.t0, a.slot, a.lane, a.want, a.why, a.mode, a.apid, a.hep, a.aehp, a.ahd, a.apd, a.hhp,
    a.amn, a.amx, a.asl, a.asp, a.ask, a.asc, a.asd, a.aov, a.aoe, a.aon, a.aet, a.aen, a.aal, a.adis, a.acd, a.acr, a.amc, a.cast3, a.same, a.pcast3, a.died
FROM assist_rows a JOIN gm USING (game_id)
WHERE :pid IS NULL OR a.pid = :pid
ORDER BY gm.file, gm.game, a.t0, a.pid

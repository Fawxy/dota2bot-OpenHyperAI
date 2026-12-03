-- The assist shadow counted (assist_offer.ts `ev=choice kind=assist`; rows: @assist_rows, fragment assist_rows). Per arm (the run
-- label's arm part, else the file), side and group (cores pos 1-3, supports pos 4-5), per game:
--   n        situations (a hero with a partner attacking an enemy hero in its reach)
--   want     those with a spell ready, in range and paid for; the others by `why`: range (ready, out of range), mana (off cooldown,
--            too dear), cooldown, block (off cooldown and paid for, not castable: silenced or stunned), nospell (none learned),
--            disabled (only a disable ready and the enemy already disabled)
-- Of the wanted ones, as shares:
--   cast     the hero cast a spell within 3 s (any spell: the cast log names no target); same: it cast the pick
--   key      the pick is a disable or other key spell
--   over_c, over_e   the mana left after the pick covers the creep rule's reserve (`aov` >= 0), the escape-only reserve (`aoe` >= 0)
--   died, died_cast, died_nocast   the enemy died within 8 s: of all wanted, of those the hero cast in, of those it did not
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: assist_rows
g AS (SELECT arm, count(DISTINCT game_id) AS games FROM gm GROUP BY arm),
a AS (
    SELECT gm.arm, r.*, CASE WHEN r.pos <= 3 THEN 'cores' ELSE 'supports' END AS grp
    FROM assist_rows r JOIN gm USING (game_id) WHERE r.pos IS NOT NULL
)
SELECT a.arm, a.team, a.grp, g.games,
    round(count(*) * 1.0 / g.games, 1) AS n,
    round(sum(a.want = 1) * 1.0 / g.games, 1) AS want,
    round(sum(a.why = 'range') * 1.0 / g.games, 1) AS range,
    round(sum(a.why = 'mana') * 1.0 / g.games, 1) AS mana,
    round(sum(a.why = 'cooldown') * 1.0 / g.games, 1) AS cooldown,
    round(sum(a.why = 'block') * 1.0 / g.games, 1) AS block,
    round(sum(a.why = 'nospell') * 1.0 / g.games, 1) AS nospell,
    round(sum(a.why = 'disabled') * 1.0 / g.games, 1) AS disabled,
    round(sum(a.want = 1 AND a.cast3 IS NOT NULL) * 1.0 / max(1, sum(a.want = 1)), 2) AS "cast",
    round(sum(a.want = 1 AND a.same) * 1.0 / max(1, sum(a.want = 1)), 2) AS same,
    round(sum(a.want = 1 AND a.ask = 'k') * 1.0 / max(1, sum(a.want = 1)), 2) AS key,
    round(sum(a.want = 1 AND a.aov >= 0) * 1.0 / max(1, sum(a.want = 1)), 2) AS over_c,
    round(sum(a.want = 1 AND a.aoe >= 0) * 1.0 / max(1, sum(a.want = 1)), 2) AS over_e,
    round(sum(a.want = 1 AND a.died) * 1.0 / max(1, sum(a.want = 1)), 2) AS died,
    round(sum(a.want = 1 AND a.cast3 IS NOT NULL AND a.died) * 1.0 / max(1, sum(a.want = 1 AND a.cast3 IS NOT NULL)), 2) AS died_cast,
    round(sum(a.want = 1 AND a.cast3 IS NULL AND a.died) * 1.0 / max(1, sum(a.want = 1 AND a.cast3 IS NULL)), 2) AS died_nocast
FROM a JOIN g USING (arm)
GROUP BY a.arm, a.team, a.grp
ORDER BY a.arm, a.team, a.grp

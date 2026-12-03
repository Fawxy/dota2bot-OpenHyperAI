-- Fragment (`-- include: stand_heroes`, after replay_heroes and side_window; params game, rg_max; the readers apply `arm`, since a hero's enemies are of the other arm): the laning heroes of the stand reads (@stand_walk, @stand_class, @stand_rhythm, @stand_side), every hero of the games (grp NULL for one in none of the groups: the enemies of a group's hero) in `sg`.
-- sg(game_id, pid, team, eteam, arm, hero, pos, lane, grp, rg): lane is side_window's ph lane. grp: melee and ranged (the side-lane cores of side_window's `cores` rule: pos 1 in the team's safe lane, pos 3 in its off lane;
-- melee when the base attack range is :rg_max or under, default 300 as hero_base.ranged, which puts Luna (330) and Morphling (350) with the ranged), mid (pos 2 in the mid lane), support (pos 4 or 5 in a side lane).
-- rg is the base attack range (hero_base, hero_data.json). Heroes with no range (a hero missing from hero_data.json) are left out. Ends with a comma.
sg AS MATERIALIZED (
    SELECT p.game_id, p.pid, p.team, 5 - p.team AS eteam, p.arm, p.hero, p.pos, p.lane, b.range AS rg,
        CASE WHEN p.pos IN (1, 3) AND p.lane = CASE WHEN (p.pos = 1) = (p.team = 2) THEN 'bot' ELSE 'top' END THEN CASE WHEN b.range <= coalesce(:rg_max, 300) THEN 'melee' ELSE 'ranged' END
            WHEN p.pos = 2 AND p.lane = 'mid' THEN 'mid'
            WHEN p.pos IN (4, 5) AND p.lane IN ('top', 'bot') THEN 'support' END AS grp
    FROM ph p JOIN hero_base b ON b.hero = p.hero
    WHERE (:game IS NULL OR p.game_id = :game)
),

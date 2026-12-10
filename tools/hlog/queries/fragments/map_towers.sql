-- Fragment (`-- include: map_towers`): the CTE `mtw(team, id, lane, tier, x, y)`, every tower of both teams (map_towers.json, 7.41
-- positions). `id` is the API's tower constant, as ev_building_fall logs it: top 1-3 = 0-2, mid 3-5, bot 6-8, the two base towers 9
-- and 10 (lane `base`, tier 4). Ends with a comma.
mtw(team, id, lane, tier, x, y) AS (VALUES
    (2, 0, 'top', 1, -6336, 1856), (2, 1, 'top', 2, -6501, -872), (2, 2, 'top', 3, -6592, -3408),
    (2, 3, 'mid', 1, -1544, -1408), (2, 4, 'mid', 2, -3190, -2926), (2, 5, 'mid', 3, -4640, -4144),
    (2, 6, 'bot', 1, 4860, -6379), (2, 7, 'bot', 2, -360, -6256), (2, 8, 'bot', 3, -3952, -6112),
    (2, 9, 'base', 4, -5712, -4864), (2, 10, 'base', 4, -5392, -5192),
    (3, 0, 'top', 1, -5275, 6036), (3, 1, 'top', 2, -128, 6016), (3, 2, 'top', 3, 3552, 5776),
    (3, 3, 'mid', 1, 524, 652), (3, 4, 'mid', 2, 2496, 2112), (3, 5, 'mid', 3, 4272, 3759),
    (3, 6, 'bot', 1, 6269, -2240), (3, 7, 'bot', 2, 6400, 384), (3, 8, 'bot', 3, 6336, 3032),
    (3, 9, 'base', 4, 4944, 4776), (3, 10, 'base', 4, 5280, 4432)),

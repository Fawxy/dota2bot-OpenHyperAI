--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local noteCourier, n0, courierSeen
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local UnitType = ____dota.UnitType
local Sustain = require(GetScriptDirectory().."/FunLib/humaniser/sustain")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local Safe = require(GetScriptDirectory().."/FunLib/humaniser/safe")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local Retreat = require(GetScriptDirectory().."/FunLib/humaniser/retreat")
local Tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
function ____exports.CourierOf(bot)
    do
        local n = 0
        while n <= 4 do
            local c = GetCourier(n)
            if c ~= nil and c ~= nil and c:GetPlayerID() == bot:GetPlayerID() then
                return c
            end
            n = n + 1
        end
    end
    return nil
end
function noteCourier(bot)
    local c = ____exports.CourierOf(bot)
    if c == nil then
        return
    end
    local st = GetCourierState(c)
    local pid = bot:GetPlayerID()
    if courierSeen[pid] == st then
        return
    end
    courierSeen[pid] = st
    Telemetry.Event(
        "sustain_courier",
        {
            {"pid", pid},
            {"st", st},
            {"dead", st == COURIER_STATE_DEAD and 1 or 0},
            {
                "d",
                n0(GetUnitToUnitDistance(bot, c))
            }
        }
    )
end
--- Sustain's `nextDue` (rule 3): seconds until the soonest last hit or deny on offer comes due (laneTargets' `due`, within
-- `NextDueWithin`); undefined with no creep near. Once per bot per game time.
local nextDueAt = {}
____exports.NextDueWithin = 30
function ____exports.NextDue(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local memo = nextDueAt[pid]
    if memo ~= nil and memo.t == now then
        return memo.due
    end
    local due
    local verbs = Tasks.Verbs()
    if verbs ~= nil then
        for ____, t in ipairs(verbs.laneTargets(bot, {within = ____exports.NextDueWithin})) do
            if due == nil or t.due < due then
                due = t.due
            end
        end
    end
    nextDueAt[pid] = {t = now, due = due}
    return due
end
--- `breaks`: salve and clarity end on damage from a hero (their descriptions; regen_obs `early` ends agree); a tango does not.
-- The bottle's is not confirmed: true is the cautious reading (a use only with no hero hitting or in reach) until a rig says.
____exports.ITEMS = {
    item_tango = {
        hp = {"health_regen", "buff_duration"},
        dur = "buff_duration",
        mod = "modifier_tango_heal",
        breaks = false,
        tree = true,
        refill = false,
        share = true,
        shop = true
    },
    item_tango_single = {
        hp = {"health_regen", "buff_duration"},
        dur = "buff_duration",
        mod = "modifier_tango_heal",
        breaks = false,
        tree = true,
        refill = false,
        share = false,
        shop = false
    },
    item_flask = {
        hp = {"health_regen", "buff_duration"},
        dur = "buff_duration",
        mod = "modifier_flask_healing",
        breaks = true,
        tree = false,
        refill = false,
        share = false,
        shop = true
    },
    item_clarity = {
        mp = {"mana_regen", "buff_duration"},
        dur = "buff_duration",
        mod = "modifier_clarity_potion",
        breaks = true,
        tree = false,
        refill = false,
        share = false,
        shop = true
    },
    item_bottle = {
        hp = "health_restore",
        mp = "mana_restore",
        dur = "restore_time",
        mod = "modifier_bottle_regeneration",
        breaks = true,
        tree = false,
        refill = true,
        share = false,
        shop = false
    },
    item_faerie_fire = {
        hp = "hp_restore",
        breaks = false,
        tree = false,
        refill = false,
        share = false,
        shop = true
    },
    item_enchanted_mango = {
        mp = "replenish_amount",
        breaks = false,
        tree = false,
        refill = false,
        share = false,
        shop = true
    },
    item_magic_stick = {
        hp = "restore_per_charge",
        mp = "restore_per_charge",
        perCharge = true,
        breaks = false,
        tree = false,
        refill = false,
        share = false,
        shop = false
    },
    item_magic_wand = {
        hp = "restore_per_charge",
        mp = "restore_per_charge",
        perCharge = true,
        breaks = false,
        tree = false,
        refill = false,
        share = false,
        shop = false
    }
}
____exports.SETTINGS = {
    TreeScan = 1200,
    TangoRange = 165,
    AllyRadius = 800,
    SafeEvery = 1,
    DecideEvery = 0.5,
    CutEvery = 2,
    Until = 720
}
--- Per item name: the most charges seen (what a purchase holds), and what one charge restores per second (a running buff).
local learned = {}
--- Per hero: the charges of each item held at the last read, for a purchase's size.
local heldCharges = {}
local itemLogged = {}
local function val(it, key)
    if key == nil then
        return 0
    end
    if type(key) == "string" then
        return it:GetSpecialValueFloat(key) or 0
    end
    return (it:GetSpecialValueFloat(key[1]) or 0) * (it:GetSpecialValueFloat(key[2]) or 0)
end
local function r1(v)
    return math.floor(v * 10 + 0.5) / 10
end
--- One decimal as record text, with no trailing ".0" on whole numbers (the test runner's Lua 5.3 prints 112 as "112.0", the game's Lua as "112").
local function t1(v)
    return string.format(
        "%.10g",
        r1(v)
    )
end
--- One item in a slot as the decision's Item, or undefined when it is not a heal or mana item.
local function readItem(slot, item)
    local name = item:GetName()
    local spec = ____exports.ITEMS[name]
    if spec == nil then
        return nil
    end
    local it = item
    local charges = item:GetCurrentCharges() or 0
    local hp = val(it, spec.hp)
    local mp = val(it, spec.mp)
    local hpRead = hp
    local mpRead = mp
    local dur = spec.dur ~= nil and (it:GetSpecialValueFloat(spec.dur) or 0) or 0
    local uses = charges
    if spec.perCharge then
        hp = hp * charges
        mp = mp * charges
        uses = charges > 0 and 1 or 0
    elseif name == "item_tango_single" or charges == 0 and not spec.refill then
        uses = 1
    end
    local ____learned_0, ____name_1 = learned, name
    if ____learned_0[____name_1] == nil then
        ____learned_0[____name_1] = {
            pack = 0,
            hp = 0,
            mp = 0,
            hpRate = 0,
            mpRate = 0
        }
    end
    local l = learned[name]
    if not spec.perCharge then
        l.hp = hp
        l.mp = mp
        if dur > 0 then
            l.hpRate = hp / dur
            l.mpRate = mp / dur
        end
    end
    if not itemLogged[name] then
        itemLogged[name] = true
        Telemetry.Event(
            "sustain_item",
            {
                {"name", name},
                {
                    "hp",
                    r1(hpRead)
                },
                {
                    "mp",
                    r1(mpRead)
                },
                {
                    "dur",
                    r1(dur)
                },
                {"ch", charges}
            }
        )
    end
    local ready = slot <= 5 and item:IsFullyCastable()
    return {
        slot = slot,
        name = (string.gsub(name, "^item_", "")),
        charges = uses,
        hp = hp,
        mp = mp,
        dur = dur,
        breaks = spec.breaks,
        tree = spec.tree,
        refill = spec.refill,
        share = spec.share,
        ready = ready
    }
end
--- The heal and mana items in slots 0-8 (the backpack counts: a swap brings one out).
function ____exports.Items(bot)
    local out = {}
    local now = {}
    do
        local s = 0
        while s <= 8 do
            do
                local __continue21
                repeat
                    local item = bot:GetItemInSlot(s)
                    if item == nil or item == nil then
                        __continue21 = true
                        break
                    end
                    local it = readItem(s, item)
                    if it == nil then
                        __continue21 = true
                        break
                    end
                    out[#out + 1] = it
                    local name = item:GetName()
                    now[name] = (now[name] or 0) + (item:GetCurrentCharges() or 0)
                    __continue21 = true
                until true
                if not __continue21 then
                    break
                end
            end
            s = s + 1
        end
    end
    local ____heldCharges_3, ____temp_4 = heldCharges, bot:GetPlayerID()
    if ____heldCharges_3[____temp_4] == nil then
        ____heldCharges_3[____temp_4] = {}
    end
    local before = heldCharges[bot:GetPlayerID()]
    for name, n in pairs(now) do
        local rise = n - (before[name] or 0)
        local l = learned[name]
        if l ~= nil and rise > 0 and (l.pack == 0 or rise < l.pack) then
            l.pack = rise
        end
    end
    heldCharges[bot:GetPlayerID()] = now
    return out
end
--- HP and mana the regen buffs on the bot still restore: the buff's time left times the rate read from the item.
local function regenLeft(bot)
    local hp = 0
    local mp = 0
    local done = {}
    for name, spec in pairs(____exports.ITEMS) do
        do
            local __continue27
            repeat
                if spec.mod == nil or done[spec.mod] or not bot:HasModifier(spec.mod) then
                    __continue27 = true
                    break
                end
                local l = learned[name]
                if l == nil or l.hpRate + l.mpRate == 0 then
                    __continue27 = true
                    break
                end
                done[spec.mod] = true
                local left = bot:GetModifierRemainingDuration(bot:GetModifierByName(spec.mod))
                hp = hp + left * l.hpRate
                mp = mp + left * l.mpRate
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
    return {hp, mp}
end
local function valid(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive()
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
--- Per hero: the tree the last read chose (its id, for the executor's order), with when it was read.
local trees = {}
--- The tree the last Gather chose for this hero, if any: the executor's target.
function ____exports.TreeOf(bot)
    local t = trees[bot:GetPlayerID()]
    return t ~= nil and ({id = t.id, loc = t.loc}) or nil
end
--- The tree a tango walks to, read only with a tree item held. Two candidates among the visible, passable trees in the
-- scan: the nearest, and, with a safe spot, the one on the shortest detour from here to it (toward our side: a hero backs
-- off and eats on the way). Each walk is the seconds into the item's cast range of it, and safe when the safe-here read
-- over it (the trip gates' horizon) is not `deadly`; none needed for a tree already in range. The nearer safe one is
-- chosen, else the nearest (unsafe). Re-read at most every SafeEvery per hero (a read walks every enemy).
local function treeOf(bot, items, now, spot)
    local pid = bot:GetPlayerID()
    local slot
    for ____, it in ipairs(items) do
        if it.tree and it.charges > 0 and (slot == nil or it.ready == true) then
            slot = it.slot
        end
    end
    if slot == nil then
        trees[pid] = nil
        return nil
    end
    local c = trees[pid]
    if c ~= nil and now - c.at < ____exports.SETTINGS.SafeEvery then
        return c.tree
    end
    local here = bot:GetLocation()
    local goal = spot
    local near
    local back
    for ____, tree in ipairs(bot:GetNearbyTrees(____exports.SETTINGS.TreeScan) or ({})) do
        do
            local __continue39
            repeat
                local loc = GetTreeLocation(tree)
                if not IsLocationVisible(loc) or not IsLocationPassable(loc) then
                    __continue39 = true
                    break
                end
                local d = GetUnitToLocationDistance(bot, loc)
                if near == nil or d < near.d then
                    near = {id = tree, loc = loc, d = d}
                end
                if goal ~= nil then
                    local via = d + math.sqrt((loc.x - goal.x) ^ 2 + (loc.y - goal.y) ^ 2)
                    if back == nil or via < back.via then
                        back = {id = tree, loc = loc, d = d, via = via}
                    end
                end
                __continue39 = true
            until true
            if not __continue39 then
                break
            end
        end
    end
    if near == nil then
        trees[pid] = nil
        return nil
    end
    local item = bot:GetItemInSlot(slot)
    local range = item ~= nil and item ~= nil and item:GetCastRange() or 0
    local speed = math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
    local function judge(t)
        local walk = math.max(0, t.d - (range > 0 and range or ____exports.SETTINGS.TangoRange)) / speed
        if walk <= 0 then
            return {walk = walk, safe = true}
        end
        local r = Threat.Read(bot, here, t.loc, Threat.SETTINGS.GateHorizon)
        local si = SafeGather.FromRead(bot, r, {away = false, held = false, hold = false})
        local sa = Safe.Decide(si)
        SafeGather.Note(
            bot,
            "sustain_tree",
            t.loc,
            si,
            sa
        )
        return {walk = walk, safe = sa.level ~= "deadly"}
    end
    local pick = near
    local tree = judge(near)
    if not tree.safe and back ~= nil and back.id ~= near.id then
        local t2 = judge(back)
        if t2.safe then
            pick = back
            tree = t2
        end
    end
    trees[pid] = {at = now, id = pick.id, loc = pick.loc, tree = tree}
    return tree
end
--- The safe-here read here, from the one stay read Gather makes: what the reachers can deal, whether one is hitting us, and the visible ones in reach.
local function safeHere(bot, r)
    local i = SafeGather.FromRead(bot, r, {away = false, held = true, hold = false})
    local a = Safe.Decide(i)
    SafeGather.Note(
        bot,
        "sustain",
        r.place,
        i,
        a
    )
    local hitting = false
    local reach = 0
    for ____, x in ipairs(i.reach) do
        if x.hitting then
            hitting = true
        end
        if x.unseen ~= true then
            reach = reach + 1
        end
    end
    return {
        {
            kill = a.kill,
            hitting = hitting,
            reach = reach,
            pressed = Safe.Pressed(i)
        },
        a.level == "deadly"
    }
end
local safeCache = {}
--- The safe spot, re-read at most every SafeEvery. `deep`: we stand under the kill line, so rule 2 may wait there: the safe-here
-- read at the spot (held: the wait is a standing answer) says whether it is deadly. Read only then (a read walks every enemy).
local function safeSpot(bot, now, deep)
    local pid = bot:GetPlayerID()
    local c = safeCache[pid]
    if c == nil or now - c.at >= ____exports.SETTINGS.SafeEvery then
        local a = Retreat.SafeSpot(bot)
        c = {at = now, spot = a ~= nil and ({x = a.at.x, y = a.at.y, walk = a.secs}) or nil}
        safeCache[pid] = c
    end
    local spot = c.spot
    if spot == nil or not deep then
        return spot
    end
    if c.okAt == nil or now - c.okAt >= ____exports.SETTINGS.SafeEvery then
        c.okAt = now
        spot.ok = SafeGather.At(
            bot,
            Vector(
                spot.x,
                spot.y,
                bot:GetLocation().z
            ),
            {held = true, who = "sustain_spot"}
        ).level ~= "deadly"
    end
    return spot
end
--- A slot in 0-8 free for a purchase to land in.
local function roomOf(bot)
    do
        local s = 0
        while s <= 8 do
            local it = bot:GetItemInSlot(s)
            if it == nil or it == nil then
                return true
            end
            s = s + 1
        end
    end
    return false
end
--- The courier free and alive: seconds for it to fetch a purchase from the fountain and bring it to the bot.
local function courierEta(bot, c, fountain)
    if c == nil then
        return nil
    end
    local st = GetCourierState(c)
    if st ~= COURIER_STATE_IDLE and st ~= COURIER_STATE_AT_BASE then
        return nil
    end
    local v = math.max(
        100,
        c:GetCurrentMovementSpeed()
    )
    return {eta = (dist(
        c:GetLocation(),
        fountain
    ) + dist(
        fountain,
        bot:GetLocation()
    )) / v}
end
--- Regen on its way to the hero, read from the game (whoever bought it): heal and mana items in its stash (slots 9-14) or on its
-- courier, what they restore (their own values, as held items are read) and the seconds until they can land: the courier's
-- walk to us when it is out delivering or moving, else to the fountain and then to us. None on the way: undefined.
function ____exports.OnTheWay(bot, c, fountain)
    if c == nil then
        c = ____exports.CourierOf(bot)
    end
    if fountain == nil then
        fountain = Retreat.Fountain(bot:GetTeam())
    end
    local hp = 0
    local mp = 0
    local found = false
    local function add(slot, item)
        if item == nil or item == nil then
            return
        end
        local it = readItem(slot, item)
        if it == nil or it.hp * it.charges + it.mp * it.charges <= 0 then
            return
        end
        found = true
        hp = hp + it.hp * math.max(1, it.charges)
        mp = mp + it.mp * math.max(1, it.charges)
    end
    do
        local s = 9
        while s <= 14 do
            add(
                s,
                bot:GetItemInSlot(s)
            )
            s = s + 1
        end
    end
    local st = c ~= nil and GetCourierState(c) or COURIER_STATE_DEAD
    if c ~= nil and st ~= COURIER_STATE_DEAD then
        do
            local s = 0
            while s <= 8 do
                add(
                    s,
                    c:GetItemInSlot(s)
                )
                s = s + 1
            end
        end
    end
    if not found then
        return nil
    end
    local eta = math.huge
    if c ~= nil and st ~= COURIER_STATE_DEAD then
        local v = math.max(
            100,
            c:GetCurrentMovementSpeed()
        )
        local out = st == COURIER_STATE_DELIVERING_ITEMS or st == COURIER_STATE_MOVING
        eta = out and dist(
            c:GetLocation(),
            bot:GetLocation()
        ) / v or (dist(
            c:GetLocation(),
            fountain
        ) + dist(
            fountain,
            bot:GetLocation()
        )) / v
    end
    return {hp = hp, mp = mp, eta = eta}
end
--- The lane regen the fountain sells now: price from GetItemCost, what one purchase restores from an item of ours read before.
local function shopOf()
    local out = {}
    for name, spec in pairs(____exports.ITEMS) do
        do
            local __continue78
            repeat
                local l = learned[name]
                if not spec.shop or l == nil or GetItemStockCount(name) <= 0 then
                    __continue78 = true
                    break
                end
                local n = math.max(1, l.pack)
                out[#out + 1] = {
                    name = (string.gsub(name, "^item_", "")),
                    cost = GetItemCost(name),
                    hp = l.hp * n,
                    mp = l.mp * n
                }
                __continue78 = true
            until true
            if not __continue78 then
                break
            end
        end
    end
    return out
end
--- Heal items an ally holds (uses of an item restoring HP over time).
local function healsOf(a)
    local n = 0
    do
        local s = 0
        while s <= 8 do
            do
                local __continue81
                repeat
                    local item = a:GetItemInSlot(s)
                    if item == nil or item == nil then
                        __continue81 = true
                        break
                    end
                    local spec = ____exports.ITEMS[item:GetName()]
                    if spec ~= nil and spec.hp ~= nil and spec.dur ~= nil then
                        n = n + math.max(
                            1,
                            item:GetCurrentCharges() or 0
                        )
                    end
                    __continue81 = true
                until true
                if not __continue81 then
                    break
                end
            end
            s = s + 1
        end
    end
    return n
end
--- The inputs of one frame, read from the game once. `run` is the executor's running answer (none in shadow).
function ____exports.Gather(bot, run)
    local now = DotaTime()
    local here = bot:GetLocation()
    local hp = bot:GetHealth()
    local stay = Threat.Read(
        bot,
        here,
        here,
        Threat.SETTINGS.StayHorizon,
        {engagedWindow = Threat.SETTINGS.StayEngaged}
    )
    local items = ____exports.Items(bot)
    local safe, deadlyHere = unpack(safeHere(bot, stay))
    local hpMax = bot:GetMaxHealth()
    local spot = safeSpot(
        bot,
        now,
        hp < Sustain.KillLine({hpMax = hpMax, safe = safe})
    )
    local t = treeOf(bot, items, now, spot)
    local tree = t ~= nil and ({walk = t.walk, safe = t.safe, start = not (t.walk > 0 and deadlyHere)}) or nil
    local rl, ml = unpack(regenLeft(bot))
    local fountain = Retreat.Fountain(bot:GetTeam())
    local courier = ____exports.CourierOf(bot)
    local speed = math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
    local allies = {}
    for ____, a in ipairs(GetUnitList(UnitType.AlliedHeroes) or ({})) do
        do
            local __continue85
            repeat
                if not valid(a) or a == bot or a:IsIllusion() or GetUnitToUnitDistance(bot, a) > ____exports.SETTINGS.AllyRadius then
                    __continue85 = true
                    break
                end
                allies[#allies + 1] = {
                    pid = a:GetPlayerID(),
                    missing = a:GetMaxHealth() - a:GetHealth(),
                    heals = healsOf(a)
                }
                __continue85 = true
            until true
            if not __continue85 then
                break
            end
        end
    end
    local ____now_7 = now
    local ____hp_8 = hp
    local ____hpMax_9 = hpMax
    local ____temp_10 = bot:GetMana()
    local ____temp_11 = bot:GetMaxMana()
    local ____items_12 = items
    local ____tree_13 = tree
    local ____temp_6
    if tree ~= nil then
        ____temp_6 = ____exports.NextDue(bot)
    else
        ____temp_6 = nil
    end
    return {
        now = ____now_7,
        hp = ____hp_8,
        hpMax = ____hpMax_9,
        mp = ____temp_10,
        mpMax = ____temp_11,
        items = ____items_12,
        tree = ____tree_13,
        nextDue = ____temp_6,
        hitRecently = bot:WasRecentlyDamagedByAnyHero(2),
        safe = safe,
        regenLeft = rl,
        manaLeft = ml,
        safeSpot = spot,
        delivery = ____exports.OnTheWay(bot, courier, fountain),
        room = roomOf(bot),
        gold = bot:GetGold(),
        courier = courierEta(bot, courier, fountain),
        shop = shopOf(),
        home = 2 * dist(here, fountain) / speed,
        idle = false,
        atFountain = bot:HasModifier("modifier_fountain_aura_buff"),
        allies = allies,
        run = run
    }
end
n0 = function(v) return math.floor(v + 0.5) end
local function b01(b)
    return b and 1 or 0
end
--- Items as `slot,name,uses,hp,mp,dur,breaks,tree,refill,share,ready` joined by `;`.
function ____exports.ItemsText(items)
    local out = {}
    for ____, it in ipairs(items) do
        out[#out + 1] = table.concat(
            {
                it.slot,
                it.name,
                it.charges,
                t1(it.hp),
                t1(it.mp),
                t1(it.dur),
                b01(it.breaks),
                b01(it.tree),
                b01(it.refill),
                b01(it.share),
                b01(it.ready ~= false)
            },
            ","
        )
    end
    return table.concat(out, ";")
end
--- The executor's running answer as `kind,slot,name,seconds since its start,hp0,dur,x,y` (an absent part is empty).
function ____exports.RunText(r, now)
    return table.concat(
        {
            r.kind,
            r.slot or "",
            r.name or "",
            t1(now - r.started),
            n0(r.hp0),
            r.dur ~= nil and t1(r.dur) or "",
            r.at ~= nil and n0(r.at.x) or "",
            r.at ~= nil and n0(r.at.y) or ""
        },
        ","
    )
end
--- The `ev=cut kind=sustain` fields for these inputs and answer (tools/hlog/sustain_diff.js reads them back into Inputs).
function ____exports.CutFields(pid, i, a)
    local shop = {}
    for ____, o in ipairs(i.shop) do
        shop[#shop + 1] = table.concat(
            {
                o.name,
                o.cost,
                t1(o.hp),
                t1(o.mp)
            },
            ","
        )
    end
    local al = {}
    for ____, x in ipairs(i.allies) do
        al[#al + 1] = table.concat(
            {
                x.pid,
                n0(x.missing),
                x.heals
            },
            ","
        )
    end
    return {
        {"pid", pid},
        {"kind", "sustain"},
        {
            "hpa",
            n0(i.hp)
        },
        {
            "hpm",
            n0(i.hpMax)
        },
        {
            "mpa",
            n0(i.mp)
        },
        {
            "mpm",
            n0(i.mpMax)
        },
        {
            "it",
            #i.items > 0 and ____exports.ItemsText(i.items) or nil
        },
        {
            "tr",
            i.tree ~= nil and (((t1(i.tree.walk) .. ",") .. tostring(b01(i.tree.safe))) .. ",") .. tostring(b01(i.tree.start ~= false)) or nil
        },
        {
            "nd",
            i.nextDue ~= nil and r1(i.nextDue) or nil
        },
        {
            "hr",
            b01(i.hitRecently)
        },
        {
            "kill",
            n0(i.safe.kill)
        },
        {
            "sh",
            b01(i.safe.hitting)
        },
        {
            "spr",
            b01(i.safe.pressed == true or i.safe.hitting)
        },
        {"rc", i.safe.reach},
        {
            "rl",
            n0(i.regenLeft)
        },
        {
            "ml",
            n0(i.manaLeft)
        },
        {
            "ss",
            i.safeSpot ~= nil and (((((tostring(n0(i.safeSpot.x)) .. ",") .. tostring(n0(i.safeSpot.y))) .. ",") .. t1(i.safeSpot.walk)) .. ",") .. tostring(b01(i.safeSpot.ok ~= false)) or nil
        },
        {
            "dl",
            i.delivery ~= nil and (((tostring(n0(i.delivery.hp)) .. ",") .. tostring(n0(i.delivery.mp))) .. ",") .. t1(i.delivery.eta) or nil
        },
        {
            "rom",
            b01(i.room ~= false)
        },
        {
            "gd",
            n0(i.gold)
        },
        {
            "co",
            i.courier ~= nil and r1(i.courier.eta) or nil
        },
        {
            "shp",
            #shop > 0 and table.concat(shop, ";") or nil
        },
        {
            "ho",
            r1(i.home)
        },
        {
            "idl",
            b01(i.idle)
        },
        {
            "af",
            b01(i.atFountain)
        },
        {
            "als",
            #al > 0 and table.concat(al, ";") or nil
        },
        {
            "srn",
            i.run ~= nil and ____exports.RunText(i.run, i.now) or nil
        },
        {"ak", a.kind},
        {"anm", a.name},
        {"ato", a.to},
        {"alb", a.also},
        {"why", a.reason},
        {"ed", a.ended}
    }
end
local cutState = {}
--- The cut line for one decision: on a changed answer, else every CutEvery. `acted`: sustain_act.ts carries it out.
function ____exports.Cut(bot, i, a, acted)
    if not Telemetry.IsEnabled() or Telemetry.Get().Cut ~= true then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local ____cutState_14, ____pid_15 = cutState, pid
    if ____cutState_14[____pid_15] == nil then
        ____cutState_14[____pid_15] = {at = -math.huge, decidedAt = -math.huge}
    end
    local st = cutState[pid]
    local key = (((((a.kind .. ":") .. tostring(a.name)) .. ":") .. a.reason) .. ":") .. tostring(a.ended)
    if key == st.key and now - st.at < ____exports.SETTINGS.CutEvery then
        return
    end
    st.key = key
    st.at = now
    local f = ____exports.CutFields(pid, i, a)
    if acted then
        f[#f + 1] = {"act", 1}
    end
    Telemetry.Event("cut", f)
end
--- Shadow: every hero in the laning stage, both teams, that sustain_act.ts does not carry out (index.ts asks); the answer is logged, never carried out. With the shadow off and Sustain on, only the items are read.
function ____exports.Tick(bot)
    local shadow = Telemetry.IsEnabled() and Telemetry.Get().Cut == true
    if not shadow and not Ours.On("Sustain") or not bot:IsAlive() then
        return
    end
    local now = DotaTime()
    if now < 0 or now > ____exports.SETTINGS.Until then
        return
    end
    local pid = bot:GetPlayerID()
    local ____cutState_17, ____pid_18 = cutState, pid
    if ____cutState_17[____pid_18] == nil then
        ____cutState_17[____pid_18] = {at = -math.huge, decidedAt = -math.huge}
    end
    local st = cutState[pid]
    if now - st.decidedAt < ____exports.SETTINGS.DecideEvery then
        return
    end
    st.decidedAt = now
    if not shadow then
        ____exports.Items(bot)
        return
    end
    noteCourier(bot)
    local i = ____exports.Gather(bot)
    ____exports.Cut(
        bot,
        i,
        Sustain.Decide(i),
        false
    )
end
--- The courier telemetry for a hero sustain_act.ts carries (its Tick is not asked).
function ____exports.NoteCourier(bot)
    noteCourier(bot)
end
courierSeen = {}
--- OHA's lane regen purchase rules call this beside each regen purchase (`item_purchase_generic.lua`).
function ____exports.Bought(bot, name, why)
    if not Telemetry.IsEnabled() then
        return
    end
    Telemetry.Event(
        "sustain_buy",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"item", name},
            {"why", why},
            {
                "gold",
                bot:GetGold()
            },
            {
                "hp",
                bot:GetMaxHealth() > 0 and r1(bot:GetHealth() / bot:GetMaxHealth() * 100) or -1
            },
            {
                "mp",
                bot:GetMaxMana() > 0 and r1(bot:GetMana() / bot:GetMaxMana() * 100) or -1
            }
        }
    )
end
____exports._test = {learned = learned, cutState = cutState, trees = trees}
return ____exports

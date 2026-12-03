--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayIndexOf(self, searchElement, fromIndex)
    if fromIndex == nil then
        fromIndex = 0
    end
    local len = #self
    if len == 0 then
        return -1
    end
    if fromIndex >= len then
        return -1
    end
    if fromIndex < 0 then
        fromIndex = len + fromIndex
        if fromIndex < 0 then
            fromIndex = 0
        end
    end
    for i = fromIndex + 1, len do
        if self[i] == searchElement then
            return i - 1
        end
    end
    return -1
end

local function __TS__CountVarargs(...)
    return select("#", ...)
end

local function __TS__SparseArrayNew(...)
    local sparseArray = {...}
    sparseArray.sparseLength = __TS__CountVarargs(...)
    return sparseArray
end

local function __TS__SparseArrayPush(sparseArray, ...)
    local args = {...}
    local argsLen = __TS__CountVarargs(...)
    local listLen = sparseArray.sparseLength
    for i = 1, argsLen do
        sparseArray[listLen + i] = args[i]
    end
    sparseArray.sparseLength = listLen + argsLen
end

local function __TS__SparseArraySpread(sparseArray)
    local _unpack = unpack or table.unpack
    return _unpack(sparseArray, 1, sparseArray.sparseLength)
end

local function __TS__ArrayPush(self, ...)
    local items = {...}
    local len = #self
    for i = 1, #items do
        len = len + 1
        self[len] = items[i]
    end
    return len
end
-- End of Lua Library inline imports
local ____exports = {}
local chanceRead, refuse, ChanceSelf, ChanceLow, ChanceRange
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local UnitType = ____dota.UnitType
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local Danger = require(GetScriptDirectory().."/FunLib/humaniser/danger")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local ____ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local OursOn = ____ours.On
local ____reads = require(GetScriptDirectory().."/FunLib/humaniser/reads")
local READS = ____reads.READS
local Tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
function chanceRead(bot)
    if not bot:IsAlive() then
        return nil
    end
    local max = bot:GetMaxHealth()
    if max <= 0 or bot:GetHealth() / max < ChanceSelf then
        return nil
    end
    local best
    local bestShare = math.huge
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue14
            repeat
                if not e:IsAlive() or e:IsIllusion() or not e:CanBeSeen() then
                    __continue14 = true
                    break
                end
                local emax = e:GetMaxHealth()
                if emax <= 0 then
                    __continue14 = true
                    break
                end
                local share = e:GetHealth() / emax
                if share > ChanceLow or share >= bestShare then
                    __continue14 = true
                    break
                end
                local dist = GetUnitToUnitDistance(bot, e)
                if dist > ChanceRange then
                    __continue14 = true
                    break
                end
                bestShare = share
                best = {
                    pid = e:GetPlayerID(),
                    hp = math.floor(share * 100 + 0.5),
                    dist = math.floor(dist)
                }
                __continue14 = true
            until true
            if not __continue14 then
                break
            end
        end
    end
    return best
end
function refuse(bot, s, r)
    s.refused[r.row] = r
    local key = (((r.row .. "|") .. (r.tgt or "")) .. "|") .. r.why
    local ____s_15, ____refLines_16 = s, "refLines"
    if ____s_15[____refLines_16] == nil then
        ____s_15[____refLines_16] = {}
    end
    local seen = s.refLines
    if seen[key] == true then
        return
    end
    seen[key] = true
    if not Telemetry.IsEnabled() then
        return
    end
    local ____Telemetry_Event_25 = Telemetry.Event
    local ____array_24 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "decider"},
        {"ref", r.row},
        {"btgt", r.tgt},
        {"bfrom", r.mode},
        {"why", r.why}
    )
    local ____opt_18 = r.chance
    __TS__SparseArrayPush(____array_24, {"bce", ____opt_18 and ____opt_18.pid})
    local ____opt_20 = r.chance
    __TS__SparseArrayPush(____array_24, {"bch", ____opt_20 and ____opt_20.hp})
    local ____opt_22 = r.chance
    __TS__SparseArrayPush(____array_24, {"bcd", ____opt_22 and ____opt_22.dist})
    ____Telemetry_Event_25(
        "choice",
        {__TS__SparseArraySpread(____array_24)}
    )
end
--- Plan s3: above 0.95, the most Valve's attack showed, and at most 1.0, since above it J.IsRetreating reads a farm-mode
-- hero as retreating; under OHA's retreat latch (1.1). The value inside that band is judgement.
____exports.HARD = 0.98
--- Plan s3: what a soft hold is worth to Valve, entering or held: above laning's desire (0.45) and under every entry of Valve's
-- attack (none of 7,419 in h2hoha742 under 0.5), so attack, item, evasive and defend-ally outbid it when they want the hero.
-- The value inside that band is judgement.
____exports.SOFT = 0.495
--- Valve multiplies the active mode's desire by about this (derived: ev=snap d over the file's own value, oha-solo-deny
-- 22574266: laning 0.446 reads 0.491, an active soft hold 0.49 reads 0.539; not every round, and the hard hold's 0.98 was
-- never boosted). While the host mode is active a soft hold returns SOFT / BONUS, so it is worth about SOFT either way.
____exports.BONUS = 1.1
--- judgement: the most an OHA Lua mode file may return while a soft row holds (plan s3: the gate caps them beneath it).
-- With Valve's bonus on the active mode (CAP x BONUS, 0.484) it stays under SOFT, so an active capped mode cannot keep the
-- hero from a soft hold.
____exports.CAP = 0.44
--- Not capped under a soft hold: retreat (stock's way out; when it leads, the retreat read lets go) and attack's own file
-- (OHA's override of Valve's attack for a few heroes: the mode a soft hold gives way to; beyond plan s3's "retreat
-- excepted", decided 24/11/2026). `farm` is a guard only: while a row holds, Host never calls farm's gated desire.
local UNCAPPED = {retreat = true, attack = true, farm = true}
--- Doctrine order: the first row that wants the hero holds it. index.ts fills it through `Add` with the pull, stack, rune detour, creep and harass rows (in that order), so no row is imported here; with none registered the decider is a pass-through.
____exports.ROWS = {}
--- The one way to add a row: appends it to ROWS (once) and guards its task name, so only the decider's begin starts that task.
function ____exports.Add(row)
    Tasks.GuardRowTask(row.name)
    if __TS__ArrayIndexOf(____exports.ROWS, row) < 0 then
        local ____exports_ROWS_0 = ____exports.ROWS
        ____exports_ROWS_0[#____exports_ROWS_0 + 1] = row
    end
end
--- The mode file that hosts the decider. Never a rival in the retreat read: its own desire is not computed while a row holds,
-- and counting it only when fresh (the round after a yield) would make the hold flicker every other round.
local HOST = "farm"
--- judgement: a mode's value older than this is from neither this round nor the last (Valve asks every mode every round), so
-- its file was not asked and its value is not a rival.
local FRESH = 0.5
local heroes = {}
local function stateOf(bot)
    local pid = bot:GetPlayerID()
    local s = heroes[pid]
    if s == nil then
        s = {seen = {}, refused = {}, slots = {}}
        heroes[pid] = s
    end
    return s
end
local function isSoft(row, bot)
    local ____temp_1
    if type(row.soft) == "function" then
        ____temp_1 = row.soft(bot)
    else
        ____temp_1 = row.soft == true
    end
    return ____temp_1
end
--- The name of the hero's running task, however the runner was loaded.
local function runningTask(bot)
    local ____opt_2 = Tasks.ForOurs.Running(bot)
    return ____opt_2 and ____opt_2.name
end
--- The modes a row's start is refused from (offers-and-the-decider s4 1a, user 27/11/2026: a row never starts over a fight;
-- fights stay Valve's). A row already holding the hero when a fight starts is not cut by this.
local FIGHT = {[BotMode.Attack] = true, [BotMode.Roam] = true, [BotMode.TeamRoam] = true}
--- The hero's own action is under way: a queued order (a TP), a channel or a cast (OHA's). The decider's copy of this test; the rows'
-- copies (creep_row, rune_job, the harass's mid-run cancels, chooser's `busy`) move here as each row converts (rule 1).
function ____exports.Acting(bot)
    return bot:NumQueuedActions() > 0 or bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility()
end
ChanceSelf = 0.4
ChanceLow = 0.4
ChanceRange = 1000
--- How long a hero's chance read is reused: the desire wrapper asks every frame and the tick is 10 Hz.
local ChanceMemo = 0.1
local chanceMemo = {}
--- The kill chance on for this hero now (the lowest-HP qualifying enemy), or undefined; read at most once per `ChanceMemo`.
local function chanceNow(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local m = chanceMemo[pid]
    if m ~= nil and now >= m.t and now - m.t < ChanceMemo then
        return m.c
    end
    local c = chanceRead(bot)
    chanceMemo[pid] = {t = now, c = c}
    return c
end
--- Why acceptance refuses any start for this hero now, before the offer is read: `fight` (Ours.FightFirst), `chance` (Ours.ChanceFirst: a
-- kill chance is on for the hero, its facts left in `out`), `retreat` (stock's retreat mode has the hero) or `acting` (Ours.BusyFirst, offers
-- proposal s9 3d: a start would cut the hero's own action or be let go at once). Undefined when nothing does.
local function busyWhy(bot, mode, out)
    if FIGHT[mode] == true and OursOn("FightFirst") then
        return "fight"
    end
    if OursOn("ChanceFirst") then
        local c = chanceNow(bot)
        if c ~= nil then
            if out ~= nil then
                out.chance = c
            end
            return "chance"
        end
    end
    if not OursOn("BusyFirst") then
        return nil
    end
    if mode == BotMode.Retreat then
        return "retreat"
    end
    if ____exports.Acting(bot) then
        return "acting"
    end
    return nil
end
--- The danger check's windows: a hero damaged by a hero within `HitWindow` s is under attack (judgement).
local HitWindow = 1
--- The burst share of HP, with no ally able to reach the place, at which a start is refused: fitted on rt2def's 9 deaths (oha-danger-start), the pro-replay read of 30/11/2026 put harmed and unharmed walk-ins apart near it.
local AloneBurst = 0.3
--- The danger check (acceptance step 4) for a hero and the danger parts at its place: `alone` (no ally reaches the place and the
-- enemy heroes in reach can deal `AloneBurst` of its HP), `hit` (an enemy hero damaged it within `HitWindow`; needs no place), both
-- as `alone+hit`. Undefined when neither holds or the parts are absent.
local function dangerWhy(bot, parts)
    local hit = bot:WasRecentlyDamagedByAnyHero(HitWindow)
    local alone = parts ~= nil and parts.allies == 0 and parts.burst >= AloneBurst
    if alone and hit then
        return "alone+hit"
    end
    if alone then
        return "alone"
    end
    return hit and "hit" or nil
end
--- Another hero's claim the offer may not take (s4 step 2): lower goes first, so one with no rank on either side, or a rank at or under this one's, holds.
local function holds(c, mine)
    return c.rank == nil or (mine and mine.rank) == nil or c.rank <= mine.rank
end
--- Acceptance (offers-and-the-decider s4), the same for a polled row and an offered one, its checks in s4's order. Step 1 (a row
-- above holds the hero) is `Offer`'s, before the row's `wants` is asked; a polled row is asked only when no row above wanted the
-- hero. 1a, the fight (Ours.FightFirst), a kill chance (Ours.ChanceFirst), stock's retreat and the hero's own action (Ours.BusyFirst) refuse. 2, the claim (another hero holds the target, `holds`), and 3, the go-by (the
-- time to go by has passed), are asked and logged and refuse nothing: each still lives in its row (the creep row's `FreeFor`,
-- each row's own `by`) and refuses here once the conversion that removes the row's own check (route step 3) shows its shadow at 0.
-- 4, danger at the place (`dangerWhy`, `Danger.At`), is `begin`'s: it refuses an offer that asks for it (`guard`),
-- and is logged (`bdg`) for the rest; 5, the order, is `pick`'s.
local function accept(bot, offer, mode)
    local found = {}
    local busy = busyWhy(bot, mode, found)
    if busy ~= nil then
        return {no = busy, others = 0, chance = found.chance}
    end
    local pid = bot:GetPlayerID()
    local others = 0
    local would
    if not OursOn("ChanceFirst") then
        found.chance = chanceNow(bot)
        if found.chance ~= nil then
            would = "chance"
        end
    end
    if offer.tgt ~= nil then
        for ____, c in ipairs(Claims.ClaimsOn(offer.tgt)) do
            do
                local __continue37
                repeat
                    if c.pid == pid then
                        __continue37 = true
                        break
                    end
                    others = others + 1
                    if would == nil and holds(c, offer.claim) then
                        would = "claim"
                    end
                    __continue37 = true
                until true
                if not __continue37 then
                    break
                end
            end
        end
    end
    if would == nil and offer.by ~= nil and DotaTime() > offer.by then
        would = "late"
    end
    return {would = would, others = others, chance = found.chance}
end
--- The one place a row's task starts: acceptance (`accept`), then the row's own begin; the decider takes the offer's target as the
-- hero's claim. True when begun; acceptance's reason when it refused; false when the row's begin did not start its task.
local function begin(bot, s, row, offer)
    local over = runningTask(bot)
    local mode = bot:GetActiveMode()
    local from = HDebug.ModeName(mode)
    local v = accept(bot, offer, mode)
    if v.no ~= nil then
        refuse(bot, s, {
            row = row.name,
            tgt = offer.tgt,
            why = v.no,
            mode = from,
            chance = v.chance
        })
        return v.no
    end
    local guarded = offer.guard == true
    local asked = guarded or Telemetry.IsEnabled()
    local d
    local dfail
    if offer.at ~= nil and asked then
        local at = offer.at
        local dok, dres = pcall(function() return Danger.At(bot, at, offer.secs) end)
        if dok then
            d = dres
        else
            dfail = true
        end
    end
    local ____asked_6
    if asked then
        ____asked_6 = dangerWhy(bot, d)
    else
        ____asked_6 = nil
    end
    local dg = ____asked_6
    if guarded and dg ~= nil then
        refuse(bot, s, {row = row.name, tgt = offer.tgt, why = dg, mode = from})
        return dg
    end
    s.refLines = nil
    local ok, res = pcall(function() return Tasks.Begin(
        row.name,
        function() return row.begin(bot, offer) end
    ) end)
    if (not ok or res == true) and offer.tgt ~= nil and runningTask(bot) == row.name then
        local c = offer.claim
        Claims.Take(
            offer.tgt,
            {
                pid = bot:GetPlayerID(),
                row = row.name,
                rank = c and c.rank,
                k = c and c.k,
                due = c and c.due,
                phase = c and c.phase
            }
        )
        s.claimRow = row.name
    end
    if not ok then
        error(res, 0)
    end
    if res ~= true then
        return false
    end
    s.reserved = nil
    s.refused[row.name] = nil
    s.begun = {
        row = row,
        offer = offer,
        over = over,
        from = from,
        v = v,
        d = d,
        dfail = dfail,
        dg = dg
    }
    return true
end
--- Tasks' end hook for a row's task: the claim that row's begin took is released (after the row's own end, which may read it).
local function rowEnded(bot, name)
    local s = heroes[bot:GetPlayerID()]
    if s == nil or s.claimRow ~= name then
        return
    end
    s.claimRow = nil
    Claims.Release(bot:GetPlayerID())
end
Tasks.OnRowEnd(rowEnded)
--- Why the decider last refused to begin `row` for this hero, once (it is forgotten on reading): `fight` (the hero was in attack,
-- roam or team roam, Ours.FightFirst), `retreat` or `acting` (Ours.BusyFirst), `alone`, `hit` or `alone+hit` (the danger check, a guarded offer). A row reads it after a begin it asked for did not happen. Undefined when none is kept.
function ____exports.Refusal(bot, row)
    local s = heroes[bot:GetPlayerID()]
    local r = s and s.refused[row]
    if r == nil then
        return nil
    end
    s.refused[row] = nil
    return r.why
end
local function slotsOf(s, row)
    local t = s.slots[row.name]
    if t == nil then
        t = {}
        s.slots[row.name] = t
    end
    return t
end
--- Whether a converted row's slot `key` has had its line for this hero (the row stops offering it).
function ____exports.Closed(bot, row, key)
    local ____opt_30 = heroes[bot:GetPlayerID()]
    local ____opt_28 = ____opt_30 and ____opt_30.slots[row]
    return (____opt_28 and ____opt_28.closed) == key
end
--- Keeps why the open slot `key` was held back this round (the row's own check, or acceptance's refusal).
local function heldBack(s, row, key, why)
    local t = slotsOf(s, row)
    t.key = key
    t.why = why
end
--- Writes a converted row's slot line and closes the slot (ARCHITECTURE rule 7: one line per opportunity, wanted or not).
local function slotLine(bot, s, row, ln, go, why, src, aid)
    local t = slotsOf(s, row)
    t.closed = ln.key
    t.key = nil
    t.why = nil
    Telemetry.Event(
        "choice",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", ln.kind},
            {"aid", aid},
            {"go", go and 1 or 0},
            {"want", ln.want and 1 or 0},
            {"why", why},
            {"src", src},
            {
                "lane",
                bot:GetAssignedLane()
            },
            {"slot", ln.slot},
            unpack(ln.fields)
        }
    )
end
--- A converted row switched off (plan s5's denominator, ARCHITECTURE rule 7): the row's slot read without its start checks, logged once
-- per slot as `go=0 why=off src=shadow` with the row's `want`. It reads and logs; nothing is begun.
local function shadow(bot, s, row)
    if not Telemetry.IsEnabled() then
        return
    end
    local ____opt_32 = row.wants(bot, READS, true)
    local ln = ____opt_32 and ____opt_32.line
    if ln == nil or slotsOf(s, row).closed == ln.key then
        return
    end
    slotLine(
        bot,
        s,
        row,
        ln,
        false,
        "off",
        "shadow"
    )
end
--- One row's turn: its offer, and its begin when its task does not run. Undefined when it does not want the hero or the begin was
-- refused. A converted row (`switch`, `Line`) is shadowed when switched off; its slot's line is written here, once.
local function turn(bot, s, row)
    if row.who ~= nil and not row.who(bot, READS) then
        return nil
    end
    local on = row.switch == nil or OursOn(row.switch)
    if row.tick ~= nil then
        row.tick(bot, READS, on)
    end
    if not on then
        shadow(bot, s, row)
        return nil
    end
    local offer = row.wants(bot, READS)
    if offer == nil then
        return nil
    end
    if runningTask(bot) == row.name then
        return offer
    end
    local ln = offer.line
    if ln ~= nil then
        local t = slotsOf(s, row)
        if t.closed == ln.key then
            return nil
        end
        if ln.close ~= nil then
            local ____slotLine_36 = slotLine
            local ____array_35 = __TS__SparseArrayNew(
                bot,
                s,
                row,
                ln,
                false
            )
            local ____temp_34
            if ln.late == true and t.key == ln.key then
                ____temp_34 = t.why
            else
                ____temp_34 = nil
            end
            __TS__SparseArrayPush(____array_35, ____temp_34 or ln.close, "own")
            ____slotLine_36(__TS__SparseArraySpread(____array_35))
            return nil
        end
        if ln.hold ~= nil then
            heldBack(s, row, ln.key, ln.hold)
            return nil
        end
    end
    local r = begin(bot, s, row, offer)
    if r == false and runningTask(bot) == row.name then
        r = true
    end
    if ln ~= nil then
        if r == true then
            slotLine(
                bot,
                s,
                row,
                ln,
                true,
                nil,
                "own",
                offer.aid
            )
        elseif r == false then
            slotLine(
                bot,
                s,
                row,
                ln,
                false,
                "refused",
                "own"
            )
        else
            heldBack(s, row, ln.key, r)
        end
    end
    return r == true and offer or nil
end
--- A refused begin passes the turn to the next row. A reservation stops the turns at its row: a row below would take the hero and
-- the reserved claim before the start it is waiting for.
local function pick(bot, s)
    local ____opt_37 = s.reserved
    local rv = ____opt_37 and ____opt_37.row
    for ____, row in ipairs(____exports.ROWS) do
        if turn(bot, s, row) ~= nil then
            return row
        end
        if row.name == rv then
            return nil
        end
    end
    return nil
end
--- Chooser.Gate, for every gated mode file: the desire `mode`'s file returned to Valve. A value that is not a number (Valve's
-- own desire falls through) is not known, so it is forgotten.
function ____exports.NoteDesire(bot, mode, v)
    local seen = stateOf(bot).seen
    if type(v) ~= "number" then
        seen[mode] = nil
        return
    end
    local n = seen[mode]
    if n == nil then
        seen[mode] = {
            v = v,
            t = DotaTime()
        }
    else
        n.v = v
        n.t = DotaTime()
    end
end
--- Plan s3, user 23/11/2026: stock would retreat when the retreat file's desire leads every other mode the hold outbids. Each
-- value is the file's latest within FRESH, as Valve's order of calls gives it, so the read can lag the retreat call by a
-- round. Valve-only modes (attack for most heroes, item, evasive) have no file and are not seen. Every error of this read
-- should only yield to stock, so a tie with a rival lets go (Valve's tie-break is not known); a retreat at 0 never leads.
-- Returns the leading retreat value, else undefined.
local function retreatLeads(s)
    local now = DotaTime()
    local r = s.seen.retreat
    if r == nil or r.v <= 0 or now - r.t > FRESH then
        return nil
    end
    for mode, n in pairs(s.seen) do
        do
            local __continue95
            repeat
                if mode == "retreat" or mode == HOST or now - n.t > FRESH then
                    __continue95 = true
                    break
                end
                if n.v > r.v then
                    return nil
                end
                __continue95 = true
            until true
            if not __continue95 then
                break
            end
        end
    end
    return r.v
end
--- `win` is the mode Valve gave the hero from the last round's desires, read at this round's farm call: Valve asks every mode
-- once a round, so the hold or yield decided now shows up in the next line.
local function note(bot, s, heldRow, softNow)
    if heldRow == nil then
        heldRow = s.held
    end
    if softNow == nil then
        softNow = s.soft
    end
    local b = s.begun
    s.begun = nil
    if not Telemetry.IsEnabled() then
        return
    end
    local held = heldRow and heldRow.name or "-"
    local win = HDebug.ModeName(bot:GetActiveMode())
    local let_ = s.letAt ~= nil
    local soft = softNow == true
    if b == nil and held == s.lineHeld and win == s.lineWin and let_ == s.lineLet and soft == s.lineSoft then
        return
    end
    s.lineHeld = held
    s.lineWin = win
    s.lineLet = let_
    s.lineSoft = soft
    local fields = {
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "decider"},
        {"held", held},
        {"win", win}
    }
    if heldRow ~= nil then
        fields[#fields + 1] = {"hs", soft and "soft" or "hard"}
    end
    if s.letAt ~= nil then
        __TS__ArrayPush(fields, {"let", "retreat"}, {"d_retreat", s.letAt})
    end
    if b ~= nil then
        local ____array_47 = __TS__SparseArrayNew(
            {"beg", b.row.name},
            {"btgt", b.offer.tgt},
            {
                "bby",
                b.offer.by ~= nil and math.floor(b.offer.by * 10 + 0.5) / 10 or nil
            },
            {"over", b.over},
            {"bfrom", b.from},
            {"bway", b.offer.way},
            {"bacc", b.v.would},
            {"bcl", b.v.others > 0 and b.v.others or nil},
            {"bdg", b.dg}
        )
        local ____opt_41 = b.v.chance
        __TS__SparseArrayPush(____array_47, {"bce", ____opt_41 and ____opt_41.pid})
        local ____opt_43 = b.v.chance
        __TS__SparseArrayPush(____array_47, {"bch", ____opt_43 and ____opt_43.hp})
        local ____opt_45 = b.v.chance
        __TS__SparseArrayPush(____array_47, {"bcd", ____opt_45 and ____opt_45.dist})
        __TS__ArrayPush(
            fields,
            __TS__SparseArraySpread(____array_47)
        )
        if b.offer.at ~= nil then
            __TS__ArrayPush(
                fields,
                {
                    "bpx",
                    math.floor(b.offer.at.x)
                },
                {
                    "bpy",
                    math.floor(b.offer.at.y)
                }
            )
        end
        if b.d ~= nil then
            for ____, f in ipairs(Danger.Fields(b.d)) do
                fields[#fields + 1] = f
            end
        end
        if b.dfail == true then
            fields[#fields + 1] = {"dfail", 1}
        end
    end
    Telemetry.Event("choice", fields)
end
--- Wraps the host file's GetDesire: a held row's strength, else the inner desire unchanged. A row does not hold while stock would retreat.
function ____exports.Host(bot, inner)
    return function()
        local s = stateOf(bot)
        if busyWhy(
            bot,
            bot:GetActiveMode()
        ) == nil then
            s.refLines = nil
        end
        local row = pick(bot, s)
        local ____temp_48
        if row ~= nil then
            ____temp_48 = retreatLeads(s)
        else
            ____temp_48 = nil
        end
        s.letAt = ____temp_48
        local ____temp_49
        if s.letAt == nil then
            ____temp_49 = row
        else
            ____temp_49 = nil
        end
        s.held = ____temp_49
        s.soft = s.held ~= nil and isSoft(s.held, bot)
        pcall(function() return note(bot, s) end)
        if s.held == nil then
            return inner()
        end
        if not s.soft then
            return ____exports.HARD
        end
        return bot:GetActiveMode() == BotMode.Farm and ____exports.SOFT / ____exports.BONUS or ____exports.SOFT
    end
end
--- Chooser.Gate, for every gated mode file, after NoteDesire saw the value as returned: while a soft row holds, an OHA Lua
-- mode's desire above CAP is returned as CAP, so only the Valve-only modes, retreat and attack's file outbid the hold. The
-- hold is the one decided at the last farm call, so files Valve asks before farm lag by one round: uncapped in the round a
-- soft hold starts, still capped in the round it lets go or stops wanting the hero. The cap follows `held`, so the lag cannot
-- flicker on its own. Anything else, and any value that is not a number, passes unchanged.
-- 
-- Known effect, not stock's: retreat is uncapped, so a retreat value between the hold's worth (about SOFT; SOFT / BONUS in a
-- round Valve gives the active farm no bonus) and the highest raw Lua mode wins the hero
-- from the hold although the retreat read (raw values) keeps holding; stock would have run that Lua mode. Plan s3 accepts
-- it ("retreat excepted"); the first soft row's smoke counts it.
function ____exports.Cap(bot, mode, v)
    local s = heroes[bot:GetPlayerID()]
    if s == nil or s.held == nil or s.soft ~= true or UNCAPPED[mode] == true or type(v) ~= "number" then
        return v
    end
    return v > ____exports.CAP and ____exports.CAP or v
end
--- Wraps the host file's Think: a held row's verb, not stepped while the bot cannot act (as Chooser.HostThink), else the inner Think.
function ____exports.HostThink(bot, inner, cannotAct)
    return function()
        local row = stateOf(bot).held
        if row == nil then
            return inner()
        end
        if cannotAct(bot) then
            return nil
        end
        if row.step(bot) then
            stateOf(bot).held = nil
        end
        return nil
    end
end
--- A row that decides at a read of its own (the creep row, at the creep offer read) asks to be begun now, so its start keeps the
-- read's moment. Begun when no row above it holds the hero (its task runs). The rows above are not asked `wants` here: theirs
-- takes the lane read and writes its decision lines at the moment it is first asked, so a second ask between rounds would move
-- them. Their last round's answer adds nothing: a row picked then has its task running now, unless that task has ended, and
-- then the row no longer wants the hero. A row above that comes to want the hero takes it at the next round (`over`). The row's
-- own `wants` is asked for the offer. True when the row was begun; a row not in ROWS is never begun.
-- What a row wants (offers-and-the-decider s3), every field optional and logged when the row is begun: its target (a name or id,
-- the claim's key), the game time it must go by, how it is taken (`way`: `attack`, `deny`, `spell`; absent where a row has one
-- way), what its claim carries (`claim`: the creep row's rank, kind, due time and phase), where the hero stands to act (`at`) and
-- the seconds it is held (`secs`, the walk back included where the row knows it): the danger at the place is asked for those
-- (`Danger.At`). The other fields of s3 (gain, phases, end) arrive with the first code that reads each.
function ____exports.Offer(bot, row)
    local at = __TS__ArrayIndexOf(____exports.ROWS, row)
    if at < 0 then
        return false
    end
    local s = stateOf(bot)
    local cur = runningTask(bot)
    do
        local i = 0
        while i < at do
            if cur == ____exports.ROWS[i + 1].name then
                return false
            end
            i = i + 1
        end
    end
    local offer = row.wants(bot, READS)
    if offer == nil or cur == row.name or begin(bot, s, row, offer) ~= true then
        return false
    end
    pcall(function() return note(
        bot,
        s,
        row,
        isSoft(row, bot)
    ) end)
    return true
end
--- A reservation (slice oha-creep-reserve): a row that plans its start takes its target's claim now and the hero later. Valve's
-- modes keep the hero meanwhile; the row's `wants` offers the start at the round it is due and `turn` begins it as for any polled
-- row, so the start falls inside farm's round and pays no wait between rounds (an `Offer` acts only at the next round). Refused, as
-- `Offer` is, while a row above runs, and by acceptance's refusals (the fight: `Refusal` keeps it for the row). True when the claim
-- was taken.
function ____exports.Reserve(bot, row, offer)
    local at = __TS__ArrayIndexOf(____exports.ROWS, row)
    if at < 0 or offer.tgt == nil then
        return false
    end
    local s = stateOf(bot)
    local cur = runningTask(bot)
    do
        local i = 0
        while i <= at do
            if cur == ____exports.ROWS[i + 1].name then
                return false
            end
            i = i + 1
        end
    end
    local mode = bot:GetActiveMode()
    local v = accept(bot, offer, mode)
    if v.no ~= nil then
        refuse(
            bot,
            s,
            {
                row = row.name,
                tgt = offer.tgt,
                why = v.no,
                mode = HDebug.ModeName(mode),
                chance = v.chance
            }
        )
        return false
    end
    local c = offer.claim
    Claims.Take(
        offer.tgt,
        {
            pid = bot:GetPlayerID(),
            row = row.name,
            rank = c and c.rank,
            k = c and c.k,
            due = c and c.due,
            phase = c and c.phase
        }
    )
    s.reserved = {row = row.name, tgt = offer.tgt}
    return true
end
--- The row drops its reservation: the claim goes, unless a begin since has taken the hero's claim (its own start's or another row's).
function ____exports.Unreserve(bot, row)
    local s = heroes[bot:GetPlayerID()]
    local r = s and s.reserved
    if r == nil or r.row ~= row.name then
        return
    end
    s.reserved = nil
    if Claims.HeldBy(bot:GetPlayerID()) == r.tgt then
        Claims.Release(bot:GetPlayerID())
    end
end
--- Whether `task` is the task of a row below `row` in doctrine order: a begin of `row` may take the hero from it (`over`), as `Host`
-- does at a round. False for any other task (a row above, a job no row started) and for a row not in ROWS.
function ____exports.Below(row, task)
    local at = __TS__ArrayIndexOf(____exports.ROWS, row)
    if at < 0 or task == nil then
        return false
    end
    do
        local i = at + 1
        while i < #____exports.ROWS do
            if ____exports.ROWS[i + 1].name == task then
                return true
            end
            i = i + 1
        end
    end
    return false
end
--- One row's turn as `Host` takes it, for that row alone (tests): true when it holds the hero, begun now or running.
function ____exports.Ask(bot, row)
    local s = stateOf(bot)
    local held = turn(bot, s, row) ~= nil
    s.begun = nil
    return held
end
--- The decider is yielding this hero to stock's retreat although a row wanted it (a cut row names it as its end's reason).
function ____exports.LetGo(bot)
    return stateOf(bot).letAt ~= nil
end
--- Whether the held row's hold was soft at this hero's last farm desire round (the overlay; the answer `Host` got, so a function-valued `Row.soft` counts).
function ____exports.Soft(bot)
    local ____opt_60 = heroes[bot:GetPlayerID()]
    return (____opt_60 and ____opt_60.soft) == true
end
--- The row that held this hero at its last farm desire round, if any (the overlay).
function ____exports.Held(bot)
    local ____opt_62 = heroes[bot:GetPlayerID()]
    return ____opt_62 and ____opt_62.held
end
--- Tests: forget every hero.
function ____exports.Reset()
    for k in pairs(heroes) do
        heroes[k] = nil
    end
    for k in pairs(chanceMemo) do
        chanceMemo[k] = nil
    end
    Claims.ResetCache()
end
return ____exports

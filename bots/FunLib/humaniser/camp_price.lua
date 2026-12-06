--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
____exports.SETTINGS = {
    Recent = 3,
    FirstHP = 1.5,
    CastMana = 30,
    MinShare = 0.3,
    GrossFloor = 0.01
}
local book = {}
function ____exports.ResetCache()
    for k in pairs(book) do
        book[k] = nil
    end
end
--- One clear's own ratios: seconds and gross HP, actual over the model's for the part of the pool killed. Undefined when it teaches nothing.
function ____exports.RatiosOf(m)
    if m.share < ____exports.SETTINGS.MinShare or m.msecs <= 0 then
        return nil
    end
    return {
        fs = m.secs / (m.msecs * m.share),
        fh = m.gross / math.max(m.mgross * m.share, ____exports.SETTINGS.GrossFloor)
    }
end
--- Records one clear of hero `pid`; returns its ratios and whether it counted as a clear with casts, or undefined when it teaches nothing.
function ____exports.Learn(pid, m)
    local r = ____exports.RatiosOf(m)
    if r == nil then
        return nil
    end
    local casts = m.spend >= ____exports.SETTINGS.CastMana
    local ____book_0, ____pid_1 = book, pid
    if ____book_0[____pid_1] == nil then
        ____book_0[____pid_1] = {on = {}, off = {}}
    end
    local rec = book[pid]
    local list = casts and rec.on or rec.off
    list[#list + 1] = {fs = r.fs, fh = r.fh, spend = m.spend}
    while #list > ____exports.SETTINGS.Recent do
        table.remove(list, 1)
    end
    return {fs = r.fs, fh = r.fh, casts = casts}
end
--- The seconds factor is the mean of the recent clears, the HP factor the worst of them.
local function of(list, set, spend)
    local fs = 0
    local fh = 0
    for ____, c in ipairs(list) do
        fs = fs + c.fs
        fh = math.max(fh, c.fh)
    end
    return {
        fs = fs / #list,
        fh = fh,
        n = #list,
        set = set,
        spend = spend
    }
end
--- The factors for hero `pid` holding `mana`: its casting clears' when it has the mana they spent, else its clears without casts, else none.
function ____exports.FactorsFor(pid, mana)
    local rec = book[pid]
    local spend
    if rec ~= nil and #rec.on > 0 then
        spend = 0
        for ____, c in ipairs(rec.on) do
            spend = spend + c.spend
        end
        spend = spend / #rec.on
        if mana >= spend then
            return of(rec.on, "on", spend)
        end
    end
    if rec ~= nil and #rec.off > 0 then
        return of(rec.off, "off", spend)
    end
    return {
        fs = 1,
        fh = ____exports.SETTINGS.FirstHP,
        n = 0,
        set = "none",
        spend = spend
    }
end
--- The model's answer (seconds, gross HP share) scaled by `f`, less what the hero's `regen` (HP a second) gives back over the scaled seconds.
function ____exports.Price(secs, gross, f, regen, maxHP)
    local s = secs * f.fs
    return {
        secs = s,
        hp = math.max(
            0,
            gross * f.fh - regen * s / math.max(maxHP, 1)
        )
    }
end
--- The guard during a clear, asked at a neutral's death: the HP share the rest will cost, `cost` (the share lost since the engage) over the
-- pool killed times the pool left. Undefined while nothing is killed.
function ____exports.RestCost(cost, killed, left)
    if killed <= 0 then
        return nil
    end
    return math.max(0, cost) * math.max(0, left) / killed
end
--- The plan for `bot` clearing a camp holding `n` neutrals on the record (`stacks` stacks): the clear model's answer for the camp's neutrals
-- times the hero's factors; with no factor yet, or no neutrals known, the type's table, its HP times FirstHP while the hero has no factor
-- and is under the table's fitted levels.
function ____exports.PlanFor(bot, spawner, n, stacks)
    local m = CampClear.PlanRead(bot, spawner, n, stacks)
    local f = ____exports.FactorsFor(
        bot:GetPlayerID(),
        bot:GetMana()
    )
    if m.path == "table" or f.set == "none" then
        local t = CampClear.TablePlan(bot, spawner, stacks)
        local margin = f.set == "none" and bot:GetLevel() < CampClear.SETTINGS.HPRefLevel and ____exports.SETTINGS.FirstHP or 1
        return {
            secs = t.secs,
            hp = t.hp * margin,
            path = m.path,
            count = m.count,
            msecs = m.secs,
            mhp = m.hp,
            f = f,
            base = "table"
        }
    end
    local p = ____exports.Price(
        m.secs,
        m.gross,
        f,
        bot:GetHealthRegen(),
        bot:GetMaxHealth()
    )
    return {
        secs = p.secs,
        hp = p.hp,
        path = m.path,
        count = m.count,
        msecs = m.secs,
        mhp = m.hp,
        f = f,
        base = "model"
    }
end
return ____exports

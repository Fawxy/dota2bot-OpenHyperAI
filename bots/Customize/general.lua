--[[
This is a place for you to customize the Open Hyper AI bots.

1. When modiftying this file, be VERY careful to the spelling, punctuation and variable names - it's very easy to cause 
   syntax errors and mess up the entire logic for all bots, and could be hard for you to debug.
2. In the case you saw the bots having some random names or picks (heroes not what you have set or without "OHA" name suffix), 
   that means you had made some mistakes/errors while modifying this file. 
3. In any case this file got messed up and caused the bots to malfunction, you can try to restore the file. Either you have a 
   copy to replace, or resubscribe the script, or download from github.
4. To avoid these customize files from getting overridden by workshop updates, you can copy 
   the entire Customize folder to under: <Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts\game>
   and then modify the settings in <Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts\game\Customize> directory.
5. Note there is a list of known to-be-improved (aka weak) heroes, check out [Appendix - 2] on the bottom of this file.

- Workshop: https://steamcommunity.com/sharedfiles/filedetails/?id=3246316298
- Github: https://github.com/forest0xia/dota2bot-OpenHyperAI
--]]


-- The variable to hold the settings. Only modify if you know exactly what you are doing.
local Customize = { }

-- Set it to true to turn on ALL of the custom settings in this file, or set it to false to turn off the settings.
Customize.Enable = true

-- Set the localization code to make bots speak the specific language when possible (not guaranteed to 100% localized). 
-- Currently supprot: "en" for "English", "zh" for "中文", "ru" for Russian, "ja" for Japanese
-- https://en.wikipedia.org/wiki/List_of_ISO_639_language_codes
Customize.Localization = "en"

-- To ban some heroes for bots - Set the heroes you DO NOT want the bots to pick. Use hero internal names.
-- Hero name ref: https://github.com/forest0xia/dota2bot-OpenHyperAI/discussions/71
-- Please note that it is not 100% guaranteed that the banned hero will not be picked; for example if you banned too many heroes 
-- like near 100% of the heroes, bots will need to randomly pick heroes regardless of the ban list to continue the game.
Customize.Ban = {
    'example_npc_dota_hero_internal_name_to_ban',
}

--[[
1. To pick heroes for the Radiant bots. You have to use hero's internal name.
2. Hero internal name ref: https://github.com/forest0xia/dota2bot-OpenHyperAI/discussions/71
3. Don't need to provide a value for all 5 bots, any empty/missing value will fallback to a Random value.
4. The position is ranked by the order of the names you put in the below list, pos 1 - 5, from top to down.
5. There are sample team picks in Appendix section below. 
6. Check Appendix to ensure you DO NOT pick more than 1 "weak" heroes in a team for your game experience.
--]]
Customize.Radiant_Heros = {
    'Random',
    'Random',
}

-- Same notes as above for picking heroes but for the Dire side.
Customize.Dire_Heros = {
    'Random',
}

--[[
1. To allow bots to randomly pick heroes that can be the same/repeated. 
2. WARNING: Setting this to true CAN reduce the gaming experience due to the fact some heroes are kind of weak or buggy
   at the moment (listed below) and are intentionally having reduced chances to get picked by bots. Setting this to true
   may cause the bots to pick multiple weak heroes. See Appendix below about "weak" heroes.
--]]
Customize.Allow_Repeated_Heroes = false

-- The max number of weak heroes allowed in a team the bots can pick.
Customize.Weak_Hero_Cap = 1

-- The weak penalty curve for bots picking weak heroes:
--   { type="linear", k=0.25 }         ->  penalty = max(0, 1 - k * (weakPicked/cap))
--   { type="quad",   k=1.0 }          ->  penalty = (1 - min(1, weakPicked/cap))^2
--   { type="exp",    base=0.6 }       ->  penalty = base^(weakPicked)  (more weak -> smaller)
Customize.Weak_Penalty = { type = "exp", base = 0.6 }

-- Exact match on unit names by default; set Customize.Strict_Ban_Match = false to allow guarded substring matches (length ≥ 6).
Customize.Strict_Ban_Match = true

-- To allow bots do trash talking in different scenarios: got fb, killing a human, etc. Disable this also disables GPT chat.
Customize.Allow_Trash_Talk = true

-- To allow bots response with GPT generated text to your chats in global channel. Disable Allow_Trash_Talk can disable this.
Customize.Allow_AI_GPT_Response = true

-- Set the level of bots' trash talks. Disable Allow_Trash_Talk can disable this.
-- 1 => no trash talks from ally bots, no taunt from enemy after it gets a kill. 2 => ally bots also trash talk to you, allow taunt from enemy after it gets a kill.
Customize.Trash_Talk_Level = 1

-- To set the names for the Radiant bots. Don't need to provide a value for all 5 bots, missing names will have a Random value.
Customize.Radiant_Names = {
    'Random',
    'Random',
}

-- Same notes as above for setting the bots' names but for the Dire side.
Customize.Dire_Names = {
    'Random',
}

-- The desire level that the bots will group up and push the same lane. 
-- 1 is mild meaning bots will group up only when convenient; 3 is bots will almost always try to push together.
-- Group pushing may increase the difficulty but can reduce the game experience. 
Customize.Force_Group_Push_Level = 1

-- The Enhanced Fretbots mode settings:
-- For more about Fretbots mode: https://github.com/forest0xia/dota2bot-OpenHyperAI/discussions/68
-- Note: these settings below will override the pre-defind settings in Fretbots folder.
Customize.Fretbots = {
    -- Default difficulty, a number between: [0, 10]
    Default_Difficulty = 2,

    -- Default ally bots bonus scale comparing to enemy bots, a number between: [0, 1]
    Default_Ally_Scale = 0.5,

    -- Set whether or not allowing the team to vote for difficulty. If false, will directly apply the default difficulty.
    Allow_To_Vote = true,

    -- Set to false disables all sounds from Fretbots mode
    Play_Sounds = true,

    -- Set to play chatwheel taunt sounds when human player died
    Player_Death_Sound = true,
}

-- Make bots think less, 0: fully think through, 1 to 10: think less and less frequently.
-- Bots can become slow or dumb in reaction and decision making if you set this value to a higher number.
-- When doing Local Host, you can potentially improve PC performance (FPS) by setting this to 1 to 10, which sacrifices some bot IQ/performance.
-- This won't be very effective for FPS improvement because Valve has a lot of compute on their side that your PC have to handle for Local Hosting.
Customize.ThinkLess = 1;

-- Our code beside OHA (FunLib/humaniser): the decisions under Customize.Ours below, the logging, the test harness.
-- Enable = false turns all of it off but the logging; defaults in FunLib/humaniser/config.lua.
Customize.Humaniser = {
    Enable = true,
    -- Enables HDebug.Log output and adds competing desires to each hero's overlay line (Overrides.Label; sv_cheats 1 to see draws).
    Debug = false,
    -- Our per-frame Tick runs its steps on every TickEvery-th frame (3 = ten times a game second); the few steps that
    -- need every frame still run on the others. 1 = every step every frame.
    TickEvery = 3,
    -- Machine-readable "[HEV]" event lines (decisions, mode switches, last hits, 1 s snapshots) for
    -- tools/hlog. Launch Dota with -condebug to write them to game/dota/console.log. "!mark <note>" in
    -- chat records a mark and every bot's state at that moment. Never changes bot behaviour.
    -- Off for people playing: only lua_error and a !mark's lines print, and "!botlog" in chat turns full logging on
    -- for the rest of the game. dotactl sets Enable = true for every test game.
    -- Also runs with Humaniser.Enable = false (A/B games): snapshots, mode switches and lua_error still
    -- print; humaniser-only events, !mark and !botlog (no humaniser chat hub) do not.
    Telemetry = {
        Enable = false,
        SnapshotInterval = 1.0,
        MarkAck = true, -- the team's lowest-PID bot replies "mark N saved" in team chat
        -- Run humaniser entry points under xpcall, with Enable on or off; an error prints "ev=lua_error where=... msg=... tb=..."
        -- (repeats every LuaErrorRepeat s with a count) and the hook falls back to its feature-off value.
        -- Also wraps the OHA entry points (mode, item and ability thinks) under pcall: an error escaping one prints
        -- ev=lua_error where=oha.<file>.<fn> and is raised again unchanged (H.1, slice 1).
        LuaErrors = true,
        LuaErrorRepeat = 10,
    },
    -- The engine's coroutine task runner (FunLib/engine, built from engine/), which the jobs run on.
    Tasks = { Enable = true },
}

-- Decisions taken over from OHA, one kill switch each (false = OHA's own decision). Defaults: FunLib/humaniser/ours.lua.
-- The lane body (the laning state machine, the trade, the drive and the lane controller) was deleted 23/11/2026 (plan s3,
-- ROADMAP 7b); bot repo tag pre-lane-body-cut holds it.
-- RuneRotation (slice rune-rotation): pos4 to the 6:00 power rune and its own 7:00 wisdom shrine, pos5 to the 6:00 rune;
-- hosted by the job chooser (needs JobChooser). Off: OHA's rune mode.
-- RuneSpawn (slice rune-spawn): the team's 6:00 power rune as one plan (mid and supports) with the plays rolled from it, and the
-- give-up on a 0:00 river bounty that a pickup does not take (rune_pickup). Off: OHA's rune mode.
-- SupportPull (doctrine D17): the lane's pos5 (else pos4) pulls our whole wave into the lane's first pull camp when the pull's
-- forecast of the lane wants it and the puller's record of the camp holds 6 neutrals, and stacks that camp in a minute the record
-- is under it (families proposal s5); two rows of the decider (needs no other switch). Off: no pull or stack, both logged as shadows. Off by default (user 01/12/2026); it beat the reference arm,
-- oha-pull-row's batch pullstack1.
-- CreepDeny (the creep row's second kind, slice oha-creep-deny): a support (pos 4 and 5) denies our own lane creeps of every kind on the
-- creep row's early go and hard hold (creep_row), in the claimed cells bar `tower` and `given`. On: it beat the reference arm on its line (cden1, cden1r: +12.5 denies a team-game). Off: the read logs a shadow and stock plays.
-- TowerCreeps (the creep row's under-tower hit, slice oha-tower-creeps; no-creep-unpaid proposal s6): a core last-hits their lane creep of
-- any kind whose creep is inside our tower's attack range, as well as their ranged creep anywhere; the `tower` refusal is lifted (creep_row).
-- Needs LaneCreeps. On: it beat the reference arm on its line (batch twc1). Off: their ranged creep outside our tower's range only.
-- SupportCreeps (the creep row's last hit for a support, slice oha-support-creeps; no-creep-unpaid proposal s6a): a support (pos 4 and 5) last-hits
-- their ranged creep when no hero with a lower creep cell in the trip table has it on offer without a refusal, holds a claim on it or is a human
-- in its lane, and yields it to such a hero that starts on it before its swing (creep_row FreeFor); their ranged creep outside our tower's
-- range only. Needs LaneCreeps. Off: stock plays. On by default: provisional (plan s5's widening, after its firing audit scraudit1), deleted at the
-- next checkpoint batch if the line or its guards fall.
-- CreepSpells (the creep row's cast, slice oha-creep-spells; no-creep-unpaid proposal s6): any position casts a unit-target spell on their lane
-- creep of any kind the attack cannot take, when the cast kills it now with no walk, keeps the mana of the hero's dearest other key spell, and as a
-- key spell also hits an enemy hero; the creep free of our claims and of a teammate's hit. Off: the cast pass is logged as a shadow, stock plays.
-- On by default: provisional (plan s5's small row, after its audit), read at the next checkpoint batch and deleted there if not above zero.
-- AimedCasts (the cast's widening, slice oha-aimed-cast): with CreepSpells, point and no-target spells are cast on the same gates, aimed;
-- a spell landing in front of the hero (a raze) turns the hero to the aim's facing first. Off: unit-target casts only (`cw=aimoff`).
-- On by default: provisional (plan s5's widening, after its firing audit aimaudit1), deleted at the next checkpoint batch if the line or its guards fall.
-- TowerStay (slice oha-tower-fallthrough): the leftover rule only decides whether to pre-hit; its refusal mid-attempt falls through to the
-- plain last hit. Off: the rule ends the attempt. On by default: provisional (plan s5's small row), read at the next checkpoint batch against
-- an arm with it off and every other switch on; the flag is deleted there either way.
-- LaneHarass (decider row, the primed harass; slice oha-harass, doctrine D18): mid and the supports step to a spot clear of their creeps' draw,
-- give the attack order on the nearest enemy hero (priming the 3 s draw cooldown), hit it inside the cooldown and step back (harass_row). Off:
-- the read logs each cycle as a shadow (ev=choice kind=harass src=shadow) and stock plays. On as a provisional small row from 30/11/2026 (read at the next checkpoint batch).
-- FightFirst (slice oha-no-start-over-fight, a flag between two versions of our code): the decider refuses to begin a row while the hero is
-- in attack, roam or team roam (fights stay Valve's); a row already holding is not cut. Off: a row begins from any mode. On by default:
-- provisional (the check before the batch could not read its line at 6 pairs), read at the next checkpoint batch; the flag is deleted there either way.
-- BusyFirst (slice oha-busy-first, a flag between two versions of our code): the decider refuses to begin a row while stock's retreat
-- mode has the hero or its own action (a queued order, channel or cast) is under way; the pull and stack drop their own copies. Off: the
-- pull and stack check both themselves, other rows begin from either. On by default: provisional, read at the next checkpoint batch.
-- CreepStand (slice oha-creep-stand, leash use 2a): the creep row's last hit walks to the spot the leash read chooses (clear of every enemy's reach and
-- reachable before the creep is due, else the least covered) instead of straight at the creep, through the engine's lastHit standAt; it never
-- refuses a creep. Off by default until its batch: off is the walk to the creep, with the spot logged as a shadow (ev=leash use=creep std=0).
-- FarmLoop (decider row, slice oha-farm-loop, doctrine D14): from 10:00 a core (pos 1 to 3) with nothing to hit walks to a neutral camp on its own
-- side that is expected alive, clears it and is stock's again, under a soft hold (farm_loop.ts). Off: stock, and the row's slots logged as a
-- shadow (ev=choice kind=farm_loop src=shadow). On by default: it beat the off arm on its line in its own batch.
-- HandsOff (decider row, slice oha-hands-off, Track B): a hero in Valve's laning attacking an enemy lane creep that a teammate of a
-- lower creep cell is on (a human attacking it or within 800 of it; bot cores are left to stock) keeps off it under a soft hold,
-- stepping sideways, until the creep dies or the human leaves (hands_off.ts). Off: stock, and the row's slots logged as a shadow.
-- On by default: it passed the Track B gate (no hold in bot games, the human's lobby games).
-- LaneCreeps (decider row, doctrine D11; no-creep-unpaid proposal s5): a core (pos 1 to 3) last-hits their ranged creep in the
-- claimed cells (in range or a walk up to 1 s, not out-damaged; a longer walk no enemy hero covers) once it is about to come due,
-- whether or not stock is attacking it (creep_row). On: it beat the reference arm on its line (batches ceh1, ceh2). Off: the creep offer read logs a shadow (ev=choice kind=creep src=shadow) and stock plays.
-- MidWater (slice rune-verb): the mid's 2:00 and 4:00 water runes are its own trips, one per spawn, and OHA's power and water
-- rune logic stands aside for it until the 6:00 plan. Off: OHA's rune mode decides.
-- Sustain (D6, sustain design steps 3-5): a held laner's heal and mana items, its walk home, its regen purchases and their
-- delivery are sustain's decision (use, step out, give, home, buy, wait); OHA's item loop, lane-regen purchases, teleport home
-- and courier skip that hero. Off: OHA's, and our retreat's heal floor sends it home.
-- TripRead (plan after the collapse, step 5 group 1): a chooser job starts on the safe read here (a rune trip on its walk too), with no HP floor or hit
-- timer of its own except the stack (no price for its neutrals); a running job ends on a deadly answer here.
-- TowerRead (step 4.2a, the read half): an enemy tower is a row in the safe read's kill line (its damage on us from when it would be on
-- us, over the kill window), not a flat deadly. Off: the flat rule.
-- ChoiceShadow (shadow choice line): per hero of ours, ev=choice kind=shadow: OHA's own desires as the real call returned them, their
-- argmax, the mode Valve picked and the module of ours that made the difference. Logging only. Off: no line.
-- Team (head-to-head scope, unset by default): "radiant" or "dire" (any case, or 2/3) turns every switch above off on the other
-- team, whose contexts then run OHA's path. Set it per run with
-- `--set Ours.Team=radiant`; unset or false: both teams; any other value raises a Lua error.
-- One switch on one team (the per-switch head-to-head): a switch's value may be "radiant" or "dire" (any case, or 2/3) in place of
-- true, `--set Ours.FarmLoop=radiant`: on for that team, off (not its default) for the other; every other switch as set. Team wins.
-- Any other value (a misspelt team, `True`, `1`) raises a Lua error: it would otherwise read as off on both teams.
Customize.Ours = { JobChooser = false, RuneRotation = false, RuneSpawn = false, SupportPull = false, StackSight = false, StackLate = false, LaneCreeps = true, CreepDeny = true, TowerCreeps = true, SupportCreeps = true, CreepSpells = true, AimedCasts = true, TowerStay = true, FightFirst = true, BusyFirst = true, LaneHarass = true, FarmLoop = true, HandsOff = true, Threat = false, Retreat = false, MidWater = false, BurstReady = false, Sustain = false, ExitWindow = false, IdleBar = false, TowerRead = false, TripRead = false, ChoiceShadow = false, RetreatClamp = true, CreepStand = false }

-- Test-harness knobs. ClockOffset (s): added to DotaTime() by the humaniser's game-phase clock (Config.Now) only,
-- so a scenario can make "is it the mid game" logic think it is later; world-timed code (camps, runes) keeps DotaTime().
-- RoleByHero: all-bot teams take positions by hero weight, not slot order (dota_bot_populate lineups; hero_selection.lua).
-- RoleOf ({} = off): a hero's short name to the position RoleByHero must give it ("--set Overrides.RoleOf.earthshaker=2"), for a
-- named lineup played in the positions of the game it came from; heroes not named keep the best fit of the rest.
-- Drill (name, "" = off): a drill from humaniser/drill.ts's table (who plays, who is benched in the fountain, a statue in
-- lane or lane-only, the reps and the forced context; dotactl --drill <name> sets it; drills replaced the old Solo,
-- StackEvery and LaneOnly knobs).
-- PullCamp (camp type, "" = off): the pull takes its lane's first pull camp of this type, not the first (a rig's knob: "large" is the
-- hard camp).
-- Label ("" = off): the run's label, written by dotactl every turn (--no-overlay leaves it out); while set, the on-screen
-- overlay (humaniser/overlay.ts) draws the label, each team's Ours switches and each hero's job or mode. Draws only.
Customize.Overrides = { ClockOffset = 0, RoleByHero = true, RoleOf = {}, Drill = "", PullCamp = "", Label = "" }

-- Per-turn overrides written by dotactl (--set / --scenario): Customize/override.lua returns
-- { ["Ours.Sustain"] = false, ... }. Loaded last so it wins; a missing file is the normal case.
-- Numeric parts index arrays, so "Radiant_Heros.1" sets Customize.Radiant_Heros[1] (lineup lock).
do
    local path = GetScriptDirectory() == 'bots' and 'bots.Customize.override' or GetScriptDirectory()..'/Customize/override'
    local ok, overrides = pcall(require, path)
    if ok and type(overrides) == 'table' then
        for key, value in pairs(overrides) do
            local node, rest = Customize, tostring(key)
            for part in rest:gmatch('([^.]+)%.') do
                part = tonumber(part) or part
                if type(node[part]) ~= 'table' then node[part] = {} end
                node = node[part]
            end
            local last = rest:match('([^.]+)$')
            node[tonumber(last) or last] = value
            print('[Customize] override '..rest..' = '..tostring(value))
        end
    end
end

return Customize




--[[

----------------------------------------------------------------------------------------------------
|                                        --- Appendix ---                                          |
----------------------------------------------------------------------------------------------------

[Appendix - 1] -- Some sample team picks: --

    -- -- All Pudges
    -- "npc_dota_hero_pudge",
    -- "npc_dota_hero_pudge",
    -- "npc_dota_hero_pudge",
    -- "npc_dota_hero_pudge",
    -- "npc_dota_hero_pudge",

    -- -- All Spirits/Pandas
    -- "npc_dota_hero_void_spirit",
    -- "npc_dota_hero_storm_spirit",
    -- "npc_dota_hero_ember_spirit",
    -- "npc_dota_hero_brewmaster",
    -- "npc_dota_hero_earth_spirit",

    -- -- Traditional -- --
    -- "npc_dota_hero_chaos_knight",
    -- "npc_dota_hero_sniper",
    -- "npc_dota_hero_axe",
    -- "npc_dota_hero_zuus",
    -- "npc_dota_hero_warlock",

    -- -- Rubick mid, and good team fights -- --
    -- "npc_dota_hero_clinkz",
    -- "npc_dota_hero_rubick",
    -- "npc_dota_hero_enigma",
    -- "npc_dota_hero_earth_spirit",
    -- "npc_dota_hero_techies",

    -- -- Invoker mid, and good team fights -- --
    -- "npc_dota_hero_arc_warden",
    -- 'npc_dota_hero_invoker',
    -- "npc_dota_hero_enigma",
    -- "npc_dota_hero_nyx_assassin",
    -- "npc_dota_hero_zuus",


[Appendix - 2] -- List of to-be-improved (aka weak) heroes, as of 2024/10/20 --

    They are relatively weaker than others and can still get selected by bots, 
    but there SHOULD NOT have more than 1 of those in a team to ensure the bar of gaming experience for human players.

    Those are weak due to:
        1, Some have bugs from Valve side, which I've spent a lot of effrot with to improve and fix things. 
        2, It's not easy to implement the hero in a good way in terms of doing it via coding with the code base we have.
        3, I do not play some of those heroes a lot myself so can't make good bots, 

    It's a matter of time to get everything improved, but I don't have a lot of time to do everything to make bots better. 
    So I put them here, and hopefully make it easy for you to use, or learn, or improve the script. 
    I'd appreciate any actual help from you to make the bots better, and I'm certain we can achieve it by contributing together.

    -- -- List A. Weak ones, meaning they are too far from being able to apply their power:
        'npc_dota_hero_chen',
        'npc_dota_hero_keeper_of_the_light',
        'npc_dota_hero_winter_wyvern',
        'npc_dota_hero_ancient_apparition',
        'npc_dota_hero_phoenix',
        'npc_dota_hero_tinker',
        'npc_dota_hero_pangolier',
        'npc_dota_hero_tusk',
        'npc_dota_hero_morphling',
        'npc_dota_hero_visage',
        'npc_dota_hero_void_spirit',
        'npc_dota_hero_pudge',
        'npc_dota_hero_ember_spirit',

    -- -- List B. Buggy ones, meaning they have bugs on Valves side:
        'npc_dota_hero_muerta',
        'npc_dota_hero_marci',
        'npc_dota_hero_lone_druid',
        'npc_dota_hero_primal_beast',
        'npc_dota_hero_dark_willow',
        'npc_dota_hero_elder_titan',
        'npc_dota_hero_hoodwink',
        'npc_dota_hero_wisp',
]]--

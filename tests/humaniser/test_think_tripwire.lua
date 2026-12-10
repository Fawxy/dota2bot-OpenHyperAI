-- A global Think takes the whole team off mode selection for the rest of the game; Humaniser.Tick clears one on its next
-- frame, with the humaniser's switches off as well as on, and reports it when telemetry is on.
dofile(HARNESS_DIR .. "/dota_stubs.lua")

local function errorLines(lines)
	local n = 0
	for _, l in ipairs(lines) do if l:find(" ev=lua_error ", 1, true) and l:find("where=global_think", 1, true) then n = n + 1 end end
	return n
end

local function run(cfg)
	ResetWorld()
	CURRENT_TEAM = 2
	local H = FreshHumaniser(cfg)
	H.LaneConfig.SetHelpers({ GetPosition = function(u) return u.pos end })
	local lines = {}
	H.Telemetry.SetSink(function(line) table.insert(lines, line) end)
	local bot = MakeUnit({ pid = 1, loc = Vector(0, 0) })
	bot.pos = 1
	T = 60.033
	rawset(_G, "Think", function() end)
	H.Tick(bot)
	return lines
end

local lines = run({ Enable = false, TickEvery = 3, Telemetry = { Enable = true } })
check("switches off: a global Think is cleared", rawget(_G, "Think") == nil)
check("switches off: the clear is reported once", errorLines(lines) == 1, table.concat(lines, "\n"))

lines = run({ Enable = true, TickEvery = 3, Telemetry = { Enable = false } })
check("telemetry off: a global Think is still cleared", rawget(_G, "Think") == nil)
check("telemetry off: the clear is still reported, and nothing else", #lines == 1 and errorLines(lines) == 1, table.concat(lines, "\n"))

rawset(_G, "Think", nil)
finish()

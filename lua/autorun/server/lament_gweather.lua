-- LAMENT: gWeather support.
-- Every new Homicide (hmcd) round picks a random gWeather weather type and spawns it.
-- Weather types are found at runtime by gWeather's class naming (gw_t<tier>_<name>),
-- so new weather types gWeather adds get picked up automatically.
-- Works with the "[GWeather] Z-City integration" addon (it reads gWeather's current weather).
-- Does nothing if gWeather isn't installed.

if not SERVER then return end

local cv_enabled  = CreateConVar("lament_weather_enabled", "1", FCVAR_ARCHIVE, "Random gWeather weather each Homicide round (1/0)")
local cv_chance   = CreateConVar("lament_weather_chance", "45", FCVAR_ARCHIVE, "Percent chance a Homicide round gets weather", 0, 100)
local cv_debug    = CreateConVar("lament_weather_debug", "1", FCVAR_ARCHIVE, "Print why weather did/didn't roll in the server console (1/0)")

local function Debug(msg)
	if cv_debug:GetBool() then MsgC(Color(120, 200, 255), "[LAMENT weather] ", color_white, msg, "\n") end
end
local cv_announce = CreateConVar("lament_weather_announce", "1", FCVAR_ARCHIVE, "Print the round's weather in chat (1/0)")
-- comma separated class names (or parts of names) to never pick, e.g. "hurricane,lava"
local cv_blacklist = CreateConVar("lament_weather_blacklist", "", FCVAR_ARCHIVE, "Comma-separated gWeather classes/keywords never to roll")
-- if set, ONLY these are rolled. comma separated class names
local cv_whitelist = CreateConVar("lament_weather_whitelist", "", FCVAR_ARCHIVE, "Comma-separated gWeather classes to roll from (empty = all)")

-- weather types LAMENT never rolls (dust/heat/acid/storm-front types)
local EXCLUDED = {
	gw_t1_drought = true,
	gw_t2_ashstorm = true,
	gw_t2_haboob = true,
	gw_t2_heatwave = true,
	gw_t3_acidrain = true,
	gw_t4_martianduststorm = true,
	gw_t4_supercell = true,
	gw_t4_derecho = true,
	gw_t1_sunny = true,
	gw_t1_partlycloudy = true,

	-- these change over time (scripted stages) and/or end themselves, so the weather would
	-- shift mid-round. LAMENT keeps one steady weather per round.
	gw_t1_warmfront = true,
	gw_t2_coldfront = true,
	gw_t2_tropicalstorm = true,
	gw_t3_c1hurricane = true,
	gw_t4_c2hurricane = true,
	gw_t5_c3hurricane = true,
	gw_t6_c4hurricane = true,
	gw_t7_c5hurricane = true,
	gw_t5_downburst = true,
	gw_t7_pyroclastic_flow = true,
}

-- MAP RULES
-- Matched against the map name, lowercase, by "contains". e.g. "clue" matches hmcd_clue, mu_clue_v2.
-- Run lament_weather_map in console to see the current map's name and which rule it got.
local MAP_RULES = {
	-- no weather at all
	{ match = "clue",        rule = "none" },
	{ match = "hazard",      rule = "none" },
	{ match = "govnova",     rule = "none" },
	{ match = "stage6",      rule = "none" },
	{ match = "bunker",      rule = "none" }, -- underground bunker
	{ match = "eliden",      rule = "none" },
	{ match = "apartment",   rule = "none" },
	{ match = "waterworld",  rule = "none" },
	{ match = "freddy",      rule = "none" }, -- freddyspizza

	-- always snowing, intensity rolled from SNOW_POOL
	{ match = "mu_smallotown_v2_snow", rule = "snow" },
	{ match = "grocer",      rule = "snow" }, -- guns and groceries
	{ match = "office",      rule = "snow" },

	-- normal weather, but never snow
	{ match = "salt",        rule = "nosnow" }, -- salt desert
	{ match = "desert",      rule = "nosnow" },
}

-- snow maps: which snow and how often. Light snow is the usual, storms are rarer.
local SNOW_POOL = {
	{ class = "gw_t1_lightsnow",  weight = 50 },
	{ class = "gw_t2_heavysnow",  weight = 25 },
	{ class = "gw_t2_coldfreeze", weight = 15 }, -- light snow + freezing temps
	{ class = "gw_t3_blizzard",   weight = 10 },
}

-- anything that snows; kept off "nosnow" maps
local SNOW_CLASSES = {
	gw_t1_lightsnow = true,
	gw_t1_sleet = true,
	gw_t2_coldfreeze = true,
	gw_t2_heavysnow = true,
	gw_t3_blizzard = true,
	gw_t6_arcticblast = true,
}

local function GetMapRule()
	local map = string.lower(game.GetMap())
	for _, r in ipairs(MAP_RULES) do
		if string.find(map, r.match, 1, true) then return r.rule, r.match end
	end
	return "normal"
end

local function PickSnow()
	local total = 0
	for _, e in ipairs(SNOW_POOL) do
		if scripted_ents.GetStored(e.class) then total = total + e.weight end
	end
	if total <= 0 then return end
	local r = math.Rand(0, total)
	for _, e in ipairs(SNOW_POOL) do
		if scripted_ents.GetStored(e.class) then
			r = r - e.weight
			if r <= 0 then return e.class end
		end
	end
end

-- LIGHTNING
-- When one of these rains rolls, there's a chance gWeather's Lightning Storm runs on top of it
-- (thunder, sky flashes, real bolts - a close strike can hurt, up to ~40 damage).
local cv_lightning = CreateConVar("lament_weather_lightning_chance", "40", FCVAR_ARCHIVE, "Percent chance heavy rain also gets a lightning storm", 0, 100)
local LIGHTNING_RAINS = {
	gw_t2_heavyrain = true,     -- "medium" rain
	gw_t3_extheavyrain = true,  -- heavy rain
}

-- PERFORMANCE
-- gWeather's weather entity thinks every server tick and, every tick, runs traces and sends
-- a particle net message to every player. This caps how often it runs. 0.03 = ~33/sec
-- (about half the work on a 66 tick server) and still looks like steady rain/snow.
-- Raise it (0.05) for more fps/less network, lower it (0.015) for denser effects.
local cv_think = CreateConVar("lament_weather_think_interval", "0.03", FCVAR_ARCHIVE, "Min seconds between gWeather weather updates (higher = faster, sparser effects)", 0, 1)
-- when 1, LAMENT sets gWeather's own server settings to lighter values on load (see TuneGWeather)
local cv_tune = CreateConVar("lament_weather_tune_gweather", "1", FCVAR_ARCHIVE, "Apply LAMENT's performance settings to gWeather on load (1/0)")

-- gWeather tiers run 1 (light rain, fog, night...) to 7 (pyroclastic flow, permian extinction, space).
-- Tier 5+ is mostly round-ending stuff, so the default cap is 4.
local cv_maxtier = CreateConVar("lament_weather_max_tier", "4", FCVAR_ARCHIVE, "Highest gWeather tier that can roll (1-7)", 1, 7)
local cv_mintier = CreateConVar("lament_weather_min_tier", "1", FCVAR_ARCHIVE, "Lowest gWeather tier that can roll (1-7)", 1, 7)
-- hail entities are add-ons that stack on top of a weather, not a weather by themselves
local cv_hail = CreateConVar("lament_weather_allow_hail", "0", FCVAR_ARCHIVE, "Allow hail-only rounds to roll (1/0)")

local function SplitList(str)
	local out = {}
	for part in string.gmatch(string.lower(str or ""), "[^,]+") do
		part = string.Trim(part)
		if part ~= "" then out[#out + 1] = part end
	end
	return out
end

-- gWeather weather classes are gw_t<tier>_<name>, e.g. gw_t1_lightrain, gw_t3_blizzard
local function GetTier(class)
	local tier = string.match(class, "^gw_t(%d)_")
	return tier and tonumber(tier)
end

local function IsHail(class)
	return string.EndsWith(class, "hail")
end

-- every gWeather weather/hail class that's loaded
local function GetAllWeatherClasses()
	local list = {}
	for class in pairs(scripted_ents.GetList()) do
		if GetTier(class) then list[#list + 1] = class end
	end
	return list
end

-- weather types that can roll with the current settings
local function GetWeatherPool()
	local pool = {}
	local black = SplitList(cv_blacklist:GetString())
	local white = SplitList(cv_whitelist:GetString())
	local minT, maxT = cv_mintier:GetInt(), cv_maxtier:GetInt()

	for _, class in ipairs(GetAllWeatherClasses()) do
		local lc = string.lower(class)
		local ok

		if EXCLUDED[lc] or string.find(lc, "wind", 1, true) then
			-- "wind" = every wind-only type (light/moderate/severe/hurricane/major hurricane/unfathomable wind)
			ok = false
		elseif #white > 0 then
			-- whitelist overrides tier/hail limits
			ok = table.HasValue(white, lc)
		else
			local tier = GetTier(lc)
			ok = tier >= minT and tier <= maxT and (cv_hail:GetBool() or not IsHail(lc))
		end

		if ok then
			for _, kw in ipairs(black) do
				if string.find(lc, kw, 1, true) then ok = false break end
			end
		end

		if ok then pool[#pool + 1] = class end
	end

	table.sort(pool)
	return pool
end

local function ClearWeather()
	for _, ent in ipairs(ents.FindByClass("gw_t*")) do
		if IsValid(ent) then ent:Remove() end
	end
	for _, ent in ipairs(ents.FindByClass("gw_lightning_storm")) do
		if IsValid(ent) then ent:Remove() end
	end
	if LAMENT_WEATHER then LAMENT_WEATHER.Ent = nil LAMENT_WEATHER.Storm = nil end
end

local function GetSpawnPos()
	for _, class in ipairs({ "info_player_start", "info_player_deathmatch", "info_player_terrorist", "info_player_counterterrorist" }) do
		local spot = ents.FindByClass(class)[1]
		if IsValid(spot) then return spot:GetPos() + Vector(0, 0, 16) end
	end
	return vector_origin
end

local function NiceName(class)
	local stored = scripted_ents.GetStored(class)
	local name = stored and stored.t and stored.t.PrintName
	if not name or name == "" then name = class end
	return name
end

LAMENT_WEATHER = LAMENT_WEATHER or {}
LAMENT_WEATHER.Current = nil

-- Spawns a weather entity and caps how often its server Think runs.
-- gWeather's own Think still runs exactly as written, just not every single tick.
function LAMENT_WEATHER.Spawn(class)
	local ent = ents.Create(class)
	if not IsValid(ent) then return end
	-- some weathers (aurora) message their spawner; there is none when LAMENT spawns them
	ent.Spawner = ent.Spawner or { ChatPrint = function() end }
	ent:SetPos(GetSpawnPos())
	ent:Spawn()
	ent:Activate()

	local origThink = ent.Think
	if isfunction(origThink) then
		ent.Think = function(self)
			local ret = origThink(self)
			local interval = cv_think:GetFloat()
			if interval > 0 then
				self:NextThink(CurTime() + interval)
				return true
			end
			return ret
		end
	end

	LAMENT_WEATHER.Ent = ent
	return ent
end

-- force = class name to spawn, false = clear, nil = roll randomly
function LAMENT_WEATHER.Roll(force)
	ClearWeather()
	LAMENT_WEATHER.Current = nil

	local class
	if force == false then
		class = nil
	elseif isstring(force) and force ~= "" then
		class = force
	else
		local rule, matched = GetMapRule()

		if rule == "none" then
			Debug("map '" .. game.GetMap() .. "' matches \"" .. matched .. "\": no weather on this map")
			return
		elseif rule == "snow" then
			class = PickSnow()
			Debug("snow map (\"" .. matched .. "\"), rolled " .. tostring(class))
		else
			local pool = GetWeatherPool()
			if rule == "nosnow" then
				for i = #pool, 1, -1 do
					if SNOW_CLASSES[pool[i]] then table.remove(pool, i) end
				end
			end
			if #pool == 0 then
				Debug("no weather types to roll - gWeather loaded: " .. tostring(gWeatherInstalled == true) .. ", gw_t* classes found: " .. #GetAllWeatherClasses() .. " (check tier/whitelist/blacklist settings)")
				return
			end
			local roll = math.random(1, 100)
			if roll <= cv_chance:GetInt() then
				class = pool[math.random(#pool)]
			end
			Debug("rolled " .. roll .. " vs " .. cv_chance:GetInt() .. "% chance, pool of " .. #pool)
		end
	end

	if class then
		if not IsValid(LAMENT_WEATHER.Spawn(class)) then
			Debug("couldn't create '" .. class .. "'")
			return
		end
		LAMENT_WEATHER.Current = class

		if LIGHTNING_RAINS[class] and math.random(1, 100) <= cv_lightning:GetInt() then
			local storm = ents.Create("gw_lightning_storm")
			if IsValid(storm) then
				storm:SetPos(GetSpawnPos())
				storm:Spawn()
				storm:Activate()
				LAMENT_WEATHER.Ent:DeleteOnRemove(storm) -- storm goes when the rain goes
				LAMENT_WEATHER.Storm = storm
				Debug("lightning storm added")
			end
		end
	end

	print("[LAMENT] Round weather: " .. (class or "clear"))

	if cv_announce:GetBool() then
		local name = class and NiceName(class) or "Clear skies"
		if IsValid(LAMENT_WEATHER.Storm) then name = name .. " + Lightning Storm" end
		PrintMessage(HUD_PRINTTALK, "Weather: " .. name)
	end
end

-- zb.CROUND holds the sub-type ("standard", "soe", "improvision"...), not "hmcd",
-- so check the resolved main mode instead. Modes built on Homicide (base = "hmcd") count too.
local function IsHomicideRound()
	if not zb or not CurrentRound then return false end
	local mode = CurrentRound()
	if not istable(mode) then return false end
	return mode.name == "hmcd" or mode.base == "hmcd" or zb.CROUND_MAIN == "hmcd"
end

-- A timer watches the round instead of relying on hooks: another addon's hook returning a
-- value stops hook.Run from reaching ours, and LAMENT cleans the map more than once per round.
-- zb.ROUND_STATE: 0 = setup/intermission, 1 = round live, 3 = round ending.
-- A new live round is spotted by zb.ROUND_BEGIN changing (set in zb:RoundStart).
local rolledFor     -- ROUND_BEGIN of the round we already rolled for
local lastSkip

local function SkipReason()
	if not cv_enabled:GetBool() then return "lament_weather_enabled is 0" end
	if not zb then return "zb (round system) not loaded" end
	if zb.ROUND_STATE ~= 1 then return nil end -- not live yet, nothing to report
	if not IsHomicideRound() then
		local mode = CurrentRound and CurrentRound()
		return "not a Homicide round (mode: " .. tostring(istable(mode) and mode.name) .. ", CROUND: " .. tostring(zb.CROUND) .. ")"
	end
end

timer.Create("LAMENT_gWeather_Watch", 1, 0, function()
	if not zb or zb.ROUND_STATE ~= 1 then return end

	local reason = SkipReason()
	if reason then
		if reason ~= lastSkip then Debug("skipping: " .. reason) lastSkip = reason end
		return
	end
	lastSkip = nil

	-- new Homicide round went live: roll
	if rolledFor ~= zb.ROUND_BEGIN then
		rolledFor = zb.ROUND_BEGIN
		Debug("Homicide round started (" .. tostring(zb.CROUND) .. "), rolling weather")
		LAMENT_WEATHER.Roll()
		return
	end

	-- weather is locked for the rest of the round: nothing re-rolls or respawns it until the
	-- next Homicide round starts. (If it ever disappears, the round just stays clear.)
	if LAMENT_WEATHER.Current and not IsValid(LAMENT_WEATHER.Ent) then
		Debug("'" .. LAMENT_WEATHER.Current .. "' ended mid-round, staying clear until next round")
		LAMENT_WEATHER.Current = nil
	end
end)

-- clear last round's weather as soon as the next round starts setting up
hook.Add("PostCleanupMap", "LAMENT_gWeather_Reset", function()
	LAMENT_WEATHER.Current = nil
	LAMENT_WEATHER.Ent = nil
	LAMENT_WEATHER.Storm = nil
end)

-- Lighter gWeather server settings. These are gWeather's own convars, so they also
-- show in its C-menu settings; set lament_weather_tune_gweather 0 to manage them yourself.
local TUNE = {
	gw_nextwind = "0.25",          -- wind pushes every prop on the map; default is every 0.1s
	gw_windphysics_unweld = "0",   -- wind breaking welds/constraints (also wrecks barricades)
	gw_global_enablehud = "0",     -- gWeather's debug HUD for everyone
}

local function TuneGWeather()
	if not cv_tune:GetBool() then return end
	for name, value in pairs(TUNE) do
		local cv = GetConVar(name)
		if cv and cv:GetString() ~= value then
			RunConsoleCommand(name, value)
		end
	end
end

hook.Add("InitPostEntity", "LAMENT_gWeather_LoadCheck", function()
	TuneGWeather()
	Debug("loaded. gWeather installed: " .. tostring(gWeatherInstalled == true) .. ", rollable types: " .. #GetWeatherPool())
end)

-- admin commands
local function IsAdmin(ply)
	return not IsValid(ply) or ply:IsSuperAdmin()
end

concommand.Add("lament_weather_reroll", function(ply)
	if not IsAdmin(ply) then return end
	LAMENT_WEATHER.Roll()
end)

concommand.Add("lament_weather_set", function(ply, _, args)
	if not IsAdmin(ply) then return end
	local class = args[1]
	if not class or class == "" or class == "clear" then
		LAMENT_WEATHER.Roll(false)
	else
		LAMENT_WEATHER.Roll(class)
	end
end)

concommand.Add("lament_weather_list", function(ply)
	local pool = GetWeatherPool()
	local msg = "[LAMENT] Rollable gWeather types (" .. #pool .. "): " .. (#pool > 0 and table.concat(pool, ", ") or "none - is gWeather installed?")
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)

-- COLD SOFTENING
-- The "[GWeather] Z-City integration" addon handles cold: damage every few seconds, added pain,
-- freezing (immobilization) in extreme cold, and dropping body temperature. Its numbers are
-- hard-coded in that addon, so LAMENT scales the effects down as they land instead.
-- 1 = full cold, 0.4 = 40% as strong, 0 = cold does nothing.
local cv_cold = CreateConVar("lament_weather_cold_mult", "0.4", FCVAR_ARCHIVE, "How strong gWeather cold is on players (1 = full, 0 = none)", 0, 1)

local function ColdActive()
	if not gWeather or not gWeather.GetTemperature then return false end
	if not IsValid(gWeather.CurrentWeather) then return false end
	local cls = gWeather.CurrentWeather:GetClass()
	return gWeather:GetTemperature() <= 0 or cls == "gw_t6_arcticblast"
end

-- cold damage: the integration deals it as plain (generic) damage from the world
hook.Add("EntityTakeDamage", "LAMENT_gWeather_SoftCold", function(ply, dmg)
	if not ply:IsPlayer() then return end
	local mult = cv_cold:GetFloat()
	if mult >= 1 then return end
	if dmg:GetDamageType() ~= DMG_GENERIC then return end
	local world = game.GetWorld()
	if dmg:GetAttacker() ~= world or dmg:GetInflictor() ~= world then return end
	if not ColdActive() then return end
	if not gWeather:IsOutside(ply, true) then return end

	dmg:ScaleDamage(mult)

	-- the integration adds pain/freeze right after this damage, based on the unscaled amount.
	-- remember the values now and shrink whatever it adds, one tick later.
	local org = ply.organism
	if not org then return end
	local pain0, immo0 = org.painadd or 0, org.immobilization or 0
	timer.Simple(0, function()
		if not IsValid(ply) or ply.organism ~= org then return end
		local pain = org.painadd or 0
		if pain > pain0 then org.painadd = pain0 + (pain - pain0) * mult end
		local immo = org.immobilization or 0
		if immo > immo0 then org.immobilization = immo0 + (immo - immo0) * mult end
	end)
end)

-- body temperature: give back part of each drop while it's cold outside
local lastBodyTemp = {}
timer.Create("LAMENT_gWeather_SoftColdTemp", 1, 0, function()
	local mult = cv_cold:GetFloat()
	local cold = mult < 1 and ColdActive()

	for _, ply in player.Iterator() do
		local org = ply.organism
		local t = org and org.temperature
		if not t or not ply:Alive() then
			lastBodyTemp[ply] = nil
		else
			local last = lastBodyTemp[ply]
			if cold and last and t < last and gWeather:IsOutside(ply, true) then
				t = t + (last - t) * (1 - mult)
				org.temperature = t
			end
			lastBodyTemp[ply] = t
		end
	end
end)

hook.Add("PlayerDisconnected", "LAMENT_gWeather_SoftColdTemp", function(ply)
	lastBodyTemp[ply] = nil
end)

concommand.Add("lament_weather_map", function(ply)
	local rule, matched = GetMapRule()
	local msg = "[LAMENT] map: " .. game.GetMap() .. " | rule: " .. rule .. (matched and (" (matched \"" .. matched .. "\")") or "")
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)

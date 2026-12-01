local MODE = MODE

MODE.name = "coop"
MODE.PrintName = "HL2 CO-OP"
MODE.randomSpawns = false
-- everyone stays on one team when they (re)spawn. This has to be a function: the round system calls
-- it between rounds, and a plain `true` crashed every round change (so co-op never set anyone up)
function MODE:OverrideBalance()
	return true
end

MODE.ROUND_TIME = 9000
MODE.start_time = 5
MODE.end_time = 8
MODE.NoRoundLimitRTV = true -- the map vote comes at the end of a chapter instead (see the chapter vote below)
MODE.NoRTVExtend = true -- "Extend map" makes no sense mid-campaign, so the vote never offers it here
hg.NextMap = ""

local COOP = hg.CoopCampaign

local coop_rts = CreateConVar("zb_coop_rts", "1", FCVAR_PROTECTED, "Toggle NPC rebel possess in Half-Life 2 CO-OP mode", 0, 1)
local coop_rts_cmb = CreateConVar("zb_coop_rts_cmb", "1", FCVAR_PROTECTED, "Toggle NPC combine possess in Half-Life 2 CO-OP mode if zb_coop_rts is enabled", 0, 1)
local coop_rts_zmb = CreateConVar("zb_coop_rts_zmb", "0", FCVAR_PROTECTED, "Toggle NPC zombie possess in Half-Life 2 CO-OP mode if zb_coop_rts is enabled", 0, 1)
local mapchange = CreateConVar("zb_coop_autochangelevel", "1", FCVAR_PROTECTED, "Toggle auto changelevel in Half-Life 2 CO-OP mode", 0, 1)
local coop_vote_time = CreateConVar("zb_coop_vote_time", "30", FCVAR_PROTECTED, "How long the end of chapter vote (continue / save and quit) lasts", 10, 120)
local coop_wait = CreateConVar("zb_coop_wait", "60", FCVAR_PROTECTED, "Longest wait (seconds) for players to load in after a co-op map change", 10, 300)
local coop_exit_wait = CreateConVar("zb_coop_exit_wait", "45", FCVAR_PROTECTED, "Once someone reaches the level exit, everyone else has this many seconds to get there before the level changes anyway (0 = wait for everyone)", 0, 600)

MODE.LootSpawn = false

-- crates and other containers can't be searched in co-op (no Z-City loot in them, breaking an HL2
-- supply crate still drops what the map put in it). Bodies can still be looted.
MODE.Lootables = {}

hook.Add("ZB_CanLootInventory", "Coop_NoContainerLoot", function(ply, ent)
	if CurrentRound() ~= MODE or not IsValid(ent) then return end
	if ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() then return end
	if not ply.CoopLootWarned or ply.CoopLootWarned < CurTime() then
		ply.CoopLootWarned = CurTime() + 3
		ply:ChatPrint("Containers can't be looted in co-op.")
	end
	return ply, ent, false
end)

local friendlytable = {
    {"Rebel", "Refugee", "Gordon"},
    {"Metrocop", "Combine"},
    {"headcrabzombie"},
}

hg.FriendlyClasses = {}

for i, tbl in ipairs(friendlytable) do
    for j, class in ipairs(tbl) do
        hg.FriendlyClasses[class] = {}
        for k, class2 in ipairs(tbl) do
            hg.FriendlyClasses[class][class2] = true
        end
    end
end

-- possessed NPCs: they don't count as the resistance (round end, map end)
local ENEMY_SIDE = {Combine = true, Metrocop = true, headcrabzombie = true}

function MODE.GuiltCheck(Attacker, Victim, add, harm, amt)
    if !hg.FriendlyClasses[Attacker.PlayerClassName] or !hg.FriendlyClasses[Attacker.PlayerClassName][Victim.PlayerClassName] then return 0, false end

    return 1.5, true
end

MODE.LootTable = {
	[1] = {1, {
		{4,"ent_ammo_9x19mmparabellum"},
		{3,"ent_ammo_4.6x30mm"},
		{3,"weapon_bigconsumable"},
		{3,"weapon_painkillers_tpik"},
		{3,"weapon_bigbandage_sh"},
		{2,"weapon_betablock_tpik"},
		{1.5,"weapon_thiamine_tpik"},

        {2,"weapon_medkit_sh"},
		{2,"weapon_bloodbag"},

        {1,"weapon_adar215"}, -- was weapon_mini14 (not in REMORSE/JUDGE/LAMENT)
        {1,"ent_ammo_5.56x45mm"},
        {1,"weapon_m16a2"},
    }},

	[2] = {1, {
		{9,"ent_ammo_pulse"},
		{9,"ent_ammo_9x19mmparabellum"},
		{9,"ent_ammo_4.6x30mm"},
		{9,"ent_ammo_12/70gauge"},
		{9,"ent_ammo_12/70slug"},
		{9,"ent_ammo_.357magnum"},
        {5,"ent_ammo_12.7x108mm"},
        {7,"ent_ammo_7.62x39mm"},
        {7,"ent_ammo_5.45x39mm"},
        {6,"ent_ammo_rpg-7projectile"},

        {8,"weapon_bigconsumable"},
		{7,"weapon_painkillers_tpik"},
		{6,"weapon_bigbandage_sh"},
        {5,"weapon_morphine"},
        {5,"weapon_naloxone"},
        {4,"weapon_mannitol"},
        {4,"weapon_betablock_tpik"},
        {3,"weapon_thiamine_tpik"},

        {9,"weapon_usp"}, -- was weapon_hk_usp
        {8,"weapon_revolver357"},
		{6,"weapon_spas12"},
		{5,"weapon_mp7"},
        {2,"weapon_ash12"},
        {4,"weapon_akm"},
        {3,"weapon_rpk"},
        {1,"weapon_ptrd"},
        {6,"ent_ammo_14.5x114mm"},
        {2,"weapon_hg_rpg"},
        {6,"ent_ammo_rpg7"},

		{6,"ent_armor_vest3"},
		{5,"ent_armor_helmet6"}, -- was ent_armor_helmet1 (doesn't exist)
		{5,"ent_armor_vest4"},

		{5,"weapon_hg_molotov_tpik"},
		{5,"weapon_hg_pipebomb_tpik"},
		{5,"weapon_hg_hl2nade_tpik"}, -- was weapon_hg_hl2grenade
		{5,"weapon_hg_slam"},
	}},
}

-- Rebel (civilian) loot: melee + light armor only, weapons stay rare.
hg.AppendLootPool(MODE.LootTable[1][2], hg.LootPools.MeleeCommon, 1)
hg.AppendLootPool(MODE.LootTable[1][2], hg.LootPools.MeleeRare, 0.6)
hg.AppendLootPool(MODE.LootTable[1][2], hg.LootPools.Sidearms, 0.5)
hg.AppendLootPool(MODE.LootTable[1][2], hg.LootPools.ArmorLight, 0.6)

-- Combine (equipped) loot: full arsenal, heavy stuff still rare.
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.MeleeCommon, 1)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.MeleeRare, 0.7)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.Sidearms, 0.6)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.SMGs, 0.5)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.Shotguns, 0.5)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.AssaultRifles, 0.4)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.Marksman, 0.3)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.LMG, 0.25)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.Explosives, 0.4)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.ArmorMedium, 0.5)
hg.AppendLootPool(MODE.LootTable[2][2], hg.LootPools.ArmorHeavy, 0.4)

-- only items that exist on this server end up in crates (a missing class used to put an item in the
-- crate that couldn't be taken out)
local validLoot = {}
local function ValidLoot(list)
	if validLoot[list] then return validLoot[list] end
	local out = {}
	for _, entry in ipairs(list) do
		local class = hg.CanonicalWeaponClass and hg.CanonicalWeaponClass(entry[2]) or entry[2]
		if string.sub(class, 1, 1) == "*" or weapons.GetStored(class) or scripted_ents.GetStored(class) then
			out[#out + 1] = {entry[1], class}
		end
	end
	validLoot[list] = out
	return out
end

function MODE:GetLootTable()
    local mapData = self:GetMapData(game.GetMap())
    local lootData = mapData.PlayerEqipment == "rebel" and self.LootTable[2] or self.LootTable[1]
    return ValidLoot(lootData[2])
end

local RemoveGordonWeapons = {
    ["weapon_hg_crowbar"] = true,
	["weapon_pocketknife"] = true,
	["weapon_usp"] = true,
	["weapon_revolver357"] = true,
	["weapon_spas12"] = true,
	["weapon_hg_crossbow"] = true,
	["weapon_osipr"] = true,
	["weapon_mp7"] = true,
	["weapon_hg_slam"] = true,
	["weapon_hg_rpg"] = true,
    ["weapon_hg_hl2nade_tpik"] = true,
    ["weapon_bugbait"] = true,
    ["weapon_physcannon"] = true,
    ["item_suit"] = true
}

MODE.ForBigMaps = true

MODE.Chance = 1

util.AddNetworkString("coop_start")
util.AddNetworkString("coop_notify")
util.AddNetworkString("coop_chapter_vote")
util.AddNetworkString("coop_chapter_ballot")
util.AddNetworkString("coop_chapter_tally")
util.AddNetworkString("coop_chapter_result")

--\\ helpers
local NOTIFY_COLORS = {
	info = Color(235, 235, 235),
	good = Color(120, 230, 140),
	bad = Color(235, 90, 90),
	gold = Color(255, 170, 40),
}

-- small centered text, same as the game's other notifications. who: a player or nil for everyone
local function Notify(who, msg, colorName)
	net.Start("coop_notify")
		net.WriteString(msg)
		net.WriteColor(NOTIFY_COLORS[colorName or "info"] or NOTIFY_COLORS.info, false)
	if IsValid(who) then net.Send(who) else net.Broadcast() end
end

local function SaveKarma()
	for _, ply in player.Iterator() do
		if ply.guilt_SetValue then ply:guilt_SetValue(ply.Karma or 100) end
	end
end

-- runs fn after `seconds` of real time (the end of round screen slows game time down)
local function AfterRealTime(name, seconds, fn)
	local at = SysTime() + seconds
	hook.Add("Think", name, function()
		if SysTime() < at then return end
		hook.Remove("Think", name)
		fn()
	end)
end

function MODE:ChangeLevelSoon(map, seconds)
	if not COOP.Installed(map) then return false end
	self.Transition = true
	for _, ply in player.Iterator() do
		ply:ScreenFade(SCREENFADE.OUT, color_black, math.max((seconds or 3) - 0.5, 0.5), 5)
	end
	AfterRealTime("Coop_ChangeLevel", seconds or 3, function()
		if hg.CoopPersistence and hg.CoopPersistence.SaveAllPlayers then
			hg.CoopPersistence.SaveAllPlayers()
		end
		SaveKarma()
		game.SetTimeScale(1)
		RunConsoleCommand("changelevel", map)
	end)
	return true
end

--\\ completed maps
function hg.ClearMapsTable()
    sql.Query("DROP TABLE IF EXISTS coop_maps;")
end

COMMANDS.clearmaps = {function(ply)
    ply:ChatPrint("Completed maps cleared!")
    hg.ClearMapsTable()
end, 1}

function hg.AddMapToTable(map)
    map = map or game.GetMap()
    sql.Query("CREATE TABLE IF NOT EXISTS coop_maps ( map TEXT, completed BOOL );")

    local data = sql.Query("SELECT * FROM coop_maps WHERE map = " .. sql.SQLStr(map) .. ";")

    if not data then
        sql.Query("INSERT INTO coop_maps ( map, completed ) VALUES( " .. sql.SQLStr(map) .. ", TRUE );")
    end
end

function hg.CheckMapCompleted(map, shouldAdd)
    map = map or game.GetMap()
    sql.Query("CREATE TABLE IF NOT EXISTS coop_maps ( map TEXT, completed BOOL );")
    local data = sql.Query("SELECT * FROM coop_maps WHERE map = " .. sql.SQLStr(map) .. ";")

    if data then
        return true
    else
        if shouldAdd then
            hg.AddMapToTable(map)
        end
        return false
    end
end

--\\ spawns
-- admin-placed HMCD_COOP_SPAWN points, else the map's own (master) player start
function MODE:GetStartPositions()
	local list = {}
	for _, point in ipairs(zb.GetMapPoints("HMCD_COOP_SPAWN") or {}) do
		if isvector(point.pos) then list[#list + 1] = point.pos end
	end
	if #list > 0 then return list end

	local starts = ents.FindByClass("info_player_start")
	for _, ent in ipairs(starts) do
		if ent:HasSpawnFlags(1) then list[#list + 1] = ent:GetPos() end
	end
	if #list > 0 then return list end

	for _, ent in ipairs(starts) do list[#list + 1] = ent:GetPos() end
	if #list > 0 then return list end

	for _, class in ipairs({"info_player_coop", "info_player_deathmatch", "info_player_rebel", "info_player_combine"}) do
		for _, ent in ipairs(ents.FindByClass(class)) do list[#list + 1] = ent:GetPos() end
	end
	return list
end

function MODE:GetStartPos(index)
	local list = self:GetStartPositions()
	if #list == 0 then return end
	return list[((index or 1) - 1) % #list + 1]
end

-- a clear spot on the floor near `base` (in sight of it, not inside walls, props or other players).
-- The HL2 maps only have one player start, so everyone used to spawn inside each other.
local SPAWN_RINGS = {0, 40, 80, 120, 170, 230, 300}
local function FindSafeSpot(ply, base)
	local mins, maxs = ply:GetHull()
	mins = mins + Vector(-2, -2, 0)
	maxs = maxs + Vector(2, 2, 0)
	local eye = base + Vector(0, 0, 40)

	for _, radius in ipairs(SPAWN_RINGS) do
		local steps = radius == 0 and 1 or math.max(8, math.floor(radius / 20))
		local startAng = math.Rand(0, 360)
		for i = 0, steps - 1 do
			local a = math.rad(startAng + i * 360 / steps)
			local candidate = base + Vector(math.cos(a) * radius, math.sin(a) * radius, 0)

			local los = util.TraceLine({start = eye, endpos = candidate + Vector(0, 0, 40), mask = MASK_PLAYERSOLID_BRUSHONLY})
			if radius > 0 and los.Hit then continue end

			local floor = util.TraceLine({start = candidate + Vector(0, 0, 60), endpos = candidate - Vector(0, 0, 400), mask = MASK_PLAYERSOLID, filter = player.GetAll()})
			if not floor.Hit or floor.StartSolid or floor.HitNormal.z < 0.7 then continue end
			local pos = floor.HitPos + Vector(0, 0, 2)

			local room = util.TraceHull({start = pos, endpos = pos, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = ply})
			if room.Hit or room.StartSolid then continue end

			return pos
		end
	end
end

function MODE:PlaceSafely(ply, base)
	if not isvector(base) then return end
	local pos = FindSafeSpot(ply, base)
	if not pos then
		local spread = hg.tpPlayer and hg.tpPlayer(base, ply, math.random(1, 24), 0)
		pos = isvector(spread) and spread or base
	end
	ply:SetPos(pos)
	ply:SetLocalVelocity(vector_origin)
end

function MODE:GetPlySpawn(ply)
	local pos = self:GetStartPos(ply:EntIndex())
	if pos then self:PlaceSafely(ply, pos) end
	return pos
end

function MODE:GetTeamSpawn()
	local list = self:GetStartPositions()
	return list, list
end

--\\ map end: a coop_mapend zone over the exit that leads on through the campaign
function COOP.SpawnMapEnd()
	for _, old in ipairs(ents.FindByClass("coop_mapend")) do old:Remove() end
	hg.NextMap = ""

	local cur = string.lower(game.GetMap())
	local spawn = MODE:GetStartPos(1)
	local exits = {}
	for _, trigger in ipairs(ents.FindByClass("trigger_changelevel")) do
		local dest = isstring(trigger.map) and trigger.map or ""
		if dest == "" then
			local ok, value = pcall(trigger.GetInternalVariable, trigger, "m_szMapName")
			if ok and isstring(value) then dest = value end
		end
		dest = string.lower(dest)
		if dest == "" or dest == cur then continue end
		local mins, maxs = trigger:WorldSpaceAABB()
		local center = (mins + maxs) / 2
		exits[#exits + 1] = {ent = trigger, map = dest, mins = mins, maxs = maxs, center = center, dist = spawn and spawn:Distance(center) or 0}
	end

	COOP.ExitMap = nil
	COOP.ExitDeadline = nil
	if #exits == 0 then
		-- the last map of a game (Dark Energy, Exit 17, T-Minus One): it ends with the credits instead
		if COOP.NextMapInCampaign(cur) then
			print("[LAMENT co-op] no level transition found on " .. cur .. " (use !coopskip to move on)")
		end
		return
	end

	local function Farthest(list)
		local best
		for _, exit in ipairs(list) do
			if not best or exit.dist > best.dist then best = exit end
		end
		return best
	end

	local index = COOP.MapIndex(cur)
	local wanted = COOP.NextMapInCampaign(cur)

	-- 1. the exit to the next map of the campaign
	local pick
	if wanted then
		local same = {}
		for _, exit in ipairs(exits) do
			if exit.map == wanted then same[#same + 1] = exit end
		end
		pick = Farthest(same)
	end
	-- 2. any exit that goes forward
	if not pick and index then
		local forward = {}
		for _, exit in ipairs(exits) do
			local exitIndex = COOP.MapIndex(exit.map)
			if exitIndex and exitIndex > index then forward[#forward + 1] = exit end
		end
		pick = Farthest(forward)
	end
	-- 3. the exit farthest from the start
	pick = pick or Farthest(exits)

	local dest = pick.map
	local destIndex = COOP.MapIndex(dest)
	if index and destIndex and destIndex <= index and wanted then
		-- this exit goes back to a map that was already played (Ravenholm, Highway 17, Episode Two):
		-- carry on to the next map of the campaign instead
		dest = wanted
	end

	local tdml = ents.Create("coop_mapend")
	tdml:SetPos(pick.center)
	tdml:SetAngles(pick.ent:GetAngles())
	tdml.min = pick.mins
	tdml.max = pick.maxs
	tdml.map = dest
	tdml:Spawn()
	tdml:Activate()

	COOP.ExitMap = dest
	print("[LAMENT co-op] exit: " .. pick.map .. " -> next map: " .. dest)
end

-- the first player through the exit starts the clock for everyone else (coop_mapend calls this)
function COOP.ExitReached(ply)
	if COOP.ExitDeadline or CurrentRound() ~= MODE then return end
	local wait = coop_exit_wait:GetInt()
	if wait <= 0 then return end

	-- nobody else left to wait for: the round end check moves on by itself
	local others = 0
	for _, other in player.Iterator() do
		if other ~= ply and other:Alive() and not other.CoopFinished and not ENEMY_SIDE[other.PlayerClassName] then others = others + 1 end
	end
	if others == 0 then return end

	COOP.ExitDeadline = CurTime() + wait
	Notify(nil, (IsValid(ply) and ply:Nick() or "Someone") .. " reached the exit. Everyone has " .. wait .. " seconds to get there.", "info")
	if wait > 15 then
		timer.Create("Coop_ExitWarn", wait - 10, 1, function()
			if CurrentRound() == MODE and COOP.ExitDeadline and not MODE.Transition then
				Notify(nil, "10 seconds until the level changes.", "info")
			end
		end)
	end
end

-- Freeman picks up the HEV suit (Kleiner's lab): he becomes Gordon with the suit. Nobody else can take it.
hook.Add("PlayerCanPickupItem", "Coop_HEVSuit", function(ply, item)
	if CurrentRound() ~= MODE or not IsValid(item) or item:GetClass() ~= "item_suit" then return end
	if ply.PlayerClassName ~= "Gordon" then return false end
	if ply:GetNetVar("HEVSuit") then return end
	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() or ply.PlayerClassName ~= "Gordon" then return end
		ply:SetPlayerClass("Gordon", {equipment = "suit"})
		MODE:GiveCoopRole(ply)
		Notify(nil, ply:Nick() .. " put on the HEV suit.", "gold")
	end)
end)

--\\ round flow
function MODE:Intermission()
    self.LootTimer = CurTime() + 2
    self.Prepared = true
    self.Transition = nil
    self.AfterEnd = nil
    self.EndReason = nil
    self.NextDest = nil
    self.Joined = {}
    self.WaitingForPlayers = nil
    hg.MapCompleted = false

    game.CleanUpMap()

    self.COOPPoints = zb.GetMapPoints("HMCD_COOP_SPAWN")

    -- the level exit: placed here as well as from PostCleanupMap, so it's there even if that hook ran
    -- before the round switched to co-op
    COOP.ExitDeadline = nil
    COOP.SpawnMapEnd()
    timer.Simple(2, function()
        if CurrentRound() == MODE and #ents.FindByClass("coop_mapend") == 0 then COOP.SpawnMapEnd() end
    end)

    for k, ply in player.Iterator() do
        ply.CoopFinished = nil
        ply.RTSUses = 0
        if ply:Team() == TEAM_SPECTATOR then continue end
        ply:SetupTeam(0)
    end

    net.Start("coop_start")
    net.Broadcast()
end

function MODE:CheckAlivePlayers()
end

function MODE:ZB_OnEntCreated( ent )
end

-- the round a map starts with: nobody is in yet. It used to end with the full ROUND CLEAR screen
-- (and the old co-op player list popping up) on every single map change.
function MODE:EndEmptyRound()
	zb:EndRound(true)
	zb.Roundscount = math.max((zb.Roundscount or 1) - 1, 0)

	-- the campaign starts at d1_trainstation_02 (the train ride is skipped)
	local start = COOP.SkipMaps and COOP.SkipMaps[string.lower(game.GetMap())]
	if start and COOP.Installed(start) then
		zb.END_TIME = CurTime() + 600
		self:ChangeLevelSoon(start, 3)
		return
	end

	-- give everyone coming over from the last map time to load in
	local wait = GetConVar("zb_dev"):GetBool() and 5 or coop_wait:GetInt()
	zb.END_TIME = CurTime() + wait
	SetGlobalVar("coop_first_round_timer", zb.END_TIME)
	self.WaitingForPlayers = true
	self.WaitStarted = CurTime()
end

-- starts the first round early once everybody from the last map (and everyone connected) is in
function MODE:CheckLoadedIn()
	if not self.WaitingForPlayers then return end
	if zb.ROUND_STATE ~= 3 or CurrentRound() ~= MODE then
		self.WaitingForPlayers = nil
		return
	end

	local expected = hg.CoopPersistence and hg.CoopPersistence.ExpectedPlayers and hg.CoopPersistence.ExpectedPlayers() or {}
	local present, loaded, total = {}, 0, 0
	for _, ply in player.Iterator() do
		if ply:IsBot() then continue end
		total = total + 1
		present[ply:SteamID()] = true
		if ply.CoopLoaded then loaded = loaded + 1 end
	end
	local missing = 0
	for sid in pairs(expected) do
		if not present[sid] then missing = missing + 1 end
	end

	SetGlobalInt("coop_loaded", loaded)
	SetGlobalInt("coop_expected", total + missing)

	if total > 0 and loaded >= total and missing == 0 and CurTime() >= (self.WaitStarted or 0) + 6 then
		local start = CurTime() + 4
		if zb.END_TIME and zb.END_TIME > start then
			zb.END_TIME = start
			SetGlobalVar("coop_first_round_timer", start)
		end
		self.WaitingForPlayers = nil
	end
end

timer.Create("Coop_WaitForPlayers", 1, 0, function()
	if MODE.WaitingForPlayers then MODE:CheckLoadedIn() end
end)

hook.Add("Player Activate", "Coop_LoadedIn", function(ply)
	ply.CoopLoaded = true
	if not CurrentRound or CurrentRound() ~= MODE then return end
	MODE:CheckLoadedIn()

	-- joined in the middle of a map: drop them in with the others
	if zb.ROUND_STATE == 1 and MODE.Prepared and not MODE.Transition then
		timer.Simple(3, function()
			if IsValid(ply) then MODE:SpawnLateJoiner(ply) end
		end)
	end
end)

function MODE:ShouldRoundEnd()
	if not self.Prepared then
		self:EndEmptyRound()
		return false
	end

	if self.Transition then return false end

	-- someone reached the exit and the time to follow them is up: everyone still out there comes along
	if hg.MapCompleted and COOP.ExitDeadline and CurTime() >= COOP.ExitDeadline then
		COOP.ExitDeadline = nil
		for _, ply in player.Iterator() do
			if not ply:Alive() or ENEMY_SIDE[ply.PlayerClassName] or ply.CoopFinished then continue end
			if hg.CoopPersistence and hg.CoopPersistence.SavePlayerData then hg.CoopPersistence.SavePlayerData(ply) end
			ply.CoopFinished = true
			ply:KillSilent()
		end
		return self:MapCompleted()
	end

    local lives = 0

    for _,ply in player.Iterator() do
        if not ply:Alive() then continue end
        if ENEMY_SIDE[ply.PlayerClassName] then continue end
        lives = lives + 1
    end

    if lives > 0 then return false end

    if hg.MapCompleted then
        return self:MapCompleted()
    end

    self.EndReason = "wiped"
    return true
end

-- everyone left alive made it to the exit
function MODE:MapCompleted()
	local cur = string.lower(game.GetMap())
	local dest = (hg.NextMap ~= "" and hg.NextMap) or COOP.ExitMap or COOP.NextMapInCampaign(cur)

	self.Transition = true
	hg.AddMapToTable(cur)
	if hg.CoopPersistence and hg.CoopPersistence.SaveAllPlayers then
		hg.CoopPersistence.SaveAllPlayers()
	end
	SaveKarma()

	if not COOP.Installed(dest) then
		-- the end of everything that's installed
		self.EndReason = "campaign"
		self.AfterEnd = "campaign_end"
		return true
	end

	self.NextDest = dest

	if not mapchange:GetBool() then
		-- auto changelevel is off: play the map again
		self.Transition = nil
		self.EndReason = "complete_stay"
		return true
	end

	if COOP.IsChapterBoundary(cur, dest) then
		COOP.SaveCampaign(dest)
		self.EndReason = "chapter"
		self.AfterEnd = "chapter_vote"
		return true
	end

	-- the middle of a chapter: straight on to the next map, no end of round screen
	zb:EndRound(true)
	zb.END_TIME = CurTime() + 600
	Notify(nil, "Moving on...", "info")
	self:ChangeLevelSoon(dest, 3)
	return false
end

function MODE:RoundStart()
	self.Joined = self.Joined or {}

	if self.Prepared then
		-- anyone who still has no role (spawned late, a class that failed) gets one now and again shortly
		pcall(self.EnsureRoles, self)
		timer.Create("Coop_EnsureRoles", 3, 1, function()
			if CurrentRound() == MODE and zb.ROUND_STATE == 1 then pcall(MODE.EnsureRoles, MODE) end
		end)
	end

    for _, ply in player.Iterator() do
        if ply:Alive() then self.Joined[ply:SteamID()] = true end

        if ply.PlayerClassName == "Gordon" then
            for k, ent in ipairs(ents.FindInSphere( ply:GetPos(), 512 )) do
                if RemoveGordonWeapons[ent:GetClass()] and not IsValid(ent:GetOwner()) then
                    SafeRemoveEntity(ent)
                end
            end
        else
            for k, v in ipairs(ply:GetWeapons()) do
                if v:GetClass() == "weapon_bugbait" then
                    ply:StripWeapon("weapon_bugbait")
                end

                if v:GetClass() == "weapon_physcannon" then
                    ply:StripWeapon("weapon_physcannon")
                end
            end
        end
    end
end

--\\ equipment
local clr_rebel, clr_medic, clr_grenadier, clr_bulldozer = Color(255, 155, 0), Color(190, 0, 0), Color(190, 90, 0), Color(120, 120, 130)
local clr_combine, clr_metrocop, clr_zombie = Color(0, 180, 180), Color(0, 100, 255), Color(100, 0, 0)

local SUBCLASS_ROLES = {
	medic = {"Medic", clr_medic},
	grenadier = {"Grenadier", clr_grenadier},
	bulldozer = {"Bulldozer", clr_bulldozer},
}

local function IsCitizenMap()
	return MODE:GetMapData(game.GetMap()).PlayerEqipment == "citizen"
end

-- the blue City 17 uniform (the refugee class wears the green-grey refugee one)
local function DressCitizen(ply)
	local female = ThatPlyIsFemale and ThatPlyIsFemale(ply)
	local sheet = female and "models/humans/female/group01/citizen_sheet" or "models/humans/male/group01/citizen_sheet"
	local slots = ply.GetSubMaterialSlots and ply:GetSubMaterialSlots() or {}
	for _, slot in ipairs(slots) do
		ply:SetSubMaterial(slot, sheet)
	end
	ply:SetNetVar("Accessories", "")
end

-- the role name shown on the HUD / intro, kept on the server too so it survives map changes
function MODE:GiveCoopRole(ply)
	local name, color
	local class = ply.PlayerClassName
	if class ~= "Gordon" and not ENEMY_SIDE[class] and IsCitizenMap() then
		ply.CoopRole = "Citizen"
		zb.GiveRole(ply, "Citizen", Color(90, 140, 230))
		return
	end
	if class == "Gordon" then
		name, color = "Freeman", clr_rebel
	elseif class == "Combine" then
		name, color = "Combine", clr_combine
	elseif class == "Metrocop" then
		name, color = "Metrocop", clr_metrocop
	elseif class == "headcrabzombie" then
		name, color = "Zombie", clr_zombie
	elseif ply.CoopSubClass and SUBCLASS_ROLES[ply.CoopSubClass] then
		name, color = SUBCLASS_ROLES[ply.CoopSubClass][1], SUBCLASS_ROLES[ply.CoopSubClass][2]
	elseif class == "Refugee" then
		name, color = "Refugee", clr_rebel
	else
		name, color = "Rebel", clr_rebel
	end
	ply.CoopRole = name
	zb.GiveRole(ply, name, color)
end

-- state = {hasGordon = bool, counts = {medic = n, ...}, limits = {medic = n, ...}}
function MODE:GiveDefaultEquipment(ply, playerClass, state)
	if not state.hasGordon and not ply:IsBot() then
		ply.CoopSubClass = nil
		ply.subClass = nil
		ply:SetPlayerClass("Gordon", {equipment = playerClass})
		state.hasGordon = true
		return
	end

	-- citizens (the first chapter): no medic / grenadier kits, nothing in their hands
	local sub
	if playerClass ~= "citizen" then
		for _, name in ipairs({"medic", "grenadier", "bulldozer"}) do
			if (state.counts[name] or 0) < (state.limits[name] or 0) then
				sub = name
				break
			end
		end
	end
	if sub then state.counts[sub] = (state.counts[sub] or 0) + 1 end

	ply.CoopSubClass = sub
	ply.subClass = sub

	if playerClass == "citizen" then
		ply:SetPlayerClass("Refugee", {bNoEquipment = true})
		DressCitizen(ply)
	elseif playerClass == "refugee" then
		ply:SetPlayerClass("Refugee")
	else
		ply:SetPlayerClass("Rebel")
	end
end

-- restores what the player had at the end of the last map, or gives the map's default kit
function MODE:EquipPlayer(ply, playerClass, state)
	local persistence = hg.CoopPersistence

	-- first chapter: everyone is a citizen with empty hands. The saved Freeman stays Freeman, but
	-- nothing carries over from the last map.
	if playerClass == "citizen" then
		local sid = ply:SteamID()
		local data = persistence and persistence.GetPlayerData and persistence.GetPlayerData(sid)
		if data and persistence.MarkPlayerRestored then persistence.MarkPlayerRestored(sid) end
		if data and (data.PlayerClass == "Gordon" or data.Role == "Freeman") and not state.hasGordon then
			ply.CoopSubClass = nil
			ply.subClass = nil
			ply:SetPlayerClass("Gordon", {equipment = "citizen"})
			state.hasGordon = true
		else
			self:GiveDefaultEquipment(ply, "citizen", state)
		end
		return
	end

	local inv = ply:GetNetVar("Inventory", {})
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
	inv["Weapons"]["hg_flashlight"] = true
	ply:SetNetVar("Inventory", inv)

	local restored, data
	if persistence and persistence.GetPlayerData and persistence.GetPlayerData(ply:SteamID()) then
		restored, data = persistence.RestorePlayerData(ply)
	end

	if restored and data then
		local class = data.PlayerClass or "Rebel"
		if class == "Gordon" or data.Role == "Freeman" then
			ply.CoopSubClass = nil
			ply.subClass = nil
			ply:SetPlayerClass("Gordon", {bRestored = true})
			state.hasGordon = true
		else
			-- someone who finished the last map as a possessed NPC comes back with the resistance
			if class ~= "Rebel" and class ~= "Refugee" then
				class = (playerClass == "refugee" or playerClass == "citizen") and "Refugee" or "Rebel"
			end
			local sub = SUBCLASS_ROLES[data.SubClass or ""] and data.SubClass or nil
			if sub then state.counts[sub] = (state.counts[sub] or 0) + 1 end
			ply.CoopSubClass = sub
			ply.subClass = sub
			ply:SetPlayerClass(class, {bNoEquipment = true})
		end
		persistence.MarkPlayerRestored(ply:SteamID())
	else
		self:GiveDefaultEquipment(ply, playerClass, state)
	end
end

-- nobody came back as Freeman (they died on the last map or didn't reconnect): promote someone
function MODE:PromoteFreeman(ply)
	ply.CoopSubClass = nil
	ply.subClass = nil
	if IsCitizenMap() then
		ply:SetPlayerClass("Gordon", {equipment = "citizen"})
		return
	end
	ply:SetPlayerClass("Gordon", {bRestored = true})
	if not ply:HasWeapon("weapon_hg_crowbar") and not ply:HasWeapon("weapon_hg_crowbar_gordon") then ply:Give("weapon_hg_crowbar") end
	if not ply:HasWeapon("weapon_hg_gravitygun") then ply:Give("weapon_hg_gravitygun") end
end

function MODE:FinishEquip(ply)
	self:GiveCoopRole(ply)
	local hands = hg.GetHandsWeaponClass and hg.GetHandsWeaponClass(ply) or "weapon_hands_sh"
	if IsCitizenMap() then
		-- citizens carry nothing
		for _, wep in ipairs(ply:GetWeapons()) do
			if IsValid(wep) and wep:GetClass() ~= hands then ply:StripWeapon(wep:GetClass()) end
		end
		ply:RemoveAllAmmo()
		if ply.PlayerClassName ~= "Gordon" then DressCitizen(ply) end
	end
	if not ply:HasWeapon(hands) then ply:Give(hands) end
	ply:SelectWeapon(hands)
end

-- who got which role (shows in the server console, handy when something looks off)
local function LogRoles(prefix)
	local parts = {}
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		parts[#parts + 1] = ply:Nick() .. "=" .. tostring(ply.CoopRole or ply.PlayerClassName or "none") .. (ply:Alive() and "" or "(dead)")
	end
	print("[LAMENT co-op] " .. prefix .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "nobody"))
end

local RESISTANCE = {Gordon = true, Rebel = true, Refugee = true}

-- safety net: anyone alive on our side without a co-op role gets one, and there is always a Freeman
function MODE:EnsureRoles()
	if self.Transition then return end
	local playerClass = self:GetMapData(game.GetMap()).PlayerEqipment
	local players, gordons = {}, {}
	for _, ply in player.Iterator() do
		if not ply:Alive() or ply:Team() == TEAM_SPECTATOR or ENEMY_SIDE[ply.PlayerClassName] or ply.CoopFinished then continue end
		players[#players + 1] = ply
		if ply.PlayerClassName == "Gordon" then gordons[#gordons + 1] = ply end
	end
	if #players == 0 then return end

	local state = self:NewEquipState(#players)
	state.hasGordon = #gordons > 0
	for _, ply in ipairs(players) do
		if ply.CoopSubClass then state.counts[ply.CoopSubClass] = (state.counts[ply.CoopSubClass] or 0) + 1 end
	end

	local fixed = 0
	for _, ply in ipairs(players) do
		if RESISTANCE[ply.PlayerClassName] then continue end
		fixed = fixed + 1
		local ok, err = pcall(self.GiveDefaultEquipment, self, ply, playerClass, state)
		if not ok then ErrorNoHalt("[LAMENT co-op] couldn't give " .. tostring(ply) .. " a role: " .. tostring(err) .. "\n") end
		pcall(self.FinishEquip, self, ply)
	end

	if not state.hasGordon then
		for _, ply in ipairs(players) do
			if not ply:IsBot() then
				fixed = fixed + 1
				pcall(self.PromoteFreeman, self, ply)
				pcall(self.FinishEquip, self, ply)
				break
			end
		end
	end

	if fixed > 0 then LogRoles("fixed " .. fixed .. " role(s)") end
end

function MODE:NewEquipState(playerCount)
	return {
		hasGordon = false,
		counts = {},
		limits = {
			medic = math.max(1, math.min(3, math.floor(playerCount / 5))),
			grenadier = math.max(1, math.min(3, math.floor(playerCount / 5))),
			bulldozer = 1,
		},
	}
end

function MODE:GiveEquipment()
    self.COOPPoints = zb.GetMapPoints("HMCD_COOP_SPAWN")
    timer.Simple(0, function()
        local players = {}
        for _, ply in player.Iterator() do
            if ply:Alive() and ply:Team() ~= TEAM_SPECTATOR then players[#players + 1] = ply end
        end
        table.Shuffle(players)

        -- players coming back from the last map go first, so the old Freeman keeps the role
        local persistence = hg.CoopPersistence
        local function HasSave(ply)
            return persistence and persistence.GetPlayerData and persistence.GetPlayerData(ply:SteamID()) and 1 or 0
        end
        local order = {}
        for i, ply in ipairs(players) do order[ply] = i end
        table.sort(players, function(a, b)
            local sa, sb = HasSave(a), HasSave(b)
            if sa ~= sb then return sa > sb end
            return order[a] < order[b]
        end)

        local playerClass = self:GetMapData(game.GetMap()).PlayerEqipment
        local state = self:NewEquipState(#players)

        for i, ply in ipairs(players) do
            if not IsValid(ply) or not ply:Alive() then continue end

            local pos = self:GetStartPos(i)
            if pos then self:PlaceSafely(ply, pos) end

            ply:SetSuppressPickupNotices(true)
            ply.noSound = true

            -- one broken loadout used to stop everyone after that player from getting anything
            local ok, err = pcall(self.EquipPlayer, self, ply, playerClass, state)
            if not ok then
                ErrorNoHalt("[LAMENT co-op] couldn't equip " .. tostring(ply) .. ": " .. tostring(err) .. "\n")
            end
        end

        -- still no Freeman (the saved one didn't make it): the first human gets the suit
        if not state.hasGordon then
            for _, ply in ipairs(players) do
                if IsValid(ply) and ply:Alive() and not ply:IsBot() then
                    local ok, err = pcall(self.PromoteFreeman, self, ply)
                    if not ok then ErrorNoHalt("[LAMENT co-op] couldn't make " .. tostring(ply) .. " Freeman: " .. tostring(err) .. "\n") end
                    state.hasGordon = true
                    break
                end
            end
        end

        for _, ply in ipairs(players) do
            if not IsValid(ply) or not ply:Alive() then continue end
            pcall(self.FinishEquip, self, ply)

            timer.Simple(0.1, function()
                if not IsValid(ply) then return end
                ply.noSound = false
                ply:SetSuppressPickupNotices(false)
            end)
        end

        LogRoles("roles")
    end)
end

-- someone who connected after the map started
function MODE:SpawnLateJoiner(ply)
	if zb.ROUND_STATE ~= 1 or self.Transition or not self.Prepared then return end
	if not IsValid(ply) or ply:Alive() or ply:Team() == TEAM_SPECTATOR then return end
	self.Joined = self.Joined or {}
	local sid = ply:SteamID()
	if self.Joined[sid] then return end -- reconnecting after dying doesn't bring you back
	self.Joined[sid] = true

	local anchor
	for _, other in player.Iterator() do
		if other ~= ply and other:Alive() and not ENEMY_SIDE[other.PlayerClassName] and not other.CoopFinished and not IsValid(other:GetVehicle()) then
			anchor = other
			break
		end
	end

	ply:SetTeam(0)
	ply:Spawn()
	if not ply:Alive() then return end
	ply:SetTeam(0)

	local base = IsValid(anchor) and anchor:GetPos() or self:GetStartPos(1)
	if base then self:PlaceSafely(ply, base) end

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	local hasGordon = false
	for _, other in player.Iterator() do
		if other ~= ply and other:Alive() and other.PlayerClassName == "Gordon" then hasGordon = true break end
	end
	local state = self:NewEquipState(player.GetCount())
	state.hasGordon = hasGordon
	for _, other in player.Iterator() do
		if other ~= ply and other:Alive() and other.CoopSubClass then
			state.counts[other.CoopSubClass] = (state.counts[other.CoopSubClass] or 0) + 1
		end
	end

	local ok, err = pcall(self.EquipPlayer, self, ply, self:GetMapData(game.GetMap()).PlayerEqipment, state)
	if not ok then ErrorNoHalt("[LAMENT co-op] couldn't equip late joiner " .. tostring(ply) .. ": " .. tostring(err) .. "\n") end
	pcall(self.FinishEquip, self, ply)

	timer.Simple(0.1, function()
		if not IsValid(ply) then return end
		ply.noSound = false
		ply:SetSuppressPickupNotices(false)
	end)

	Notify(ply, IsValid(anchor) and ("You joined up with " .. anchor:Nick() .. ".") or "You joined the fight.", "good")
end

function MODE:EndRound()
	timer.Remove("Coop_ExitWarn")
	COOP.ExitDeadline = nil
	timer.Remove("Coop_EnsureRoles")
	if not self.Prepared then return end

	local after = self.AfterEnd
	self.AfterEnd = nil

	if after == "chapter_vote" then
		-- hold the map: the vote decides where we go
		zb.END_TIME = CurTime() + 900
		local dest = self.NextDest
		AfterRealTime("Coop_ChapterVoteStart", 11, function()
			if CurrentRound() == MODE and MODE.Transition then COOP.StartChapterVote(dest) end
		end)
	elseif after == "campaign_end" then
		zb.END_TIME = CurTime() + 900
		COOP.ClearCampaignSave()
		AfterRealTime("Coop_CampaignOver", 12, function()
			Notify(nil, "That's everything. Back to Z-City.", "gold")
			if zb.StartRTV then zb.StartRTV(25, {excludeFeaturedModes = {coop = true}}) end
		end)
	end
end

function MODE:GetRoundEndText()
	if self.EndReason == "chapter" then
		local index = COOP.ChapterIndex(game.GetMap())
		local chapter = COOP.Chapters[index or 0]
		return "Chapter Complete" .. (chapter and (": " .. chapter.name) or ""), Color(80, 140, 255)
	elseif self.EndReason == "campaign" then
		return "The Campaign Is Over", Color(255, 170, 40)
	elseif self.EndReason == "complete_stay" then
		return "Map Complete", Color(80, 140, 255)
	elseif self.EndReason == "wiped" then
		return "Everyone Died", Color(220, 60, 60)
	end
end

function MODE:RoundThink()
end

-- nobody respawns by themselves mid-map (late joiners and possessions are spawned by the mode)
function MODE:CanSpawn()
	return false
end

function MODE:CanLaunch()
	return zb.GetMapLockedMode and zb.GetMapLockedMode() == "coop" or false
end

--\\ end of chapter vote: continue to the next chapter, or save and go back to Z-City
function COOP.StartChapterVote(dest)
	if not COOP.Installed(dest) then return end
	local duration = coop_vote_time:GetInt()
	local fromIndex = COOP.ChapterIndex(game.GetMap())
	local toIndex = COOP.ChapterIndex(dest)

	COOP.Vote = {
		dest = dest,
		ballots = {},
		endTime = CurTime() + duration,
		duration = duration,
	}

	net.Start("coop_chapter_vote")
		net.WriteString(dest)
		net.WriteUInt(fromIndex or 0, 8)
		net.WriteUInt(toIndex or 0, 8)
		net.WriteFloat(COOP.Vote.endTime)
		net.WriteFloat(duration)
	net.Broadcast()
	COOP.SendTally()

	timer.Create("Coop_ChapterVote", 0.5, 0, function()
		local vote = COOP.Vote
		if not vote or vote.done then timer.Remove("Coop_ChapterVote") return end

		local humans, voted = 0, 0
		for _, ply in ipairs(player.GetHumans()) do
			humans = humans + 1
			if vote.ballots[ply] then voted = voted + 1 end
		end
		if CurTime() >= vote.endTime or (humans > 0 and voted >= humans) then
			COOP.FinishChapterVote()
		end
	end)
end

function COOP.SendTally(target)
	local vote = COOP.Vote
	if not vote then return end
	local keepGoing, quit = 0, 0
	for ply, choice in pairs(vote.ballots) do
		if not IsValid(ply) then continue end
		if choice == COOP_VOTE_QUIT then quit = quit + 1 else keepGoing = keepGoing + 1 end
	end
	net.Start("coop_chapter_tally")
		net.WriteUInt(keepGoing, 8)
		net.WriteUInt(quit, 8)
		net.WriteUInt(math.min(#player.GetHumans(), 255), 8)
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

net.Receive("coop_chapter_ballot", function(len, ply)
	local vote = COOP.Vote
	if not vote or vote.done then return end
	if (ply.CoopBallotCD or 0) > CurTime() then return end
	ply.CoopBallotCD = CurTime() + 0.3

	local choice = net.ReadUInt(2)
	if choice ~= COOP_VOTE_CONTINUE and choice ~= COOP_VOTE_QUIT then return end
	vote.ballots[ply] = choice
	COOP.SendTally()
end)

function COOP.FinishChapterVote(forced)
	local vote = COOP.Vote
	if not vote or vote.done then return end
	vote.done = true
	timer.Remove("Coop_ChapterVote")

	local keepGoing, quit = 0, 0
	for ply, choice in pairs(vote.ballots) do
		if not IsValid(ply) then continue end
		if choice == COOP_VOTE_QUIT then quit = quit + 1 else keepGoing = keepGoing + 1 end
	end

	-- ties and no votes keep the campaign going
	local result = forced or (quit > keepGoing and COOP_VOTE_QUIT or COOP_VOTE_CONTINUE)

	net.Start("coop_chapter_result")
		net.WriteUInt(result, 2)
	net.Broadcast()

	if result == COOP_VOTE_CONTINUE then
		MODE:ChangeLevelSoon(vote.dest, 5)
	else
		-- the campaign was saved when the chapter ended; pick a Z-City map
		AfterRealTime("Coop_SaveAndQuit", 4, function()
			if zb.StartRTV then zb.StartRTV(25, {excludeFeaturedModes = {coop = true}}) end
		end)
	end
end

hook.Add("PlayerInitialSpawn", "Coop_ChapterVoteLateJoin", function(ply)
	timer.Simple(5, function()
		local vote = COOP.Vote
		if not IsValid(ply) or not vote or vote.done then return end
		net.Start("coop_chapter_vote")
			net.WriteString(vote.dest)
			net.WriteUInt(COOP.ChapterIndex(game.GetMap()) or 0, 8)
			net.WriteUInt(COOP.ChapterIndex(vote.dest) or 0, 8)
			net.WriteFloat(vote.endTime)
			net.WriteFloat(vote.duration)
		net.Send(ply)
		COOP.SendTally(ply)
	end)
end)

--\\ the last map of a game ends with the credits, not a changelevel
function COOP.CampaignFinale()
	if COOP.FinaleStarted or CurrentRound() ~= MODE or zb.ROUND_STATE ~= 1 then return end
	COOP.FinaleStarted = true

	hg.NextMap = COOP.NextMapInCampaign(game.GetMap()) or ""
	hg.MapCompleted = true

	-- let the ending play out for a bit, then wrap the map up
	AfterRealTime("Coop_Finale", 20, function()
		if CurrentRound() ~= MODE or zb.ROUND_STATE ~= 1 then return end
		for _, ply in player.Iterator() do
			if ply:Alive() and not ENEMY_SIDE[ply.PlayerClassName] then
				if hg.CoopPersistence and hg.CoopPersistence.SavePlayerData then hg.CoopPersistence.SavePlayerData(ply) end
				ply.CoopFinished = true
				ply:KillSilent()
			end
		end
	end)
end

hook.Add("AcceptInput", "Coop_MapScripts", function(ent, input, activator, caller, value)
	if not CurrentRound or CurrentRound() ~= MODE then return end
	local class = ent:GetClass()
	input = string.lower(input or "")

	-- some map scripts send console commands to clients (disconnect, main menu, map): never in co-op
	if class == "point_clientcommand" and input == "command" then
		local cmd = string.lower(value or "")
		for _, bad in ipairs({"disconnect", "startupmenu", "quit", "map ", "changelevel", "killserver"}) do
			if string.find(cmd, bad, 1, true) then return true end
		end
		return
	end

	if class == "env_credits" and input == "rolloutrocredits" then
		COOP.CampaignFinale()
		return
	end

	if class == "game_end" and input == "endgame" then
		COOP.CampaignFinale()
		return true
	end
end)

--\\ admin commands
COMMANDS.coopskip = {function(ply)
	if CurrentRound() ~= MODE then ply:ChatPrint("Not in co-op.") return end
	local dest = COOP.ExitMap or COOP.NextMapInCampaign(game.GetMap())
	if not COOP.Installed(dest) then ply:ChatPrint("No next map.") return end
	hg.NextMap = dest
	hg.MapCompleted = true
	for _, other in player.Iterator() do
		if other:Alive() and not ENEMY_SIDE[other.PlayerClassName] then
			if hg.CoopPersistence and hg.CoopPersistence.SavePlayerData then hg.CoopPersistence.SavePlayerData(other) end
			other.CoopFinished = true
			other:KillSilent()
		end
	end
	ply:ChatPrint("Skipping to " .. dest)
end, 1, "skip to the next co-op map"}

COMMANDS.coopchapter = {function(ply, args)
	local index = tonumber(args[1] or "")
	local map = index and COOP.ChapterStartMap(index)
	if not map then
		ply:ChatPrint("Usage: !coopchapter <1-" .. #COOP.Chapters .. ">")
		return
	end
	ply:ChatPrint("Changing to " .. COOP.ChapterLongTitle(index))
	RunConsoleCommand("changelevel", map)
end, 1, "start a co-op chapter"}

COMMANDS.coopcontinue = {function(ply)
	if not COOP.Vote or COOP.Vote.done then ply:ChatPrint("No chapter vote running.") return end
	COOP.FinishChapterVote(COOP_VOTE_CONTINUE)
end, 1, "end the chapter vote: continue"}

COMMANDS.coopquit = {function(ply)
	if not COOP.Vote or COOP.Vote.done then ply:ChatPrint("No chapter vote running.") return end
	COOP.FinishChapterVote(COOP_VOTE_QUIT)
end, 1, "end the chapter vote: save and quit"}

COMMANDS.coopresetsave = {function(ply)
	COOP.ClearCampaignSave()
	ply:ChatPrint("The saved co-op campaign was cleared.")
end, 1, "clear the saved co-op campaign"}

--\\ RTV: the FEATURED row offers to continue the saved campaign (or start one)
function MODE:GetFeaturedMaps(currentMap)
	if zb.GetMapLockedMode and zb.GetMapLockedMode(currentMap) == "coop" then return {} end

	local save = COOP.LoadCampaignSave and COOP.LoadCampaignSave()
	if save and COOP.Installed(save.map) then
		local index = COOP.ChapterIndex(save.map)
		local players = table.Count(save.players or {})
		local ago = save.saved and os.time() - save.saved or nil
		local when = ""
		if ago then
			if ago < 3600 then when = math.max(1, math.floor(ago / 60)) .. " min ago"
			elseif ago < 86400 then when = math.floor(ago / 3600) .. " h ago"
			else when = math.floor(ago / 86400) .. " days ago" end
		end
		return {{
			map = save.map,
			mode = "coop",
			name = "HL2 Co-op: " .. ((COOP.Chapters[index or 0] or {}).name or save.map),
			sub = "CONTINUE · " .. COOP.ChapterTitle(index),
			desc = "Pick up the saved campaign" .. (players > 0 and (" (" .. players .. " player" .. (players == 1 and "" or "s") .. "' gear saved)") or "") .. (when ~= "" and (", saved " .. when) or "") .. ". Plays chapter by chapter, with a vote to continue or quit after each one.",
			color = {255, 150, 30},
		}}
	end

	local first = COOP.FirstChapter or 1
	local start = COOP.ChapterStartMap(first)
	if start then
		return {{
			map = start,
			mode = "coop",
			name = "HL2 Co-op: " .. ((COOP.Chapters[first] or {}).name or start),
			sub = "NEW CAMPAIGN · " .. COOP.ChapterTitle(first),
			desc = "Play Half-Life 2 together, chapter by chapter. After each chapter you vote to keep going or save and come back to Z-City.",
			color = {255, 150, 30},
		}}
	end

	return {}
end

--\\ NPC possession (dead players take over a friendly NPC)
local friendlyNPCClasses = {
    ["npc_citizen"] = true,
}

local combineNPCClasses = {
    ["npc_combine_s"] = true,
    ["npc_metropolice"] = true,
}

local zombieNPCClasses = {
    ["npc_zombie"] = true,
}

local zb_coop_maxpossesses = ConVarExists("zb_coop_maxpossesses") and GetConVar("zb_coop_maxpossesses") or CreateConVar("zb_coop_maxpossesses",3,FCVAR_SERVER_CAN_EXECUTE,"Max NPC possession amount in Half-Life 2 CO-OP round",1,100)

local function CanUseNPCClass(npcClass)
	if friendlyNPCClasses[npcClass] then return true end
	if coop_rts_cmb:GetBool() and combineNPCClasses[npcClass] then return true end
	if coop_rts_zmb:GetBool() and zombieNPCClasses[npcClass] then return true end
	return false
end

local function CanPossessNPC(ply, npc)
    if not IsValid(ply) or not IsValid(npc) then return false end
    if ply:Alive() then return false end
    if CurrentRound() ~= MODE or zb.ROUND_STATE ~= 1 or MODE.Transition then return false end
    if not coop_rts:GetBool() then return false end
    if ply.CoopFinished then return false end -- already through the exit
    if (ply.RTSUses or 0) >= zb_coop_maxpossesses:GetInt() and not ply:IsAdmin() then return false end

    return CanUseNPCClass(npc:GetClass())
end

local function GetNPCWeapon(npc)
    if not IsValid(npc) then return nil end

    local weapon = npc:GetActiveWeapon()
    if IsValid(weapon) then
        return weapon:GetClass()
    end

    return nil
end

local function PossessNPC(ply, npc)
    if not CanPossessNPC(ply, npc) then return false end

    local npcPos = npc:GetPos()
    local npcAngles = npc:GetAngles()
    local npcWeapon = GetNPCWeapon(npc)
    local npcHealth = npc:Health()
    local npcClass = npc:GetClass()
    local isCombine = combineNPCClasses[npcClass]
	local isZombie = zombieNPCClasses[npcClass]

    local playerClass = MODE:GetMapData(game.GetMap()).PlayerEqipment

    npc:Remove()

    ply:SetTeam(0)
    ply:Spawn()
    ply:SetPos(npcPos)
    ply:SetEyeAngles(Angle(0, npcAngles.y, 0))
    ply:SetHealth(math.max(npcHealth, 50))

    ply.RTSUses = (ply.RTSUses or 0) + 1

    timer.Simple(0, function()
        if not IsValid(ply) then return end

        ply:SetSuppressPickupNotices(true)
        ply.noSound = true

        local inv = ply:GetNetVar("Inventory")
        if inv then
            inv["Weapons"] = inv["Weapons"] or {}
            inv["Weapons"]["hg_sling"] = true
            inv["Weapons"]["hg_flashlight"] = true
            ply:SetNetVar("Inventory", inv)
        end

        ply.CoopSubClass = nil
        ply.subClass = nil

        -- zombies are checked first: they used to be turned into rebels on every rebel map
        if isZombie then
            ply:SetPlayerClass("headcrabzombie")
            zb.GiveRole(ply, "Zombie", clr_zombie)
        elseif isCombine then
            if npcClass == "npc_combine_s" then
                ply:SetPlayerClass("Combine")
                zb.GiveRole(ply, "Combine", clr_combine)
            else
                ply:SetPlayerClass("Metrocop")
                zb.GiveRole(ply, "Metrocop", clr_metrocop)
            end
        elseif playerClass == "refugee" or playerClass == "citizen" then
            ply:SetPlayerClass("Refugee", {bNoEquipment = playerClass == "citizen"})
            zb.GiveRole(ply, "Refugee", clr_rebel)
        else
            ply:SetPlayerClass("Rebel")
            zb.GiveRole(ply, "Rebel", clr_rebel)
        end
        ply.CoopRole = nil

        ply:Give("weapon_hands_sh")

        if npcWeapon and not isZombie then
            local wep = ply:Give(npcWeapon)
            if IsValid(wep) then
                ply:SelectWeapon(npcWeapon)
            end
        end

        timer.Simple(0.1, function()
            if IsValid(ply) then
                ply.noSound = false
                ply:SetSuppressPickupNotices(false)
            end
        end)
    end)

    return true
end

hook.Add("PlayerButtonDown", "Coop_Possess", function(ply, button)
    if button ~= KEY_E then return end
    if not CurrentRound or CurrentRound() ~= MODE then return end
    if not coop_rts:GetBool() then return end
    if ply:Alive() or ply.CoopFinished then return end
    if (ply.RTSUses or 0) >= zb_coop_maxpossesses:GetInt() and not ply:IsAdmin() then return end

    local observeTarget = ply:GetObserverTarget()
    local searchPos

    if IsValid(observeTarget) then
        searchPos = observeTarget:GetPos()
    else
        searchPos = ply:GetPos()
    end

    local nearestNPC = nil
    local nearestDist = 300

    for _, ent in ipairs(ents.FindInSphere(searchPos, nearestDist)) do
        if IsValid(ent) and ent:IsNPC() and CanUseNPCClass(ent:GetClass()) then
            local dist = ent:GetPos():Distance(searchPos)
            if dist < nearestDist then
                nearestDist = dist
                nearestNPC = ent
            end
        end
    end

    if IsValid(nearestNPC) then
        PossessNPC(ply, nearestNPC)
    end
end)

hook.Add("ZB_StartRound", "RTSoff", function()
    if CurrentRound() ~= MODE then return end

    for _, ply in player.Iterator() do
        ply.RTSUses = 0
    end
end)

hook.Add("PostCleanupMap", "RTScleanup", function()
    if CurrentRound() ~= MODE then return end

    for _, ply in player.Iterator() do
        ply.RTSUses = 0
    end
end)

hook.Add("OnEntityCreated", "CoopAlyxWeapon", function(ent)
    if CurrentRound() ~= MODE then return end

    timer.Simple(0, function()
        if not IsValid(ent) then return end
        if ent:GetClass() ~= "npc_alyx" then return end

        timer.Simple(0.1, function()
            if not IsValid(ent) then return end

            local currentWeapon = ent:GetActiveWeapon()
            if IsValid(currentWeapon) then
                currentWeapon:Remove()
            end

            ent:Give("weapon_pl15")
        end)
    end)
end)

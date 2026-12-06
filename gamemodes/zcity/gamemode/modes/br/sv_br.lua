local MODE = MODE
local BR = hg.BR

util.AddNetworkString("br_state")
util.AddNetworkString("br_plane")
util.AddNetworkString("br_zone")
util.AddNetworkString("br_drop")
util.AddNetworkString("br_placed")
util.AddNetworkString("br_supply")
util.AddNetworkString("br_notify")
util.AddNetworkString("br_pick")
util.AddNetworkString("br_picks")
util.AddNetworkString("br_field_burst")

local cv_pretime = CreateConVar("lament_br_pretime", "20", FCVAR_ARCHIVE, "Danger Zone: seconds players get to pick where they spawn", 8, 90)
local cv_zone = CreateConVar("lament_br_zonespeed", "1", FCVAR_ARCHIVE, "Danger Zone: zone timing multiplier (lower = shorter rounds)", 0.25, 4)
local cv_loot = CreateConVar("lament_br_loot", "1", FCVAR_ARCHIVE, "Danger Zone: how much loot gets placed around the map", 0.25, 4)
local cv_supply = CreateConVar("lament_br_supplydrops", "1", FCVAR_ARCHIVE, "Danger Zone: supply drops during the match", 0, 1)
local cv_crates = CreateConVar("lament_br_crates", "70", FCVAR_ARCHIVE, "Danger Zone: percent of loot spots that are a crate (weapons, armor, medical, ammo inside) instead of a single item on the floor", 0, 100)


--\\ the plane: the real iw9_veh_blima (Glide // Blackhawk) flown along the route. Nobody can get in,
-- hurt it or bump into it; the riders are carried inside by the parachute code. Without Glide or the
-- Blackhawk installed, clients draw the model themselves (or a plain shape).
function BR.RemoveHeli()
	hook.Remove("Tick", "LAMENT_BR_Heli")
	if IsValid(BR.Heli) then BR.Heli:Remove() end
	BR.Heli = nil
	SetGlobalEntity("BR_Heli", NULL)
end

function BR.SpawnHeli(plane)
	BR.RemoveHeli()
	if not plane or not scripted_ents.GetStored(BR.HeliClass) then return end
	local ok, heli = pcall(ents.Create, BR.HeliClass)
	if not ok or not IsValid(heli) then return end

	local function Place()
		local now = CurTime()
		local pos = BR.PlanePos(plane, math.Clamp(now, plane.t0, plane.t0 + plane.dur + 6))
		return pos + Vector(0, 0, 20), Angle(4, plane.dir:Angle().y, 0)
	end
	local pos, ang = Place()
	heli:SetPos(pos)
	heli:SetAngles(ang)
	heli.BRHeli = true
	local spawned = pcall(function()
		heli:Spawn()
		heli:Activate()
	end)
	if not spawned or not IsValid(heli) then
		if IsValid(heli) then heli:Remove() end
		return
	end
	local phys = heli:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	heli:SetNotSolid(true)
	pcall(function() if heli.TurnOn then heli:TurnOn() end end)
	BR.Heli = heli
	SetGlobalEntity("BR_Heli", heli)

	local doorsOpen = false
	hook.Add("Tick", "LAMENT_BR_Heli", function()
		if not IsValid(heli) or BR.Plane ~= plane or CurTime() > plane.t0 + plane.dur + 6 then
			BR.RemoveHeli()
			return
		end
		local p, a = Place()
		heli:SetPos(p)
		heli:SetAngles(a)
		heli:SetNotSolid(true)
		local ph = heli:GetPhysicsObject()
		if IsValid(ph) then ph:EnableMotion(false) end
		-- rotors at full speed
		pcall(function()
			if heli.SetEngineState then heli:SetEngineState(2) end
			if heli.SetPower then heli:SetPower(1) end
		end)
		if not doorsOpen and CurTime() >= plane.t0 then
			doorsOpen = true
			pcall(function() if heli.OpenDoors then heli:OpenDoors() end end)
		end
	end)
	return heli
end

local function IsHeli(ent)
	return IsValid(ent) and (ent.BRHeli or (IsValid(ent:GetParent()) and ent:GetParent().BRHeli))
end
hook.Add("EntityTakeDamage", "LAMENT_BR_Heli", function(ent) if IsHeli(ent) then return true end end)
hook.Add("PlayerUse", "LAMENT_BR_Heli", function(ply, ent) if IsHeli(ent) then return false end end)
hook.Add("CanPlayerEnterVehicle", "LAMENT_BR_Heli", function(ply, veh) if IsHeli(veh) then return false end end)

-- loot containers placed on the map (and the ones we put down) open with the Danger Zone loot table
MODE.Lootables = setmetatable({}, {__index = function(tbl, key)
	return isstring(key) and rawget(tbl, string.lower(key)) or nil
end})
for model in pairs(hg.loot_boxes or {}) do
	MODE.Lootables[model] = true
end

local COLORS = {
	white = Color(235, 235, 235),
	gold = Color(235, 200, 70),
	red = Color(220, 60, 60),
	gas = Color(175, 205, 70),
}

local function Notify(target, msg, colorName)
	net.Start("br_notify")
		net.WriteString(msg)
		net.WriteColor(COLORS[colorName or "white"] or COLORS.white, false)
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

local function Participants()
	local list = {}
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then list[#list + 1] = ply end
	end
	return list
end

local function Character(ply)
	local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)
	return IsValid(ent) and ent or ply
end

local function IsBRRound()
	return CurrentRound() == MODE
end

--\\ map analysis: where can people land, how big is the play area
local BAD_TEX = {
	["TOOLS/TOOLSNODRAW"] = true,
	["TOOLS/TOOLSSKYBOX"] = true,
	["TOOLS/TOOLSINVISIBLE"] = true,
	["TOOLS/TOOLSPLAYERCLIP"] = true,
	["TOOLS/TOOLSBLACK"] = true,
}

local function InWater(pos)
	return bit.band(util.PointContents(pos), CONTENTS_WATER) ~= 0
end

local function GroundAt(pos, mask)
	local tr = util.TraceLine({start = pos + Vector(0, 0, 48), endpos = pos - Vector(0, 0, 320), mask = mask or MASK_PLAYERSOLID_BRUSHONLY})
	if not tr.Hit or tr.HitSky or tr.StartSolid or tr.HitNormal.z < 0.6 then return end
	if BAD_TEX[string.upper(tr.HitTexture or "")] then return end
	if InWater(tr.HitPos + Vector(0, 0, 8)) then return end
	return tr.HitPos
end

-- height of the sky over a spot (nil when something other than sky is overhead)
local function SkyAbove(pos)
	local tr = util.TraceLine({start = pos + Vector(0, 0, 40), endpos = pos + Vector(0, 0, 32768), mask = MASK_SOLID_BRUSHONLY})
	if tr.HitSky then return tr.HitPos.z end
	if not tr.Hit then return pos.z + 4096 end
end

-- Danger Zone maps keep their loot spots as point_dz_weaponspawn / point_dz_itemspawn. GMod doesn't
-- create those entities, so read them straight out of the map's entity lump.
-- where lump `index` of an open .bsp is: offset, length. Most maps store {offset, length, version},
-- L4D2-style maps {version, offset, length}
local function LumpAt(f, index)
	f:Seek(8 + index * 16)
	local a, b, c = f:ReadLong(), f:ReadLong(), f:ReadLong()
	local size = f:Size()
	local function fits(o, l) return o and l and o >= 1036 and l > 0 and l < 33554432 and o + l <= size end
	if fits(a, b) then return a, b elseif fits(b, c) then return b, c end
end

local function ReadEntityLump()
	local f = file.Open("maps/" .. game.GetMap() .. ".bsp", "rb", "GAME")
	if not f then return end
	local ok, data = pcall(function()
		if f:Read(4) ~= "VBSP" then return end
		local ofs, len = LumpAt(f, 0)
		if not ofs then return end
		f:Seek(ofs)
		return f:Read(len)
	end)
	f:Close()
	if ok and isstring(data) and string.sub(data, 1, 4) ~= "LZMA" then return data end
end

-- the bounds of brush model *n (the models lump: 48 bytes each, mins then maxs)
local function BrushModelBounds(n)
	local f = file.Open("maps/" .. game.GetMap() .. ".bsp", "rb", "GAME")
	if not f then return end
	local ok, mins, maxs = pcall(function()
		if f:Read(4) ~= "VBSP" then return end
		local ofs, len = LumpAt(f, 14)
		if not ofs or (n + 1) * 48 > len then return end
		f:Seek(ofs + n * 48)
		local a = Vector(f:ReadFloat(), f:ReadFloat(), f:ReadFloat())
		local b = Vector(f:ReadFloat(), f:ReadFloat(), f:ReadFloat())
		return a, b
	end)
	f:Close()
	if ok and mins then return mins, maxs end
end

function BR.ParseMapSpawns()
	if BR.MapSpawns and BR.MapSpawns.map == game.GetMap() then return BR.MapSpawns end
	local out = {map = game.GetMap(), weapon = {}, item = {}}
	local data = ReadEntityLump()
	if data then
		for block in string.gmatch(data, "%b{}") do
			local class = string.match(block, '"classname"%s+"([^"]*)"')
			local kind = (class == "point_dz_weaponspawn" and "weapon") or (class == "point_dz_itemspawn" and "item") or nil
			if kind then
				local x, y, z = string.match(block, '"origin"%s+"([%-%d%.eE]+)%s+([%-%d%.eE]+)%s+([%-%d%.eE]+)"')
				x, y, z = tonumber(x), tonumber(y), tonumber(z)
				if x and y and z then table.insert(out[kind], Vector(x, y, z)) end
			end
		end
	end
	BR.MapSpawns = out
	return out
end

--\\ the overview pictures for blacksite and county (materials/lament/dangerzone/). Each covers the
-- map's play area (its trigger_survival_playarea), or the whole 20480 unit Danger Zone world if the map
-- has none. Admins can line a picture up with !dzmap if it's off.
local MAP_IMAGES = {"blacksite", "county"}
local CAL_FILE = "lament_dz_mapcal.json"

local function LoadCalibration()
	local tab = util.JSONToTable(file.Read(CAL_FILE, "DATA") or "") or {}
	return tab[game.GetMap()] or {}
end

local function SaveCalibration(cal)
	local tab = util.JSONToTable(file.Read(CAL_FILE, "DATA") or "") or {}
	tab[game.GetMap()] = cal
	file.Write(CAL_FILE, util.TableToJSON(tab, true))
	BR.ImageArea = nil
end

local function PlayArea()
	local data = ReadEntityLump()
	if not data then return end
	for block in string.gmatch(data, "%b{}") do
		if string.match(block, '"classname"%s+"([^"]*)"') ~= "trigger_survival_playarea" then continue end
		local n = tonumber(string.match(block, '"model"%s+"%*(%d+)"') or "")
		local mins, maxs
		if n then mins, maxs = BrushModelBounds(n) end
		if mins and maxs then
			local ox, oy = string.match(block, '"origin"%s+"([%-%d%.eE]+)%s+([%-%d%.eE]+)')
			local off = Vector(tonumber(ox) or 0, tonumber(oy) or 0, 0)
			return mins + off, maxs + off
		end
	end
end

function BR.MapImage()
	local map = string.lower(game.GetMap())
	if BR.ImageArea and BR.ImageArea.map == map then return BR.ImageArea.image end
	local key
	for _, name in ipairs(MAP_IMAGES) do
		if string.find(map, name, 1, true) then key = name break end
	end
	local image
	if key then
		local cal = LoadCalibration()
		local cx, cy, side = 0, 0, 20480
		local mins, maxs
		if cal.mode ~= "world" then mins, maxs = PlayArea() end
		if mins then
			cx, cy = (mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2
			side = math.max(maxs.x - mins.x, maxs.y - mins.y)
		end
		side = side * (tonumber(cal.scale) or 1)
		cx, cy = cx + (tonumber(cal.dx) or 0), cy + (tonumber(cal.dy) or 0)
		image = {key = key, minX = cx - side / 2, minY = cy - side / 2, side = side, playArea = mins ~= nil}
		print(string.format("[LAMENT Danger Zone] map picture %s: centre %d %d, %d units across (%s)", key, cx, cy, side, mins and "play area" or "whole world"))
	end
	BR.ImageArea = {map = map, image = image}
	return image
end

local SPAWN_CLASSES = {
	"info_player_start", "info_player_deathmatch", "info_player_terrorist", "info_player_counterterrorist",
	"info_player_combine", "info_player_rebel", "gmod_player_start", "info_player_teamspawn",
}

function BR.Analyze()
	local map = game.GetMap()
	if BR.Info and BR.Info.map == map then return BR.Info end

	local raw = {}
	local function add(pos)
		if isvector(pos) then raw[#raw + 1] = pos end
	end

	local areas = navmesh.GetAllNavAreas() or {}
	if #areas > 3500 then table.Shuffle(areas) end
	local navCount = 0
	for _, area in ipairs(areas) do
		if navCount >= 3500 then break end
		if area:IsUnderwater() or area:GetSizeX() < 32 or area:GetSizeY() < 32 then continue end
		add(area:GetCenter())
		navCount = navCount + 1
	end

	local spawns = BR.ParseMapSpawns()
	for i, pos in ipairs(spawns.weapon) do if i <= 800 then add(pos) end end
	for i, pos in ipairs(spawns.item) do if i <= 800 then add(pos) end end

	for _, class in ipairs(SPAWN_CLASSES) do
		for _, ent in ipairs(ents.FindByClass(class)) do add(ent:GetPos()) end
	end
	for i, point in ipairs(zb.GetMapPoints and zb.GetMapPoints("RandomSpawns") or {}) do
		if i > 1500 then break end
		add(point.pos)
	end

	local candidates = {}
	local function addCandidate(pos)
		local ground = GroundAt(pos)
		if not ground then return end
		local skyZ = SkyAbove(ground)
		candidates[#candidates + 1] = {pos = ground, outdoor = skyZ ~= nil and (skyZ - ground.z) > 600, skyZ = skyZ}
	end
	for _, pos in ipairs(raw) do addCandidate(pos) end

	-- barely anything to go on (no navmesh, few spawns): drop traces from the sky over the whole map
	if #candidates < 30 then
		local world = game.GetWorld()
		local wmins = world:GetInternalVariable("m_WorldMins")
		local wmaxs = world:GetInternalVariable("m_WorldMaxs")
		if isvector(wmins) and isvector(wmaxs) then
			local steps = 40
			for ix = 0, steps do
				for iy = 0, steps do
					local x = Lerp(ix / steps, wmins.x, wmaxs.x)
					local y = Lerp(iy / steps, wmins.y, wmaxs.y)
					local start = Vector(x, y, wmaxs.z - 2)
					local tr = util.TraceLine({start = start, endpos = Vector(x, y, wmins.z), mask = MASK_PLAYERSOLID_BRUSHONLY})
					if tr.StartSolid and tr.FractionLeftSolid and tr.FractionLeftSolid < 1 then
						local inside = start + (Vector(x, y, wmins.z) - start) * tr.FractionLeftSolid + Vector(0, 0, -4)
						tr = util.TraceLine({start = inside, endpos = Vector(x, y, wmins.z), mask = MASK_PLAYERSOLID_BRUSHONLY})
					end
					if tr.Hit and not tr.HitSky and not tr.StartSolid then addCandidate(tr.HitPos) end
				end
			end
		end
	end
	print("[LAMENT Danger Zone] " .. game.GetMap() .. ": " .. #candidates .. " landing spots (" .. navCount .. " nav areas, " .. #spawns.weapon .. " + " .. #spawns.item .. " Danger Zone loot spots)")
	if #candidates == 0 then return end

	-- play area: ignore the odd stray spot far outside it
	local xs, ys = {}, {}
	for i, c in ipairs(candidates) do
		xs[i], ys[i] = c.pos.x, c.pos.y
	end
	table.sort(xs)
	table.sort(ys)
	local trim = #xs > 200 and math.floor(#xs * 0.01) or 0
	local minX, maxX = xs[1 + trim], xs[#xs - trim]
	local minY, maxY = ys[1 + trim], ys[#ys - trim]
	local side = math.max(maxX - minX, maxY - minY, 1024) * 1.08
	local cx, cy = (minX + maxX) / 2, (minY + maxY) / 2
	local grid = BR.MakeGrid(cx - side / 2, cy - side / 2, side)

	local hexes, validList, spots = {}, {}, {}
	local maxSky, minZ, maxZ
	for _, c in ipairs(candidates) do
		local id = BR.HexAt(grid, c.pos.x, c.pos.y)
		if not id then continue end
		local hex = hexes[id] or {all = {}, outdoor = {}}
		hexes[id] = hex
		hex.all[#hex.all + 1] = c
		if c.outdoor then
			hex.outdoor[#hex.outdoor + 1] = c
			maxSky = math.max(maxSky or c.skyZ, c.skyZ)
		end
		minZ = math.min(minZ or c.pos.z, c.pos.z)
		maxZ = math.max(maxZ or c.pos.z, c.pos.z)
	end
	for id, hex in pairs(hexes) do
		if #hex.outdoor > 0 or #hex.all >= 2 then
			validList[#validList + 1] = id
			for _, c in ipairs(hex.all) do spots[#spots + 1] = c end
		else
			hexes[id] = nil
		end
	end
	table.sort(validList)
	if #validList == 0 then return end

	local info = {
		map = map,
		grid = grid,
		hexes = hexes,
		validList = validList,
		spots = spots, -- every landable spot inside a valid hex
		spawns = spawns,
		-- the overview camera sits just above the sky, outside the level, so the whole map renders
		camZ = maxSky and (maxSky + 256) or ((maxZ or 0) + 4096),
		floorZ = (minZ or 0) - 512,
		navCount = navCount,
	}
	BR.Info = info
	return info
end

--\\ loot. Mostly guns and medical, with misc (melee, grenades, attachments, food) as the rarer part.
local AMMO_POOL = {{1, "*ammo*"}}
local ATTACH_POOL = {{3, "*sight*"}, {2, "*attachments*"}}
local EXTRA_MISC = {{4, "weapon_bigconsumable"}, {4, "weapon_smallconsumable"}, {2, "weapon_walkie_talkie"}}

-- percent of the rolls each category gets, per kind of spot
local RECIPES = {
	any = {guns = 40, medical = 27, ammo = 13, armor = 12, misc = 8},
	weapon = {guns = 63, medical = 8, ammo = 15, armor = 8, misc = 6}, -- the map's weapon spots
	item = {guns = 8, medical = 48, ammo = 15, armor = 18, misc = 11}, -- the map's item spots
}
local GUN_SPLIT = {{"Sidearms", 30}, {"SMGs", 24}, {"Shotguns", 18}, {"AssaultRifles", 18}, {"Marksman", 7}, {"LMG", 3}}
local ARMOR_SPLIT = {{"ArmorLight", 70}, {"ArmorMedium", 26}, {"ArmorHeavy", 4}}

local function Canonical(class)
	return hg.CanonicalWeaponClass and hg.CanonicalWeaponClass(class) or class
end

local function LootExists(class)
	if not isstring(class) or class == "" then return false end
	if string.sub(class, 1, 1) == "*" then return true end
	if hg.LootBlacklist and hg.LootBlacklist[class] then return false end
	return weapons.GetStored(class) ~= nil or scripted_ents.GetStored(class) ~= nil
end

local function AddPool(dest, pool, share)
	if not istable(pool) or share <= 0 then return end
	local valid, total = {}, 0
	for _, entry in ipairs(pool) do
		local class = Canonical(entry[2])
		if entry[1] > 0 and LootExists(class) then
			valid[#valid + 1] = {entry[1], class}
			total = total + entry[1]
		end
	end
	if total <= 0 then return end
	for _, entry in ipairs(valid) do
		dest[#dest + 1] = {entry[1] / total * share, entry[2]}
	end
end

local function Finish(tab)
	local total = 0
	for _, entry in ipairs(tab) do total = total + entry[1] end
	tab.total = total
	return tab
end

local function BuildTable(r)
	local LP = hg.LootPools or {}
	local out = {}
	for _, split in ipairs(GUN_SPLIT) do AddPool(out, LP[split[1]], r.guns * split[2] / 100) end
	AddPool(out, LP.Medicine, r.medical)
	AddPool(out, AMMO_POOL, r.ammo)
	for _, split in ipairs(ARMOR_SPLIT) do AddPool(out, LP[split[1]], r.armor * split[2] / 100) end
	AddPool(out, LP.MeleeCommon, r.misc * 0.22)
	AddPool(out, LP.MeleeRare, r.misc * 0.08)
	AddPool(out, LP.Explosives, r.misc * 0.38)
	AddPool(out, ATTACH_POOL, r.misc * 0.20)
	AddPool(out, EXTRA_MISC, r.misc * 0.12)
	return Finish(out)
end

-- built on first use: the weapon and entity lists aren't filled in yet while the gamemode loads
function BR.GetLootTable(kind)
	BR.LootTables = BR.LootTables or {}
	kind = RECIPES[kind] and kind or "any"
	if not BR.LootTables[kind] then BR.LootTables[kind] = BuildTable(RECIPES[kind]) end
	return BR.LootTables[kind]
end

-- containers on the map roll from this (sv_lootspawn calls it)
function MODE:GetLootTable()
	return BR.GetLootTable("any")
end

local function Roll(tab)
	if not tab or #tab == 0 or (tab.total or 0) <= 0 then return end
	local r = math.Rand(0, tab.total)
	for _, entry in ipairs(tab) do
		r = r - entry[1]
		if r <= 0 then return entry[2] end
	end
	return tab[#tab][2]
end

local ammoKeys = {}
local function AmmoKeyFor(class)
	if ammoKeys[class] ~= nil then return ammoKeys[class] or nil end
	local wep = weapons.Get(class)
	local ammoName = wep and wep.Primary and wep.Primary.Ammo
	local def = isstring(ammoName) and hg.ammotypeshuy and hg.ammotypeshuy[ammoName]
	local key = def and def.name
	if key and not scripted_ents.GetStored("ent_ammo_" .. key) then key = nil end
	ammoKeys[class] = key or false
	return key
end

local function RandomAmmoKey()
	local def = table.Random(hg.ammotypesallowed or {})
	local key = istable(def) and def.name
	if key and scripted_ents.GetStored("ent_ammo_" .. key) then return key end
end

local function AmmoBoxSize(key)
	local data = hg.ammoents and hg.ammoents[key]
	return data and data.Count or 30
end

local function SpawnEnt(class, pos)
	local ent = ents.Create(class)
	if not IsValid(ent) then return end
	ent.IsSpawned = true
	ent:SetPos(pos)
	ent:SetAngles(Angle(0, math.random(0, 359), 0))
	ent:Spawn()
	ent.init = true
	return ent
end

local function SpawnAmmo(key, pos, count)
	if not key then return end
	local ent = SpawnEnt("ent_ammo_" .. key, pos)
	if IsValid(ent) then
		local size = AmmoBoxSize(key)
		ent.AmmoCount = count or math.random(math.ceil(size * 0.5), size)
	end
	return ent
end

local function RandomAttachment(sightsOnly)
	local valid = hg.validattachments
	if not istable(valid) then return end
	local pool = sightsOnly and valid.sight or table.Random(valid)
	if not istable(pool) then return end
	local keys = table.GetKeys(pool)
	if #keys == 0 then return end
	return keys[math.random(#keys)]
end

function BR.SpawnLootAt(pos, class)
	if class == "*ammo*" then return SpawnAmmo(RandomAmmoKey(), pos) end
	if class == "*attachments*" or class == "*sight*" then
		local att = RandomAttachment(class == "*sight*")
		return att and SpawnEnt("ent_att_" .. att, pos)
	end
	if not (weapons.GetStored(class) or scripted_ents.GetStored(class)) then return end

	local ent = SpawnEnt(class, pos)
	if IsValid(ent) and weapons.GetStored(class) then
		-- a gun always comes with something to shoot
		local key = AmmoKeyFor(class)
		if key then
			for _ = 1, math.random(1, 2) do
				SpawnAmmo(key, pos + Vector(math.Rand(-16, 16), math.Rand(-16, 16), 2))
			end
		end
	end
	return ent
end

function BR.LootPoints(info)
	if info.lootPoints then return info.lootPoints end
	local points = {}
	for _, pos in ipairs(info.spawns.weapon) do points[#points + 1] = {pos = pos, kind = "weapon"} end
	for _, pos in ipairs(info.spawns.item) do points[#points + 1] = {pos = pos, kind = "item"} end

	if #points < 80 then
		local areas = navmesh.GetAllNavAreas() or {}
		table.Shuffle(areas)
		local n = 0
		for _, area in ipairs(areas) do
			if n >= 2500 then break end
			if area:IsUnderwater() or area:GetSizeX() < 24 or area:GetSizeY() < 24 then continue end
			points[#points + 1] = {pos = area:GetRandomPoint(), kind = "any"}
			n = n + 1
		end
		if n == 0 then
			for _, spot in ipairs(info.spots) do points[#points + 1] = {pos = spot.pos, kind = "any"} end
		end
	end

	info.lootPoints = points
	return points
end

-- random spots, at least `spacing` apart (spots on different floors don't block each other)
local function PickSpaced(points, count, spacing)
	local order = {}
	for i = 1, #points do order[i] = i end
	table.Shuffle(order)

	local buckets, chosen = {}, {}
	local sp2 = spacing * spacing
	for _, idx in ipairs(order) do
		if #chosen >= count then break end
		local p = points[idx].pos
		local gx, gy = math.floor(p.x / spacing), math.floor(p.y / spacing)
		local clear = true
		for dx = -1, 1 do
			for dy = -1, 1 do
				for _, q in ipairs(buckets[(gx + dx) .. ":" .. (gy + dy)] or {}) do
					if math.abs(q.z - p.z) < 96 and (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < sp2 then
						clear = false
						break
					end
				end
				if not clear then break end
			end
			if not clear then break end
		end
		if clear then
			local key = gx .. ":" .. gy
			buckets[key] = buckets[key] or {}
			table.insert(buckets[key], p)
			chosen[#chosen + 1] = points[idx]
		end
	end
	return chosen
end

local SpawnLootCrate -- below, with the supply drop helpers

local function SpawnLootPoint(point)
	local ground = GroundAt(point.pos, MASK_SOLID) -- tables and shelves count as floor
	if not ground then return end
	-- most spots are a crate with a few things inside, the rest a single item on the floor
	if math.random(100) <= cv_crates:GetInt() then
		local crate = SpawnLootCrate(ground + Vector(0, 0, 2), point.kind)
		if IsValid(crate) then return crate end
	end
	local class = Roll(BR.GetLootTable(point.kind))
	if class then return BR.SpawnLootAt(ground + Vector(0, 0, 10), class) end
end

-- spread over a few ticks so the drop-in doesn't hitch
function BR.SpawnWorldLoot(info, playerCount)
	local want = math.floor(math.Clamp(70 + playerCount * 12, 90, 240) * cv_loot:GetFloat())
	local chosen = PickSpaced(BR.LootPoints(info), want, 150)
	local index = 0
	timer.Create("BR_SpawnLoot", 0.05, 0, function()
		if not IsBRRound() then timer.Remove("BR_SpawnLoot") return end
		for _ = 1, 20 do
			index = index + 1
			local point = chosen[index]
			if not point then
				timer.Remove("BR_SpawnLoot")
				return
			end
			SpawnLootPoint(point)
		end
	end)
end

--\\ supply drops: a crate on a parachute, full of better gear
local SUPPLY_FALL = 220
local SUPPLY_MODELS = {"models/props_survival/cases/case_paradrop.mdl", "models/props_junk/wood_crate001a.mdl"}
local SUPPLY_MEDICAL = {"weapon_medkit_sh", "weapon_bloodbag", "weapon_morphine", "weapon_bigbandage_sh", "weapon_tourniquet", "weapon_adrenaline", "weapon_painkillers_tpik"}
local SUPPLY_GUNS = {{"AssaultRifles", 55}, {"Marksman", 25}, {"LMG", 12}, {"Shotguns", 8}}

local function SupplyTables()
	if BR.SupplyTables then return BR.SupplyTables end
	local LP = hg.LootPools or {}
	local guns = {}
	for _, split in ipairs(SUPPLY_GUNS) do AddPool(guns, LP[split[1]], split[2]) end
	local vests, helmets = {}, {}
	for _, pool in ipairs({LP.ArmorMedium or {}, LP.ArmorHeavy or {}}) do
		for _, entry in ipairs(pool) do
			if string.find(entry[2], "ent_armor_vest", 1, true) then
				vests[#vests + 1] = entry
			elseif string.find(entry[2], "ent_armor_helmet", 1, true) then
				helmets[#helmets + 1] = entry
			end
		end
	end
	local vestTab, helmetTab, nadeTab = {}, {}, {}
	AddPool(vestTab, vests, 1)
	AddPool(helmetTab, helmets, 1)
	AddPool(nadeTab, LP.Explosives, 1)
	local medical = {}
	for _, class in ipairs(SUPPLY_MEDICAL) do
		if LootExists(class) then medical[#medical + 1] = class end
	end
	BR.SupplyTables = {guns = Finish(guns), vests = Finish(vestTab), helmets = Finish(helmetTab), nades = Finish(nadeTab), medical = medical}
	return BR.SupplyTables
end

local function InvAddWeapon(ent, class)
	if not class or not weapons.GetStored(class) then return end
	ent.inventory.Weapons = ent.inventory.Weapons or {}
	if ent.inventory.Weapons[class] then return end
	local stored = weapons.Get(class)
	local data = true
	if stored and stored.GetInfo then
		local ok, res = pcall(stored.GetInfo, stored)
		if ok and res ~= nil then data = res end
	end
	ent.inventory.Weapons[class] = data
	return true
end

local function InvAddAmmo(ent, key, amount)
	local def = key and hg.ammotypes and hg.ammotypes[key]
	if not def then return end
	local id = game.GetAmmoID(def.name)
	if not id or id < 0 then return end
	ent.inventory.Ammo = ent.inventory.Ammo or {}
	ent.inventory.Ammo[id] = (ent.inventory.Ammo[id] or 0) + amount
end

local function InvAddArmor(ent, class)
	if not class or not hg.AddArmor then return end
	ent.armors = ent.armors or {}
	pcall(hg.AddArmor, ent, (string.gsub(class, "^ent_armor_", "")))
end

local function FillSupply(crate)
	local t = SupplyTables()
	crate.inventory = {Weapons = {}, Ammo = {}, Attachments = {}}
	crate.armors = {}
	crate.was_opened = true -- keeps the normal loot roll from replacing all this

	local gun = Roll(t.guns)
	if InvAddWeapon(crate, gun) then
		local key = AmmoKeyFor(gun)
		local stored = weapons.GetStored(gun)
		local clip = stored and stored.Primary and tonumber(stored.Primary.ClipSize) or 30
		if key then InvAddAmmo(crate, key, math.max(clip, 5) * 3) end
	end
	InvAddArmor(crate, Roll(t.vests))
	InvAddArmor(crate, Roll(t.helmets))

	local medical = table.Copy(t.medical)
	table.Shuffle(medical)
	for i = 1, math.min(#medical, math.random(2, 3)) do InvAddWeapon(crate, medical[i]) end
	if math.random() < 0.6 then InvAddWeapon(crate, Roll(t.nades)) end
	if math.random() < 0.5 then
		local att = RandomAttachment(true)
		if att then crate.inventory.Attachments[#crate.inventory.Attachments + 1] = att end
	end

	crate:SetNetVar("Inventory", crate.inventory)
	crate:SetNetVar("Armor", crate.armors)
end

--\\ loot crates: weapons, armor, medical and ammo inside (open them like any container, or break them)
local CRATE_MODELS = {"models/props_junk/wood_crate001a.mdl", "models/props_junk/wood_crate002a.mdl"}
-- chance of each kind of thing per crate, by the kind of spot it's on
local CRATE_ODDS = {
	any = {gun = 0.6, medical = 0.65, ammo = 0.5, armor = 0.42, misc = 0.18},
	weapon = {gun = 0.85, medical = 0.45, ammo = 0.65, armor = 0.4, misc = 0.15},
	item = {gun = 0.35, medical = 0.85, ammo = 0.45, armor = 0.55, misc = 0.22},
}

local function CrateTables()
	if BR.CrateTables then return BR.CrateTables end
	local LP = hg.LootPools or {}
	local guns, medical, armor, misc = {}, {}, {}, {}
	for _, split in ipairs(GUN_SPLIT) do AddPool(guns, LP[split[1]], split[2]) end
	AddPool(medical, LP.Medicine, 1)
	for _, split in ipairs(ARMOR_SPLIT) do AddPool(armor, LP[split[1]], split[2]) end
	AddPool(misc, LP.Explosives, 38)
	AddPool(misc, LP.MeleeCommon, 22)
	AddPool(misc, LP.MeleeRare, 8)
	AddPool(misc, ATTACH_POOL, 20)
	AddPool(misc, EXTRA_MISC, 12)
	BR.CrateTables = {guns = Finish(guns), medical = Finish(medical), armor = Finish(armor), misc = Finish(misc)}
	return BR.CrateTables
end

local function InvAddAttachment(ent, sightsOnly)
	local att = RandomAttachment(sightsOnly)
	if not att then return end
	ent.inventory.Attachments = ent.inventory.Attachments or {}
	ent.inventory.Attachments[#ent.inventory.Attachments + 1] = att
	return true
end

-- puts one rolled loot class into a container, whatever kind of thing it is
local function InvAddLoot(ent, class)
	if not class then return end
	if class == "*ammo*" then
		local key = RandomAmmoKey()
		if key then InvAddAmmo(ent, key, AmmoBoxSize(key)) return true end
		return
	end
	if class == "*sight*" or class == "*attachments*" then return InvAddAttachment(ent, class == "*sight*") end
	if string.sub(class, 1, 10) == "ent_armor_" then
		local before = table.Count(ent.armors or {})
		InvAddArmor(ent, class)
		return table.Count(ent.armors or {}) > before
	end
	if InvAddWeapon(ent, class) then
		-- a gun always comes with a couple of magazines
		local key = AmmoKeyFor(class)
		if key then
			local stored = weapons.GetStored(class)
			local clip = stored and stored.Primary and tonumber(stored.Primary.ClipSize) or 0
			InvAddAmmo(ent, key, clip > 0 and clip * math.random(2, 3) or AmmoBoxSize(key))
		end
		return true
	end
end

local function FillLootCrate(crate, kind)
	local t = CrateTables()
	local odds = CRATE_ODDS[kind] or CRATE_ODDS.any
	crate.inventory = {Weapons = {}, Ammo = {}, Attachments = {}}
	crate.armors = {}
	crate.was_opened = true -- keeps the normal container loot roll from replacing all this

	local added = 0
	local function Try(chance, tab)
		if math.random() < chance and InvAddLoot(crate, Roll(tab)) then added = added + 1 end
	end
	Try(odds.gun, t.guns)
	Try(odds.medical, t.medical)
	Try(odds.medical * 0.4, t.medical)
	if math.random() < odds.ammo then InvAddLoot(crate, "*ammo*") added = added + 1 end
	Try(odds.armor, t.armor)
	Try(odds.misc, t.misc)
	-- never an empty crate
	for _ = 1, 4 do
		if added > 0 then break end
		Try(1, math.random() < 0.5 and t.medical or t.guns)
	end

	crate:SetNetVar("Inventory", crate.inventory)
	crate:SetNetVar("Armor", crate.armors)
end

SpawnLootCrate = function(pos, kind)
	local model = CRATE_MODELS[math.random(#CRATE_MODELS)]
	if not util.IsValidModel(model) then return end
	local crate = ents.Create("prop_physics")
	if not IsValid(crate) then return end
	crate:SetModel(model)
	crate:SetAngles(Angle(0, math.random(0, 359), 0))
	crate:SetPos(pos)
	crate:Spawn()
	crate:SetPos(pos - Vector(0, 0, crate:OBBMins().z - 1))

	local tr = util.TraceEntity({start = crate:GetPos(), endpos = crate:GetPos(), mask = MASK_SOLID, filter = crate}, crate)
	if tr.StartSolid then
		crate:Remove()
		return
	end
	local phys = crate:GetPhysicsObject()
	if IsValid(phys) then phys:Sleep() end
	crate.BRLootCrate = true
	FillLootCrate(crate, kind)
	return crate
end

local function SupplyThink()
	local falling = 0
	for i = #(BR.Supplies or {}), 1, -1 do
		local crate = BR.Supplies[i]
		if not IsValid(crate) then
			table.remove(BR.Supplies, i)
			continue
		end
		if not crate:GetNW2Bool("BR_SupplyFalling", false) then continue end

		local phys = crate:GetPhysicsObject()
		local pos = crate:GetPos()
		local tr = util.TraceLine({start = pos, endpos = pos - Vector(0, 0, 40 - crate:OBBMins().z), mask = MASK_SOLID, filter = crate})
		local age = CurTime() - (crate.BRSpawned or 0)
		local stuck = age > 1.5 and IsValid(phys) and phys:GetVelocity().z > -20
		if tr.Hit or stuck or age > 40 or InWater(pos) or not IsValid(phys) then
			if IsValid(phys) then
				phys:EnableGravity(true)
				phys:Wake()
			end
			crate:SetNW2Bool("BR_SupplyFalling", false)
			crate:SetNW2Float("BR_SupplyLanded", CurTime())
			crate:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(1, 5) .. ".wav", 85)
		else
			falling = falling + 1
			phys:SetVelocity(Vector(0, 0, -SUPPLY_FALL))
			phys:AddAngleVelocity(-phys:GetAngleVelocity() * 0.5)
		end
	end
	if falling == 0 then timer.Remove("BR_SupplyThink") end
end

function BR.SpawnSupplyDrop(x, y, radius)
	local info = BR.Info
	if not info then return end

	-- an open spot inside the coming circle
	local pick
	local inside = {}
	for _, spot in ipairs(info.spots) do
		if spot.outdoor and (spot.pos.x - x) ^ 2 + (spot.pos.y - y) ^ 2 <= (math.max(radius, 300) * 0.75) ^ 2 then
			inside[#inside + 1] = spot
		end
	end
	pick = inside[math.random(math.max(#inside, 1))]
	if not pick then
		local best
		for _, spot in ipairs(info.spots) do
			if not spot.outdoor then continue end
			local d = (spot.pos.x - x) ^ 2 + (spot.pos.y - y) ^ 2
			if not best or d < best then best, pick = d, spot end
		end
	end
	if not pick then return end

	local ground = pick.pos
	local top = (pick.skyZ or (ground.z + 2800)) - 140
	local startZ = math.max(math.min(ground.z + 2400, top), ground.z + 300)

	local model = SUPPLY_MODELS[#SUPPLY_MODELS]
	for _, m in ipairs(SUPPLY_MODELS) do
		if util.IsValidModel(m) then model = m break end
	end

	local crate = ents.Create("prop_physics")
	if not IsValid(crate) then return end
	crate:SetModel(model)
	crate:SetPos(Vector(ground.x, ground.y, startZ))
	crate:SetAngles(Angle(0, math.random(0, 359), 0))
	crate:Spawn()
	crate:Activate()
	crate.BRSupply = true
	crate.BRSpawned = CurTime()
	crate:SetNW2Bool("BR_Supply", true)
	crate:SetNW2Bool("BR_SupplyFalling", true)

	local phys = crate:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(math.max(phys:GetMass(), 150))
		phys:EnableGravity(false)
		phys:Wake()
		phys:SetVelocity(Vector(0, 0, -SUPPLY_FALL))
	end
	FillSupply(crate)

	BR.Supplies = BR.Supplies or {}
	table.insert(BR.Supplies, crate)
	if not timer.Exists("BR_SupplyThink") then timer.Create("BR_SupplyThink", 0.1, 0, SupplyThink) end

	net.Start("br_supply")
		net.WriteVector(ground)
	net.Broadcast()
	return crate
end

hook.Add("EntityTakeDamage", "LAMENT_BR_SupplyCrate", function(ent)
	if ent.BRSupply then return true end
end)

--\\ networking
local function SendState(target)
	local info = MODE.Info
	-- worked out before the message starts: an error in the middle of a net message breaks the next one
	local okImage, image = pcall(BR.MapImage)
	if not okImage then
		ErrorNoHalt("[LAMENT Danger Zone] map picture: " .. tostring(image) .. "\n")
		image = nil
	end
	net.Start("br_state")
		net.WriteBool(info ~= nil)
		if info then
			local g = info.grid
			net.WriteFloat(g.minX)
			net.WriteFloat(g.minY)
			net.WriteFloat(g.side)
			net.WriteUInt(g.cols, 8)
			net.WriteFloat(info.camZ)
			net.WriteFloat(info.floorZ)
			net.WriteUInt(#info.validList, 16)
			for _, id in ipairs(info.validList) do net.WriteUInt(id, 16) end
			net.WriteBool(image ~= nil)
			if image then
				net.WriteString(image.key)
				net.WriteFloat(image.minX)
				net.WriteFloat(image.minY)
				net.WriteFloat(image.side)
			end
		end
		net.WriteBool(MODE.Selecting and true or false)
		net.WriteDouble(MODE.DropAt or 0)
		net.WriteDouble(MODE.IntroStart or 0)
		net.WriteUInt(math.Clamp(MODE.RoundNumber or 1, 0, 255), 8)
		net.WriteUInt(math.Clamp(MODE.RoundLimit or MODE.RTVRoundLimit or 3, 0, 255), 8)
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

local function SendPlane(target)
	local plane = MODE.Plane
	if not plane then return end
	net.Start("br_plane")
		net.WriteVector(plane.start)
		net.WriteVector(plane.dir)
		net.WriteFloat(plane.speed)
		net.WriteDouble(plane.t0)
		net.WriteFloat(plane.dur)
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

local function SendZone(target)
	local zone = MODE.Zone
	if not zone then return end
	local n = #zone.times
	net.Start("br_zone")
		net.WriteUInt(n, 5)
		for i = 0, n do
			local c = zone.circles[i]
			net.WriteFloat(c[1])
			net.WriteFloat(c[2])
			net.WriteFloat(c[3])
		end
		for i = 1, n do
			net.WriteDouble(zone.times[i][1])
			net.WriteDouble(zone.times[i][2])
		end
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

--\\ zone
local function BuildZone(info, start)
	local g = info.grid
	local cx, cy = g.minX + g.side / 2, g.minY + g.side / 2
	local r0 = g.side * 0.72 -- reaches the corners of the play area
	local circles = {[0] = {cx, cy, r0}}
	local times = {}
	local t = start
	local speed = cv_zone:GetFloat()
	local spots = info.spots

	for i, phase in ipairs(BR.Phases) do
		local prev = circles[i - 1]
		local r = math.max(r0 * phase.frac, 0)
		local slack = math.max(prev[3] - r, 0)
		local nx, ny
		-- centre it on somewhere people can stand, keeping the new circle inside the old one
		for _ = 1, (#spots > 0 and 60 or 0) do
			local spot = spots[math.random(#spots)]
			if not spot then break end
			if (spot.pos.x - prev[1]) ^ 2 + (spot.pos.y - prev[2]) ^ 2 <= (slack * 0.85) ^ 2 then
				nx, ny = spot.pos.x, spot.pos.y
				break
			end
		end
		if not nx then
			local a, d = math.Rand(0, math.pi * 2), math.Rand(0, slack * 0.5)
			nx, ny = prev[1] + math.cos(a) * d, prev[2] + math.sin(a) * d
		end
		circles[i] = {nx, ny, r}

		local wait, shrink = phase.wait * speed, phase.shrink * speed
		times[i] = {t + wait, t + wait + shrink}
		t = t + wait + shrink
	end

	return {circles = circles, times = times}
end

-- outside the safe zone the gas is carbon monoxide: it builds up in the organism, knocks you out and
-- then suffocates you. Holding your breath keeps it out, a gas mask only filters about half of it.
local function GasPlayer(ply, rate, dt)
	local org = ply.organism
	if not org or org.holdingbreath then return end
	local face = ply.armors and ply.armors.face
	if face == "mask2" or face == "mask5" then rate = rate * 0.5 end
	-- the organism clears 1 CO per second on its own, so add that on top
	org.CO = math.min((org.CO or 0) + (1 + rate) * dt, 30)
end

--\\ the forcefield (the same one as deathmatch): stay outside it for 5 seconds and your head pops.
-- The deathmatch head-pop sound starts 1.65 seconds before; getting back inside in time cancels it.
local BURST_TIME = 1.65
BR.FieldGrace = 5

local function BurstTarget(ply)
	if not IsValid(ply) then return end
	return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or IsValid(ply:GetNWEntity("RagdollDeath")) and ply:GetNWEntity("RagdollDeath") or ply
end

local function ClearBurst(ply)
	if not IsValid(ply) then return end
	if ply.BRFieldBurst then
		-- tell clients to stop the sound
		net.Start("br_field_burst")
			net.WriteEntity(ply)
			net.WriteBool(false)
		net.Broadcast()
	end
	ply.BRFieldBurst = nil
	ply.BROutsideSince = nil
	timer.Remove("BR_FieldBurst_" .. ply:EntIndex())
end
BR.ClearBurst = ClearBurst

local function StartBurst(ply)
	if not IsValid(ply) or ply.BRFieldBurst then return end
	if not IsValid(BurstTarget(ply)) then return end
	ply.BRFieldBurst = CurTime() + BURST_TIME
	net.Start("br_field_burst")
		net.WriteEntity(ply)
		net.WriteBool(true)
	net.Broadcast()
	local delay = BURST_TIME
	if ply.BROutsideSince then delay = math.max(ply.BROutsideSince + BR.FieldGrace - CurTime(), 0.1) end
	ply.BRFieldBurst = CurTime() + delay
	timer.Create("BR_FieldBurst_" .. ply:EntIndex(), delay, 1, function()
		if not IsValid(ply) then return end
		local target = BurstTarget(ply)
		ClearBurst(ply)
		if not IsValid(target) or not IsBRRound() or not MODE.Live then return end
		ply.BRInGasAt = CurTime()
		if hg.ExplodeHead then hg.ExplodeHead(target) elseif ply:Alive() then ply:Kill() end
	end)
end

local function GasThink()
	if not IsBRRound() or not MODE.Live or zb.ROUND_STATE ~= 1 or not MODE.Zone then return end
	local now = CurTime()
	local x, y, r, phase = BR.ZoneAt(MODE.Zone, now)
	if not x then return end

	-- a short grace at the start, so nobody dies to a spawn right on the edge
	if now - (MODE.LiveSince or now) > 8 then
		local r2 = r * r
		for _, ply in player.Iterator() do
			if not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
			local ent = BurstTarget(ply)
			if not IsValid(ent) then continue end
			local pos = ent:GetPos()
			if (pos.x - x) ^ 2 + (pos.y - y) ^ 2 > r2 then
				ply.BROutsideSince = ply.BROutsideSince or now
				if now - ply.BROutsideSince >= BR.FieldGrace - BURST_TIME then StartBurst(ply) end
			elseif ply.BROutsideSince then
				ClearBurst(ply) -- made it back inside
			end
		end
	end

	-- a new phase: its circle is now known, drop supplies inside it
	if phase ~= MODE.LastPhase then
		MODE.LastPhase = phase
		local circle = MODE.Zone.circles[phase]
		if circle and BR.SupplyPhases[phase] and cv_supply:GetBool() then
			BR.SpawnSupplyDrop(circle[1], circle[2], circle[3])
		end
	end
end

--\\ the plane
-- a straight route across the play area, just under the sky, with clear air the whole way
local function PlanPlane(info)
	local g = info.grid
	local cx, cy = g.minX + g.side / 2, g.minY + g.side / 2
	local minSky, maxGround
	for _, spot in ipairs(info.spots) do
		maxGround = math.max(maxGround or spot.pos.z, spot.pos.z)
		if spot.outdoor and spot.skyZ then minSky = math.min(minSky or spot.skyZ, spot.skyZ) end
	end
	maxGround = maxGround or 0
	local z = minSky and (minSky - 160) or (maxGround + 3000)
	local mins, maxs = Vector(-20, -20, 0), Vector(20, 20, 80)

	local best
	for try = 1, 40 do
		local height = z - math.floor((try - 1) / 10) * 300
		local a = math.Rand(0, math.pi * 2)
		local dir = Vector(math.cos(a), math.sin(a), 0)
		local offset = Vector(-dir.y, dir.x, 0) * (math.Rand(-0.15, 0.15) * g.side)
		local mid = Vector(cx, cy, height) + offset
		local s, e = mid - dir * (g.side * 0.47), mid + dir * (g.side * 0.47)
		local tr = util.TraceHull({start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID_BRUSHONLY})
		if not tr.StartSolid then
			if not tr.Hit then
				best = {s, e}
				break
			end
			-- remember the longest clear stretch in case nothing is clear all the way
			local len = tr.HitPos:Distance(s)
			if len > g.side * 0.3 and (not best or len > best.len) then best = {s, tr.HitPos - dir * 64, len = len} end
		end
	end
	if not best then
		-- no clean route: fly straight across the middle just above the highest ground
		local s = Vector(cx - g.side * 0.3, cy, maxGround + 1500)
		best = {s, s + Vector(g.side * 0.6, 0, 0)}
	end

	local s, e = best[1], best[2]
	local dist = math.max(s:Distance(e), 1)
	local speed = math.min(BR.PlaneSpeed, dist / 8) -- at least 8 seconds in the air
	return {start = s, dir = (e - s):GetNormalized(), speed = speed, t0 = CurTime(), dur = dist / speed}
end

local function Equip(ply)
	ply:SetSuppressPickupNotices(true)
	ply:StripWeapons()
	ply:RemoveAllAmmo()

	local inv = ply:GetNetVar("Inventory", {})
	inv.Weapons = inv.Weapons or {}
	inv.Weapons.hg_sling = true
	inv.Weapons.hg_flashlight = true
	ply:SetNetVar("Inventory", inv)

	local hands = hg.GetHandsWeaponClass and hg.GetHandsWeaponClass(ply) or "weapon_hands_sh"
	ply:Give(hands)
	ply:Give("weapon_bandage_sh")
	ply:SelectWeapon(hands)
	timer.Simple(1, function()
		if IsValid(ply) then ply:SetSuppressPickupNotices(false) end
	end)
end

-- back to normal (out of the plane, no chute)
function BR.ResetDrop(ply)
	if not IsValid(ply) then return end
	if ply:GetNW2Int("BR_Drop", 0) == BR.DROP_PLANE then
		ply:SetNoDraw(false)
		ply:GodDisable()
		ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
	end
	ply:SetNW2Int("BR_Drop", BR.DROP_NONE)
	ply.BRBotJumpAt = nil
end

-- out of the door: free fall until they open the chute (or it opens by itself near the ground)
function BR.Jump(ply)
	if not IsValid(ply) or ply:GetNW2Int("BR_Drop", 0) ~= BR.DROP_PLANE then return end
	local plane = BR.Plane
	ply:SetNoDraw(false)
	ply:GodDisable()
	ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
	ply:SetNW2Int("BR_Drop", BR.DROP_FREEFALL)
	-- the chute opens by itself at about a third of the way down (at most BR.AutoOpen): on maps with
	-- a low sky the plane isn't far up, and opening at the full height left no free fall at all
	local pos = ply:GetPos()
	local tr = util.TraceLine({start = pos, endpos = pos - Vector(0, 0, 32768), mask = MASK_PLAYERSOLID, filter = ply})
	local height = tr.Hit and (pos.z - tr.HitPos.z) or 4000
	ply:SetNW2Float("BR_AutoOpen", math.Clamp(height * 0.3, 350, BR.AutoOpen))
	ply.hg_no_fake_until = CurTime() + 2
	ply.BRJumpedAt = CurTime()
	ply.BRChuteToggled = nil
	ply.BRParaGrace = CurTime() + 1
	ply.BRParaUntil = CurTime() + 120
	ply.BRBotJumpAt = nil
	ply:SetGroundEntity(NULL)
	local v = plane and plane.dir * 300 or Vector(0, 0, 0)
	v.z = -80
	ply:SetLocalVelocity(v)
	ply:EmitSound("ambient/wind/wind_snippet2.wav", 70, 110)
end

local function BoardPlane(ply, plane)
	ply:SetTeam(0)
	ply:Spawn()
	if not ply:Alive() then return end
	ply:SetTeam(0)
	ply:SetPlayerClass()
	Equip(ply)
	zb.GiveRole(ply, "Survivor", COLORS.gold)
	ply:SetNW2Int("BR_Kills", 0)
	ply.BRInGasAt = nil

	-- nothing ragdolls them while they ride (see the parachute code in sh_br.lua)
	ply.hg_no_fake_until = CurTime() + 2
	ply:SetPos(BR.PlanePos(plane, plane.t0))
	ply:SetLocalVelocity(vector_origin)
	ply:SetGroundEntity(NULL)
	ply:SetEyeAngles(plane.dir:Angle())
	-- riding inside: hidden, untouchable, not bumping into each other
	ply:SetNoDraw(true)
	ply:GodEnable()
	ply:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	ply:SetNW2Int("BR_Drop", BR.DROP_PLANE)
	if ply:IsBot() then ply.BRBotJumpAt = plane.t0 + plane.dur * math.Rand(0.2, 0.85) end
end

--\\ picking where you spawn: click the map during the countdown, you start on the ground there
local PICK_RANGE = 1600 -- a click this far from any spot doesn't count
local SPAWN_SPACING = 350 -- nobody starts closer than this to someone else

local function NearestSpot(info, x, y, avoid, maxDist)
	local best, bestD
	for _, spot in ipairs(info.spots) do
		local p = spot.pos
		local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
		if maxDist and d > maxDist * maxDist then continue end
		if bestD and d >= bestD then continue end
		local free = true
		for _, u in ipairs(avoid or {}) do
			if p:DistToSqr(u) < SPAWN_SPACING * SPAWN_SPACING then free = false break end
		end
		if free then best, bestD = spot, d end
	end
	return best
end

function BR.SendPicks(target)
	net.Start("br_picks")
	local list = {}
	for _, ply in ipairs(Participants()) do
		if ply.BRPick then list[#list + 1] = ply end
	end
	net.WriteUInt(#list, 8)
	for _, ply in ipairs(list) do
		net.WriteEntity(ply)
		net.WriteFloat(ply.BRPick.x)
		net.WriteFloat(ply.BRPick.y)
	end
	if IsValid(target) then net.Send(target) else net.Broadcast() end
end

net.Receive("br_pick", function(_, ply)
	if not IsBRRound() or not MODE.Selecting or not MODE.Info then return end
	if (ply.BRPickCD or 0) > CurTime() then return end
	ply.BRPickCD = CurTime() + 0.15
	local x, y = net.ReadFloat(), net.ReadFloat()
	if x ~= x or y ~= y then return end
	local spot = NearestSpot(MODE.Info, x, y, nil, PICK_RANGE)
	if not spot then return end
	ply.BRPick = spot.pos
	ply.BRPickedAt = CurTime()
	BR.SendPicks()
end)

function BR.SpawnAtPick(ply, info, used)
	local want = ply.BRPick
	if not want or ply:IsBot() then
		local spot = info.spots[math.random(#info.spots)]
		want = spot and spot.pos
	end
	local spot = want and (NearestSpot(info, want.x, want.y, used) or NearestSpot(info, want.x, want.y))
	ply.BRPick, ply.BRPickedAt = nil, nil

	ply:SetTeam(0)
	ply:Spawn()
	if not ply:Alive() then return end
	ply:SetTeam(0)
	ply:SetPlayerClass()
	Equip(ply)
	zb.GiveRole(ply, "Survivor", COLORS.gold)
	ply:SetNW2Int("BR_Kills", 0)
	ply.BRInGasAt = nil
	ply.hg_no_fake_until = CurTime() + 2
	if spot then
		used[#used + 1] = spot.pos
		ply:SetPos(spot.pos + Vector(0, 0, 4))
	end
	ply:SetLocalVelocity(vector_origin)
	ply:SetEyeAngles(Angle(0, math.random(0, 359), 0))
end

--\\ round flow
local function CountStanding()
	local n = 0
	for _, ply in player.Iterator() do
		if ply:Alive() and ply:Team() ~= TEAM_SPECTATOR then n = n + 1 end
	end
	return n
end

local function ClearTimers()
	for _, name in ipairs({"BR_Think", "BR_SupplyThink", "BR_SpawnLoot", "BR_ClearFade"}) do
		timer.Remove(name)
	end
	BR.RemoveHeli()
	for _, ply in player.Iterator() do
		if BR.ClearBurst then BR.ClearBurst(ply) end
	end
end

function MODE:CanLaunch()
	return zb.GetMapLockedMode ~= nil and zb.GetMapLockedMode() == "br"
end

function MODE:Intermission()
	ClearTimers()
	self.Prepared = false
	self.Selecting = false
	self.Live = false
	self.Dummy = nil
	self.Winner = nil
	self.EndReason = nil
	self.Zone = nil
	self.LastPhase = nil
	BR.Supplies = {}
	self.Plane = nil
	BR.Plane = nil
	for _, ply in player.Iterator() do
		BR.ResetDrop(ply)
	end

	game.CleanUpMap()

	-- the map vote opens next (round limit or enough !rtv). No flight now; if the map gets extended
	-- the next round starts with a fresh one.
	if zb.votestarted then return end
	if (zb.Roundscount or 0) >= (self.RTVRoundLimit or 3) then
		-- the last round is done: straight to the map vote
		if zb.StartRTV then zb.StartRTV(20) end
		return
	end
	if zb.ShouldStartRTV and zb.ShouldStartRTV() then return end

	local info = BR.Analyze()
	if not info then
		PrintMessage(HUD_PRINTTALK, "[Danger Zone] Couldn't find anywhere to land on this map.")
		return
	end

	local players = Participants()
	self.Info = info
	self.Prepared = true
	self.Selecting = true
	self.IntroStart = CurTime()
	self.DropAt = CurTime() + cv_pretime:GetInt()
	self.RoundNumber = (zb.Roundscount or 0) + 1
	self.RoundLimit = self.RTVRoundLimit

	-- the round starts when the countdown is over; until then everyone picks a spot on the map
	zb.START_TIME = self.DropAt
	hg.UpdateRoundTime(self.ROUND_TIME, CurTime(), self.DropAt)

	for _, ply in ipairs(players) do
		ply:SetNW2Int("BR_Kills", 0)
		ply.BRPick = nil
		if ply:Alive() then ply:KillSilent() end
	end
	SetGlobalInt("BR_Alive", #players)
	SetGlobalEntity("BR_Winner", NULL)

	SendState()
	BR.SendPicks()

	-- loot goes down while everyone waits
	timer.Simple(1, function()
		if IsBRRound() and MODE.Selecting then BR.SpawnWorldLoot(info, #Participants()) end
	end)

	-- the round end screen leaves a long fade to black; clear it once the intro is done
	timer.Create("BR_ClearFade", 0.5, 1, function()
		for _, ply in player.Iterator() do
			ply:ScreenFade(bit.bor(SCREENFADE.PURGE, SCREENFADE.IN), color_black, 0.5, 0)
		end
	end)
end

function MODE:GiveEquipment()
end

function MODE:RoundStart()
	-- the first round on a fresh map (and the one after an extended map vote) has no countdown and
	-- planned flight behind it: it's ended straight away, see ShouldRoundEnd
	if not self.Prepared or not self.Info then
		self.Dummy = true
		return
	end

	self.Selecting = false
	self.Live = true
	self.LiveSince = CurTime()
	hg.UpdateRoundTime(self.ROUND_TIME, CurTime(), CurTime())

	-- everyone spawns where they picked (or somewhere random), not on top of each other
	local used = {}
	local players = Participants()
	table.sort(players, function(a, b) return (a.BRPickedAt or math.huge) < (b.BRPickedAt or math.huge) end)
	for _, ply in ipairs(players) do
		local ok, err = pcall(BR.SpawnAtPick, ply, self.Info, used)
		if not ok then ErrorNoHalt("[LAMENT Danger Zone] couldn't spawn " .. tostring(ply) .. ": " .. tostring(err) .. "\n") end
	end

	self.Zone = BuildZone(self.Info, CurTime())
	self.LastPhase = 1
	SendZone()
	SetGlobalInt("BR_Alive", CountStanding())

	net.Start("br_drop")
	net.Broadcast()

	timer.Create("BR_Think", 0.5, 0, GasThink)
end

function MODE:RoundThink()
	if not self.Live then return end
	SetGlobalInt("BR_Alive", CountStanding())
end

-- the empty round: ends without the round end screen and doesn't count towards the map vote
function MODE:EndEmptyRound()
	self.Dummy = true
	zb:EndRound(true)
	zb.Roundscount = math.max((zb.Roundscount or 1) - 1, 0)
end

function MODE:ShouldRoundEnd()
	if not self.Prepared or self.Dummy then
		self:EndEmptyRound()
		return false
	end
	if not self.Live then return false end
	if CurTime() - (self.LiveSince or 0) < 5 then return false end

	local standing = zb:CheckAlive(true)
	if #standing <= 1 then
		self.Winner = standing[1]
		self.EndReason = IsValid(self.Winner) and "winner" or "nobody"
		return true
	end
	-- nil (not false): the round system's time limit still applies
end

local function ResolveWinner(self)
	if self.EndReason then return end
	local standing = zb:CheckAlive(true)
	if #standing == 1 then
		self.Winner, self.EndReason = standing[1], "winner"
	elseif #standing == 0 then
		self.EndReason = "nobody"
	else
		self.EndReason = "time"
	end
end

-- the line under ROUND CLEAR (sh_clearround.lua); runs before EndRound
function MODE:GetRoundEndText()
	if self.Dummy or not self.Live then return end
	ResolveWinner(self)
	if self.EndReason == "winner" and IsValid(self.Winner) then
		return self.Winner:Name() .. " Is The Last One Standing", COLORS.gold
	elseif self.EndReason == "time" then
		return "The Gas Took Too Long", COLORS.white
	end
	return "Nobody Made It", COLORS.white
end

function MODE:EndRound()
	ClearTimers()
	for _, ply in player.Iterator() do
		BR.ResetDrop(ply)
	end

	local wasLive = self.Live
	self.Live = false
	self.Selecting = false
	self.Prepared = false

	if self.Dummy then
		self.Dummy = nil
		return
	end
	if not wasLive then return end

	ResolveWinner(self)
	local winner = self.EndReason == "winner" and self.Winner or nil
	SetGlobalEntity("BR_Winner", IsValid(winner) and winner or NULL)

	if IsValid(winner) and winner.GiveExp then
		winner:GiveExp(math.random(150, 250))
		if winner.GiveSkill then winner:GiveSkill(math.Rand(0.2, 0.3)) end
	end
	for _, ply in player.Iterator() do
		local kills = ply:GetNW2Int("BR_Kills", 0)
		if kills > 0 and ply.GiveExp then ply:GiveExp(kills * math.random(15, 25)) end
	end
end

function MODE:CanSpawn()
	return false
end

function MODE:CheckAlivePlayers()
	return zb:CheckAliveTeams(true)
end

--\\ deaths: placement for the one who died, kill count for whoever did it
hook.Add("Player_Death", "LAMENT_BR_Death", function(victim)
	if not IsBRRound() or not MODE.Live or zb.ROUND_STATE ~= 1 then return end
	if not IsValid(victim) or not victim:IsPlayer() then return end

	local killer
	local lh = victim.RSLastHit
	if lh and IsValid(lh.att) and lh.att:IsPlayer() and lh.att ~= victim and (CurTime() - (lh.t or 0)) < 20 then
		killer = lh.att
	else
		local most = 0
		for att, dmg in pairs(zb.HarmDone and zb.HarmDone[victim] or {}) do
			if IsValid(att) and att:IsPlayer() and att ~= victim and dmg > most then
				most, killer = dmg, att
			end
		end
	end
	if IsValid(killer) then killer:SetNW2Int("BR_Kills", killer:GetNW2Int("BR_Kills", 0) + 1) end

	local standing = CountStanding()
	SetGlobalInt("BR_Alive", standing)

	net.Start("br_placed")
		net.WriteUInt(math.Clamp(standing + 1, 1, 255), 8)
		net.WriteUInt(math.Clamp(victim:GetNW2Int("BR_Kills", 0), 0, 255), 8)
		net.WriteString(IsValid(killer) and killer:Name() or "")
		net.WriteBool(not IsValid(killer) and (CurTime() - (victim.BRInGasAt or -100)) < 3)
	net.Send(victim)
end)

hook.Add("PlayerDisconnected", "LAMENT_BR_Leave", function()
	if not IsBRRound() or not MODE.Live then return end
	timer.Simple(0, function() SetGlobalInt("BR_Alive", CountStanding()) end)
end)

hook.Add("Player Activate", "LAMENT_BR_LateJoin", function(ply)
	if not IsBRRound() then return end
	timer.Simple(2, function()
		if not IsValid(ply) or not IsBRRound() then return end
		if MODE.Info and (MODE.Selecting or MODE.Live) then
			SendState(ply)
			BR.SendPicks(ply)
		end
		if MODE.Live then SendZone(ply) end
	end)
end)

--\\ map vote: the FEATURED row offers another Danger Zone map
local function PrettyMap(map)
	local parts = string.Explode("_", map)
	if #parts > 1 then table.remove(parts, 1) end
	for i, part in ipairs(parts) do
		parts[i] = string.upper(string.sub(part, 1, 1)) .. string.sub(part, 2)
	end
	return table.concat(parts, " ")
end

function MODE:GetFeaturedMaps(currentMap)
	local list = {}
	for _, map in ipairs(zb.GetMapModeMaps and zb.GetMapModeMaps("br") or {}) do
		if map ~= string.lower(currentMap or "") then list[#list + 1] = map end
	end
	if #list == 0 then return {} end

	local map = list[math.random(#list)]
	return {{
		map = map,
		mode = "br",
		name = "Danger Zone: " .. PrettyMap(map),
		sub = "DANGER ZONE · " .. (self.RTVRoundLimit or 3) .. " rounds",
		desc = "Pick where you land, loot guns and meds, and outlast the gas. Last one standing wins. Map vote after " .. (self.RTVRoundLimit or 3) .. " rounds.",
		color = {110, 200, 120},
	}}
end

--\\ admin
-- line the map picture up: !dzmap <move east> <move north> <size multiplier>, !dzmap world (the picture
-- covers the whole 20480 unit world), !dzmap reset
COMMANDS.dzmap = {function(ply, args)
	local cal = LoadCalibration()
	local a = string.lower(args[1] or "")
	if a == "reset" then
		cal = {}
	elseif a == "world" or a == "playarea" then
		cal.mode = a
	elseif tonumber(a) then
		cal.dx = (tonumber(cal.dx) or 0) + tonumber(a)
		cal.dy = (tonumber(cal.dy) or 0) + (tonumber(args[2] or "") or 0)
		cal.scale = (tonumber(cal.scale) or 1) * (tonumber(args[3] or "") or 1)
	end
	if a ~= "" then
		SaveCalibration(cal)
		if MODE.Info then SendState() end
	end
	local image = BR.MapImage()
	if not image then ply:ChatPrint("No map picture for this map.") return end
	ply:ChatPrint(string.format("Map picture: moved %d east, %d north, size x%.3f, covering %s. Usage: !dzmap <east> <north> <size multiplier> | world | playarea | reset",
		tonumber(cal.dx) or 0, tonumber(cal.dy) or 0, tonumber(cal.scale) or 1, (cal.mode == "world" or not image.playArea) and "the whole world" or "the play area"))
end, 1, "Danger Zone: line up the map picture"}

COMMANDS.brskip = {function(ply)
	local zone = MODE.Zone
	if not IsBRRound() or not MODE.Live or not zone then ply:ChatPrint("No Danger Zone round running.") return end
	local now = CurTime()
	local _, _, _, phase, _, _, nextT = BR.ZoneAt(zone, now)
	if not nextT then ply:ChatPrint("The zone is already fully closed.") return end
	local shift = nextT - now - 3
	if shift <= 0 then return end
	for i = phase, #zone.times do
		if zone.times[i][1] > now then zone.times[i][1] = zone.times[i][1] - shift end
		zone.times[i][2] = zone.times[i][2] - shift
	end
	SendZone()
	ply:ChatPrint("Zone moved forward " .. math.Round(shift) .. " seconds.")
end, 1, "Danger Zone: skip to the next zone change"}

COMMANDS.brsupply = {function(ply)
	if not IsBRRound() or not MODE.Live or not MODE.Zone then ply:ChatPrint("No Danger Zone round running.") return end
	local x, y, r = BR.ZoneAt(MODE.Zone, CurTime())
	if IsValid(BR.SpawnSupplyDrop(x, y, r)) then ply:ChatPrint("Supply drop incoming.") end
end, 1, "Danger Zone: send a supply drop into the zone"}

COMMANDS.brinfo = {function(ply)
	local info = BR.Analyze()
	if not info then ply:ChatPrint("Danger Zone: no landing spots found on this map.") return end
	local spawns = BR.ParseMapSpawns()
	ply:ChatPrint(string.format("Danger Zone on %s: %d landing spots in %d hexes (%dx%d grid), %d nav areas, %d DZ weapon spots, %d DZ item spots.",
		info.map, #info.spots, #info.validList, info.grid.cols, info.grid.rows, info.navCount or 0, #spawns.weapon, #spawns.item))
end, 1, "Danger Zone: map analysis info"}

local MODE = MODE

util.AddNetworkString("vip_roundbegin")
util.AddNetworkString("vip_reinforced")
util.AddNetworkString("vip_objectives")
util.AddNetworkString("vip_notify")

local TEAM_ATTACK, TEAM_DEFEND = 0, 1
local ROLE_COLORS = {
	VIP = Color(235, 200, 70),
	Defender = Color(60, 130, 255),
	Reinforcement = Color(60, 130, 255),
	Attacker = Color(190, 35, 35),
}
local ROLE_NAMES = {
	VIP = "VIP",
	Defender = "VIP Defender",
	Reinforcement = "Evac Team",
	Attacker = "Attacker",
}

--\\ helpers
local NOTIFY_COLORS = {
	info = Color(235, 235, 235),
	good = Color(120, 230, 140),
	bad = Color(235, 90, 90),
	gold = Color(235, 200, 70),
}

-- the small centered info text (homigrad notification). who: a player, "all", "defense" or "attack"
local function Notify(who, msg, colorName)
	local recipients
	if isentity(who) then
		if not IsValid(who) then return end
		recipients = who
	else
		recipients = RecipientFilter()
		for _, ply in player.Iterator() do
			local attacker = ply:GetNWString("VIPRole") == "Attacker"
			if who == "all" or (who == "attack" and attacker) or (who == "defense" and not attacker) then
				recipients:AddPlayer(ply)
			end
		end
	end
	net.Start("vip_notify")
		net.WriteString(msg)
		net.WriteColor(NOTIFY_COLORS[colorName or "info"] or NOTIFY_COLORS.info, false)
	net.Send(recipients)
end
local function Participants()
	local result = {}
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then result[#result + 1] = ply end
	end
	return result
end

local function Standing(ply)
	return IsValid(ply) and ply:Alive()
		and not (ply.organism and (ply.organism.incapacitated or ply.organism.otrub))
end

local function PointPositions(group)
	local result = {}
	for _, point in ipairs(zb.GetMapPoints(group) or {}) do
		if isvector(point.pos) then result[#result + 1] = point end
	end
	return result
end

-- every place a player could normally spawn on this map, used when a VIP point group is empty
local function SpawnCandidates()
	local result = {}
	for _, point in ipairs(PointPositions("RandomSpawns")) do result[#result + 1] = point.pos end
	if #result == 0 then
		for _, class in ipairs({"info_player_start", "info_player_deathmatch", "info_player_counterterrorist", "info_player_terrorist", "info_player_combine", "info_player_rebel"}) do
			for _, ent in ipairs(ents.FindByClass(class)) do result[#result + 1] = ent:GetPos() end
		end
	end
	return result
end

--\ reachable spots
-- objectives used to land wherever the farthest spawn entity was, which on a lot of maps is a
-- roof, a sealed room or the sky. Everything is now checked to be on the floor, with room to
-- stand, and (when the map has a navmesh) walkable from the VIP's spawn.
local HULL_MINS, HULL_MAXS = Vector(-16, -16, 0), Vector(16, 16, 72)

local function Ground(pos)
	local tr = util.TraceLine({start = pos + Vector(0, 0, 40), endpos = pos - Vector(0, 0, 1024), mask = MASK_PLAYERSOLID_BRUSHONLY})
	if not tr.Hit or tr.StartSolid or tr.HitSky or tr.HitNormal.z < 0.7 then return end
	return tr.HitPos
end

local function Standable(pos)
	if not util.IsInWorld(pos + Vector(0, 0, 36)) then return false end
	local tr = util.TraceHull({start = pos + Vector(0, 0, 4), endpos = pos + Vector(0, 0, 4), mins = HULL_MINS, maxs = HULL_MAXS, mask = MASK_PLAYERSOLID})
	return not tr.Hit and not tr.StartSolid
end

-- floor spots on every navmesh area you can walk to from `from`
local function ReachableNavSpots(from)
	if not (navmesh and navmesh.IsLoaded and navmesh.IsLoaded()) then return end
	local start = navmesh.GetNearestNavArea(from, false, 2000, false, true)
	if not start then return end

	local seen, queue, head, spots = {[start:GetID()] = true}, {start}, 1, {}
	while head <= #queue and head <= 30000 do
		local area = queue[head]
		head = head + 1
		if not area:IsUnderwater() and area:GetSizeX() >= 48 and area:GetSizeY() >= 48 then
			local pos = Ground(area:GetCenter())
			if pos and Standable(pos) then spots[#spots + 1] = pos end
		end
		for _, nextArea in ipairs(area:GetAdjacentAreas()) do
			local id = nextArea:GetID()
			if not seen[id] then
				seen[id] = true
				queue[#queue + 1] = nextArea
			end
		end
	end
	return #spots > 0 and spots or nil
end

local function GroundedSpots(list)
	local result = {}
	for _, pos in ipairs(list) do
		local ground = Ground(pos)
		if ground and Standable(ground) then result[#result + 1] = ground end
	end
	return result
end

-- a spot far from `from`, kept away from `avoid`. Picks at random from the best third rather than
-- the single farthest spot, since the very edge of a map is where the unreachable places are
local function PickFar(candidates, from, avoid, avoidDist)
	local scored = {}
	for _, pos in ipairs(candidates) do
		local score = 0
		for _, other in ipairs(from) do score = score + math.sqrt(pos:DistToSqr(other)) end
		if avoid then
			for _, other in ipairs(avoid) do
				if pos:DistToSqr(other) < avoidDist * avoidDist then score = score * 0.25 end
			end
		end
		scored[#scored + 1] = {pos = pos, score = score}
	end
	if #scored == 0 then return end
	table.sort(scored, function(a, b) return a.score > b.score end)
	return scored[math.random(math.max(1, math.ceil(#scored * 0.35)))].pos
end

local function PickPoint(group, fallback)
	local points = PointPositions(group)
	if #points > 0 then
		local point = points[math.random(#points)]
		return Ground(point.pos) or point.pos, point.ang
	end
	return fallback, nil
end

--\\ safe spawn placement
-- finds a clear, grounded spot near the spawn point for each player: on the floor, not inside
-- walls, props or other players, and in sight of the spawn point (so nobody lands in the next room)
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

			-- must be reachable in a straight line from the spawn point
			local los = util.TraceLine({start = eye, endpos = candidate + Vector(0, 0, 40), mask = MASK_PLAYERSOLID_BRUSHONLY})
			if radius > 0 and los.Hit then continue end

			-- find the floor under it
			local floor = util.TraceLine({start = candidate + Vector(0, 0, 60), endpos = candidate - Vector(0, 0, 400), mask = MASK_PLAYERSOLID, filter = player.GetAll()})
			if not floor.Hit or floor.StartSolid or floor.HitNormal.z < 0.7 then continue end
			local pos = floor.HitPos + Vector(0, 0, 2)

			-- room for a whole player, with nobody else there
			local room = util.TraceHull({start = pos, endpos = pos, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = ply})
			if room.Hit or room.StartSolid then continue end

			return pos
		end
	end
end

function MODE:PlaceSafely(ply, base, yaw)
	if not isvector(base) then return end
	local pos = FindSafeSpot(ply, base)
	if not pos then
		-- nowhere clear near this point at all: fall back to homigrad's own spread
		local spread = hg.tpPlayer(base, ply, math.random(1, 24), 0)
		pos = isvector(spread) and spread or base
	end
	ply:SetPos(pos)
	ply:SetLocalVelocity(vector_origin)
	if yaw then ply:SetEyeAngles(Angle(0, yaw, 0)) end

	-- something else may move them on the spawn frame; check once more right after
	timer.Simple(0.1, function()
		if not IsValid(ply) or not ply:Alive() then return end
		local mins, maxs = ply:GetHull()
		local stuck = util.TraceHull({start = ply:GetPos(), endpos = ply:GetPos(), mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = ply})
		if stuck.StartSolid or stuck.Hit then
			local again = FindSafeSpot(ply, base)
			if again then ply:SetPos(again) end
		end
	end)
end

function MODE:GetSettings()
	return self.LoadSettings and self:LoadSettings() or {evacType = "point", vehicle = "van"}
end

--\\ loadouts
local function GiveWeapon(ply, class, extraClips)
	local weapon = ply:Give(class)
	if not IsValid(weapon) then weapon = ply:GetWeapon(class) end
	if IsValid(weapon) and (extraClips or 0) > 0 then
		local clip, ammo = weapon:GetMaxClip1(), weapon:GetPrimaryAmmoType()
		if clip > 0 and ammo >= 0 then ply:GiveAmmo(clip * extraClips, ammo, true) end
	end
	return weapon
end

local function ApplyAttachments(ply, weaponClass, attachments)
	timer.Simple(0.5, function()
		if not IsValid(ply) or not ply:Alive() or not ply:HasWeapon(weaponClass) then return end
		local weapon = ply:GetWeapon(weaponClass)
		if not IsValid(weapon) or not hg.AddAttachmentForce then return end
		for _, attachment in ipairs(attachments) do hg.AddAttachmentForce(ply, weapon, attachment) end
	end)
end

function MODE:ReadLoadout(ply, roleKey)
	local def = self.LoadoutRoles[roleKey]
	if not def then return {} end
	local raw = ply:GetInfo(def.convar)
	local parsed
	if isstring(raw) and raw ~= "" and #raw < 8192 then
		local ok, result = pcall(util.JSONToTable, raw)
		if ok then parsed = result end
	end
	local list = self.SanitizeLoadout(def, parsed)
	if #list == 0 then list = self.SanitizeLoadout(def, def.default) end
	return list, def
end

function MODE:GiveLoadout(ply, roleKey)
	local list, def = self:ReadLoadout(ply, roleKey)
	if not def then return end

	local inv = ply:GetNetVar("Inventory", {})
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_flashlight"] = true
	inv["Weapons"]["hg_sling"] = true
	ply:SetNetVar("Inventory", inv)

	local armor, attachments = {}, {}
	for _, id in ipairs(list) do
		if def.items[id] then
			if string.StartWith(id, "ent_armor_") then
				armor[#armor + 1] = id
			else
				GiveWeapon(ply, id, 2)
				if id == "weapon_handcuffs" then ply:Give("weapon_handcuffs_key") end
			end
		end
	end
	for _, id in ipairs(list) do
		local addon = def.addons[id]
		if not addon then continue end
		local weapon = ply:GetWeapon(addon.parent)
		if not IsValid(weapon) then continue end
		if addon.type == "ammo" then
			local clip, ammo = weapon:GetMaxClip1(), weapon:GetPrimaryAmmoType()
			if clip > 0 and ammo >= 0 then ply:GiveAmmo(clip * (addon.extraClips or 1), ammo, true) end
		elseif addon.type == "attachment" and addon.attachment then
			attachments[addon.parent] = attachments[addon.parent] or {}
			table.insert(attachments[addon.parent], addon.attachment)
		end
	end
	for weaponClass, atts in pairs(attachments) do ApplyAttachments(ply, weaponClass, atts) end
	if hg.AddArmor then
		for _, id in ipairs(armor) do hg.AddArmor(ply, id) end
	end
end

function MODE:GiveVIPKit(ply)
	local inv = ply:GetNetVar("Inventory", {})
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_flashlight"] = true
	ply:SetNetVar("Inventory", inv)

	for _, class in ipairs(self.VIPKit.weapons) do GiveWeapon(ply, class, 2) end
	if hg.AddArmor then
		for _, id in ipairs(self.VIPKit.armor) do hg.AddArmor(ply, id) end
	end
end

--\\ state
function MODE:Publish()
	SetGlobalInt("VIP_Stage", self.Stage or VIP_STAGE_PREP)
	SetGlobalEntity("VIP_Player", IsValid(self.VIP) and self.VIP or NULL)
	SetGlobalString("VIP_Name", IsValid(self.VIP) and self.VIP:Name() or "")
	SetGlobalString("VIP_EvacType", self.EvacType or "point")
	SetGlobalFloat("VIP_CallEnd", self.CallEnd or 0)
	SetGlobalFloat("VIP_EvacReadyAt", self.EvacReadyAt or 0)
	SetGlobalFloat("VIP_EndAt", self.EndAt or 0)
	SetGlobalInt("VIP_Winner", self.Winner or 0)
	SetGlobalEntity("VIP_Vehicle", IsValid(self.Vehicle) and self.Vehicle or NULL)
	self:SendObjectives()
end

-- the hidden cell areas only go to the VIP's phone (for the beeping, nothing is drawn), and the evac
-- location only goes to the VIP's side once the evac has actually arrived. Attackers get nothing.
function MODE:SendObjectives()
	local stage = self.Stage or VIP_STAGE_PREP
	local cells = (stage == VIP_STAGE_CALLPOINT or stage == VIP_STAGE_CALLING) and self.CellZones or {}
	local evacKnown = stage >= VIP_STAGE_READY and self.EvacPos

	for _, ply in player.Iterator() do
		local role = ply:GetNWString("VIPRole")
		local sendCells = ply == self.VIP and cells or {}
		local count = math.min(#sendCells, 15)
		net.Start("vip_objectives")
			net.WriteUInt(count, 4)
			for i = 1, count do net.WriteVector(sendCells[i]) end
			net.WriteVector((role ~= "Attacker" and evacKnown) or vector_origin)
		net.Send(ply)
	end
	self.NextObjectiveSend = CurTime() + 2
end

function MODE:Reset()
	self.Stage = VIP_STAGE_PREP
	self.Winner = nil
	self.VIP = nil
	self.Players = {}
	self.CallPos, self.EvacPos, self.EvacAng = nil, nil, nil
	self.CellZones, self.CallCell, self.SignalCell = {}, nil, nil
	self.CallEnd, self.EvacReadyAt, self.EndAt = 0, 0, 0
	self.Vehicle = nil
	self.Started = false
	self.Evacuated = false
	self.EndReason = nil
	self.HadAttackers = false
	timer.Remove("VIP_Think")
	for _, ply in player.Iterator() do
		ply:SetNWString("VIPRole", "")
		ply.VIPSpawn = nil
	end
end

function MODE:CanLaunch()
	return #Participants() >= self.MinPlayers
end

function MODE:GetTeamSpawn()
	local defenders, attackers = {}, {}
	for _, point in ipairs(PointPositions("VIP_Defenders")) do defenders[#defenders + 1] = point.pos end
	for _, point in ipairs(PointPositions("VIP_Attackers")) do attackers[#attackers + 1] = point.pos end
	return attackers, defenders
end

function MODE:Intermission()
	game.CleanUpMap()
	self:Reset()

	local settings = self:GetSettings()
	self.EvacType = VIP_EVAC_TYPES[settings.evacType] and settings.evacType or "point"
	self.EvacVehicle = VIP_EVAC_VEHICLES[settings.vehicle] and settings.vehicle or "van"

	local players = Participants()
	table.Shuffle(players)
	self.Players = players

	for _, ply in ipairs(players) do
		ply:KillSilent()
		ply:SetupTeam(TEAM_ATTACK)
	end

	if #players < self.MinPlayers then
		self.Winner = 3
		PrintMessage(HUD_PRINTTALK, "VIP Escort needs at least " .. self.MinPlayers .. " players.")
		self:Publish()
		return
	end

	-- roles: 1 VIP, about a third defenders, the rest attackers (always at least one attacker)
	local defenders = math.Clamp(math.floor((#players - 1) / 3), 1, #players - 2)

	-- spawns: real player spawns on the floor with room to stand
	local candidates = GroundedSpots(SpawnCandidates())
	if #candidates == 0 then candidates = SpawnCandidates() end
	local defendPos = PickPoint("VIP_Defenders", candidates[math.random(math.max(#candidates, 1))])
	local attackPos = PickPoint("VIP_Attackers", defendPos and PickFar(candidates, {defendPos}) or nil)
	defendPos = defendPos or (zb:GetRandomSpawn())
	attackPos = attackPos or (zb:GetRandomSpawn())

	-- objectives only go where the VIP can actually walk to
	local reachable = ReachableNavSpots(defendPos) or candidates

	-- hidden cell areas: spread out, away from both spawns
	self.CellZones = {}
	local adminCells = PointPositions("VIP_CallPoint")
	if #adminCells > 0 then
		table.Shuffle(adminCells)
		for i = 1, math.min(#adminCells, MODE.CellCount or 3) do
			self.CellZones[#self.CellZones + 1] = Ground(adminCells[i].pos) or adminCells[i].pos
		end
	else
		for _ = 1, MODE.CellCount or 3 do
			local avoid = {defendPos, attackPos}
			for _, cell in ipairs(self.CellZones) do avoid[#avoid + 1] = cell end
			local cell = PickFar(reachable, {defendPos, attackPos}, avoid, 900)
			if not cell then break end
			self.CellZones[#self.CellZones + 1] = cell
		end
	end
	if #self.CellZones == 0 then self.CellZones[1] = attackPos end
	self.CallPos = self.CellZones[1]

	-- evac: away from the cell areas and both spawns
	local evacPos, evacAng = PickPoint("VIP_Evac")
	if not evacPos then
		evacPos = PickFar(reachable, self.CellZones, {attackPos, defendPos}, 900) or defendPos
	end
	self.EvacPos, self.EvacAng = evacPos, evacAng or Angle(0, 0, 0)

	for i, ply in ipairs(players) do
		local role = i == 1 and "VIP" or (i <= defenders + 1) and "Defender" or "Attacker"
		ply:SetNWString("VIPRole", role)
		ply.VIPTeam = role == "Attacker" and TEAM_ATTACK or TEAM_DEFEND
		ply.VIPSpawn = role == "Attacker" and attackPos or defendPos
		ply:SetTeam(ply.VIPTeam)
	end
	self.VIP = players[1]

	-- homicide style round commence: music for everyone, then each player gets their own role screen
	MODE.RoundBeginSequence = ((MODE.RoundBeginSequence or 0) + 1) % 65536
	for _, ply in ipairs(players) do
		net.Start("vip_roundbegin")
			net.WriteUInt(MODE.RoundBeginSequence, 16)
			net.WriteString(ply:GetNWString("VIPRole"))
			net.WriteString(self.EvacType)
		net.Send(ply)
	end

	self:Publish()
end

function MODE:GiveEquipment()
end

function MODE:SpawnAs(ply, role, pos, index, yaw)
	ply:SetNWString("VIPRole", role)
	ply.VIPTeam = role == "Attacker" and TEAM_ATTACK or TEAM_DEFEND

	ApplyAppearance(ply, nil, nil, nil, true)
	ply:SetTeam(ply.VIPTeam)
	ply:Spawn()
	ply:SetTeam(ply.VIPTeam)
	if not ply:Alive() then return false end

	if role == "Defender" or role == "Reinforcement" then
		ply:SetPlayerClass("swat")
	elseif role == "Attacker" then
		ply:SetPlayerClass("terrorist")
	else
		ply:SetPlayerClass()
	end

	if pos then self:PlaceSafely(ply, pos, yaw) end

	ply:SetSuppressPickupNotices(true)
	ply:StripWeapons()
	ply:RemoveAllAmmo()

	if role == "VIP" then
		ply:Give("weapon_vip_phone")
		self:GiveVIPKit(ply)
	elseif role == "Attacker" then
		self:GiveLoadout(ply, "attacker")
	else
		self:GiveLoadout(ply, "defender")
		if hg.AddArmor then hg.AddArmor(ply, self.DefenderArmor) end
	end

	local hands = ply:Give("weapon_hands_sh")
	if IsValid(hands) then ply:SelectWeapon("weapon_hands_sh") end
	timer.Simple(1, function() if IsValid(ply) then ply:SetSuppressPickupNotices(false) end end)

	zb.GiveRole(ply, ROLE_NAMES[role] or role, ROLE_COLORS[role] or color_white)
	return true
end

function MODE:RoundStart()
	if self.Winner then return end
	self.Started = true

	-- the VIP and defenders share a spawn, so count per team to spread everyone out
	local counters = {}
	for _, ply in ipairs(self.Players) do
		if not IsValid(ply) then continue end
		local role = ply:GetNWString("VIPRole")
		if role == "" then continue end
		local key = role == "Attacker" and TEAM_ATTACK or TEAM_DEFEND
		counters[key] = (counters[key] or 0) + 1
		self:SpawnAs(ply, role, ply.VIPSpawn, counters[key])
		if role == "Attacker" then self.HadAttackers = true end
	end

	self.Stage = VIP_STAGE_CALLPOINT
	self.EndAt = CurTime() + self.ROUND_TIME
	hg.UpdateRoundTime(self.ROUND_TIME, CurTime(), CurTime())
	self:Publish()

	-- wait for the round commence screen to finish before telling the VIP what to do
	local vip = self.VIP
	timer.Simple(math.max((self.IntroDuration or 7) - 1, 0), function()
		if IsValid(vip) and vip == MODE.VIP and MODE.Stage == VIP_STAGE_CALLPOINT then
			Notify(vip, "Take out your phone and follow the beeps to find a cell signal.", "gold")
		end
	end)

	timer.Create("VIP_Think", 0.2, 0, function()
		local mode = CurrentRound()
		if mode ~= MODE or zb.ROUND_STATE ~= 1 then return end
		MODE:FastThink()
	end)
end

--\\ the phone call
-- which hidden cell area the player is standing in, if any
function MODE:CellAt(ply)
	if not Standing(ply) then return end
	local pos = ply:GetPos()
	for i, cell in ipairs(self.CellZones or {}) do
		if pos:DistToSqr(cell) <= self.CallRadius ^ 2 then return i end
	end
end

function MODE:InCallRange(ply)
	if self.CallCell then
		local cell = self.CellZones[self.CallCell]
		return Standing(ply) and cell and ply:GetPos():DistToSqr(cell) <= self.CallRadius ^ 2
	end
	return self:CellAt(ply) ~= nil
end

function MODE:TryStartCall(ply, phone)
	if zb.ROUND_STATE ~= 1 or ply ~= self.VIP then return end
	if self.Stage ~= VIP_STAGE_CALLPOINT then
		if self.Stage == VIP_STAGE_CALLING then Notify(ply, "You're already on the line.") end
		if self.Stage >= VIP_STAGE_INBOUND then Notify(ply, "The evac is already on its way.") end
		return false
	end
	local cell = self:CellAt(ply)
	if not cell then
		Notify(ply, "No signal here. Follow the beeps to find a cell signal.", "bad")
		ply:EmitSound("buttons/button10.wav", 55)
		return false
	end

	self.CallCell = cell
	self.CallPos = self.CellZones[cell]
	self.Stage = VIP_STAGE_CALLING
	self.CallEnd = CurTime() + self.CallDuration
	ply:EmitSound("rem_iedcall.mp3", 70)
	self:Publish()
	Notify(ply, "Calling the evac... stay in the signal area.", "gold")
	return true
end

-- lowers the phone from the VIP's ear once the call is over
function MODE:EndPhoneCall()
	local phone = IsValid(self.VIP) and self.VIP:GetWeapon("weapon_vip_phone")
	if IsValid(phone) and phone.EndCallAnim then phone:EndCallAnim() end
end

function MODE:CallSucceeded()
	self.Stage = VIP_STAGE_INBOUND
	self.EvacReadyAt = CurTime() + self.EvacDelay
	self.CallCell = nil
	self:Publish()

	self:EndPhoneCall()
	Notify("defense", "The evac is on its way. You'll be told where it is in " .. self.EvacDelay .. " seconds.", "good")
	Notify("attack", "The VIP called for an evac. You have " .. self.EvacDelay .. " seconds.", "bad")
	self:SpawnReinforcements()
	self:SendObjectives() -- reinforcements may have been attackers before
end

function MODE:CallFailed(reason)
	self.Stage = VIP_STAGE_CALLPOINT
	self.CallEnd = 0
	self.CallCell = nil
	self:Publish()
	self:EndPhoneCall()
	if IsValid(self.VIP) then
		Notify(self.VIP, reason or "The call dropped. Find a signal and try again.", "bad")
		self.VIP:EmitSound("buttons/button10.wav", 55)
	end
end

-- 4 dead players come back as defenders at the evac point
function MODE:SpawnReinforcements()
	local pool, picked = {}, {}
	for _, ply in player.Iterator() do
		if ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
		if ply.afkTime2 and ply.afkTime2 > 60 then continue end
		local role = ply:GetNWString("VIPRole")
		-- dead defenders get first pick, then anyone else
		pool[#pool + 1] = {ply = ply, weight = (role == "Defender" or role == "Reinforcement") and 2 or 1, rand = math.random()}
	end
	table.sort(pool, function(a, b)
		if a.weight ~= b.weight then return a.weight > b.weight end
		return a.rand > b.rand
	end)
	for i = 1, math.min(#pool, self.Reinforcements) do picked[#picked + 1] = pool[i].ply end

	-- stand them a little to the side when a vehicle is going to land on the point
	local base = self.EvacPos
	if self.EvacType == "vehicle" then
		local side = (self.EvacAng or Angle()):Right() * 260
		local tr = util.TraceHull({start = self.EvacPos + Vector(0, 0, 36), endpos = self.EvacPos + side + Vector(0, 0, 36), mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 36), mask = MASK_PLAYERSOLID})
		base = tr.HitPos - Vector(0, 0, 36)
	end

	local count = 0
	for i, ply in ipairs(picked) do
		if self:SpawnAs(ply, "Reinforcement", base, i) then
			count = count + 1
			ply:ScreenFade(SCREENFADE.IN, color_black, 1, 0)
			net.Start("vip_reinforced")
			net.Send(ply)
		end
	end
	if count > 0 then
		Notify("defense", count .. " defender" .. (count == 1 and " has" or "s have") .. " arrived at the evac point.", "good")
	end
end

--\\ evac
function MODE:SpawnEvacVehicle()
	local info = VIP_EVAC_VEHICLES[self.EvacVehicle] or VIP_EVAC_VEHICLES.van
	local pos = self.EvacPos + Vector(0, 0, 20)
	local ang = Angle(0, (self.EvacAng or Angle()).y, 0)

	local ent
	if info.class and scripted_ents.GetStored(info.class) then
		ent = ents.Create(info.class)
	end
	if not IsValid(ent) then
		ent = ents.Create("prop_physics")
		if IsValid(ent) then ent:SetModel(info.model) end
	end
	if not IsValid(ent) then return end

	ent:SetPos(pos)
	ent:SetAngles(ang)
	ent:Spawn()
	ent:Activate()
	ent.VIPEvacVehicle = true

	-- static: it never moves and nobody can drive off with it
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	ent:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	timer.Simple(3, function()
		if IsValid(ent) then ent:SetCollisionGroup(COLLISION_GROUP_NONE) end
	end)

	self.Vehicle = ent
	sound.Play(self.EvacVehicle == "heli" and "snd_jack_hmcd_heli2.mp3" or "vehicles/v8/v8_stop1.wav", pos, 100, 100)
end

function MODE:EvacReady()
	self.Stage = VIP_STAGE_READY
	if self.EvacType == "vehicle" then self:SpawnEvacVehicle() end
	self:Publish()
	Notify("defense", self.EvacType == "vehicle" and "The evac vehicle has arrived. Get the VIP to it!" or "The evac is ready. Get the VIP to the extraction point!", "good")
	Notify("attack", "The evac has arrived. Don't let the VIP reach it!", "bad")
end

function MODE:VIPEvacuated()
	if self.Winner then return end
	self.Stage = VIP_STAGE_DONE
	self.Evacuated = true
	self.EndReason = "escaped"
	self.Winner = TEAM_DEFEND
	self:Publish()
end

function MODE:FastThink()
	if self.Winner then return end
	-- keep late joiners and people who changed sides up to date
	if CurTime() >= (self.NextObjectiveSend or 0) then self:SendObjectives() end
	local vip = self.VIP

	-- with the phone out, the VIP is told when they walk into or out of a cell area
	if self.Stage == VIP_STAGE_CALLPOINT and IsValid(vip) and vip:Alive() then
		local weapon = vip:GetActiveWeapon()
		local phoneOut = IsValid(weapon) and weapon:GetClass() == "weapon_vip_phone"
		local cell = phoneOut and self:CellAt(vip) or nil
		if cell ~= self.SignalCell then
			if cell then
				Notify(vip, "You've got signal here. Press LMB to call the evac.", "good")
			elseif self.SignalCell and phoneOut then
				Notify(vip, "Signal lost.", "bad")
			end
			self.SignalCell = cell
		end
	end

	if self.Stage == VIP_STAGE_CALLING then
		if not IsValid(vip) or not vip:Alive() then return end
		if not self:InCallRange(vip) then
			self:CallFailed("You left the signal area. The call dropped.")
		elseif CurTime() >= self.CallEnd then
			self:CallSucceeded()
		end
	elseif self.Stage == VIP_STAGE_INBOUND then
		if CurTime() >= self.EvacReadyAt then self:EvacReady() end
	elseif self.Stage == VIP_STAGE_READY then
		if not Standing(vip) then return end
		if self.EvacType == "vehicle" and IsValid(self.Vehicle) then
			if vip:GetPos():DistToSqr(self.Vehicle:WorldSpaceCenter()) <= self.VehicleRadius ^ 2 then self:VIPEvacuated() end
		elseif vip:GetPos():DistToSqr(self.EvacPos) <= self.EvacRadius ^ 2 then
			self:VIPEvacuated()
		end
	end
end

function MODE:RoundThink()
end

function MODE:ShouldRoundEnd()
	if self.Winner then return true end
	if not self.Started then return false end

	if not IsValid(self.VIP) or not self.VIP:Alive() then
		self.Winner = TEAM_ATTACK
		self.EndReason = "died"
		return true
	end

	if self.HadAttackers then
		local attackersAlive = false
		for _, ply in player.Iterator() do
			if ply:Alive() and ply:GetNWString("VIPRole") == "Attacker" then attackersAlive = true break end
		end
		if not attackersAlive then
			self.Winner = TEAM_DEFEND
			self.EndReason = "wiped"
			return true
		end
	end

	if self.EndAt > 0 and CurTime() >= self.EndAt then
		self.Winner = TEAM_ATTACK
		self.EndReason = "timeout"
		return true
	end

	return false
end

function MODE:EndRound()
	timer.Remove("VIP_Think")
	local winner = self.Winner or 3
	self.Stage = VIP_STAGE_DONE
	self:Publish()
	SetGlobalInt("VIP_Winner", winner)

	if winner == TEAM_DEFEND then
		PrintMessage(HUD_PRINTTALK, self.Evacuated and "The VIP made it out." or "The attackers were wiped out.")
	elseif winner == TEAM_ATTACK then
		PrintMessage(HUD_PRINTTALK, "The VIP didn't make it. Attackers win.")
	end

	for _, ply in player.Iterator() do
		local role = ply:GetNWString("VIPRole")
		local onDefense = role == "VIP" or role == "Defender" or role == "Reinforcement"
		local won = (winner == TEAM_DEFEND and onDefense) or (winner == TEAM_ATTACK and role == "Attacker")
		if ply.GiveExp and ply.GiveSkill then
			if won then
				ply:GiveExp(math.random(15, 30))
				ply:GiveSkill(math.Rand(0.1, 0.15))
			elseif role ~= "" then
				ply:GiveSkill(-math.Rand(0.05, 0.1))
			end
		end
		if ply.PlayerClassName == "swat" or ply.PlayerClassName == "terrorist" then ply:SetPlayerClass() end
	end
end

-- the line under ROUND CLEAR on the end of round screen (sh_clearround.lua)
local END_TEXT = {
	died = {"The VIP Has Died", Color(220, 60, 60)},
	escaped = {"The VIP Has Escaped", Color(80, 140, 255)},
	wiped = {"The Attackers Have Been Wiped Out", Color(80, 140, 255)},
	timeout = {"The VIP Didn't Make It Out In Time", Color(220, 60, 60)},
}
function MODE:GetRoundEndText()
	local entry = END_TEXT[self.EndReason or ""]
	if entry then return entry[1], entry[2] end
	if self.Winner == 3 then return "Not Enough Players", Color(235, 235, 235) end
end

function MODE:CheckAlivePlayers()
	return zb:CheckAliveTeams(true)
end

-- the VIP dying ends the round right away, attackers win
function MODE:VIPDied()
	if zb.ROUND_STATE ~= 1 or self.Winner or not self.Started then return end
	self.Winner = TEAM_ATTACK
	self.EndReason = "died"
	self.Stage = VIP_STAGE_DONE
	self:Publish()
	zb:EndRound()
end

local function CheckVIPDeath(ply)
	if zb.CROUND ~= "vip" or not IsValid(ply) or ply ~= MODE.VIP then return end
	MODE:VIPDied()
end
hook.Add("PlayerDeath", "VIP_VIPDied", CheckVIPDeath)
hook.Add("PlayerSilentDeath", "VIP_VIPDied", CheckVIPDeath)
hook.Add("Player_Death", "VIP_VIPDied", CheckVIPDeath)
hook.Add("PlayerDisconnected", "VIP_VIPDied", CheckVIPDeath)

-- nobody respawns on their own during the round; reinforcements are spawned by the mode
function MODE:CanSpawn()
	return false
end

-- only the VIP can carry the phone
hook.Add("PlayerCanPickupWeapon", "VIP_PhoneOwner", function(ply, weapon)
	if zb.CROUND ~= "vip" or not IsValid(weapon) or weapon:GetClass() ~= "weapon_vip_phone" then return end
	if ply ~= MODE.VIP then return false end
end)

-- only defenders can climb into the evac vehicle, and the VIP getting in counts as evacuated
local function VehicleOf(ent)
	while IsValid(ent) do
		if ent.VIPEvacVehicle then return ent end
		ent = ent:GetParent()
	end
end

hook.Add("CanPlayerEnterVehicle", "VIP_EvacVehicle", function(ply, seat)
	if zb.CROUND ~= "vip" or not VehicleOf(seat) then return end
	if ply:GetNWString("VIPRole") == "Attacker" then return false end
end)

hook.Add("PlayerEnteredVehicle", "VIP_EvacVehicle", function(ply, seat)
	if zb.CROUND ~= "vip" or zb.ROUND_STATE ~= 1 or ply ~= MODE.VIP or not VehicleOf(seat) then return end
	MODE:VIPEvacuated()
end)

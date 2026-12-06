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
	Defender = "SWAT Member",
	Reinforcement = "Evac Team",
	Attacker = "Anarchist",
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

local function PickPoint(group, fallback)
	local points = PointPositions(group)
	if #points > 0 then
		local point = points[math.random(#points)]
		return Ground(point.pos) or point.pos, point.ang
	end
	return fallback, nil
end

--\\ map analysis
-- Where things go on maps nobody has set up by hand.
-- The old picker used the map's spawn entities and the farthest navmesh areas, which on a lot of
-- maps means one spawn room for both teams, or objectives on roofs, ledges, in the skybox gap or
-- behind sealed doors. Now:
--  * every point any mode saved for this map (loot, TDM / CRI / riot spawns, random spawns...) counts
--    as an "anchor": a spot a person already chose inside the playable area. With the map's own spawn
--    entities, those are the backbone of everything VIP picks.
--  * with a navmesh, the walkable floor near those anchors fills the gaps, and every distance is a
--    WALKING distance (Dijkstra over the navmesh) that won't climb ledges a player can't climb.
--  * team spawns reuse the map's own opposing team spawns when it has them.
--  * call areas sit in the middle band of the walk (not at the far edges), spread apart, away from
--    the anarchist spawn. The evac sits past them, away from both spawns, and for a vehicle it needs
--    open flat ground (and open sky for the helicopter).
-- Admin-placed VIP points (vip_setup) still always win.
local SPAWN_CLASSES = {"info_player_start", "info_player_deathmatch", "info_player_counterterrorist", "info_player_terrorist", "info_player_combine", "info_player_rebel"}
local SKIP_GROUPS = {Example = true, VIP_CallPoint = true, VIP_Evac = true, VIP_Defenders = true, VIP_Attackers = true}
local TEAM_PAIRS = {
	{"HMCD_TDM_CT", "HMCD_TDM_T"},
	{"HMCD_CRI_CT", "HMCD_CRI_T"},
	{"RIOT_TDM_LAW", "RIOT_TDM_RIOTERS"},
	{"HMCD_ARENA_CT", "HMCD_ARENA_T"},
}
local MAX_STEP_UP = 58          -- higher than this between two nav areas isn't walkable
local NAV_FILL_RANGE = 900      -- navmesh floor this close to an anchor counts as playable
local MIN_TEAM_SPAWN_GAP = 1200 -- the two team spawns are never closer than this (when the map allows)

local function HasNav()
	return navmesh and navmesh.IsLoaded and navmesh.IsLoaded() and navmesh.GetNavAreaCount() > 0
end

local function OpenBox(pos, half, height)
	local tr = util.TraceHull({start = pos + Vector(0, 0, 6), endpos = pos + Vector(0, 0, 6), mins = Vector(-half, -half, 0), maxs = Vector(half, half, height), mask = MASK_PLAYERSOLID})
	return not tr.Hit and not tr.StartSolid
end

local function SkyAbove(pos)
	local tr = util.TraceLine({start = pos + Vector(0, 0, 64), endpos = pos + Vector(0, 0, 6000), mask = MASK_SOLID_BRUSHONLY})
	return tr.HitSky or not tr.Hit
end

-- puts a spot on walkable floor. With a navmesh it has to be on (or right next to) a nav area.
local function Snap(pos, useNav)
	if useNav then
		local area = navmesh.GetNearestNavArea(pos, false, 200, false, true)
		if not area or area:IsUnderwater() then return end
		local onArea = area:GetClosestPointOnArea(pos)
		if not onArea or math.abs(onArea.z - pos.z) > 100 then return end
		local ground = Ground(onArea)
		if ground and Standable(ground) then return ground, area end
		return
	end
	local ground = Ground(pos)
	if ground and Standable(ground) then return ground end
end

local function RawAnchorPositions()
	local list = {}
	for group in pairs(zb.Points or {}) do
		if SKIP_GROUPS[group] then continue end
		for _, point in ipairs(zb.GetMapPoints(group) or {}) do
			if istable(point) and isvector(point.pos) then list[#list + 1] = point.pos end
		end
	end
	for _, class in ipairs(SPAWN_CLASSES) do
		for _, ent in ipairs(ents.FindByClass(class)) do list[#list + 1] = ent:GetPos() end
	end
	return list
end

local function AddSpot(spots, grid, pos, area, anchor)
	local key = math.floor(pos.x / 64) .. ":" .. math.floor(pos.y / 64) .. ":" .. math.floor(pos.z / 64)
	if grid[key] then
		if anchor then grid[key].anchor = true end
		return
	end
	local spot = {pos = pos, area = area, anchor = anchor, sky = SkyAbove(pos)}
	grid[key] = spot
	spots[#spots + 1] = spot
end

local layoutCache = {}

-- every usable spot on the map: {pos, area (nav), anchor (hand placed / spawn entity), sky}
local function MapSpots()
	local raw = RawAnchorPositions()
	local cacheKey = game.GetMap() .. "#" .. #raw .. "#" .. (HasNav() and navmesh.GetNavAreaCount() or 0)
	if layoutCache.key == cacheKey then return layoutCache.spots, layoutCache.useNav end

	local function Build(useNav)
		local spots, grid, anchors = {}, {}, {}
		for _, pos in ipairs(raw) do
			local ground, area = Snap(pos, useNav)
			if ground then
				AddSpot(spots, grid, ground, area, true)
				anchors[#anchors + 1] = ground
			end
		end

		if useNav and #anchors > 0 then
			-- walkable floor near the anchors, so places nobody marked still get used
			local cell = NAV_FILL_RANGE
			local near = {}
			for _, a in ipairs(anchors) do
				local k = math.floor(a.x / cell) .. ":" .. math.floor(a.y / cell)
				near[k] = near[k] or {}
				table.insert(near[k], a)
			end
			local rangeSqr = NAV_FILL_RANGE * NAV_FILL_RANGE
			for _, area in ipairs(navmesh.GetAllNavAreas()) do
				if area:IsUnderwater() or area:GetSizeX() < 40 or area:GetSizeY() < 40 then continue end
				local center = area:GetCenter()
				local cx, cy = math.floor(center.x / cell), math.floor(center.y / cell)
				local close = false
				for dx = -1, 1 do
					for dy = -1, 1 do
						for _, a in ipairs(near[(cx + dx) .. ":" .. (cy + dy)] or {}) do
							if math.abs(a.z - center.z) < 400 and a:DistToSqr(center) < rangeSqr then close = true break end
						end
						if close then break end
					end
					if close then break end
				end
				if close then
					local ground = Ground(center)
					if ground and Standable(ground) then AddSpot(spots, grid, ground, area, false) end
				end
			end
		end
		return spots, #anchors
	end

	local useNav = HasNav()
	local spots, anchorCount = Build(useNav)
	-- a broken or partial navmesh: work from the hand-placed spots alone instead
	if useNav and anchorCount < 6 and #raw >= 6 then
		useNav = false
		spots = Build(false)
	end

	layoutCache = {key = cacheKey, spots = spots, useNav = useNav}
	return spots, useNav
end

-- tiny binary heap for the walking distance search
local function HeapPush(heap, cost, item)
	local n = #heap + 1
	heap[n] = {cost, item}
	while n > 1 do
		local parent = math.floor(n / 2)
		if heap[parent][1] <= heap[n][1] then break end
		heap[parent], heap[n] = heap[n], heap[parent]
		n = parent
	end
end

local function HeapPop(heap)
	local top = heap[1]
	local last = table.remove(heap)
	if #heap > 0 then
		heap[1] = last
		local n = 1
		while true do
			local l, r, small = n * 2, n * 2 + 1, n
			if heap[l] and heap[l][1] < heap[small][1] then small = l end
			if heap[r] and heap[r][1] < heap[small][1] then small = r end
			if small == n then break end
			heap[small], heap[n] = heap[n], heap[small]
			n = small
		end
	end
	return top
end

-- walking distance from `from` to every nav area you can actually walk to (area id -> distance)
local function WalkField(from)
	local start = navmesh.GetNearestNavArea(from, false, 400, false, true)
	if not start then return end
	local dist = {[start:GetID()] = from:Distance(start:GetCenter())}
	local heap = {}
	HeapPush(heap, dist[start:GetID()], start)
	local visited = 0
	while #heap > 0 and visited < 40000 do
		local entry = HeapPop(heap)
		local cost, area = entry[1], entry[2]
		if cost > (dist[area:GetID()] or math.huge) then continue end
		visited = visited + 1
		local center = area:GetCenter()
		for _, nextArea in ipairs(area:GetAdjacentAreas()) do
			if area:ComputeAdjacentConnectionHeightChange(nextArea) > MAX_STEP_UP then continue end
			local id = nextArea:GetID()
			local newCost = cost + center:Distance(nextArea:GetCenter())
			if newCost < (dist[id] or math.huge) then
				dist[id] = newCost
				HeapPush(heap, newCost, nextArea)
			end
		end
	end
	return dist
end

-- distance function for spots: walking distance with a navmesh, straight line without
local function DistanceFrom(origin, useNav)
	if useNav then
		local field = WalkField(origin)
		if field then
			return function(spot)
				if not spot.area then return end
				local d = field[spot.area:GetID()]
				return d and (d + spot.area:GetCenter():Distance(spot.pos)) or nil
			end
		end
	end
	return function(spot) return math.sqrt(origin:DistToSqr(spot.pos)) end
end

local function SnappedGroup(group, useNav)
	local list = {}
	if not zb.Points[group] then return list end
	for _, point in ipairs(zb.GetMapPoints(group) or {}) do
		if istable(point) and isvector(point.pos) then
			local ground = Snap(point.pos, useNav) or Ground(point.pos)
			if ground then list[#list + 1] = ground end
		end
	end
	return list
end

local function RandomFrom(list) return list[math.random(#list)] end

-- picks from `spots` whose distance (by `distFn`) falls in [lo, hi] of the farthest reachable one
local function InBand(spots, distFn, lo, hi, filter)
	local scored, maxD = {}, 0
	for _, spot in ipairs(spots) do
		local d = distFn(spot)
		if d then
			scored[#scored + 1] = {spot = spot, d = d}
			if d > maxD then maxD = d end
		end
	end
	local result = {}
	for _, s in ipairs(scored) do
		if s.d >= maxD * lo and s.d <= maxD * hi and (not filter or filter(s.spot, s.d)) then
			result[#result + 1] = s
		end
	end
	return result, maxD
end

-- the two team spawns: admin points, else the map's own opposing team spawns, else worked out
function MODE:PickTeamSpawns(spots, useNav)
	local adminDef, adminAtk = PointPositions("VIP_Defenders"), PointPositions("VIP_Attackers")
	local defendPos, attackPos, defendAng, attackAng

	if #adminDef > 0 then
		local p = RandomFrom(adminDef)
		defendPos, defendAng = Ground(p.pos) or p.pos, p.ang
	end
	if #adminAtk > 0 then
		local p = RandomFrom(adminAtk)
		attackPos, attackAng = Ground(p.pos) or p.pos, p.ang
	end
	if defendPos and attackPos then return defendPos, attackPos, defendAng, attackAng end

	-- the map's own opposing team spawns (TDM, crisis response, riot, arena)
	if not defendPos and not attackPos then
		for _, pair in ipairs(TEAM_PAIRS) do
			local a, b = SnappedGroup(pair[1], useNav), SnappedGroup(pair[2], useNav)
			if #a > 0 and #b > 0 then
				local pa = RandomFrom(a)
				local best, bestD = nil, 0
				for _, pb in ipairs(b) do
					local d = pa:Distance(pb)
					if d > bestD then best, bestD = pb, d end
				end
				if best and bestD >= MIN_TEAM_SPAWN_GAP then
					if math.random(2) == 1 then return pa, best end
					return best, pa
				end
			end
		end
	end

	-- worked out from the map: the VIP side starts on a hand-placed spot when there is one
	if not defendPos then
		local pool = {}
		for _, spot in ipairs(spots) do if spot.anchor then pool[#pool + 1] = spot end end
		if #pool == 0 then pool = spots end
		if #pool == 0 then return end
		if attackPos then
			-- keep the VIP side well away from an admin-placed anarchist spawn
			local band = InBand(pool, DistanceFrom(attackPos, useNav), 0.55, 0.9)
			defendPos = (#band > 0 and RandomFrom(band).spot or RandomFrom(pool)).pos
		else
			defendPos = RandomFrom(pool).pos
		end
	end
	if not attackPos then
		-- far from the VIP side but not the farthest corner of the map (that's where the dead ends are)
		local distFn = DistanceFrom(defendPos, useNav)
		local band = InBand(spots, distFn, 0.6, 0.9, function(spot) return spot.anchor end)
		if #band == 0 then band = InBand(spots, distFn, 0.6, 0.95) end
		if #band == 0 then band = InBand(spots, distFn, 0.3, 1) end
		if #band > 0 then attackPos = RandomFrom(band).spot.pos end
	end
	return defendPos, attackPos, defendAng, attackAng
end

-- spread picks: each new one as far as possible from the ones already taken
local function SpreadPick(band, count, minGap, taken)
	local chosen = {}
	taken = taken or {}
	for _ = 1, count do
		local scored = {}
		for _, s in ipairs(band) do
			local closest = math.huge
			for _, other in ipairs(chosen) do closest = math.min(closest, s.spot.pos:Distance(other)) end
			for _, other in ipairs(taken) do closest = math.min(closest, s.spot.pos:Distance(other)) end
			if closest >= minGap then scored[#scored + 1] = {s = s, gap = closest} end
		end
		if #scored == 0 then break end
		table.sort(scored, function(a, b) return a.gap > b.gap end)
		-- a little randomness among the best few so rounds on the same map differ
		local pick = scored[math.random(math.min(#scored, #chosen == 0 and #scored or 4))]
		chosen[#chosen + 1] = pick.s.spot.pos
	end
	return chosen
end

function MODE:PickCellZones(spots, useNav, defendPos, attackPos)
	local admin = PointPositions("VIP_CallPoint")
	local cells = {}
	if #admin > 0 then
		table.Shuffle(admin)
		for i = 1, math.min(#admin, self.CellCount or 3) do
			cells[#cells + 1] = Ground(admin[i].pos) or admin[i].pos
		end
		return cells
	end

	local fromDefend = DistanceFrom(defendPos, useNav)
	local count = self.CellCount or 3
	local farFromAttack = function(gap) return function(spot) return spot.pos:Distance(attackPos) >= gap end end

	-- middle of the walk: a real trip for the VIP, but never the far edges of the map
	local tries = {
		{0.3, 0.75, 1000, 800},
		{0.2, 0.85, 800, 600},
		{0.1, 0.95, 600, 400},
		{0, 1, 0, 0},
	}
	for _, t in ipairs(tries) do
		local band = InBand(spots, fromDefend, t[1], t[2], farFromAttack(t[3]))
		cells = SpreadPick(band, count, t[4], {defendPos})
		if #cells >= count then break end
	end
	return cells
end

local EVAC_CLEARANCE = {
	point = {half = 24, height = 72},
	van = {half = 130, height = 110},
	hl2van = {half = 130, height = 110},
	heli = {half = 220, height = 200, sky = true},
}

function MODE:PickEvac(spots, useNav, defendPos, attackPos, cells)
	local evacPos, evacAng = PickPoint("VIP_Evac")
	if evacPos then return evacPos, evacAng end

	local kind = self.EvacType == "vehicle" and (self.EvacVehicle or "van") or "point"
	local need = EVAC_CLEARANCE[kind] or EVAC_CLEARANCE.van
	local fromDefend = DistanceFrom(defendPos, useNav)
	local cellFields = {}
	for _, cell in ipairs(cells) do cellFields[#cellFields + 1] = DistanceFrom(cell, useNav) end

	local function FromCells(spot)
		local nearest = math.huge
		for _, fn in ipairs(cellFields) do
			local d = fn(spot)
			if d then nearest = math.min(nearest, d) end
		end
		return nearest
	end

	local tries = {
		{0.35, 0.95, 1000, 1000, true},
		{0.25, 1, 800, 800, true},
		{0.1, 1, 500, 500, true},
		{0, 1, 0, 0, false},
	}
	for _, t in ipairs(tries) do
		local band = InBand(spots, fromDefend, t[1], t[2], function(spot)
			if spot.pos:Distance(attackPos) < t[3] then return false end
			if #cells > 0 and FromCells(spot) < t[4] then return false end
			if t[5] then
				if need.sky and not spot.sky then return false end
				if not OpenBox(spot.pos, need.half, need.height) then return false end
			end
			return true
		end)
		if #band > 0 then
			-- outdoors and farther from the call areas first
			table.sort(band, function(a, b)
				local sa = (a.spot.sky and 1.25 or 1) * math.min(FromCells(a.spot), 4000)
				local sb = (b.spot.sky and 1.25 or 1) * math.min(FromCells(b.spot), 4000)
				return sa > sb
			end)
			local pick = band[math.random(math.min(#band, 5))].spot.pos
			-- face the vehicle along its longest clear direction
			local bestYaw, bestLen = 0, -1
			for yaw = 0, 315, 45 do
				local dir = Angle(0, yaw, 0):Forward()
				local tr = util.TraceLine({start = pick + Vector(0, 0, 40), endpos = pick + Vector(0, 0, 40) + dir * 600, mask = MASK_PLAYERSOLID_BRUSHONLY})
				local len = tr.Fraction
				if len > bestLen then bestYaw, bestLen = yaw, len end
			end
			return pick, Angle(0, bestYaw, 0)
		end
	end
end

-- works out the whole layout for a round: team spawns, call areas, evac
function MODE:BuildLayout()
	local spots, useNav = MapSpots()
	local defendPos, attackPos = self:PickTeamSpawns(spots, useNav)
	defendPos = defendPos or zb:GetRandomSpawn()
	attackPos = attackPos or zb:GetRandomSpawn()

	local cells = self:PickCellZones(spots, useNav, defendPos, attackPos)
	if #cells == 0 then cells[1] = attackPos end

	local evacPos, evacAng = self:PickEvac(spots, useNav, defendPos, attackPos, cells)
	evacPos = evacPos or defendPos
	return {
		defend = defendPos, attack = attackPos,
		cells = cells, evac = evacPos, evacAng = evacAng or Angle(0, 0, 0),
		spotCount = #spots, nav = useNav,
	}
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
	if not pos and navmesh and navmesh.IsLoaded and navmesh.IsLoaded() then
		-- the spot itself is too cramped for the whole team: try the walkable floor around it
		local areas = navmesh.Find(base, 700, 96, 96)
		table.sort(areas, function(a, b) return a:GetCenter():DistToSqr(base) < b:GetCenter():DistToSqr(base) end)
		for i = 1, math.min(#areas, 12) do
			local ground = Ground(areas[i]:GetCenter())
			pos = ground and FindSafeSpot(ply, ground)
			if pos then break end
		end
	end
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

	-- spawns, call areas and evac (see "map analysis" above)
	local layout = self:BuildLayout()
	local defendPos, attackPos = layout.defend, layout.attack
	self.CellZones = layout.cells
	self.CallPos = self.CellZones[1]
	self.EvacPos, self.EvacAng = layout.evac, layout.evacAng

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
		Notify(ply, "No signal here.", "bad")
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
		Notify(self.VIP, "No signal here.", "bad")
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
			self:CallFailed()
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
		PrintMessage(HUD_PRINTTALK, self.Evacuated and "The VIP made it out." or "The anarchists were wiped out.")
	elseif winner == TEAM_ATTACK then
		PrintMessage(HUD_PRINTTALK, "The VIP didn't make it. Anarchists win.")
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
	wiped = {"The Anarchists Have Been Wiped Out", Color(80, 140, 255)},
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

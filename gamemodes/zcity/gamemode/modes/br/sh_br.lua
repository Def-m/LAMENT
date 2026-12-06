-- LAMENT: Danger Zone (Danger Zone / Fortnite style)
-- Map-locked: runs only on its own maps (dz_blacksite, gm_blacksite, dz_county, gm_county and any dz_ map),
-- and those maps run nothing else.
--   * everyone starts in a plane flying across the map (its route is shown before take-off)
--   * jump whenever you like (or get dropped at the end of the route), free fall, open the parachute
--   * loot up (mostly guns and medical, rarer misc) and outlast the gas
--   * the safe zone shrinks in phases; outside it the gas poisons you (hold your breath to cross it)
--   * supply drops with better gear fall during the match
--   * last one standing wins. Map vote after 3 rounds, extending it plays 2 more.
local MODE = MODE

MODE.name = "br"
MODE.PrintName = "Danger Zone"
MODE.Description = "Pick where you spawn, loot up and stay inside the forcefield. Last one standing wins."
MODE.Chance = 0 -- never rolled at random: the round system forces it on its own maps

MODE.ROUND_TIME = 1500 -- safety net, the gas closes completely long before this
MODE.start_time = 3 -- only the empty first round on a fresh map uses this; the pre-flight countdown sets its own time
MODE.end_time = 10
MODE.IntroDuration = 0 -- no round intro: straight to picking a spawn

MODE.RTVRoundLimit = 3 -- the map vote opens after 3 rounds
MODE.RTVExtendRounds = 2 -- "Extend map" plays 2 more
MODE.RTVAfterRoundEnd = true -- let the winner screen and round summary finish before the vote opens

MODE.LootSpawn = false -- loot is placed once at the start of each round instead of spawning near players
MODE.GuiltDisabled = true
MODE.randomSpawns = true
-- free for all: everyone stays on team 0. Must be a function (the round system calls it between rounds)
function MODE:OverrideBalance()
	return true
end

zb.RegisterMapMode("br", {
	maps = {"dz_blacksite", "gm_blacksite", "dz_county", "gm_county"},
	prefixes = {"dz_"},
	-- other versions of the same maps (gm_blacksite_v2, gm_county_night, ...)
	match = function(map)
		return (string.sub(map, 1, 3) == "gm_" or string.sub(map, 1, 3) == "dz_")
			and (string.find(map, "blacksite", 1, true) ~= nil or string.find(map, "county", 1, true) ~= nil)
	end,
})

hg.BR = hg.BR or {}
local BR = hg.BR

BR.SQRT3 = math.sqrt(3)
BR.HEX_COLS = 10

-- drop states (NW2Int "BR_Drop")
BR.DROP_NONE, BR.DROP_PLANE, BR.DROP_FREEFALL, BR.DROP_CANOPY = 0, 1, 2, 3

-- plane and parachute (units per second)
BR.PlaneSpeed = 1100
BR.FreefallSpeed = 520 -- stays under the speed that knocks you over on landing
BR.FreefallSteer = 450
BR.AutoOpen = 1100 -- the chute opens by itself this high above the ground (and can't be cut below it)
BR.ChuteToggle = 0.35 -- seconds between opening and cutting the chute

-- models: the parachute from Profiteers Parachute (its model, textures and sounds ship with LAMENT,
-- its code doesn't) and the Blackhawk from "Glide // Blackhawk" (workshop 3492097849)
BR.ChuteModel = "models/props_survival/parachute/chute.mdl"
BR.ChuteOpenSound = "profiteers/para_open.wav"
BR.ChuteCloseSound = "profiteers/para_close.wav"
BR.HeliWorkshop = "3492097849"
BR.HeliClass = "iw9_veh_blima"
BR.HeliModel = "models/iw9/veh/vulture/chassis.mdl"
BR.HeliRotorModel = "models/iw9/veh/vulture/rotorblur.mdl"
BR.HeliTailRotorModel = "models/iw9/veh/vulture/rearrotorblur.mdl"
BR.HeliRotorOffset = Vector(0, 0, 110)
BR.HeliTailRotorOffset = Vector(-424, -26, 115)
BR.HeliTailRotorAngle = Angle(0, 0, -22)
BR.ParaFall = 280 -- normal descent
BR.ParaDive = 600 -- holding crouch
BR.ParaSteer = 300 -- horizontal speed when steering
BR.ParaAccel = 700
BR.ParaFlare = 380 -- the dive is cut this close to the ground so you always land softly

-- zone phases. frac = radius of the safe circle as a fraction of the starting circle (which covers the
-- whole map), wait = seconds before it starts closing, shrink = seconds it takes to close,
-- gas = how fast the gas poisons you outside the circle during that phase (carbon monoxide per second)
BR.Phases = {
	{frac = 0.62, wait = 120, shrink = 60, gas = 0.35},
	{frac = 0.38, wait = 75, shrink = 50, gas = 0.6},
	{frac = 0.22, wait = 60, shrink = 40, gas = 1.0},
	{frac = 0.11, wait = 45, shrink = 35, gas = 1.6},
	{frac = 0.045, wait = 30, shrink = 30, gas = 2.4},
	{frac = 0, wait = 25, shrink = 30, gas = 3.5},
}
BR.SupplyPhases = {[2] = true, [4] = true} -- a supply drop falls when these phases' circles are revealed

--\\ hex grid (flat-topped hexes over a square that covers the playable area)
-- grid = {minX, minY, side, cols, rows, R}
function BR.MakeGrid(minX, minY, side, cols)
	cols = cols or BR.HEX_COLS
	local R = side / (1.5 * cols + 0.5)
	local rows = math.max(1, math.ceil((side - BR.SQRT3 / 2 * R) / (BR.SQRT3 * R)))
	return {minX = minX, minY = minY, side = side, cols = cols, rows = rows, R = R}
end

function BR.HexCenter(g, col, row)
	local x = g.minX + g.R + col * 1.5 * g.R
	local y = g.minY + BR.SQRT3 / 2 * g.R + row * BR.SQRT3 * g.R + ((col % 2 == 1) and BR.SQRT3 / 2 * g.R or 0)
	return x, y
end

function BR.HexId(g, col, row)
	return row * g.cols + col
end

function BR.HexColRow(g, id)
	return id % g.cols, math.floor(id / g.cols)
end

-- which hex a world position is in (nil outside the square). Along the edges of the square the
-- hexes leave small gaps; points there go to the nearest hex.
function BR.HexAt(g, x, y)
	if not g then return end
	if x < g.minX or y < g.minY or x > g.minX + g.side or y > g.minY + g.side then return end
	local approx = math.Round((x - g.minX - g.R) / (1.5 * g.R))
	local bestD, bc, brow
	for col = approx - 1, approx + 1 do
		if col < 0 or col >= g.cols then continue end
		local off = (col % 2 == 1) and BR.SQRT3 / 2 * g.R or 0
		local rowApprox = math.Round((y - g.minY - BR.SQRT3 / 2 * g.R - off) / (BR.SQRT3 * g.R))
		for row = rowApprox - 1, rowApprox + 1 do
			if row < 0 or row >= g.rows then continue end
			local cx, cy = BR.HexCenter(g, col, row)
			local d = (cx - x) ^ 2 + (cy - y) ^ 2
			if not bestD or d < bestD then bestD, bc, brow = d, col, row end
		end
	end
	if not bestD or bestD > (1.75 * g.R) ^ 2 then return end
	return BR.HexId(g, bc, brow), bc, brow
end

-- "C4": column letter west to east, row number north to south (like the Danger Zone tablet)
function BR.HexLabel(g, id)
	local col, row = BR.HexColRow(g, id)
	return string.char(65 + col % 26) .. tostring(g.rows - row)
end

--\\ zone: circles[0] is the starting circle, circles[i] is where phase i closes to.
-- times[i] = {shrinkStart, shrinkEnd}. Both sides work the current circle out from the same data.
-- returns x, y, radius, phase, shrinking, nextCircle, nextChangeTime
function BR.ZoneAt(zone, t)
	if not zone or not zone.circles or not zone.circles[0] then return end
	local n = #zone.times
	for i = 1, n do
		local tm = zone.times[i]
		if t < tm[1] then
			local c = zone.circles[i - 1]
			return c[1], c[2], c[3], i, false, zone.circles[i], tm[1]
		elseif t < tm[2] then
			local a, b = zone.circles[i - 1], zone.circles[i]
			local f = math.Clamp((t - tm[1]) / math.max(tm[2] - tm[1], 0.01), 0, 1)
			return Lerp(f, a[1], b[1]), Lerp(f, a[2], b[2]), Lerp(f, a[3], b[3]), i, true, b, tm[2]
		end
	end
	local c = zone.circles[n]
	return c[1], c[2], c[3], n + 1, false, nil, nil
end

function BR.InGas(zone, t, pos)
	local x, y, r = BR.ZoneAt(zone, t)
	if not x then return false end
	return (pos.x - x) ^ 2 + (pos.y - y) ^ 2 > r * r
end

--\\ the plane: plane = {start = Vector, dir = Vector (flat, normalized), speed, t0, dur}
function BR.PlanePos(plane, t)
	return plane.start + plane.dir * (plane.speed * (t - plane.t0))
end

function BR.CanJump(plane, t)
	return plane and t >= plane.t0 + 0.5
end

--\\ in the plane / free fall / under the chute. Runs on both sides so it's predicted.
local function GroundBelow(ply, dist)
	local pos = ply:GetPos()
	local mins, maxs = ply:GetHull()
	local tr = util.TraceHull({start = pos, endpos = pos - Vector(0, 0, dist), mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = ply})
	return tr.Hit or bit.band(util.PointContents(pos - Vector(0, 0, dist)), CONTENTS_WATER) ~= 0
end

-- server only: open or cut the chute
local function SetChute(ply, open)
	if not SERVER then return end
	ply:SetNW2Int("BR_Drop", open and BR.DROP_CANOPY or BR.DROP_FREEFALL)
	ply.BRChuteToggled = CurTime()
	ply:EmitSound(open and BR.ChuteOpenSound or BR.ChuteCloseSound, 75)
end
BR.SetChute = SetChute

hook.Add("Move", "LAMENT_BR_Parachute", function(ply, mv)
	local state = ply:GetNW2Int("BR_Drop", 0)
	if state == BR.DROP_NONE then return end

	-- riding the plane: carried along its route, JUMP bails out. The velocity is kept at zero on
	-- purpose: at the plane's speed Z-City's "slammed into a wall" check ragdolled everyone aboard,
	-- and a ragdoll doesn't get a parachute.
	if state == BR.DROP_PLANE then
		local plane = BR.Plane
		mv:SetVelocity(vector_origin)
		if not plane then return true end
		local now = CurTime()
		mv:SetOrigin(BR.PlanePos(plane, math.Clamp(now, plane.t0, plane.t0 + plane.dur)))
		if SERVER and BR.Jump and mv:KeyPressed(IN_JUMP) and BR.CanJump(plane, now) then
			BR.Jump(ply)
			local v = plane.dir * 300
			v.z = -80
			mv:SetVelocity(v)
		end
		return true
	end

	if ply:GetMoveType() ~= MOVETYPE_WALK or ply:IsOnGround() then return end

	local dt = FrameTime()
	local vel = mv:GetVelocity()
	local freefall = state == BR.DROP_FREEFALL

	-- steering
	local yaw = Angle(0, mv:GetMoveAngles().y, 0)
	local wish = yaw:Forward() * mv:GetForwardSpeed() + yaw:Right() * mv:GetSideSpeed()
	wish.z = 0
	local steer = freefall and BR.FreefallSteer or BR.ParaSteer
	local tx, ty = 0, 0
	if wish:LengthSqr() > 1 then
		wish:Normalize()
		tx, ty = wish.x * steer, wish.y * steer
	end
	vel.x = math.Approach(vel.x, tx, BR.ParaAccel * dt)
	vel.y = math.Approach(vel.y, ty, BR.ParaAccel * dt)

	-- JUMP opens the chute, JUMP again cuts it, and again opens it (as often as you like).
	-- Too close to the ground it opens by itself and can't be cut.
	if SERVER then
		local low = GroundBelow(ply, ply:GetNW2Float("BR_AutoOpen", BR.AutoOpen))
		local ready = CurTime() > math.max(ply.BRJumpedAt or 0, ply.BRChuteToggled or 0) + BR.ChuteToggle
		if freefall then
			if low or (ready and mv:KeyPressed(IN_JUMP)) then
				SetChute(ply, true)
				freefall = false
			end
		elseif ready and mv:KeyPressed(IN_JUMP) and not low then
			SetChute(ply, false)
			freefall = true
		end
	end

	if freefall then
		if vel.z < -BR.FreefallSpeed then vel.z = math.Approach(vel.z, -BR.FreefallSpeed, 2000 * dt) end
	else
		-- under the chute: slow, crouch to dive, soft landing near the ground
		local dive = mv:KeyDown(IN_DUCK) and not GroundBelow(ply, BR.ParaFlare)
		local maxFall = dive and BR.ParaDive or BR.ParaFall
		if vel.z < -maxFall then vel.z = math.Approach(vel.z, -maxFall, 1600 * dt) end
	end
	if vel.z > 40 then vel.z = 40 end

	mv:SetVelocity(vel)
end)

-- the parachute is Danger Zone only: Profiteers Parachute (if it's installed) would give everyone a
-- SPACE-to-open chute in every mode, and on Danger Zone maps it fights this one. It's switched off.
function BR.DisableOtherParachutes()
	hook.Remove("SetupMove", "ProfiteersSetupMoveParachute")
	hook.Remove("PlayerPostThink", "ProfiteersPostPlayerThinkParachute")
	hook.Remove("HUDPaint", "ProfiteersHUDPaintParachute")
end
hook.Add("InitPostEntity", "LAMENT_BR_OtherParachutes", function()
	BR.DisableOtherParachutes()
	timer.Simple(5, BR.DisableOtherParachutes)
end)
if game.GetMap and game.GetMap() ~= "" then timer.Simple(0, BR.DisableOtherParachutes) end

if SERVER then
	hook.Add("PlayerTick", "LAMENT_BR_ParachuteLand", function(ply)
		local state = ply:GetNW2Int("BR_Drop", 0)
		if state == BR.DROP_NONE then return end

		if state == BR.DROP_PLANE then
			local plane = BR.Plane
			ply.hg_no_fake_until = math.max(ply.hg_no_fake_until or 0, CurTime() + 0.5)
			if not ply:Alive() then
				if BR.ResetDrop then BR.ResetDrop(ply) end
				return
			end
			-- the end of the route: everyone still aboard gets pushed out (bots pick their own moment)
			if not plane or CurTime() >= plane.t0 + plane.dur - 0.2 or (ply.BRBotJumpAt and CurTime() >= ply.BRBotJumpAt) then
				if BR.Jump then BR.Jump(ply) end
			end
			return
		end

		-- nothing knocks you over on the way down (Z-City's own ragdoll checks respect this)
		ply.hg_no_fake_until = math.max(ply.hg_no_fake_until or 0, CurTime() + 0.5)

		if (ply.BRParaGrace or 0) > CurTime() and ply:Alive() and not IsValid(ply.FakeRagdoll) then return end
		local landed = ply:IsOnGround() or ply:WaterLevel() >= 2
		if landed or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:GetMoveType() ~= MOVETYPE_WALK or (ply.BRParaUntil or 0) < CurTime() then
			local wasOpen = state == BR.DROP_CANOPY
			ply:SetNW2Int("BR_Drop", BR.DROP_NONE)
			if landed and ply:Alive() then
				-- and a moment after touching down, so the landing itself doesn't either
				ply.hg_no_fake_until = CurTime() + 1.5
				if wasOpen then ply:EmitSound(BR.ChuteCloseSound, 70) end
				ply:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 70, math.random(95, 105))
			end
		end
	end)
end

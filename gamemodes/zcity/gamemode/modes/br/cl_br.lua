-- Danger Zone client: the plane and its route, minimap, gas, parachutes, supply drops, placement.
-- (this file loads before sh_br.lua, so hg.BR's functions are only used at runtime, never at load)
local MODE = MODE
hg.BR = hg.BR or {}
local BR = hg.BR

local S = {
	info = nil, -- {grid, camZ, floorZ, valid = {[id] = true}}
	selecting = false,
	dropAt = 0,
	introStart = 0,
	round = 1,
	roundLimit = 3,
	zone = nil,
	dropT = nil,
	placed = nil,
	gasBlend = 0,
	supplies = {},
}
BR.ClientState = S

local function U(n)
	return math.floor(n * ScrH() / 1080 + 0.5)
end

local function Fonts()
	local f = "Bahnschrift"
	surface.CreateFont("BR_Huge", {font = f, size = U(72), weight = 700, antialias = true, extended = true})
	surface.CreateFont("BR_Big", {font = f, size = U(36), weight = 600, antialias = true, extended = true})
	surface.CreateFont("BR_Med", {font = f, size = U(23), weight = 500, antialias = true, extended = true})
	surface.CreateFont("BR_Small", {font = f, size = U(17), weight = 500, antialias = true, extended = true})
	surface.CreateFont("BR_Tiny", {font = f, size = U(13), weight = 600, antialias = true, extended = true})
end
Fonts()
hook.Add("OnScreenSizeChanged", "LAMENT_BR_Fonts", Fonts)

local C = {
	white = Color(236, 236, 236),
	dim = Color(150, 150, 154),
	faint = Color(255, 255, 255, 30),
	red = Color(200, 30, 36),
	gold = Color(235, 200, 70),
	gas = Color(230, 60, 55), -- the forcefield
	black = Color(0, 0, 0, 220),
	bg = Color(6, 6, 8, 246),
}

local function Shadow(text, font, x, y, col, ax, ay)
	draw.SimpleText(text, font, x + 1, y + 2, C.black, ax, ay)
	draw.SimpleText(text, font, x, y, col, ax, ay)
end

local function FormatTime(sec)
	sec = math.max(math.ceil(sec), 0)
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function PrettyMap(map)
	local parts = string.Explode("_", map or "")
	if #parts > 1 then table.remove(parts, 1) end
	for i, part in ipairs(parts) do
		parts[i] = string.upper(string.sub(part, 1, 1)) .. string.sub(part, 2)
	end
	return table.concat(parts, " ")
end

-- LAMENT: Danger Zone events don't show thought text anymore (their sounds still play)
local function Notify(msg, col)
end

local function IsBR()
	return zb and zb.CROUND == "br"
end

local function Character(ply)
	local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)
	return IsValid(ent) and ent or ply
end

local function ViewPos()
	local lp = LocalPlayer()
	if lp:Alive() then return Character(lp):GetPos() end
	local target = lp:GetObserverTarget()
	if IsValid(target) then return Character(target):GetPos() end
	return EyePos()
end

local function Circle(cx, cy, r, col, thick, segs)
	surface.SetDrawColor(col)
	segs = segs or math.Clamp(math.floor(r / 3), 32, 128)
	local px, py
	for i = 0, segs do
		local a = i / segs * math.pi * 2
		local nx, ny = cx + math.cos(a) * r, cy + math.sin(a) * r
		if px then
			surface.DrawLine(px, py, nx, ny)
			if thick then
				surface.DrawLine(px + 1, py, nx + 1, ny)
				surface.DrawLine(px, py + 1, nx, ny + 1)
			end
		end
		px, py = nx, ny
	end
end

local function Ring(cx, cy, r, thick, frac, col)
	if frac <= 0 then return end
	draw.NoTexture()
	surface.SetDrawColor(col)
	local seg = 60
	local steps = seg * frac
	local ri = r - thick
	for i = 0, math.ceil(steps) - 1 do
		local a1 = math.rad(-90 + i / seg * 360)
		local a2 = math.rad(-90 + math.min(i + 1, steps) / seg * 360)
		surface.DrawPoly({
			{x = cx + math.cos(a1) * r, y = cy + math.sin(a1) * r},
			{x = cx + math.cos(a2) * r, y = cy + math.sin(a2) * r},
			{x = cx + math.cos(a2) * ri, y = cy + math.sin(a2) * ri},
			{x = cx + math.cos(a1) * ri, y = cy + math.sin(a1) * ri},
		})
	end
end

-- a small triangle pointing along (dx, dy) in screen space
local function Arrow(x, y, dx, dy, size, col)
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.001 then return end
	dx, dy = dx / len, dy / len
	local px, py = -dy, dx
	draw.NoTexture()
	surface.SetDrawColor(col)
	surface.DrawPoly({
		{x = x + dx * size, y = y + dy * size},
		{x = x - dx * size * 0.6 + px * size * 0.6, y = y - dy * size * 0.6 + py * size * 0.6},
		{x = x - dx * size * 0.6 - px * size * 0.6, y = y - dy * size * 0.6 - py * size * 0.6},
	})
end

--\\ top-down picture of the map, rendered once per round into a texture
local RT_SIZE = 2048
local overviewRT, overviewMat
local renderingOverview = false
local MapImage -- below: the overview image for blacksite and county

local function EnsureRT()
	if overviewRT then return end
	overviewRT = GetRenderTargetEx("LAMENT_BR_Overview", RT_SIZE, RT_SIZE, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_SEPARATE, bit.bor(4, 8, 16, 256), 0, IMAGE_FORMAT_BGRA8888)
	overviewMat = CreateMaterial("LAMENT_BR_OverviewMat", "UnlitGeneric", {
		["$basetexture"] = overviewRT:GetName(),
		["$vertexcolor"] = 1,
		["$vertexalpha"] = 1,
		["$nolod"] = 1,
	})
end

local function RenderOverview()
	local info = S.info
	if not info then return end
	EnsureRT()
	local g = info.grid
	local half = g.side / 2

	renderingOverview = true
	render.PushRenderTarget(overviewRT)
	render.Clear(14, 14, 16, 255, true, true)
	-- straight down from just above the sky, north up. Outside the level the engine draws all of it.
	local ok, err = pcall(render.RenderView, {
		origin = Vector(g.minX + half, g.minY + half, info.camZ),
		angles = Angle(90, 90, 0),
		x = 0, y = 0, w = RT_SIZE, h = RT_SIZE,
		ortho = {left = -half, right = half, top = -half, bottom = half},
		ortholeft = -half, orthoright = half, orthotop = -half, orthobottom = half, -- older clients
		znear = 8,
		zfar = math.max(info.camZ - info.floorZ, 2048) + 4096,
		drawviewmodel = false,
		drawhud = false,
		drawmonitors = false,
		dopostprocess = false,
		bloomtone = false,
	})
	render.PopRenderTarget()
	renderingOverview = false

	S.overviewReady = ok
	if not ok then print("[LAMENT Danger Zone] couldn't render the map overview: " .. tostring(err)) end
end

hook.Add("PostRender", "LAMENT_BR_Overview", function()
	if not S.needRender then return end
	S.needRender = false
	if MapImage() then return end
	RenderOverview()
end)

-- no fog in the overview picture
hook.Add("SetupWorldFog", "LAMENT_BR_OverviewFog", function()
	if renderingOverview then
		render.FogMode(MATERIAL_FOG_NONE)
		return true
	end
end)
hook.Add("SetupSkyboxFog", "LAMENT_BR_OverviewFog", function()
	if renderingOverview then
		render.FogMode(MATERIAL_FOG_NONE)
		return true
	end
end)

--\\ map <-> screen
local function WorldToMap(g, x, y, mx, my, size)
	return mx + (x - g.minX) / g.side * size, my + (1 - (y - g.minY) / g.side) * size
end

local function MapToWorld(g, sx, sy, mx, my, size)
	return g.minX + (sx - mx) / size * g.side, g.minY + (1 - (sy - my) / size) * g.side
end

local HEX_CORNERS = {}
for i = 0, 5 do
	local a = math.rad(60 * i)
	HEX_CORNERS[i + 1] = {math.cos(a), math.sin(a)}
end

-- corners come out clockwise on screen (world counter-clockwise, y flipped)
local function HexPoly(g, id, mx, my, size, shrink)
	local col, row = BR.HexColRow(g, id)
	local cx, cy = BR.HexCenter(g, col, row)
	local R = g.R * (shrink or 1)
	local poly = {}
	for i = 1, 6 do
		local sx, sy = WorldToMap(g, cx + HEX_CORNERS[i][1] * R, cy + HEX_CORNERS[i][2] * R, mx, my, size)
		poly[i] = {x = sx, y = sy}
	end
	local px, py = WorldToMap(g, cx, cy, mx, my, size)
	return poly, px, py
end

local function PolyOutline(poly, col)
	surface.SetDrawColor(col)
	for i = 1, #poly do
		local a, b = poly[i], poly[i % #poly + 1]
		surface.DrawLine(a.x, a.y, b.x, b.y)
	end
end

-- the map picture: the overview image for blacksite and county, otherwise a top-down render of the map
local imageMats = {}
function MapImage()
	local img = S.info and S.info.image
	if not img then return end
	local mat = imageMats[img.key]
	if mat == nil then
		local path = "lament/dangerzone/" .. img.key .. ".jpg"
		mat = file.Exists("materials/" .. path, "GAME") and Material(path, "smooth") or false
		if mat and mat:IsError() then mat = false end
		imageMats[img.key] = mat
	end
	return mat or nil
end

-- the square of the world the map picture covers (the image's, or the analysis grid's)
local function MapView()
	local info = S.info
	if not info then return end
	return (info.image and MapImage()) and info.image or info.grid
end

local function DrawMapPicture(mx, my, size, alpha)
	local img = MapImage()
	if img then
		surface.SetMaterial(img)
		surface.SetDrawColor(255, 255, 255, alpha or 255)
		surface.DrawTexturedRect(mx, my, size, size)
	elseif S.overviewReady and overviewMat then
		surface.SetMaterial(overviewMat)
		surface.SetDrawColor(255, 255, 255, alpha or 255)
		surface.DrawTexturedRect(mx, my, size, size)
	else
		surface.SetDrawColor(20, 22, 24, alpha or 255)
		surface.DrawRect(mx, my, size, size)
		draw.SimpleText("drawing the map...", "BR_Small", mx + size / 2, my + size / 2, C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawZoneOnMap(g, mx, my, size)
	local zone = S.zone
	if not zone then return end
	local x, y, r, _, _, nextC = BR.ZoneAt(zone, CurTime())
	if not x then return end
	local scale = size / g.side
	local sx, sy = WorldToMap(g, x, y, mx, my, size)
	-- everything outside the forcefield: tinted red
	local rr = math.max(r, 0) * scale
	local outer = rr + size * 2
	draw.NoTexture()
	surface.SetDrawColor(C.gas.r, C.gas.g, C.gas.b, 70)
	local segs = 72
	for i = 0, segs - 1 do
		local a1, a2 = i / segs * math.pi * 2, (i + 1) / segs * math.pi * 2
		local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
		surface.DrawPoly({
			{x = sx + c1 * outer, y = sy + s1 * outer},
			{x = sx + c2 * outer, y = sy + s2 * outer},
			{x = sx + c2 * rr, y = sy + s2 * rr},
			{x = sx + c1 * rr, y = sy + s1 * rr},
		})
	end
	if r > 1 then Circle(sx, sy, r * scale, Color(235, 70, 60, 230), true) end
	if nextC and nextC[3] > 1 then
		local nx, ny = WorldToMap(g, nextC[1], nextC[2], mx, my, size)
		Circle(nx, ny, nextC[3] * scale, Color(255, 255, 255, 210), false)
	end
end

local function SupplyCrates()
	return S.supplies
end

local function DrawRouteOnMap(g, mx, my, size)
	local plane = BR.Plane
	if not plane then return end
	local now = CurTime()
	if now > plane.t0 + plane.dur + 2 then return end
	local endPos = BR.PlanePos(plane, plane.t0 + plane.dur)
	local sx, sy = WorldToMap(g, plane.start.x, plane.start.y, mx, my, size)
	local ex, ey = WorldToMap(g, endPos.x, endPos.y, mx, my, size)
	surface.SetDrawColor(255, 255, 255, 170)
	local steps = 40
	for i = 0, steps - 1, 2 do
		local a, b = i / steps, (i + 1) / steps
		surface.DrawLine(Lerp(a, sx, ex), Lerp(a, sy, ey), Lerp(b, sx, ex), Lerp(b, sy, ey))
	end
	local p = BR.PlanePos(plane, math.Clamp(now, plane.t0, plane.t0 + plane.dur))
	local px, py = WorldToMap(g, p.x, p.y, mx, my, size)
	Arrow(px, py, ex - sx, ey - sy, U(11), C.gold)
end

local function DrawMarkersOnMap(g, mx, my, size)
	DrawRouteOnMap(g, mx, my, size)
	for _, crate in ipairs(SupplyCrates()) do
		if not IsValid(crate) then continue end
		local p = crate:GetPos()
		local sx, sy = WorldToMap(g, p.x, p.y, mx, my, size)
		local s = U(5)
		surface.SetDrawColor(C.gold)
		surface.DrawRect(sx - s, sy - s, s * 2, s * 2)
		surface.SetDrawColor(0, 0, 0, 200)
		surface.DrawOutlinedRect(sx - s, sy - s, s * 2, s * 2, 1)
	end

	local lp = LocalPlayer()
	local pos = ViewPos()
	local px, py = WorldToMap(g, pos.x, pos.y, mx, my, size)
	local yaw = math.rad(EyeAngles().y)
	Arrow(px, py, math.cos(yaw), -math.sin(yaw), U(9), lp:Alive() and C.white or C.dim)
end

--\\ before take-off: the map with the plane's route
local chatOpen = false
hook.Add("StartChat", "LAMENT_BR_Chat", function() chatOpen = true end)
hook.Add("FinishChat", "LAMENT_BR_Chat", function() chatOpen = false end)

local function RTVOpen()
	return zb and zb.IsRTVActive and zb.IsRTVActive()
end

local function JumpKey()
	local key = input.LookupBinding("+jump")
	return key and string.upper(key) or "JUMP"
end

local TIPS = {
	"Click the map to pick where you spawn. You can change it until the timer runs out.",
	"No pick? You start somewhere random.",
	"Guns and medical supplies are everywhere. Supply drops bring better gear.",
	"The forcefield closes in once the round starts. Step outside it and your head pops.",
	"Hold M for the full map.",
}

local function DrawPreflight()
	local info = S.info
	if not info then return end
	local grid, g = info.grid, MapView()
	local w, h = ScrW(), ScrH()
	local appear = math.Clamp((CurTime() - S.introStart) / 0.4, 0, 1)
	if appear <= 0 then return end
	surface.SetAlphaMultiplier(appear)

	surface.SetDrawColor(C.bg)
	surface.DrawRect(0, 0, w, h)

	local size = math.floor(math.min(h * 0.82, w * 0.55))
	local mx, my = math.floor(w * 0.06), math.floor((h - size) / 2)
	DrawMapPicture(mx, my, size, 255)
	if g == grid then
		surface.SetDrawColor(0, 0, 0, 50)
		surface.DrawRect(mx, my, size, size)
		for row = 0, grid.rows - 1 do
			for col = 0, grid.cols - 1 do
				local id = BR.HexId(grid, col, row)
				if not info.valid[id] then continue end
				local poly, px, py = HexPoly(grid, id, mx, my, size, 0.98)
				PolyOutline(poly, Color(255, 255, 255, 25))
				draw.SimpleText(BR.HexLabel(grid, id), "BR_Tiny", px, py, Color(255, 255, 255, 70), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
	S.pickRect = {mx = mx, my = my, size = size, g = g}
	render.SetScissorRect(mx, my, mx + size, my + size, true)
	-- everyone else's picks as small dots, yours as a gold marker, the cursor as a preview
	local lp = LocalPlayer()
	for ply, p in pairs(S.picks or {}) do
		if not IsValid(ply) or ply == lp then continue end
		local sx, sy = WorldToMap(g, p[1], p[2], mx, my, size)
		Circle(sx, sy, U(4), Color(255, 255, 255, 170))
	end
	local cx, cy = gui.MousePos()
	if cx >= mx and cx <= mx + size and cy >= my and cy <= my + size then
		Circle(cx, cy, U(9), Color(255, 255, 255, 120), true)
	end
	local mine = S.picks and S.picks[lp]
	if mine then
		local sx, sy = WorldToMap(g, mine[1], mine[2], mx, my, size)
		Circle(sx, sy, U(8), C.gold)
		Circle(sx, sy, U(14), C.gold, true)
		draw.SimpleText("YOU", "BR_Tiny", sx, sy - U(24), C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	render.SetScissorRect(0, 0, 0, 0, false)
	surface.SetDrawColor(255, 255, 255, 40)
	surface.DrawOutlinedRect(mx, my, size, size, 1)
	Arrow(mx + U(22), my + U(30), 0, -1, U(10), C.white)
	draw.SimpleText("N", "BR_Tiny", mx + U(22), my + U(46), C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local rx = mx + size + U(48)
	local y = my + U(10)
	draw.SimpleText("DANGER ZONE", "BR_Big", rx, y, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	y = y + U(42)
	draw.SimpleText(string.upper(PrettyMap(game.GetMap())) .. "  ·  ROUND " .. S.round .. " OF " .. S.roundLimit, "BR_Small", rx, y, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	y = y + U(56)

	local left = math.max(S.dropAt - CurTime(), 0)
	local total = math.max(S.dropAt - S.introStart, 1)
	local secs = math.ceil(left)
	if secs ~= S.lastSecs then
		if secs <= 3 and secs > 0 and S.lastSecs then surface.PlaySound("buttons/blip1.wav") end
		S.lastSecs = secs
	end
	local cr = U(46)
	local rcx, rcy = rx + cr, y + cr
	Ring(rcx, rcy, cr, U(5), 1, Color(255, 255, 255, 18))
	Ring(rcx, rcy, cr, U(5), math.Clamp(left / total, 0, 1), secs <= 3 and C.red or C.white)
	draw.SimpleText(tostring(secs), "BR_Big", rcx, rcy, secs <= 3 and C.red or C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local picked = S.picks and S.picks[LocalPlayer()]
	draw.SimpleText(left > 0 and "until you spawn" or "spawning...", "BR_Small", rx + cr * 2 + U(16), rcy - U(12), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(picked and "spot picked - click again to change it" or "click the map to pick a spot", "BR_Small", rx + cr * 2 + U(16), rcy + U(12), picked and C.gold or C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	y = y + cr * 2 + U(40)

	surface.SetDrawColor(255, 255, 255, 18)
	surface.DrawRect(rx, y, U(420), 1)
	y = y + U(18)
	for _, tip in ipairs(TIPS) do
		draw.SimpleText("·  " .. tip, "BR_Small", rx, y, Color(200, 200, 204), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + U(26)
	end

	surface.SetAlphaMultiplier(1)
end

-- the cursor is on while you pick (not while the map vote or chat has it)
local cursorOn = false
local function SetPickCursor(on)
	if on == cursorOn then return end
	cursorOn = on
	gui.EnableScreenClicker(on)
end
hook.Add("Think", "LAMENT_BR_PickCursor", function()
	SetPickCursor(IsBR() and S.selecting and S.info ~= nil and not RTVOpen() and not chatOpen and not gui.IsGameUIVisible())
end)

hook.Add("GUIMousePressed", "LAMENT_BR_Pick", function(code)
	if code ~= MOUSE_LEFT or not cursorOn then return end
	local r = S.pickRect
	if not r then return end
	local cx, cy = gui.MousePos()
	if cx < r.mx or cx > r.mx + r.size or cy < r.my or cy > r.my + r.size then return end
	local x, y = MapToWorld(r.g, cx, cy, r.mx, r.my, r.size)
	net.Start("br_pick")
		net.WriteFloat(x)
		net.WriteFloat(y)
	net.SendToServer()
	surface.PlaySound("buttons/lightswitch2.wav")
end)

--\\ net
net.Receive("br_state", function()
	local hasInfo = net.ReadBool()
	if hasInfo then
		local minX, minY, side = net.ReadFloat(), net.ReadFloat(), net.ReadFloat()
		local cols = net.ReadUInt(8)
		local camZ, floorZ = net.ReadFloat(), net.ReadFloat()
		local valid = {}
		for _ = 1, net.ReadUInt(16) do valid[net.ReadUInt(16)] = true end
		local image
		if net.ReadBool() then
			image = {key = net.ReadString(), minX = net.ReadFloat(), minY = net.ReadFloat(), side = net.ReadFloat()}
		end
		local old = S.info
		S.info = {grid = BR.MakeGrid(minX, minY, side, cols), camZ = camZ, floorZ = floorZ, valid = valid, image = image}
		if not old or old.grid.minX ~= minX or old.grid.side ~= side then S.overviewReady = false end
	end
	local wasSelecting = S.selecting
	S.selecting = net.ReadBool()
	S.dropAt = net.ReadDouble()
	S.introStart = net.ReadDouble()
	S.round = net.ReadUInt(8)
	S.roundLimit = net.ReadUInt(8)

	if S.selecting and not wasSelecting then
		-- a fresh round
		S.zone, S.placed, S.dropT = nil, nil, nil
		S.picks = {}
		S.supplies = {}
		S.needRender = true -- every round, in case the texture got lost (alt-tab)
	elseif hasInfo and not S.overviewReady then
		S.needRender = true
	end
end)

net.Receive("br_picks", function()
	local picks = {}
	for _ = 1, net.ReadUInt(8) do
		local ply = net.ReadEntity()
		local x, y = net.ReadFloat(), net.ReadFloat()
		if IsValid(ply) then picks[ply] = {x, y} end
	end
	S.picks = picks
end)

net.Receive("br_plane", function()
	BR.Plane = {
		start = net.ReadVector(),
		dir = net.ReadVector(),
		speed = net.ReadFloat(),
		t0 = net.ReadDouble(),
		dur = net.ReadFloat(),
	}
end)

net.Receive("br_zone", function()
	local n = net.ReadUInt(5)
	local circles, times = {}, {}
	for i = 0, n do
		circles[i] = {net.ReadFloat(), net.ReadFloat(), net.ReadFloat()}
	end
	for i = 1, n do
		times[i] = {net.ReadDouble(), net.ReadDouble()}
	end
	S.zone = {circles = circles, times = times}
	S.lastZonePhase, S.lastZoneShrink = nil, nil
end)

net.Receive("br_drop", function()
	S.selecting = false
	S.dropT = CurTime()
	surface.PlaySound("buttons/button14.wav")
end)

net.Receive("br_placed", function()
	S.placed = {
		place = net.ReadUInt(8),
		kills = net.ReadUInt(8),
		killer = net.ReadString(),
		gas = net.ReadBool(),
		t = CurTime(),
	}
	surface.PlaySound("buttons/button10.wav")
end)

net.Receive("br_supply", function()
	local pos = net.ReadVector()
	local lp = LocalPlayer()
	local dist = IsValid(lp) and math.Round(lp:GetPos():Distance(pos) * 0.01905) or 0
	Notify("Supply drop incoming, " .. dist .. "m away. Look for the red smoke.", C.gold)
	surface.PlaySound("buttons/button9.wav")
end)

net.Receive("br_notify", function()
	local msg = net.ReadString()
	local col = net.ReadColor(false)
	Notify(msg, col)
end)

--\\ client round hooks (cl_init calls these on RoundInfo)
function MODE:RoundStart()
	S.selecting = false
end

function MODE:EndRound()
	S.selecting = false
	S.zone = nil
	S.gasBlend = 0
end

--\\ zone announcements, gas, supply crate tracking
local gasSound
local nextSupplyScan = 0
local emitters = {}

local function ZoneAnnouncements()
	local zone = S.zone
	if not zone then return end
	local _, _, _, phase, shrinking, nextC, nextT = BR.ZoneAt(zone, CurTime())
	local n = #zone.times
	if phase ~= S.lastZonePhase then
		local first = S.lastZonePhase == nil
		S.lastZonePhase = phase
		if phase <= n and nextT and not shrinking and not first then
			Notify("The next zone is marked on your map. It starts closing in " .. FormatTime(nextT - CurTime()) .. ".", C.white)
			surface.PlaySound("buttons/blip1.wav")
		elseif phase > n and not first then
			Notify("The forcefield has closed completely.", C.gas)
		end
	end
	if shrinking ~= S.lastZoneShrink then
		local first = S.lastZoneShrink == nil
		S.lastZoneShrink = shrinking
		if shrinking and not first then
			Notify(phase >= n and "The last of the safe zone is closing!" or "The forcefield is closing in!", C.gas)
			surface.PlaySound("ambient/alarms/warningbell1.wav")
		end
	end
end

local function UpdateSupplies()
	if CurTime() < nextSupplyScan then return end
	nextSupplyScan = CurTime() + 1
	local list = {}
	for _, ent in ipairs(ents.FindByClass("prop_physics")) do
		if ent:GetNW2Bool("BR_Supply", false) then list[#list + 1] = ent end
	end
	S.supplies = list
end

-- each drop gets its own smoke color (picked from its entity index, so everyone sees the same one)
local SMOKE_COLORS = {
	{210, 55, 40},   -- red
	{60, 200, 80},   -- green
	{235, 200, 40},  -- yellow
	{150, 70, 220},  -- purple
	{240, 120, 30},  -- orange
	{50, 150, 240},  -- blue
}
local SMOKE_TIME = 120 -- seconds the plume keeps going after landing

local function SmokeColor(crate)
	return SMOKE_COLORS[crate:EntIndex() % #SMOKE_COLORS + 1]
end

local function SupplySmoke()
	local now = CurTime()
	for _, crate in ipairs(S.supplies) do
		if not IsValid(crate) then continue end
		local falling = crate:GetNW2Bool("BR_SupplyFalling", false)
		local landed = crate:GetNW2Float("BR_SupplyLanded", 0)
		if not falling and (landed <= 0 or now - landed > SMOKE_TIME) then continue end

		local idx = crate:EntIndex()
		local e = emitters[idx]
		if not e or not e.emitter then
			e = {emitter = ParticleEmitter(crate:GetPos()), next = 0}
			emitters[idx] = e
		end
		if now < e.next then continue end
		local pos = crate:GetPos()
		e.emitter:SetPos(pos)
		local col = SmokeColor(crate)

		if falling then
			-- trail behind the crate on the way down
			e.next = now + 0.05
			local p = e.emitter:Add("particle/particle_smokegrenade", pos + VectorRand(-10, 10))
			if p then
				p:SetVelocity(VectorRand(-15, 15))
				p:SetDieTime(4)
				p:SetStartAlpha(200)
				p:SetEndAlpha(0)
				p:SetStartSize(24)
				p:SetEndSize(110)
				p:SetColor(col[1], col[2], col[3])
				p:SetRoll(math.Rand(0, 360))
				p:SetRollDelta(math.Rand(-0.5, 0.5))
				p:SetAirResistance(40)
			end
		else
			-- big column of smoke rising off the crate, thinning out over its last 20 seconds
			e.next = now + 0.06
			local fade = math.Clamp((SMOKE_TIME - (now - landed)) / 20, 0.2, 1)
			for _ = 1, 2 do
				local p = e.emitter:Add("particle/particle_smokegrenade", pos + Vector(math.Rand(-12, 12), math.Rand(-12, 12), 24))
				if p then
					p:SetVelocity(Vector(math.Rand(-25, 25), math.Rand(-25, 25), math.Rand(110, 180)))
					p:SetDieTime(math.Rand(9, 12))
					p:SetStartAlpha(220 * fade)
					p:SetEndAlpha(0)
					p:SetStartSize(20)
					p:SetEndSize(math.Rand(180, 240))
					p:SetColor(col[1], col[2], col[3])
					p:SetRoll(math.Rand(0, 360))
					p:SetRollDelta(math.Rand(-0.4, 0.4))
					p:SetAirResistance(20)
					p:SetGravity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), 22))
				end
			end
		end
	end
	for idx, e in pairs(emitters) do
		local crate = Entity(idx)
		local done = not IsValid(crate) or not crate:GetNW2Bool("BR_Supply", false)
		if not done and not crate:GetNW2Bool("BR_SupplyFalling", false) then
			local landed = crate:GetNW2Float("BR_SupplyLanded", 0)
			done = landed <= 0 or now - landed > SMOKE_TIME
		end
		if done then
			if e.emitter then e.emitter:Finish() end
			emitters[idx] = nil
		end
	end
end

local function StopGasSound()
	if gasSound then
		gasSound:Stop()
		gasSound = nil
	end
end

local planeSound
local function PlaneSound()
	local plane = BR.Plane
	local lp = LocalPlayer()
	local now = CurTime()
	local flying = plane and IsBR() and now >= plane.t0 - 1 and now <= plane.t0 + plane.dur + 4
	if not flying then
		if planeSound then planeSound:Stop() planeSound = nil end
		return
	end
	if not planeSound then
		planeSound = CreateSound(lp, "npc/attack_helicopter/aheli_rotor_loop1.wav")
		if planeSound then planeSound:PlayEx(0, 70) end
	end
	if planeSound then
		local dist = EyePos():Distance(BR.PlanePos(plane, now))
		local inside = lp:GetNW2Int("BR_Drop", 0) == BR.DROP_PLANE
		local vol = inside and 0.55 or math.Clamp(1 - dist / 9000, 0, 1) * 0.6
		if IsValid(GetGlobalEntity("BR_Heli")) then vol = vol * 0.35 end -- the Blackhawk has its own sound
		planeSound:ChangeVolume(vol, 0.2)
	end
end

--\\ the zone edge: the ground height every few degrees around the circle (traced twice a second),
-- so the shine and the smoke sit on the ground all the way round, not just near you
local RING_SEGS = 128
local ring = {t = 0, z = {}}
local function RingHeights(x, y, r)
	local now = CurTime()
	if now < ring.t and ring.x == x and ring.y == y and math.abs((ring.r or 0) - r) < 32 then return ring.z end
	ring.t, ring.x, ring.y, ring.r = now + 0.5, x, y, r
	local top = (S.info and S.info.camZ or EyePos().z + 4000) - 300
	local fallback = EyePos().z - 64
	for i = 0, RING_SEGS - 1 do
		local a = i / RING_SEGS * math.pi * 2
		local px, py = x + math.cos(a) * r, y + math.sin(a) * r
		local tr = util.TraceLine({start = Vector(px, py, top), endpos = Vector(px, py, top - 30000), mask = MASK_SOLID_BRUSHONLY})
		ring.z[i] = (tr.Hit and not tr.StartSolid) and tr.HitPos.z or (ring.z[i] or fallback)
	end
	return ring.z
end

hook.Add("Think", "LAMENT_BR_ClientThink", function()
	if not IsBR() then
		S.gasBlend = 0
		StopGasSound()
		if planeSound then planeSound:Stop() planeSound = nil end
		return
	end
	local lp = LocalPlayer()
	if not IsValid(lp) then return end

	ZoneAnnouncements()
	UpdateSupplies()
	SupplySmoke()
	PlaneSound()

	local inGas = false
	if S.zone and lp:Alive() and zb.ROUND_STATE == 1 then
		inGas = BR.InGas(S.zone, CurTime(), Character(lp):GetPos())
	end
	if inGas and not S.inGas then S.outsideSince = CurTime() end
	S.inGas = inGas
	S.gasBlend = math.Approach(S.gasBlend, inGas and 1 or 0, FrameTime() * 6)

	-- the forcefield hum, loudest within 200 units of the edge (same as deathmatch)
	local vol = 0
	if S.zone and zb.ROUND_STATE == 1 then
		local x, y, r = BR.ZoneAt(S.zone, CurTime())
		if x then
			local p = EyePos()
			local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
			vol = math.Clamp((d - r) + 200, 0, 200) / 200
		end
	end
	if vol > 0.01 then
		if not gasSound then
			gasSound = CreateSound(lp, "ambient/energy/force_field_loop1.wav")
			if gasSound then gasSound:PlayEx(0, 100) end
		end
		if gasSound then gasSound:ChangeVolume(vol, 0) end
	else
		StopGasSound()
	end
end)

-- someone outside the forcefield: the deathmatch head-pop sound on them until it happens
local bursts = {}
net.Receive("br_field_burst", function()
	local ply = net.ReadEntity()
	local start = net.ReadBool()
	if not IsValid(ply) then return end
	local old = bursts[ply]
	if old and old.station then old.station:Stop() end
	bursts[ply] = start and {endTime = CurTime() + 1.65} or nil
end)
hook.Add("Think", "LAMENT_BR_FieldBurst", function()
	for ply, burst in pairs(bursts) do
		if not IsValid(ply) or CurTime() >= burst.endTime then
			if burst.station then burst.station:Stop() end
			bursts[ply] = nil
			continue
		end
		local target = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or IsValid(ply:GetNWEntity("RagdollDeath")) and ply:GetNWEntity("RagdollDeath") or ply
		if burst.target ~= target then
			if burst.station then burst.station:Stop() end
			burst.target, burst.station = target, nil
			if IsValid(target) then
				burst.station = CreateSound(target, "rem_intracranialied.mp3")
				burst.station:PlayEx(1, 100)
			end
		end
	end
end)

--\\ world: the gas wall, parachutes
local CANOPY_SEG, CANOPY_RINGS = 14, 4
local function DrawCanopy(base, yaw, radius, height, c1, c2, rider)
	local ang = Angle(0, yaw, 0)
	local fwd, right = ang:Forward(), ang:Right()
	local function P(a, b)
		local rr = math.sin(a) * radius
		return base + fwd * (math.cos(b) * rr * 1.35) + right * (math.sin(b) * rr) + Vector(0, 0, math.cos(a) * height)
	end
	for ring = 0, CANOPY_RINGS - 1 do
		local a1, a2 = ring / CANOPY_RINGS * math.pi / 2, (ring + 1) / CANOPY_RINGS * math.pi / 2
		for s = 0, CANOPY_SEG - 1 do
			local b1, b2 = s / CANOPY_SEG * math.pi * 2, (s + 1) / CANOPY_SEG * math.pi * 2
			local col = (s % 2 == 0) and c1 or c2
			local v1, v2, v3, v4 = P(a1, b1), P(a1, b2), P(a2, b2), P(a2, b1)
			render.DrawQuad(v1, v2, v3, v4, col)
			render.DrawQuad(v4, v3, v2, v1, col)
		end
	end
	if rider then
		for s = 0, CANOPY_SEG - 1, 2 do
			render.DrawLine(P(math.pi / 2, s / CANOPY_SEG * math.pi * 2), rider, Color(35, 35, 35), true)
		end
	end
end

local CANOPY_RED, CANOPY_WHITE = Color(185, 55, 40), Color(228, 222, 206)
local CANOPY_OLIVE, CANOPY_SAND = Color(70, 95, 55), Color(196, 182, 130)
local FIELD_MAT = Material("hmcd_dmzone") -- the deathmatch forcefield
local PLANE_BODY, PLANE_WING, PLANE_NOSE = Color(118, 124, 112), Color(92, 98, 88), Color(52, 56, 52)

--\\ models: the Blackhawk and the parachutes are drawn by hand each frame (nothing to clean up on the server)
local modelOK = {}
local function HaveModel(model)
	-- util.IsValidModel says no on the client for anything not precached yet, so look for the file
	if modelOK[model] == nil then modelOK[model] = file.Exists(model, "GAME") end
	return modelOK[model]
end

local csModels = {}
local function CSModel(key, model)
	local ent = csModels[key]
	if IsValid(ent) then return ent end
	if not HaveModel(model) then return end
	ent = ClientsideModel(model, RENDERGROUP_OPAQUE)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	csModels[key] = ent
	return ent
end

local function DrawAt(ent, pos, ang)
	ent:SetPos(pos)
	ent:SetAngles(ang)
	ent:SetupBones()
	ent:DrawModel()
end

-- returns false when the model isn't there (the old boxes are drawn instead)
local function DrawHeli(plane)
	-- the server is flying the real Blackhawk entity: nothing to draw
	if IsValid(GetGlobalEntity("BR_Heli")) then return true end
	local body = CSModel("heli", BR.HeliModel)
	if not body then return false end
	local now = CurTime()
	if now < plane.t0 - 2 or now > plane.t0 + plane.dur + 6 then return true end

	-- the riders stand in the cabin: their feet just above its floor
	local pos = BR.PlanePos(plane, now) + Vector(0, 0, 20)
	local ang = plane.dir:Angle()
	ang.p = 4 -- nose down a little, flying forward
	DrawAt(body, pos, ang)

	local spin = (RealTime() * 1080) % 360
	local rotor = CSModel("heli_rotor", BR.HeliRotorModel)
	if rotor then
		local ra = Angle(ang.p, ang.y, ang.r)
		ra:RotateAroundAxis(ra:Up(), spin)
		DrawAt(rotor, LocalToWorld(BR.HeliRotorOffset, angle_zero, pos, ang), ra)
	end
	local tail = CSModel("heli_tail", BR.HeliTailRotorModel)
	if tail then
		local _, ta = LocalToWorld(vector_origin, BR.HeliTailRotorAngle, pos, ang)
		ta:RotateAroundAxis(ta:Right(), spin * 1.6)
		DrawAt(tail, LocalToWorld(BR.HeliTailRotorOffset, angle_zero, pos, ang), ta)
	end
	return true
end

local chutes = {}
hook.Add("PostDrawOpaqueRenderables", "LAMENT_BR_Chutes", function(bDepth, bSkybox, isDraw3DSkybox)
	if bSkybox or isDraw3DSkybox or renderingOverview or not IsBR() then return end
	if not HaveModel(BR.ChuteModel) then return end
	for _, ply in player.Iterator() do
		if ply:GetNW2Int("BR_Drop", 0) ~= BR.DROP_CANOPY or not ply:Alive() or ply:IsDormant() then continue end
		local chute = chutes[ply]
		if not IsValid(chute) then
			chute = ClientsideModel(BR.ChuteModel, RENDERGROUP_OPAQUE)
			if not IsValid(chute) then continue end
			chute:SetNoDraw(true)
			chutes[ply] = chute
		end
		DrawAt(chute, ply:GetPos(), Angle(0, ply:EyeAngles().y - 90, 0))
	end
end)

-- drop the chute models nobody is using any more
timer.Create("LAMENT_BR_ChuteCleanup", 2, 0, function()
	for ply, chute in pairs(chutes) do
		if not IsValid(ply) or ply:GetNW2Int("BR_Drop", 0) ~= BR.DROP_CANOPY then
			if IsValid(chute) then chute:Remove() end
			chutes[ply] = nil
		end
	end
end)

function MODE:PostDrawTranslucentRenderables(bDepth, bSkybox, isDraw3DSkybox)
	if bSkybox or isDraw3DSkybox or renderingOverview then return end
	render.SetColorMaterial()

	-- the forcefield: a wall around the circle with the deathmatch forcefield material and tint
	local zone = S.zone
	if zone and zb.ROUND_STATE == 1 then
		local x, y, r = BR.ZoneAt(zone, CurTime())
		if x and r > 1 then
			local eye = EyePos()
			local z1, z2 = eye.z - 1500, eye.z + 3500
			local heights = RingHeights(x, y, r)
			local circ = 2 * math.pi * r
			local tile = 512
			local vTop = (z2 - z1) / tile
			render.SetMaterial(FIELD_MAT)
			render.SetColorModulation(1, 0.15, 0.15)
			render.SetBlend(0.45)
			mesh.Begin(MATERIAL_QUADS, RING_SEGS * 2)
			for i = 0, RING_SEGS - 1 do
				local j = (i + 1) % RING_SEGS
				local a1, a2 = i / RING_SEGS * math.pi * 2, (i + 1) / RING_SEGS * math.pi * 2
				local x1, y1 = x + math.cos(a1) * r, y + math.sin(a1) * r
				local x2, y2 = x + math.cos(a2) * r, y + math.sin(a2) * r
				local lo1, lo2 = math.min(z1, heights[i] - 200), math.min(z1, heights[j] - 200)
				local u1, u2 = i / RING_SEGS * circ / tile, (i + 1) / RING_SEGS * circ / tile
				local quad = {
					{Vector(x1, y1, lo1), u1, 0}, {Vector(x2, y2, lo2), u2, 0},
					{Vector(x2, y2, z2), u2, vTop}, {Vector(x1, y1, z2), u1, vTop},
				}
				-- both sides, so it shows from inside and outside
				for _, order in ipairs({{1, 2, 3, 4}, {4, 3, 2, 1}}) do
					for _, k in ipairs(order) do
						local v = quad[k]
						mesh.Position(v[1])
						mesh.TexCoord(0, v[2], v[3])
						mesh.Color(255, 255, 255, 255)
						mesh.AdvanceVertex()
					end
				end
			end
			mesh.End()
			render.SetBlend(1)
			render.SetColorModulation(1, 1, 1)
			render.SetColorMaterial()
		end
	end

	-- the plane: the Blackhawk, or plain boxes for anyone who doesn't have its model
	local plane = BR.Plane
	if plane and not DrawHeli(plane) then
		local now = CurTime()
		if now >= plane.t0 - 2 and now <= plane.t0 + plane.dur + 6 then
			local pos = BR.PlanePos(plane, now) + plane.dir * 330 + Vector(0, 0, -30)
			local ang = plane.dir:Angle()
			render.DrawBox(pos, ang, Vector(-260, -38, -34), Vector(260, 38, 34), PLANE_BODY)
			render.DrawBox(pos, ang, Vector(-70, -330, -6), Vector(40, 330, 6), PLANE_WING)
			render.DrawBox(pos, ang, Vector(-260, -120, 20), Vector(-200, 120, 28), PLANE_WING)
			render.DrawBox(pos, ang, Vector(-262, -5, 30), Vector(-195, 5, 120), PLANE_WING)
			render.DrawBox(pos, ang, Vector(200, -30, -26), Vector(285, 30, 24), PLANE_NOSE)
			for _, side in ipairs({-170, 170}) do
				render.DrawBox(pos, ang, Vector(-10, side - 22, -40), Vector(70, side + 22, -6), PLANE_NOSE)
			end
		end
	end

	-- parachutes (the drawn canopy is only for anyone missing the chute model)
	if not HaveModel(BR.ChuteModel) then
		for _, ply in player.Iterator() do
			if ply:GetNW2Int("BR_Drop", 0) ~= BR.DROP_CANOPY or not ply:Alive() then continue end
			local pos = ply:GetPos()
			DrawCanopy(pos + Vector(0, 0, 150), ply:EyeAngles().y, 95, 42, CANOPY_RED, CANOPY_WHITE, pos + Vector(0, 0, 62))
		end
	end
	for _, crate in ipairs(S.supplies) do
		if IsValid(crate) and crate:GetNW2Bool("BR_SupplyFalling", false) then
			local pos = crate:GetPos()
			DrawCanopy(pos + Vector(0, 0, 170), crate:GetAngles().y, 110, 48, CANOPY_OLIVE, CANOPY_SAND, pos + Vector(0, 0, 18))
		end
	end
end

--\\ HUD
local function DrawMinimap()
	local info = S.info
	if not info then return 0 end
	local grid, g = info.grid, MapView()
	local size = math.floor(ScrH() * 0.21)
	local x, y = ScrW() - size - U(24), U(24)
	local pos = ViewPos()
	local range = math.Clamp(g.side * 0.3, 2600, 7000)
	local scale = size / range
	local full = g.side * scale

	surface.SetDrawColor(8, 8, 10, 225)
	surface.DrawRect(x - 2, y - 2, size + 4, size + 4)

	render.SetScissorRect(x, y, x + size, y + size, true)
	local ox = x + size / 2 - (pos.x - g.minX) * scale
	local oy = y + size / 2 - (1 - (pos.y - g.minY) / g.side) * full
	DrawMapPicture(ox, oy, full, 235)
	DrawZoneOnMap(g, ox, oy, full)
	DrawMarkersOnMap(g, ox, oy, full)
	render.SetScissorRect(0, 0, 0, 0, false)

	surface.SetDrawColor(255, 255, 255, 50)
	surface.DrawOutlinedRect(x - 2, y - 2, size + 4, size + 4, 1)
	draw.SimpleText("N", "BR_Tiny", x + size / 2, y + U(10), C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local id = g == grid and BR.HexAt(grid, pos.x, pos.y)
	if id then draw.SimpleText(BR.HexLabel(grid, id), "BR_Tiny", x + U(8), y + size - U(10), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
	return y + size + U(10), x, size
end

local function DrawStatus(top, x, size)
	if not top or top == 0 then return end
	local lp = LocalPlayer()
	local alive = GetGlobalInt("BR_Alive", 0)
	local kills = lp:GetNW2Int("BR_Kills", 0)
	Shadow("ALIVE " .. alive .. "   ·   KILLS " .. kills, "BR_Small", x + size, top, C.white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

	local zone = S.zone
	if not zone then return end
	local now = CurTime()
	local _, _, _, phase, shrinking, _, nextT = BR.ZoneAt(zone, now)
	local n = #zone.times
	local label, col, frac
	if phase > n or not nextT then
		label, col, frac = "THE FORCEFIELD HAS CLOSED", C.gas, 1
	elseif shrinking then
		local tm = zone.times[phase]
		label, col = "FORCEFIELD MOVING IN  " .. FormatTime(nextT - now), C.gas
		frac = math.Clamp((now - tm[1]) / math.max(tm[2] - tm[1], 1), 0, 1)
	else
		local start = phase == 1 and (S.dropT or (zone.times[1][1] - 120)) or zone.times[phase - 1][2]
		label, col = "ZONE " .. phase .. "/" .. n .. "  ·  CLOSES IN " .. FormatTime(nextT - now), C.white
		frac = math.Clamp((now - start) / math.max(nextT - start, 1), 0, 1)
	end
	local by = top + U(24)
	Shadow(label, "BR_Small", x + size, by, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	surface.SetDrawColor(255, 255, 255, 25)
	surface.DrawRect(x, by + U(24), size, U(4))
	surface.SetDrawColor(col.r, col.g, col.b, 200)
	surface.DrawRect(x, by + U(24), size * frac, U(4))
end

local function DrawGasNearby()
	if not S.zone or S.inGas or zb.ROUND_STATE ~= 1 then return end
	local lp = LocalPlayer()
	if not lp:Alive() then return end
	local x, y, r = BR.ZoneAt(S.zone, CurTime())
	if not x or r <= 1 then return end
	local pos = Character(lp):GetPos()
	local toEdge = r - math.sqrt((pos.x - x) ^ 2 + (pos.y - y) ^ 2)
	if toEdge > 700 then return end
	local a = 255 * math.Clamp(1 - toEdge / 700, 0.35, 1)
	Shadow("FORCEFIELD " .. math.max(math.Round(toEdge * 0.01905), 0) .. "m AWAY", "BR_Small", ScrW() / 2, ScrH() * 0.14, Color(C.gas.r, C.gas.g, C.gas.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function DrawGasWarning()
	local b = S.gasBlend
	if b < 0.05 or not S.zone then return end
	local lp = LocalPlayer()
	if not lp:Alive() then return end
	local x, y = BR.ZoneAt(S.zone, CurTime())
	if not x then return end

	local a = 255 * b
	local pulse = 0.75 + math.sin(CurTime() * 5) * 0.25
	Shadow("OUTSIDE THE FORCEFIELD", "BR_Big", ScrW() / 2, ScrH() * 0.2, Color(C.gas.r, C.gas.g, C.gas.b, a * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	if S.inGas and S.outsideSince then
		local left = math.max(5 - (CurTime() - S.outsideSince), 0)
		Shadow(string.format("get back inside: %.1fs", left), "BR_Small", ScrW() / 2, ScrH() * 0.2 + U(34), Color(235, 235, 235, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawParachuteHint()
	local lp = LocalPlayer()
	local state = lp:GetNW2Int("BR_Drop", 0)
	if state == BR.DROP_NONE or not lp:Alive() then return end
	local cx, y = ScrW() / 2, ScrH() * 0.78

	if state == BR.DROP_PLANE then
		local plane = BR.Plane
		local left = plane and math.max(plane.t0 + plane.dur - CurTime(), 0) or 0
		local pulse = 0.75 + math.sin(CurTime() * 4) * 0.25
		Shadow("PRESS " .. JumpKey() .. " TO JUMP", "BR_Big", cx, y, Color(255, 255, 255, 255 * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		Shadow("everyone still aboard is pushed out in " .. math.ceil(left) .. "s", "BR_Small", cx, y + U(34), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return
	end

	local pos = lp:GetPos()
	local tr = util.TraceLine({start = pos, endpos = pos - Vector(0, 0, 12000), mask = MASK_SOLID, filter = lp})
	local alt = math.Round((pos.z - tr.HitPos.z) * 0.01905)
	Shadow(alt .. " m", "BR_Big", cx, y, C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local autoAt = math.Round(lp:GetNW2Float("BR_AutoOpen", BR.AutoOpen) * 0.01905)
	if state == BR.DROP_FREEFALL then
		Shadow("PRESS " .. JumpKey() .. " TO OPEN YOUR PARACHUTE   ·   WASD steer", "BR_Small", cx, y + U(34), C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		Shadow("it opens by itself at " .. autoAt .. " m", "BR_Tiny", cx, y + U(56), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif alt > autoAt then
		Shadow("PRESS " .. JumpKey() .. " TO CUT THE CORD   ·   WASD steer   ·   hold CROUCH to dive", "BR_Small", cx, y + U(34), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	else
		Shadow("WASD steer   ·   hold CROUCH to dive", "BR_Small", cx, y + U(34), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawSupplyMarkers()
	local eye = EyePos()
	for _, crate in ipairs(S.supplies) do
		if not IsValid(crate) then continue end
		local pos = crate:GetPos() + Vector(0, 0, 40)
		local dist = eye:Distance(pos)
		if dist < 200 or dist > 9000 then continue end
		local sp = pos:ToScreen()
		if not sp.visible then continue end
		local s = U(7)
		draw.NoTexture()
		surface.SetDrawColor(C.gold)
		surface.DrawPoly({{x = sp.x, y = sp.y - s}, {x = sp.x + s, y = sp.y}, {x = sp.x, y = sp.y + s}, {x = sp.x - s, y = sp.y}})
		Shadow("SUPPLY  " .. math.Round(dist * 0.01905) .. "m", "BR_Tiny", sp.x, sp.y + U(16), C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawPlaced()
	local p = S.placed
	if not p then return end
	local t = CurTime() - p.t
	if t > 9 then S.placed = nil return end
	local a = 255 * math.Clamp(t / 0.4, 0, 1) * math.Clamp((9 - t) / 1, 0, 1)
	local y = ScrH() * 0.3
	Shadow("YOU PLACED", "BR_Small", ScrW() / 2, y - U(50), Color(200, 200, 200, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	Shadow("#" .. p.place, "BR_Huge", ScrW() / 2, y, Color(C.red.r, C.red.g, C.red.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local sub = (p.kills == 1 and "1 kill" or (p.kills .. " kills"))
	if p.killer ~= "" then
		sub = sub .. "   ·   killed by " .. p.killer
	elseif p.gas then
		sub = sub .. "   ·   the forcefield got you"
	end
	Shadow(sub, "BR_Small", ScrW() / 2, y + U(52), Color(220, 220, 220, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function DrawBigMap()
	local info = S.info
	if not info or chatOpen or gui.IsGameUIVisible() or IsValid(vgui.GetKeyboardFocus()) then return end
	if not input.IsKeyDown(KEY_M) then return end
	local grid, g = info.grid, MapView()
	local size = math.floor(ScrH() * 0.82)
	local mx, my = math.floor((ScrW() - size) / 2), math.floor((ScrH() - size) / 2)

	surface.SetDrawColor(0, 0, 0, 200)
	surface.DrawRect(mx - U(8), my - U(8), size + U(16), size + U(16))
	DrawMapPicture(mx, my, size, 245)

	-- faint grid with labels, for callouts (not over the overview images)
	if g == grid then
		for row = 0, grid.rows - 1 do
			for col = 0, grid.cols - 1 do
				local id = BR.HexId(grid, col, row)
				if not info.valid[id] then continue end
				local poly, px, py = HexPoly(grid, id, mx, my, size, 0.98)
				PolyOutline(poly, Color(255, 255, 255, 22))
				draw.SimpleText(BR.HexLabel(grid, id), "BR_Tiny", px, py, Color(255, 255, 255, 60), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end

	render.SetScissorRect(mx, my, mx + size, my + size, true)
	DrawZoneOnMap(g, mx, my, size)
	DrawMarkersOnMap(g, mx, my, size)
	render.SetScissorRect(0, 0, 0, 0, false)

	surface.SetDrawColor(255, 255, 255, 45)
	surface.DrawOutlinedRect(mx, my, size, size, 1)
	Shadow("red: the forcefield now   ·   white: the next safe zone   ·   yellow: supply drops", "BR_Tiny", ScrW() / 2, my + size + U(18), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function MODE:HUDPaint()
	if S.selecting then
		if not RTVOpen() then DrawPreflight() end
		return
	end
	if not S.info then return end

	local top, x, size = DrawMinimap()
	DrawStatus(top, x, size)
	DrawParachuteHint()
	DrawGasWarning()
	DrawPlaced()
	DrawBigMap()
end

-- the passengers sit inside each other in the plane: never draw them
hook.Add("PrePlayerDraw", "LAMENT_BR_PlaneRiders", function(ply)
	if ply:GetNW2Int("BR_Drop", 0) == BR.DROP_PLANE then return true end
end)

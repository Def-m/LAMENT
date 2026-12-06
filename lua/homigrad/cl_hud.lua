local hide = {
	["CHudHealth"] = true,
	["CHudBattery"] = true,
	["CHudSecondaryAmmo"] = true,
	["CHudCrosshair"] = true,
	["CHudDamageIndicator"] = true,
	["CHudGeiger"] = true,
	["CHudSquadStatus"] = true,
	["CHudTrain"] = true,
	["CHudZoom"] = true,
	["CHudSuitPower"] = true,
	["CHUDQuickInfo"] = true,
	["CHudHistoryResource"] = true,
}

local gordon_hide = {
	["CHudHealth"] = true,
	["CHudBattery"] = true,
	["CHudSecondaryAmmo"] = true,
	["CHudCrosshair"] = true,
	["CHudSuitPower"] = true,
}

hook.Add("HUDShouldDraw", "homigrad", function(name)
	if hide[name] then
		return false
	end
	local ply = IsValid(lply) and lply or LocalPlayer()
	if IsValid(ply) and ply.PlayerClassName == "Gordon" and gordon_hide[name] then
		return false
	end
end)
hook.Add("HUDDrawTargetID", "homigrad", function()
	return false
end)

hook.Add("DrawDeathNotice", "homigrad", function()
	return false
end)

hook.Add("HUDWeaponPickedUp", "HidePickedStuff", function(wep)
	--if not IsValid(lply) or not lply:Alive() then return end
	if IsValid(lply) and lply.PlayerClassName and lply.PlayerClassName == "Gordon" then
		return
	end

	--[[if not IsValid(wep) then return end
	if not wep.GetPrintName then return end
	
	lply:Notify("+ " .. wep:GetPrintName(), 0)]]

	return false
end)

hook.Add("HUDAmmoPickedUp", "HidePickedStuff", function(ammoname, amt)
	if IsValid(lply) and lply.PlayerClassName and lply.PlayerClassName == "Gordon" then
		return
	end

	return false
end)

hook.Add("HUDItemPickedUp", "HidePickedStuff", function(itemname)
	if IsValid(lply) and lply.PlayerClassName and lply.PlayerClassName == "Gordon" then
		return
	end

	return false
end)

hook.Add("HUDDrawPickupHistory", "HidePickedStuff", function()
	if IsValid(lply) and lply.PlayerClassName and lply.PlayerClassName == "Gordon" then
		return
	end

	return false
end)

--local hg_coolvetica = ConVarExists("hg_coolvetica") and GetConVar("hg_coolvetica") or CreateClientConVar("hg_coolvetica", "0", true, false, "changes every text to coolvetica because its good", 0, 1)
local hg_font_default = "Lora"
local hg_font = ConVarExists("hg_font") and GetConVar("hg_font") or CreateClientConVar("hg_font", hg_font_default, true, false, "Change UI text font")
local hg_oldradialmenu = ConVarExists("hg_oldradialmenu") and GetConVar("hg_oldradialmenu") or CreateClientConVar("hg_oldradialmenu", "0", true, false, "Use the old radial menu style", 0, 1)

if hg_font:GetString() != hg_font_default then
	RunConsoleCommand("hg_font", hg_font_default)
end

local font = function() -- hg_coolvetica:GetBool() and "Coolvetica" or "Courier Prime"
    return hg_font_default
end

--atlaschat.coolvetica
surface.CreateFont("HomigradFont", {
	font = font(),
	size = ScreenScale(10),
	weight = 1100,
	outline = false
})

surface.CreateFont("ScoreboardPlayer", {
	font = font(),
	size = ScreenScale(7),
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontBig", {
	font = font(),
	size = ScreenScale(12),
	weight = 1100,
	outline = false,
	shadow = true
})

surface.CreateFont("HomigradFontMedium", {
	font = font(),
	size = ScreenScale(8),
	weight = 1100,
	outline = false,
})

surface.CreateFont("HomigradFontRadialOld", {
	font = font(),
	size = ScreenScale(11),
	weight = 1100,
	outline = false,
})

surface.CreateFont("HomigradFontRadialCenter", {
	font = font(),
	size = ScreenScale(14),
	weight = 1100,
	outline = false,
})

surface.CreateFont("HomigradFontLarge", {
	font = font(),
	size = ScreenScale(15),
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontGigantoNormous", {
	font = font(),
	size = ScreenScale(25),
	weight = 1100,
	outline = false,
	shadow = false
})

surface.CreateFont("HomigradFontSmall", {
	font = font(),
	size = 17,
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontVSmall", {
	font = font(),
	size = 12,
	weight = 400,
	outline = false
})

local w, h

hook.Add("HUDPaint", "homigrad-dev", function()
	if engine.ActiveGamemode() ~= "sandbox" then return end
	w, h = ScrW(), ScrH()
end)

--draw.SimpleText(lply:Health(),"HomigradFontBig",100,h - 50,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
function draw.CirclePart(x, y, radius, seg, parts, pos)
	local cir = {}
	table.insert(cir, {
		x = x,
		y = y,
		u = 0.5,
		v = 0.5
	})

	for i = 0, seg do
		local a = math.rad((i / seg) * -360 / parts - pos * 360 / parts) + math.pi
		table.insert(cir, {
			x = x + math.sin(a) * radius,
			y = y + math.cos(a) * radius,
			u = math.sin(a) / 2 + 0.5,
			v = math.cos(a) / 2 + 0.5
		})
		--draw.DrawText("asd","HomigradFontBig",x + math.sin(a) * radius,y + math.cos(a) * radius)
	end

	--local a = math.rad(0)
	--table.insert(cir, {x = x + math.sin(a) * radius, y = y + math.cos(a) * radius, u = math.sin(a) / 2 + 0.5, v = math.cos(a) / 2 + 0.5})
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	surface.DrawPoly(cir)
	render.PopFilterMin()
end

if IsValid(MENUPANELHUYHUY) then
	MENUPANELHUYHUY:Remove()
	MENUPANELHUYHUY = nil
end

hg.radialOptions = hg.radialOptions or {}
local colBlack = Color(0, 0, 0, 152)
local colOption = Color(40, 0, 55, 152)
local colWhite = Color(255, 255, 255, 255)
local colWhiteTransparent = Color(176, 40, 40, 100)
local colTransparent = Color(0, 0, 0, 0)
local matHuy = Material("vgui/white")
local vecXY = Vector(0, 0)
local vecDown = Vector(0, 1)
local isMouseIntersecting = false
local isMouseOnRadial = false
local current_option = 1
local current_option_select = 1
local hook_Run = hook.Run

local incoentCol = Color(128,0,0)
local taitorCol = Color(155,0,0)

local menuPanel

local colBack = Color(0,0,0)
local surface, draw, hook, IsColor, IsValid, math, input = surface, draw, hook, IsColor, IsValid, math, input
local radialBackgroundColor = Color(0, 0, 0, 220)
local radialRingColor = Color(0, 0, 0, 255)
local radialInnerColor = Color(0, 0, 0, 0)
local radialOutlineColor = Color(255, 255, 255, 255)
local radialTextColor = Color(245, 245, 245, 255)
local radialFallbackTextColor = Color(18, 18, 18, 255)
local radialCenterTextAlpha = 0
local radialDrawSegments = 144
local radialSpinAngle = 0
local radialSpinSpeed = 10
local radialRollDrumSpinDuration = 0.32
local radialRollDrumSpinAngle = 540
local oldRadialSliceColor = Color(26, 26, 30, 170)
local oldRadialHoverColor = Color(230, 230, 235, 95)
local oldRadialTextColor = Color(245, 245, 245, 255)
local oldRadialIconSizeMul = 0.05
local oldRadialTextRadiusMul = 0.76
local oldRadialLabelGap = 0.008
local radialModernRadiusMul = 0.215
local radialModernInnerRadiusMul = 0.84
local radialModernIconSizeMul = 0.09
local radialModernHudScaleStrength = 0.3
local radialCenterTextWidthMul = 1.62
local radialCenterTextScaleMin = 0.5
local radialCenterTextScaleMax = 1.05
local radialIconMaterials = {
	["weapon menu"] = Material("radialmenu/weaponmenu.png", "smooth mips"),
	["attachments menu"] = Material("radialmenu/attachments.png", "smooth mips"),
	["drop equipment"] = Material("radialmenu/droparmor.png", "smooth mips"),
	["inspect"] = Material("radialmenu/inspect.png", "smooth mips"),
	["drop weapon"] = Material("radialmenu/dropstuff.png", "smooth mips"),
	["drop ammo"] = Material("radialmenu/dropammo.png", "smooth mips"),
	["do phrase rmb menu"] = Material("radialmenu/scream.png", "smooth mips"),
	["change posture rmb menu"] = Material("radialmenu/changeposture.png", "smooth mips"),
	["reset posture"] = Material("radialmenu/resetposture.png", "smooth mips"),
	["yell in pain"] = Material("radialmenu/scream.png", "smooth mips"),
	["moan in pain"] = Material("radialmenu/scream.png", "smooth mips"),
	["meow"] = Material("radialmenu/scream.png", "smooth mips"),
	["do gesture rmb menu"] = Material("radialmenu/gesture.png", "smooth mips"), -- waving figure (defchudimages)
	["surrender"] = Material("radialmenu/surrender.png", "smooth mips"),
	["unload"] = Material("radialmenu/unload.png", "smooth mips"),
	["roll drum"] = Material("radialmenu/spindrum.png", "smooth mips"),
	["fix dislocation"] = Material("radialmenu/broken.png", "smooth mips"),
	["inventory"] = Material("radialmenu/inventory.png", "smooth mips"),
	-- character overview uses the same eye as inspect (also matches "Character" / "Overview" labels)
	["character overview"] = Material("radialmenu/inspect.png", "smooth mips"),
	["overview"] = Material("radialmenu/inspect.png", "smooth mips"),
	["character"] = Material("radialmenu/inspect.png", "smooth mips"),
}

-- per-icon size tweaks for icons whose artwork sits small in its image (1 = normal)
local radialIconScale = {
	["do gesture rmb menu"] = 1.25, -- waving figure
}

local function NormalizeRadialText(txt)
	if txt == nil then txt = "" end
	if not isstring(txt) then txt = tostring(txt) end
	txt = string.lower((txt:gsub("\n", " ")))
	txt = txt:gsub("[^%w%s]", "")
	txt = txt:gsub("%s+", " ")
	return string.Trim(txt)
end

local function DrawFilledCircle(x, y, radius, segments, color)
	local poly = {
		{
			x = x,
			y = y
		}
	}

	for i = 0, segments do
		local ang = math.rad((i / segments) * -360)
		poly[#poly + 1] = {
			x = x + math.sin(ang) * radius,
			y = y + math.cos(ang) * radius
		}
	end

	draw.NoTexture()
	surface.SetDrawColor(color)
	surface.DrawPoly(poly)
end

local function DrawCircleRing(x, y, innerRadius, outerRadius, segments, color)
	draw.NoTexture()
	surface.SetDrawColor(color)

	for i = 0, segments - 1 do
		local ang1 = math.rad((i / segments) * -360)
		local ang2 = math.rad(((i + 1) / segments) * -360)
		local sin1 = math.sin(ang1)
		local cos1 = math.cos(ang1)
		local sin2 = math.sin(ang2)
		local cos2 = math.cos(ang2)

		surface.DrawPoly({
			{ x = x + sin1 * outerRadius, y = y + cos1 * outerRadius },
			{ x = x + sin2 * outerRadius, y = y + cos2 * outerRadius },
			{ x = x + sin2 * innerRadius, y = y + cos2 * innerRadius },
			{ x = x + sin1 * innerRadius, y = y + cos1 * innerRadius }
		})
	end
end

local function GetRadialIcon(option)
	if not istable(option) then return nil end

	if isfunction(option[5]) then
		local mat = option[5](option)
		if mat and type(mat) == "IMaterial" then
			return mat
		end
	end

	if option[5] and type(option[5]) == "IMaterial" then
		return option[5]
	end

	-- labels can be functions (e.g. revolver drum slots), resolve them before normalizing
	local label = option[2]
	if isfunction(label) then label = label(option) end
	local txt = NormalizeRadialText(label)
	if txt == "" then return nil end

	if radialIconMaterials[txt] then
		return radialIconMaterials[txt]
	end

	for key, mat in pairs(radialIconMaterials) do
		if string.find(txt, key, 1, true) then
			return mat
		end
	end
end

local function GetRadialText(option)
	local txt = option and option[2]
	if isfunction(txt) then
		txt = txt(option)
	end

	return txt or ""
end

local function GetRadialIconAngle(option)
	local txt = NormalizeRadialText(GetRadialText(option))
	if txt != "roll drum" then return 0 end

	local startTime = hg.radialRollDrumSpinStart or 0
	local delta = CurTime() - startTime
	if delta < 0 or delta > radialRollDrumSpinDuration then return 0 end

	local progress = math.Clamp(delta / radialRollDrumSpinDuration, 0, 1)
	local remain = 1 - progress

	return remain * remain * remain * radialRollDrumSpinAngle
end

local function GetRadialFallbackText(txt)
	if not isstring(txt) then txt = txt ~= nil and tostring(txt) or "" end
	txt = string.Trim((txt:gsub("\n", " ")))
	if txt == "" then return "?" end

	local out = {}
	for word in string.gmatch(txt, "[^%s%-_]+") do
		out[#out + 1] = string.upper(string.sub(word, 1, 1))
		if #out >= 2 then break end
	end

	if #out == 0 then
		return string.upper(string.sub(txt, 1, 2))
	end

	return table.concat(out)
end

local function DrawOldRadialLabel(centerX, centerY, angleRad, radius, text, icon, scaleMul)
	local baseX = centerX + math.sin(angleRad) * radius * oldRadialTextRadiusMul
	local baseY = centerY + math.cos(angleRad) * radius * oldRadialTextRadiusMul
	local iconSize = ScrH() * oldRadialIconSizeMul * scaleMul
	local textY = baseY

	if icon then
		surface.SetMaterial(icon)
		surface.SetDrawColor(oldRadialTextColor)
		surface.DrawTexturedRect(baseX - iconSize * 0.5, baseY - iconSize - ScrH() * oldRadialLabelGap * scaleMul, iconSize, iconSize)
		textY = textY + iconSize * 0.1
	end

	draw.DrawText(text, "HomigradFontRadialOld", baseX, textY, oldRadialTextColor, TEXT_ALIGN_CENTER)
end

local function GetModernRadialHudScale()
	return 1 + math.max(ScreenScale(10) / 22.5 - 1, 0) * radialModernHudScaleStrength
end

local function DrawModernRadialCenterText(text, x, y, maxWidth, color)
	if not isstring(text) then text = text ~= nil and tostring(text) or "" end
	text = string.Trim((text:gsub("\n", " ")))
	if text == "" then return end

	surface.SetFont("HomigradFontRadialCenter")
	local textW, textH = surface.GetTextSize(text)
	if textW <= 0 or textH <= 0 then return end

	local scale = math.Clamp(maxWidth / textW, radialCenterTextScaleMin, radialCenterTextScaleMax)
	local matrix = Matrix()
	matrix:Translate(Vector(x, y, 0))
	matrix:Scale(Vector(scale, scale, 1))
	matrix:Translate(Vector(-textW * 0.5, -textH * 0.5, 0))

	cam.PushModelMatrix(matrix, true)
	draw.SimpleText(text, "HomigradFontRadialCenter", 0, 0, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	cam.PopModelMatrix()
end

-- Runs every radialOptions provider in isolation so one broken provider
-- can't take the whole Q menu down (each error is only reported once).
local radialReportedErrors = {}
local function CollectRadialOptions()
	local functions = hook.GetTable()["radialOptions"]
	if not functions then return end

	for name, func in SortedPairs(functions) do
		if not isfunction(func) then continue end
		local ok, err = pcall(func)
		if not ok then
			local key = tostring(name) .. tostring(err)
			if not radialReportedErrors[key] then
				radialReportedErrors[key] = true
				ErrorNoHalt("[Q menu] radialOptions hook '" .. tostring(name) .. "' errored: " .. tostring(err) .. "\n")
			end
		end
	end

	-- drop malformed entries so Paint never trips over them
	for i = #hg.radialOptions, 1, -1 do
		if not istable(hg.radialOptions[i]) then table.remove(hg.radialOptions, i) end
	end
end

-- ============================================================
-- LAMENT Q menu look: same palette / fonts / shapes as the ESC menu, scoreboard and
-- loadout pages. Only the drawing changed - the options, aiming, sub-options (option[4],
-- picked by distance) and the pain mode work exactly as before. hg_oldradialmenu 1 keeps
-- the old pie look.
-- ============================================================
local QM = {
	slice      = Color(31, 31, 31, 205),
	sliceHover = Color(48, 48, 48, 235),
	border     = Color(180, 180, 180),
	accent     = Color(225, 225, 225),
	white      = Color(240, 240, 240),
	text       = Color(220, 220, 220),
	textIdle   = Color(188, 188, 188),
	textDim    = Color(140, 140, 140),
	bar        = Color(28, 28, 28, 180),
}
local QM_SOUND_HOVER = "ui/rem_hover.wav"
local QM_GAP = 1.4            -- degrees between slices

local function QMUnit(n)
	return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
end

local function QMCreateFonts()
	local scale = math.min(ScrW(), ScrH()) / 1000
	local mono = "IBM Plex Mono"
	surface.CreateFont("LAMENT_Q_Center", { font = mono, size = math.max(16, math.floor(30 * scale)), weight = 400, antialias = true })
	surface.CreateFont("LAMENT_Q_Label", { font = mono, size = math.max(13, math.floor(19 * scale)), weight = 400, antialias = true })
	surface.CreateFont("LAMENT_Q_Name", { font = mono, size = math.max(14, math.floor(24 * scale)), weight = 400, antialias = true })
	surface.CreateFont("LAMENT_Q_Tiny", { font = mono, size = math.max(11, math.floor(14 * scale)), weight = 400, antialias = true })
	-- big name / role in the top left, same size as the original Q menu header
	surface.CreateFont("LAMENT_Q_Big", { font = mono, size = ScreenScale(25), weight = 700, antialias = true })
end
hook.Add("OnScreenSizeChanged", "LAMENT_QMenu_Fonts", QMCreateFonts)
QMCreateFonts()

-- point on a circle: 0 deg = top, clockwise (screen space)
local function QMPoint(cx, cy, deg, r)
	local a = math.rad(deg)
	return cx + math.sin(a) * r, cy - math.cos(a) * r
end

-- ring segment between two angles and two radii, as small quads (clockwise winding)
local function QMArc(cx, cy, d1, d2, r1, r2, col)
	if d2 <= d1 or r2 <= r1 then return end
	draw.NoTexture()
	surface.SetDrawColor(col)
	local steps = math.max(2, math.ceil((d2 - d1) / 4))
	local step = (d2 - d1) / steps
	for i = 0, steps - 1 do
		local a1, a2 = d1 + step * i, d1 + step * (i + 1)
		local ox1, oy1 = QMPoint(cx, cy, a1, r2)
		local ox2, oy2 = QMPoint(cx, cy, a2, r2)
		local ix2, iy2 = QMPoint(cx, cy, a2, r1)
		local ix1, iy1 = QMPoint(cx, cy, a1, r1)
		surface.DrawPoly({ { x = ox1, y = oy1 }, { x = ox2, y = oy2 }, { x = ix2, y = iy2 }, { x = ix1, y = iy1 } })
	end
end

-- text scaled down to fit maxW (never up)
local function QMFitText(text, font, x, y, maxW, col)
	if not isstring(text) then text = text ~= nil and tostring(text) or "" end
	text = string.Trim((text:gsub("\n", " ")))
	if text == "" then return end
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	if tw <= 0 then return end
	local scale = math.Clamp(maxW / tw, 0.5, 1)
	if scale >= 0.999 then
		draw.SimpleText(text, font, x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return
	end
	local m = Matrix()
	m:Translate(Vector(x, y, 0))
	m:Scale(Vector(scale, scale, 1))
	m:Translate(Vector(-tw * 0.5, -th * 0.5, 0))
	cam.PushModelMatrix(m, true)
	draw.SimpleText(text, font, 0, 0, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	cam.PopModelMatrix()
end

local function QMAlpha(col, mul)
	return Color(col.r, col.g, col.b, (col.a or 255) * mul)
end

local qmLastHover, qmHoverTime, qmLastOption = nil, 0, nil

-- message of the day in the middle of the wheel: a random player quote, re-rolled once
-- every round (never the same one twice in a row).
-- Server owners can override it with the replicated convar lament_motd
-- (see lua/autorun/sh_lament_motd.lua).
local QM_MOTD_QUOTES = {
	{ "I'm bleeding out somebody bandage me", "some random" },
	{ "imma beat the bricks out of you", "barry" },
	{ "gollavo", "logan" },
	{ "im a tcc boiii", "wiley" },
	{ "Bro, I dislocated my arm just climbing a fence.", "another person" },
	{ "yo stop vibecoding", "claude" },
	{ "fix da fuckin server", "angry player" },
}

local qmQuoteIndex = math.random(#QM_MOTD_QUOTES)

-- pick a new quote (once per round, see QMGetMOTD)
local qmQuoteRound
local function QMRollMOTD()
	local n = #QM_MOTD_QUOTES
	if n <= 1 then qmQuoteIndex = 1 return end
	local pick = math.random(n - 1)
	if pick >= qmQuoteIndex then pick = pick + 1 end
	qmQuoteIndex = pick
end

-- returns the message and who said it (nil when it's the server's own lament_motd)
local function QMGetMOTD()
	local cv = GetConVar("lament_motd")
	local msg = cv and string.Trim(cv:GetString()) or ""
	if msg ~= "" then return msg, nil end

	-- new round: new quote
	local roundKey = zb and zb.ROUND_START
	if roundKey ~= qmQuoteRound then
		if qmQuoteRound ~= nil then QMRollMOTD() end
		qmQuoteRound = roundKey
	end

	local q = QM_MOTD_QUOTES[qmQuoteIndex] or QM_MOTD_QUOTES[1]
	return q[1], q[2]
end

-- word-wrap into lines no wider than maxW
local function QMWrap(text, font, maxW, maxLines)
	surface.SetFont(font)
	local lines, cur = {}, ""
	for word in string.gmatch(text, "%S+") do
		local test = cur == "" and word or (cur .. " " .. word)
		if surface.GetTextSize(test) > maxW and cur ~= "" then
			lines[#lines + 1] = cur
			cur = word
			if #lines >= maxLines then break end
		else
			cur = test
		end
	end
	if cur ~= "" and #lines < maxLines then lines[#lines + 1] = cur end
	return lines
end

local function LAMENT_DrawQMenu(panel, w, h, options, mx, my, distance, viewLerp, paining, optionSelected)
	local cx, cy = w / 2, h / 2
	local count = #options
	local partDeg = count > 0 and (360 / count) or 360
	local outerR = ScrH() * 0.36 * (0.85 + 0.15 * viewLerp)
	local innerR = outerR * 0.42
	local a = viewLerp

	-- which slice is under the mouse (0 deg = top, clockwise)
	local angle = math.deg(math.atan2(my, mx)) + 90
	if angle < 0 then angle = angle + 360 end
	isMouseOnRadial = count > 0 and distance >= innerR * 0.55
	isMouseIntersecting = isMouseOnRadial
	if isMouseOnRadial then
		current_option = math.Clamp(math.floor(angle / partDeg) + 1, 1, count)
	end
	if isMouseOnRadial and current_option ~= qmLastOption then
		surface.PlaySound(QM_SOUND_HOVER)
	end
	qmLastOption = isMouseOnRadial and current_option or nil

	local hoveredText
	for index, option in ipairs(options) do
		optionSelected[index] = optionSelected[index] or 0
		local selected = isMouseOnRadial and current_option == index
		optionSelected[index] = LerpFT(0.15, optionSelected[index], selected and 1 or 0)
		local hl = optionSelected[index]

		local gap = count > 1 and QM_GAP * 0.5 or 0
		local d1 = partDeg * (index - 1) + gap
		local d2 = partDeg * index - gap
		local mid = (d1 + d2) * 0.5
		local push = QMUnit(10) * hl                -- hovered slice slides out a little
		local px, py = QMPoint(0, 0, mid, push)
		local scx, scy = cx + px, cy + py
		local r2 = outerR

		local subs = option[3] and istable(option[4]) and #option[4] > 0 and option[4] or nil

		-- slice body + outline
		QMArc(scx, scy, d1, d2, innerR, r2, QMAlpha(selected and QM.sliceHover or QM.slice, a))
		local edge = QMAlpha(Color(QM.border.r, QM.border.g, QM.border.b, 45 + 100 * hl), a)
		QMArc(scx, scy, d1, d2, r2 - 1, r2, edge)
		QMArc(scx, scy, d1, d2, innerR, innerR + 1, edge)

		-- accent strip along the outer edge while hovered (the menu buttons' left strip)
		if hl > 0.01 then
			local accent = (option[7] and IsColor(option[7])) and option[7] or QM.accent
			QMArc(scx, scy, d1, d2, r2 - QMUnit(4), r2, QMAlpha(Color(accent.r, accent.g, accent.b, 210 * hl), a))
		end

		local txt = GetRadialText(option)
		if paining then
			math.randomseed(math.Round(CurTime() / 5 + index, 0))
			txt = hg.get_status_message and hg.get_status_message(lply) or txt
			math.randomseed(os.time())
		end

		if subs then
			-- sub-options are bands from the inside out; distance picks one (same as before)
			local n = #subs
			local band = (r2 - innerR) / n
			if selected then
				current_option_select = math.Clamp(math.floor((distance - innerR) / band) + 1, 1, n)
			end
			for i, opt in ipairs(subs) do
				local b1, b2 = innerR + band * (i - 1), innerR + band * i
				if i > 1 then QMArc(scx, scy, d1, d2, b1, b1 + 1, QMAlpha(Color(255, 255, 255, 24), a)) end
				local on = selected and current_option_select == i
				if on then QMArc(scx, scy, d1, d2, b1 + 1, b2 - 1, QMAlpha(Color(255, 255, 255, 18), a)) end
				local tx, ty = QMPoint(scx, scy, mid, (b1 + b2) * 0.5)
				local label = paining and "" or opt
				local maxW = 2 * ((b1 + b2) * 0.5) * math.sin(math.rad(math.min(partDeg, 170) * 0.5)) * 0.85
				QMFitText(label, "LAMENT_Q_Label", tx, ty, maxW, QMAlpha(on and QM.white or QM.textIdle, a))
			end
			if selected then hoveredText = subs[current_option_select] or txt end
		else
			-- icon (or the name) in the middle of the slice
			local tx, ty = QMPoint(scx, scy, mid, (innerR + r2) * 0.5)
			local icon = GetRadialIcon(option)
			if icon then
				local size = (r2 - innerR) * 0.46 * (1 + 0.1 * hl) * (radialIconScale[NormalizeRadialText(isfunction(option[2]) and option[2](option) or option[2])] or 1)
				surface.SetMaterial(icon)
				surface.SetDrawColor(255, 255, 255, (selected and 255 or 200) * a)
				local iconAngle = GetRadialIconAngle(option)
				if iconAngle ~= 0 then
					surface.DrawTexturedRectRotated(tx, ty, size, size, iconAngle)
				else
					surface.DrawTexturedRect(tx - size * 0.5, ty - size * 0.5, size, size)
				end
			else
				local maxW = math.min(2 * ((innerR + r2) * 0.5) * math.sin(math.rad(math.min(partDeg, 170) * 0.5)) * 0.85, (r2 - innerR) * 1.8)
				QMFitText(txt, "LAMENT_Q_Label", tx, ty, maxW, QMAlpha(selected and QM.white or QM.textIdle, a))
			end
			if selected then hoveredText = txt end
		end
	end

	-- centre: dark disc with the hovered option's name typed in
	local discR = innerR * 0.9
	DrawFilledCircle(cx, cy, discR, 72, QMAlpha(Color(20, 20, 20, 230), a))
	QMArc(cx, cy, 0, 360, discR - 1, discR, QMAlpha(Color(QM.border.r, QM.border.g, QM.border.b, 60), a))
	if hoveredText ~= qmLastHover then
		qmLastHover = hoveredText
		qmHoverTime = RealTime()
	end
	if hoveredText and hoveredText ~= "" then
		local full = string.upper(string.Trim((tostring(hoveredText):gsub("\n", " "))))
		local chars = math.min(#full, math.floor((RealTime() - qmHoverTime) * 40))
		local shown = full:sub(1, chars) .. string.rep("#", #full - chars)
		QMFitText(shown, "LAMENT_Q_Center", cx, cy, discR * 1.7, QMAlpha(QM.white, a))
	else
		-- nothing hovered: message of the day (a player quote)
		local motd, who = QMGetMOTD()
		if who then motd = "\"" .. motd .. "\"" end
		local lines = QMWrap(motd, "LAMENT_Q_Label", discR * 1.45, 4)
		surface.SetFont("LAMENT_Q_Label")
		local _, lh = surface.GetTextSize("Ag")
		lh = lh * 1.1
		local headH = QMUnit(22)
		local whoH = who and QMUnit(22) or 0
		local total = headH + #lines * lh + whoH
		local y = cy - total / 2
		draw.SimpleText("MESSAGE OF THE DAY", "LAMENT_Q_Tiny", cx, y + headH * 0.4, QMAlpha(QM.textDim, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(255, 255, 255, 24 * a)
		surface.DrawRect(cx - discR * 0.35, math.floor(y + headH * 0.85), discR * 0.7, 1)
		y = y + headH
		for _, line in ipairs(lines) do
			draw.SimpleText(line, "LAMENT_Q_Label", cx, y + lh / 2, QMAlpha(QM.textIdle, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			y = y + lh
		end
		if who then
			draw.SimpleText("- " .. who, "LAMENT_Q_Tiny", cx, y + whoH * 0.55, QMAlpha(QM.textDim, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- top left like the original: big name in your player colour and role in its colour,
	-- with a dark drop shadow, sliding in from the left (IBM Plex Mono instead of the old font)
	if not paining then
		local sw, sh = ScrW(), ScrH()
		local shadow = Color(0, 0, 0, 255 * a)
		local name = lply:GetPlayerName()
		local roleName = (lply.role and lply.role.name) or ""
		draw.SimpleText(name, "LAMENT_Q_Big", sw * 0.0215 * a, sh * 0.042, shadow, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(roleName, "LAMENT_Q_Big", sw * 0.0215 * a, sh * 0.098, shadow, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local pc = lply:GetPlayerColor():ToColor()
		draw.SimpleText(name, "LAMENT_Q_Big", sw * 0.02 * a, sh * 0.04, Color(pc.r, pc.g, pc.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local rc = (lply.role and lply.role.color) or incoentCol
		draw.SimpleText(roleName, "LAMENT_Q_Big", sw * 0.02 * a, sh * 0.095, Color(rc.r, rc.g, rc.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

-- blurred black & white game behind the Q menu, like the ESC menu (drawn before vgui)
hook.Add("PostDrawHUD", "LAMENT_QMenuBackdrop", function()
	local pnl = MENUPANELHUYHUY
	if not IsValid(pnl) or hg_oldradialmenu:GetBool() then return end
	local mul = pnl:GetAlpha() / 255
	if mul <= 0 then return end
	cam.Start2D()
		if hg.PaintMenuBackgroundMono then
			hg.PaintMenuBackgroundMono(ScrW(), ScrH(), mul)
		else
			surface.SetDrawColor(0, 0, 0, 185 * mul)
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end
	cam.End2D()
end)

local function CreateRadialMenu(options_arg, bAutoClose)
	local sizeX, sizeY = ScrW(), ScrH()
	hg.radialOptions = {}
	local org = lply.organism
	local paining = org and ((tonumber(org.pain) or 0) > 100 or (tonumber(org.brain) or 0) > 0.2) or false

	if !options_arg then
		CollectRadialOptions()
	end

	//hook_Run("radialOptions")
	local options1 = options_arg or hg.radialOptions

	hg.radialOptions = options1
	
	if IsValid(MENUPANELHUYHUY) then
		MENUPANELHUYHUY:Remove()
		MENUPANELHUYHUY = nil
	end

	local scrH, scrW = ScrH(), ScrW()

	MENUPANELHUYHUY = vgui.Create("DPanel")
	menuPanel = MENUPANELHUYHUY
	menuPanel:SetPos(scrW / 2 - sizeX / 2, scrH / 2 - sizeY / 2)
	menuPanel:SetSize(sizeX, sizeY)
	menuPanel:MakePopup()
	menuPanel:SetKeyBoardInputEnabled(false)
	menuPanel:SetAlpha(0)
	menuPanel:AlphaTo(255,0.2)
	menuPanel.bAutoClose = bAutoClose
	radialSpinAngle = 0
	if !options_arg then input.SetCursorPos(sizeX / 2, sizeY / 2) end

	function menuPanel:Close()
		if not IsValid(menuPanel) then return end
		menuPanel:AlphaTo(0,0.1,0,function()
			if IsValid(menuPanel) then
				menuPanel:Remove()
				menuPanel = nil
			end
		end)
	end

	local thinkwait = 0
	if !options_arg then
		menuPanel.Think = function()
			if menuPanel:GetAlpha() < 255 then return end
			if thinkwait > CurTime() then return end
			thinkwait = CurTime() + 0.25
			table.Empty(hg.radialOptions)
			CollectRadialOptions()
		end
	end
	
	local sizePan = 0
	local optionSelected = {}
	menuPanel.Paint = function(self, w, h)
		local x, y = input.GetCursorPos()
		local centerX, centerY = w / 2, h / 2
		x = x - centerX
		y = y - centerY
		
		local options = {}
		if paining then
			options[#options + 1] = {function() RunConsoleCommand("hg_phrase") end, ""}
		else
			options = options1
		end

		sizePan = LerpFT( menuPanel:GetAlpha() > 100 and 0.05 or 0.25,sizePan,(menuPanel:GetAlpha()/255))
		local viewLerp = Lerp(math.ease.OutExpo(sizePan),0,1)
		local optionCount = #options
		local distance = math.sqrt(x ^ 2 + y ^ 2)
		local partDeg = optionCount > 0 and (360 / optionCount) or 360
		local useOldRadial = hg_oldradialmenu:GetBool()
		local hasMultiButtons = false
		for _, option in ipairs(options) do
			if option[3] then
				hasMultiButtons = true
				break
			end
		end

		if useOldRadial then
			vecXY.x = x
			vecXY.y = y
			local deg = (vecXY:GetNormalized() - vecDown):Angle()
			deg = math.NormalizeAngle((deg[2] - 180) * 2) + 180

			for num, option in ipairs(options) do
				local oldNum = num - 1
				local r = scrH * (options_arg ~= nil and 0.4 or 0.45) * viewLerp
				isMouseOnRadial = distance <= r and distance > 4
				isMouseIntersecting = isMouseOnRadial and deg > oldNum * partDeg and deg < (oldNum + 1) * partDeg
				if isMouseIntersecting then current_option = oldNum + 1 end

				optionSelected[oldNum] = optionSelected[oldNum] or 0
				optionSelected[oldNum] = LerpFT(0.1, optionSelected[oldNum], isMouseIntersecting and 1 or 0)

				if option[3] and istable(option[4]) and #option[4] > 0 then
					surface.SetMaterial(matHuy)
					surface.SetDrawColor(useOldRadial and oldRadialSliceColor or colBlack)
					draw.CirclePart(centerX, centerY, r, 40, optionCount, oldNum)
					local count = #option[4]
					local selectedPart = count - (math.floor((r - distance) / (r / count)))
					current_option_select = math.Clamp(selectedPart, 1, count)

					for i, opt in pairs(option[4]) do
						local selected = current_option_select == i
						surface.SetMaterial(matHuy)
						surface.SetDrawColor((selected and isMouseIntersecting) and (useOldRadial and oldRadialHoverColor or colWhiteTransparent) or colTransparent)
						draw.CirclePart(centerX, centerY, r * (i / count), 40, optionCount, oldNum)
						local a = -partDeg * oldNum - partDeg / 2
						a = math.rad(a) + math.pi

						if paining then
							math.randomseed(math.Round(CurTime() / 5 + oldNum + i, 0))
							opt = ""
							math.randomseed(os.time())
						end

						draw.DrawText(opt, useOldRadial and "HomigradFontRadialOld" or "HomigradFont", centerX + math.sin(a) * r * (i / count - 0.5 / count), centerY + math.cos(a) * r * (i / count - 0.5 / count), useOldRadial and oldRadialTextColor or colWhite, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					end
				else
					surface.SetMaterial(matHuy)
					if option[6] and IsColor(option[6]) then
						if option[7] and IsColor(option[7]) then
							surface.SetDrawColor(option[7]:Lerp(option[6], 1 - optionSelected[oldNum]))
						else
							surface.SetDrawColor((useOldRadial and oldRadialHoverColor or colWhiteTransparent):Lerp(option[6], 1 - optionSelected[oldNum]))
						end
					else
						if option[7] and IsColor(option[7]) then
							surface.SetDrawColor(option[7]:Lerp(options_arg ~= nil and (useOldRadial and oldRadialSliceColor or colOption) or (useOldRadial and oldRadialSliceColor or colBlack), 1 - optionSelected[oldNum]))
						else
							surface.SetDrawColor((useOldRadial and oldRadialHoverColor or colWhiteTransparent):Lerp(options_arg ~= nil and (useOldRadial and oldRadialSliceColor or colOption) or (useOldRadial and oldRadialSliceColor or colBlack), 1 - optionSelected[oldNum]))
						end
					end

					draw.CirclePart(centerX, centerY, r * (1 + 0.1 * optionSelected[oldNum]), 30, optionCount, oldNum)
					local a = -partDeg * oldNum - partDeg / 2
					a = math.rad(a) + math.pi

					if useOldRadial then
						local txt = GetRadialText(option)
						local icon = GetRadialIcon(option)
						if paining then
							math.randomseed(math.Round(CurTime() / 5 + oldNum, 0))
							txt = hg.get_status_message(lply)
							math.randomseed(os.time())
						end
						DrawOldRadialLabel(centerX, centerY, a, r, txt, icon, viewLerp)
					elseif GetRadialIcon(option) then
						surface.SetMaterial(GetRadialIcon(option))
						surface.SetDrawColor(color_white)
						local sizeW = scrW / 2.25 + math.sin(a) * r * 0.7
						local sizeH = scrH / 2.2 + math.cos(a) * r * 0.7
						surface.DrawTexturedRect(sizeW, sizeH, scrW * 0.1, scrH * 0.1)
					else
						local txt = GetRadialText(option)
						if paining then
							math.randomseed(math.Round(CurTime() / 5 + oldNum, 0))
							txt = hg.get_status_message(lply)
							math.randomseed(os.time())
						end
						draw.DrawText(txt, "HomigradFont", centerX + math.sin(a) * r * 0.75, centerY + math.cos(a) * r * 0.75, colWhite, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					end
				end
			end

			if !paining then
				draw.SimpleText(lply:GetPlayerName(),"HomigradFontGigantoNormous",scrW * 0.0215* viewLerp,scrH * 0.042, colBack, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText( ( (lply.role and lply.role.name) or ""),"HomigradFontGigantoNormous" ,scrW * 0.0215 * viewLerp,scrH * 0.098, colBack, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

				local col = lply:GetPlayerColor():ToColor()
				draw.SimpleText(lply:GetPlayerName(),"HomigradFontGigantoNormous",scrW * 0.02 * viewLerp,scrH * 0.04, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText( ( (lply.role and lply.role.name) or ""),"HomigradFontGigantoNormous" ,scrW * 0.02 * viewLerp,scrH * 0.095, lply.role and lply.role.color or incoentCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			return
		end

		LAMENT_DrawQMenu(self, w, h, options, x, y, distance, viewLerp, paining, optionSelected)
	end
end

local function PressRadialMenu(mouseClick)
	local options = hg.radialOptions
	--print(options[current_option][1])
	--[[if lply.organism and lply.organism.pain and lply.organism.pain > 100 then
		hook_Run("RadialMenuPressed")

		if IsValid(menuPanel) then
			menuPanel:Close()
		end

		return
	end--]]

	hook_Run("RadialMenuPressed")

	local needed_mouseclick
	if IsValid(menuPanel) and options[current_option] and isMouseOnRadial then
		local func = options[current_option][1]
		if isfunction(func) then needed_mouseclick = func(mouseClick, current_option_select) end
	end

	if needed_mouseclick != -1 and IsValid(menuPanel) and mouseClick != (needed_mouseclick or 2) and not menuPanel.bAutoClose then
		menuPanel:Close()
	end
end

hg.CreateRadialMenu = CreateRadialMenu
hg.PressRadialMenu = PressRadialMenu

local firstTime = true
local firstTime2 = true
local firstTime3 = true
local firstTime4 = true
local firstTime5 = true
local firstTime6 = true

-- first time?..

hook.Add("HG_OnOtrub", "resetshit", function(ply)
	if ply == lply then
		hook_Run("RadialMenuPressed")

		if IsValid(menuPanel) then
			menuPanel:Close()
		end
	end
end)

hook.Add( "PlayerBindPress", "PlayerBindPressExample2huy", function( ply, bind, pressed )
	if string.find(bind, "+menu") then

		if (lply.organism and lply.organism.otrub) then
			return (bind == "+menu") or nil
		end

		if (bind == "+menu") then
			if pressed and !IsValid(MENUPANELHUYHUY) then
				CreateRadialMenu()
			else
				PressRadialMenu(1)
			end
		else
			if lply:IsAdmin() then return end
		end

		return true
	end
end)

hook.Add("Think", "hg-radial-menu", function()
	if (lply.organism and lply.organism.otrub) then

		if IsValid(menuPanel) then
			hook_Run("RadialMenuPressed")
			menuPanel:Close()
		end

		return
	end
	
	if (engine.ActiveGamemode() ~= "sandbox" and input.IsKeyDown(KEY_Q)) or (engine.ActiveGamemode() == "sandbox" and input.IsKeyDown(KEY_C)) then
		if firstTime then
			firstTime = false
			--CreateRadialMenu()
		end

		firstTime4 = true
	else
		if firstTime4 then
			firstTime4 = false
			--PressRadialMenu()
		end

		firstTime = true
	end

	if input.IsMouseDown(MOUSE_LEFT) then
		if firstTime2 then
			firstTime2 = false
			--print("pressed")
		end

		firstTime3 = true
	else
		if firstTime3 then
			firstTime3 = false
			--print("released")
			PressRadialMenu(1)
		end

		firstTime2 = true
	end

	if input.IsMouseDown(MOUSE_RIGHT) then
		if firstTime5 then
			firstTime5 = false
			--print("pressed")
		end

		firstTime6 = true
	else
		if firstTime6 then
			firstTime6 = false
			--print("released")
			PressRadialMenu(2)
		end

		firstTime5 = true
	end
end)

local function dropWeapon()
	RunConsoleCommand("drop")
end

hook.Add("radialOptions", "77", function()
	local organism = lply.organism or {}
	if not organism.otrub and IsValid(lply:GetActiveWeapon()) and lply:GetActiveWeapon():GetClass() ~= "weapon_hands_sh" then
		local tbl = {dropWeapon, "Drop Weapon"}
		hg.radialOptions[#hg.radialOptions + 1] = tbl
	end
end)

local randomGestures = {
	"wave",
	"salute",
	"halt",
	"group",
	"forward",
	"disagree",
	--"agree",
	"becon",
	{"point", function() RunConsoleCommand("hg_hand_gesture", "point") end},
	{"fuck you", function() RunConsoleCommand("hg_hand_gesture", "fuckyou") end},
	{"thumb_up", function() RunConsoleCommand("hg_hand_gesture" , "thumb_up") end},
}

concommand.Add("hg_randomgesture",function()
	randomGesture()
end)

hook.Add("radialOptions", "7", function()
    local ply = LocalPlayer()
    local organism = ply.organism or {}

    if ply:Alive() and not organism.otrub and hg.GetCurrentCharacter(ply) == ply then
        if ply.GetPlayerClass and ply:GetPlayerClass() and ply:GetPlayerClass().CanUseGestures ~= nil and not ply:GetPlayerClass().CanUseGestures then return end
		local tbl = {function(mouseClick)
			if mouseClick == 1 then
				RunConsoleCommand("act", randomGestures[math.random(#randomGestures)])
				if (ply.NextFoley or 0) < CurTime() then
					ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55)
					ply.NextFoley = CurTime() + 1
				end
			else
				local commands = {}
				for i, str in ipairs(randomGestures) do
					commands[i] = {
						[1] = function()
							if istable(str) then
								str[2]()
							else
								RunConsoleCommand("act", str)
								if (ply.NextFoley or 0) < CurTime() then
									ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55)
									ply.NextFoley = CurTime() + 1
								end
							end
						end,
						[2] = string.NiceName(istable(str) and str[1] or str)
					}
				end
				CreateRadialMenu(commands)
			end
		end, "Do Gesture\nRMB - Menu"}
        hg.radialOptions[#hg.radialOptions + 1] = tbl
    end
end)

local font_size = 50
surface.CreateFont("HG_font", {
	font = "Arial",
	extended = false,
	size = font_size,
	weight = 500,
	outline = true
})

local CurTime = CurTime

local vector_one = Vector( 1, 1, 1 )

local function CopyRight( text, font, x, y, color, ang, scale )
	--render.PushFilterMag( TEXFILTER.ANISOTROPIC )
	--render.PushFilterMin( TEXFILTER.ANISOTROPIC )

	local m = Matrix()
	m:Translate( Vector( x, y, 0 ) )
	m:Rotate( Angle( 0, ang, 0 ) )
	m:Scale( vector_one * ( scale or 1 ) )

	surface.SetFont( font )
	local w, h = surface.GetTextSize( text )

	m:Translate( Vector( -(w / 2)-25, -h / 2, 0 ) )

	cam.PushModelMatrix( m, true )
		draw.RoundedBox(5,0,2,w+52,h+2,Color(0,0,0))
		draw.RoundedBox(5,0,2,w+50,h,Color(255,0,0))
		draw.DrawText( text, font, 25, 0, color )	
	cam.PopModelMatrix()

	--render.PopFilterMag()
	--render.PopFilterMin()
end

--hook.Add("HUDPaint","homigrad-copyright",function()
	--local i = 1
	--CopyRight("ЖДИ ДОКС ЖДИ СВАТ","HomigradFontBig",ScrW()/2 +(math.cos(CurTime()*1)*15*i),ScrH()/2+(math.sin(CurTime()*1)*55*i)+15,Color(255,255,255),math.cos(CurTime()*1)*1,2+math.sin(CurTime()*1)*0.5)
--end)

hook.Add("HUDPaint","Identifier",function()
	if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	if lply:GetNetVar("disappearance", nil) then return end 
	
	local trace = hg.eyeTrace(lply)
	
	if not trace then return end

	local Size = math.max(math.min(1 - trace.Fraction, 1), 0.1)
	local x, y = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y

	if trace.Hit and (trace.Entity:IsRagdoll() or trace.Entity:IsPlayer()) then
		if trace.Entity.PlayerClassName == "sc_infiltrator" then return end
		if trace.Entity:GetNetVar("disappearance", nil) then return end

		draw.NoTexture()

		local col = trace.Entity:GetPlayerColor():ToColor()
		col.a = 255 * Size * 1.5

		local coloutline = (col.r < 50 and col.g < 50 and col.b < 50) and Color(100,100,100) or Color(0,0,0)
		coloutline.a = 255 * Size * 1

		draw.DrawText(trace.Entity:GetPlayerName() or "", "HomigradFontLarge", x + 1, y + 31, coloutline, TEXT_ALIGN_CENTER)

		draw.DrawText(trace.Entity:GetPlayerName() or "", "HomigradFontLarge", x, y + 30, col, TEXT_ALIGN_CENTER)
	end
end)

--sound.PlayURL("https://cdn.discordapp.com/attachments/1254022273661145108/1257385761414582382/pon_pon_016eb317d_1.mp4?ex=66882bbe&is=6686da3e&hm=429f0e4427bdc9d80673d3bfa2eccf48221ae5572ec508fb7699274c2c7041ef&","",function() end)

function scare()
	-- hook.Add("RenderScreenspaceEffects","Scare",function()
		-- for i = 1, 5 do
		-- CopyRight("Плывиски","HomigradFontBig",ScrW()/2 +(math.cos(CurTime()*1)*15*i),ScrH()/2+(math.sin(CurTime()*1)*55*i)+15,Color(255,255,255),math.cos(CurTime()*1)*1,2+math.sin(CurTime()*1)*0.5)
		-- end
	-- end)
	-- for i = 1, 15 do
		-- sound.PlayURL("https://cdn.discordapp.com/attachments/1254022273661145108/1257385761414582382/pon_pon_016eb317d_1.mp4?ex=66882bbe&is=6686da3e&hm=429f0e4427bdc9d80673d3bfa2eccf48221ae5572ec508fb7699274c2c7041ef&","",function() end)
	-- end
end

local hint
local hg_hints = ConVarExists("hg_hints") and GetConVar("hg_hints") or CreateClientConVar("hg_hints", "1", true, false, "Toggle UI hints")

local HintBackgroundColor = Color( 0, 0, 0, 200 )

hook.Add("HUDPaint","EntHints",function()
	if not hg_hints:GetBool() then return end 
	if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	
	local trace = hg.eyeTrace(lply)

	if not trace then return end

	HintBackgroundColor.a = LerpFT(0.1, HintBackgroundColor.a, (IsValid(trace.Entity) and trace.Entity.HudHintMarkup) and 200 or 0)

	hg.BasicHudHint(trace.Entity, trace, hint)
end)

function hg.BasicHudHint(ent, trace)
	hint = (IsValid(ent) and ent.HudHintMarkup) or hint

	if not hint then return end

	local x, y = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
	y = y + 145 + -45

	draw.RoundedBox(2, x - hint:GetWidth() / 2 - 2.5, y - 2.5, hint:GetWidth() + 5, hint:GetHeight() + 5, HintBackgroundColor)
	
	hint:Draw(x, y, TEXT_ALIGN_CENTER, nil, 175 * (HintBackgroundColor.a / 200), TEXT_ALIGN_CENTER)

	if ent.AdditionalInfoFunc then
		local str = ent.AdditionalInfoFunc()

		local w, h = surface.GetTextSize(str)
		surface.SetFont("ZCity_Tiny")
		surface.SetTextColor(color_white)
		surface.SetTextPos(x - w * 0.5, y + hint:GetHeight() + h)
		surface.DrawText(str)
	end
end

local leg = Material("zbattle/medical/broken_bone.png", "")

local white = Color(255, 255, 255, 255)
local bkg = Color(43, 30, 30)
hook.Add("HUDPaint","afflictionlist",function()
	--[[if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	
	local org = lply.organism

	if org.lleg >= 0.99 then
		local w, h = 200, 200

		local ent = hg.GetCurrentCharacter(lply)
		local lkp = ent:LookupBone("ValveBiped.Bip01_R_Thigh")
		local matrix = ent:GetBoneMatrix(lkp)

		if matrix then
			local pos = matrix:GetTranslation() + matrix:GetForward() * ent:BoneLength(lkp + 1) * 0.5
			local scrpos = pos:ToScreen()

			surface.SetMaterial(leg)
			surface.SetDrawColor(white)
			--surface.DrawRect(sw / 2 - w / 2, sh / 2 - h / 2, w, h)
			surface.SetDrawColor(white)
			surface.DrawTexturedRect(scrpos.x - w / 2, scrpos.y - h / 2, w, h)
		end
	end--]]
end)

-- Now playable :steamhappy:
-- No. fuc kyouy
if game.SinglePlayer() then
	hook.Add("HUDPaint","Exit the singleplayer",function()
		draw.SimpleText("Z-City is not meant to be played in singleplayer, in map selection menu change SINGLEPLAYER (green button top right corner) to 2 players or any.", "HomigradFontMedium", ScrW() / 2,ScrH() / 2, nil, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("A lot of stuff won't work and we won't provide any fixes to singleplayer EVER", "HomigradFontMedium", ScrW() / 2,ScrH() * 7 / 12, nil,TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end)
end

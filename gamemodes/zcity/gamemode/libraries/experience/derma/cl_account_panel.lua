--
-- Account screen, styled like the ESC menu / round stats / scoreboard
-- (blurred b&w backdrop, slide-in bars, appearance-editor palette) with a personal grade.
local PANEL = {}

local ACC = {
	bar      = Color(28, 28, 28, 180),
	panel    = Color(28, 28, 28, 180),
	border   = Color(180, 180, 180),
	btn      = Color(31, 31, 31, 205),
	btnHover = Color(48, 48, 48, 235),
	accent   = Color(225, 225, 225),
	white    = Color(240, 240, 240, 240),
	text     = Color(220, 220, 220),
	textIdle = Color(188, 188, 188),
	textDim  = Color(140, 140, 140),
	label    = Color(132, 132, 132),
}
local ACC_SOUND_HOVER = "ui/rem_hover.wav"
local ACC_SOUND_SELECT = "ui/rem_select.wav"

local ACC_ROLE_COLORS = {
	user       = Color(80, 150, 255),
	operator   = Color(255, 210, 60),
	admin      = Color(40, 200, 120),
	superadmin = Color(170, 90, 255),
}

local function AccUnit(num)
	return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local function CreateAccountFonts()
	local scale = math.min(ScrW(), ScrH()) / 1000
	local mono = "IBM Plex Mono"
	surface.CreateFont("ZB_Acc_Title", { font = mono, size = math.max(16, math.floor(32 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZB_Acc_Big", { font = mono, size = math.max(22, math.floor(46 * scale)), weight = 500, antialias = true })
	surface.CreateFont("ZB_Acc_Huge", { font = mono, size = math.max(30, math.floor(70 * scale)), weight = 600, antialias = true })
	surface.CreateFont("ZB_Acc_Small", { font = mono, size = math.max(14, math.floor(22 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZB_Acc_Stat", { font = mono, size = math.max(12, math.floor(18 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZB_Acc_Tiny", { font = mono, size = math.max(11, math.floor(15 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZB_Grade_Big", { font = mono, size = math.max(30, math.floor(76 * scale)), weight = 600, antialias = true })
	surface.CreateFont("ZB_Grade_Badge", { font = mono, size = math.max(12, math.floor(19 * scale)), weight = 600, antialias = true })
end
hook.Add("OnScreenSizeChanged", "ZB_Account_Fonts", CreateAccountFonts)
CreateAccountFonts()

-- stats --------------------------------------------------------------------

local function RawStat(ply, key)
	if not IsValid(ply) then return 0 end
	local cached = ply.SvDB and ply.SvDB[key]
	if cached ~= nil then return tonumber(cached) or 0 end
	if key == "Headshots" then return tonumber(ply:GetNWInt("Headshots", 0)) or 0 end
	return 0
end

-- ==========================================================================
-- Personal grade: same letters / colours as the round stats grade (S A B C D F),
-- but from the player's overall stats. Shared by the account screen, the
-- ESC menu's information page and the scoreboard (hg.PlayerGrade).
-- ==========================================================================
hg = hg or {}
hg.PlayerGrade = hg.PlayerGrade or {}
local PG = hg.PlayerGrade

PG.Colors = {
	S = Color(232, 190, 70),
	A = Color(110, 200, 95),
	B = Color(80, 160, 220),
	C = Color(225, 225, 225),
	D = Color(220, 140, 60),
	F = Color(200, 55, 55),
}
PG.Unranked = Color(120, 120, 120)

-- score (0-100) needed for each letter, best first
PG.Steps = { { "S", 85 }, { "A", 70 }, { "B", 55 }, { "C", 38 }, { "D", 20 }, { "F", 0 } }

function PG.Letter(score)
	for _, st in ipairs(PG.Steps) do
		if score >= st[2] then return st[1] end
	end
	return "F"
end

function PG.Next(score)
	local nextStep
	for _, st in ipairs(PG.Steps) do
		if score >= st[2] then return nextStep end
		nextStep = st
	end
	return nextStep
end

-- asks the server for what the grade needs (throttled per player)
function PG.Request(ply, force)
	if not IsValid(ply) then return end
	if not force and (ply.zbGradeRequested or 0) > CurTime() then return end
	ply.zbGradeRequested = CurTime() + 30
	if ply.skill == nil and util.NetworkStringToID("zb_xp_get") ~= 0 then
		net.Start("zb_xp_get")
			net.WriteEntity(ply)
		net.SendToServer()
	end
	if util.NetworkStringToID("get_svPData") == 0 then return end
	for _, key in ipairs({ "Kills", "Deaths", "Suicides" }) do
		net.Start("get_svPData")
			net.WriteEntity(ply)
			net.WriteString(key)
		net.SendToServer()
	end
end

local function GatherStats(ply)
	local s = {}
	s.kills = math.floor(RawStat(ply, "Kills"))
	s.deaths = math.floor(RawStat(ply, "Deaths"))
	s.suicides = math.floor(RawStat(ply, "Suicides"))
	s.headshots = math.floor(RawStat(ply, "Headshots"))
	s.kd = s.kills / math.max(math.max(s.deaths - s.suicides, 0), 1)
	s.hsRate = s.kills > 0 and math.min(s.headshots / s.kills, 1) or 0
	s.skill = IsValid(ply) and (ply.skill or 0) or 0
	s.exp = IsValid(ply) and (ply.exp or 0) or 0
	return s
end
PG.GatherStats = GatherStats

-- overall score: medal skill 50%, k/d 30%, headshot rate 20% (experience is not counted)
function PG.Compute(ply)
	local s = GatherStats(ply)
	local parts = {
		{ label = "SKILL",      frac = math.Clamp(s.skill / 4.6, 0, 1), weight = 50, value = string.format("%.2f", s.skill) },
		{ label = "COMBAT",     frac = math.Clamp(s.kd / 3, 0, 1), weight = 30, value = string.format("%.2f K/D", s.kd) },
		{ label = "PRECISION",  frac = math.Clamp(s.hsRate / 0.5, 0, 1), weight = 20, value = math.Round(s.hsRate * 100) .. "% HS" },
	}
	local score = 0
	for _, p in ipairs(parts) do
		score = score + p.frac * p.weight
		p.grade = PG.Letter(p.frac * 100)
		p.color = PG.Colors[p.grade]
	end
	score = math.Clamp(math.floor(score + 0.5), 0, 100)

	local r = { score = score, parts = parts, stats = s }
	r.unranked = s.skill <= 0 and s.kills <= 0 and s.deaths <= 0
	r.grade = r.unranked and "-" or PG.Letter(score)
	r.color = r.unranked and PG.Unranked or PG.Colors[r.grade]
	r.next = (not r.unranked) and PG.Next(score) or nil
	return r
end

-- small letter box (scoreboard)
function PG.PaintBadge(ply, cx, cy, size)
	local r = PG.Compute(ply)
	local x, y = math.floor(cx - size / 2), math.floor(cy - size / 2)
	draw.RoundedBox(3, x, y, size, size, Color(20, 20, 20, 225))
	surface.SetDrawColor(r.color.r, r.color.g, r.color.b, 150)
	surface.DrawOutlinedRect(x, y, size, size, 1)
	surface.SetDrawColor(r.color.r, r.color.g, r.color.b, 210)
	surface.DrawRect(x, y, math.max(2, math.floor(size / 12)), size)
	draw.SimpleText(r.grade, "ZB_Grade_Badge", cx + 1, cy, r.color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	return r
end

local function PaintSectionLine(title, x, y, w)
	surface.SetFont("ZB_Acc_Tiny")
	draw.SimpleText(title, "ZB_Acc_Tiny", x, y, Color(132, 132, 132), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local tw = surface.GetTextSize(title)
	surface.SetDrawColor(255, 255, 255, 24)
	surface.DrawLine(x + tw + AccUnit(7), math.floor(y), x + w, math.floor(y))
end

local function PaintGradeBar(x, y, w, h, frac, col)
	draw.RoundedBox(2, x, y, w, h, Color(14, 14, 14, 220))
	if frac > 0 then
		draw.RoundedBox(2, x, y, math.max(AccUnit(3), w * frac), h, col)
	end
	surface.SetDrawColor(180, 180, 180, 35)
	surface.DrawOutlinedRect(x, y, w, h, 1)
end

-- the full grade card: grade box like the round stats card, score + progress, and a
-- breakdown where every part gets its own letter. Draws inside (0, 0, w, h).
function PG.PaintCard(ply, w, h, title)
	if not IsValid(ply) then return end
	local pad = AccUnit(18)
	local r = PG.Compute(ply)

	-- grade box (top right)
	local box = AccUnit(116)
	local bx, by = w - pad - box, pad
	draw.RoundedBox(3, bx, by, box, box, Color(31, 31, 31, 205))
	surface.SetDrawColor(180, 180, 180, 145)
	surface.DrawOutlinedRect(bx, by, box, box, 1)
	surface.SetDrawColor(r.color.r, r.color.g, r.color.b, 210)
	surface.DrawRect(bx, by, AccUnit(3), box)
	draw.SimpleText(r.grade, "ZB_Grade_Big", bx + box / 2, by + box * 0.44, r.color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("GRADE", "ZB_Acc_Tiny", bx + box / 2, by + box - AccUnit(16), Color(140, 140, 140), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- score (big, in the grade's colour) and progress to the next grade letter
	draw.SimpleText(title or "PERSONAL GRADE", "ZB_Acc_Tiny", pad, pad + AccUnit(6), Color(132, 132, 132), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(r.unranked and "NO GRADE YET" or (r.score .. " / 100"), "ZB_Acc_Big", pad, pad + AccUnit(44), r.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local infoY = pad + AccUnit(76)
	local scoreText = r.unranked and "PLAY SOME ROUNDS TO GET GRADED" or ("OVERALL SCORE   /   GRADE " .. r.grade)
	draw.SimpleText(scoreText, "ZB_Acc_Tiny", pad, infoY, Color(140, 140, 140), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local barY = infoY + AccUnit(18)
	local barW = bx - pad * 2
	local frac, nextText
	if r.unranked then
		frac, nextText = 0, ""
	elseif r.next then
		-- where this letter starts: the step just below the next one
		local from = 0
		for i, st in ipairs(PG.Steps) do
			if st[1] == r.next[1] then from = PG.Steps[i + 1] and PG.Steps[i + 1][2] or 0 break end
		end
		frac = (r.score - from) / math.max(1, r.next[2] - from)
		nextText = "NEXT GRADE: " .. r.next[1] .. "  (+" .. (r.next[2] - r.score) .. ")"
	else
		frac, nextText = 1, "TOP GRADE"
	end
	PaintGradeBar(pad, barY, barW, AccUnit(10), math.Clamp(frac, 0, 1), r.color)
	draw.SimpleText(nextText, "ZB_Acc_Tiny", pad, barY + AccUnit(24), Color(140, 140, 140), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- breakdown rows, like the round stats rows, each with its own letter
	local secY = by + box + AccUnit(22)
	PaintSectionLine("BREAKDOWN", pad, secY, w - pad * 2)
	local startY = secY + AccUnit(14)
	local rowH = math.min(AccUnit(34), (h - startY - pad) / #r.parts)
	if rowH < AccUnit(14) then return r end
	local labelW = AccUnit(140)
	local valueW = AccUnit(150)
	local letterW = AccUnit(30)
	for i, p in ipairs(r.parts) do
		local y = startY + (i - 1) * rowH
		local rh = rowH - AccUnit(3)
		surface.SetDrawColor(31, 31, 31, 205)
		surface.DrawRect(pad, y, w - pad * 2, rh)
		surface.SetDrawColor(180, 180, 180, 30)
		surface.DrawOutlinedRect(pad, y, w - pad * 2, rh, 1)
		local cy = y + rh / 2
		draw.SimpleText(p.label, "ZB_Acc_Stat", pad + AccUnit(10), cy, Color(188, 188, 188), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local bh = AccUnit(6)
		local barX = pad + labelW
		local bw = w - pad * 2 - labelW - valueW - letterW
		if bw > AccUnit(20) then
			PaintGradeBar(barX, cy - bh / 2, bw, bh, p.frac, Color(p.color.r, p.color.g, p.color.b, 200))
		end
		draw.SimpleText(p.value, "ZB_Acc_Stat", w - pad - letterW - AccUnit(6), cy, Color(240, 240, 240, 240), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText(r.unranked and "-" or p.grade, "ZB_Grade_Badge", w - pad - letterW / 2, cy, r.unranked and PG.Unranked or p.color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	return r
end

local function BandLevel(ply)
	local band = select(1, zb.Experience.GetAwards(ply))
	if not band then return 0 end
	for i, b in ipairs(zb.Experience.Bands) do
		if b.icon == band.icon then return #zb.Experience.Bands - i + 1 end
	end
	return 0
end

-- drawing helpers ----------------------------------------------------------

local function PaintCard(w, h)
	surface.SetDrawColor(ACC.panel)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 50)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
end

local function PaintSection(title, x, y, w)
	surface.SetFont("ZB_Acc_Tiny")
	draw.SimpleText(title, "ZB_Acc_Tiny", x, y, ACC.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local tw = surface.GetTextSize(title)
	surface.SetDrawColor(255, 255, 255, 24)
	surface.DrawLine(x + tw + AccUnit(7), math.floor(y), x + w, math.floor(y))
end

local function PaintStatRow(label, value, x, y, w, h, valueColor)
	surface.SetDrawColor(ACC.btn)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 30)
	surface.DrawOutlinedRect(x, y, w, h, 1)
	draw.SimpleText(label, "ZB_Acc_Stat", x + AccUnit(10), y + h / 2, ACC.textIdle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(value, "ZB_Acc_Stat", x + w - AccUnit(10), y + h / 2, valueColor or ACC.white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

local function PaintBar(x, y, w, h, frac, col)
	draw.RoundedBox(2, x, y, w, h, Color(14, 14, 14, 220))
	if frac > 0 then
		draw.RoundedBox(2, x, y, math.max(AccUnit(3), w * frac), h, col)
	end
	surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 35)
	surface.DrawOutlinedRect(x, y, w, h, 1)
end

-- menu-style button (rounded box, border, accent strip, typed-in label)
local function MakeButton(parent, label, onClick)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.HoverLerp = 0
	btn.OpenTime = CurTime()
	function btn:Think()
		local hovered = self:IsHovered()
		if hovered and not self.WasHovered then surface.PlaySound(ACC_SOUND_HOVER) end
		self.WasHovered = hovered
		self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, hovered and 1 or 0)
	end
	function btn:Paint(w, h)
		local hl = self.HoverLerp or 0
		local hovered = self:IsHovered()
		draw.RoundedBox(3, 0, 0, w, h, hovered and ACC.btnHover or ACC.btn)
		surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 45 + 100 * hl)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if hl > 0.01 then
			surface.SetDrawColor(ACC.accent.r, ACC.accent.g, ACC.accent.b, 210 * hl)
			surface.DrawRect(0, 0, AccUnit(3), h)
		end
		local chars = math.min(#label, math.floor((CurTime() - self.OpenTime) * 22))
		local shown = label:sub(1, chars) .. string.rep("#", #label - chars)
		draw.SimpleText(shown, "ZB_Acc_Tiny", w / 2, h / 2, hovered and ACC.text or ACC.textIdle, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function btn:DoClick()
		surface.PlaySound(ACC_SOUND_SELECT)
		onClick()
	end
	return btn
end

-- same backdrop as the ESC menu / scoreboard, drawn before vgui so the blur never catches us
hook.Add("PostDrawHUD", "ZB_AccountBackdrop", function()
	local frame = (zb and zb.Experience and zb.Experience.OpenedAccount) or hg.AccountClosing
	if not IsValid(frame) then return end
	local mul = frame:GetAlpha() / 255
	if mul <= 0 then return end
	local top, bottom = 0, ScrH()
	if IsValid(frame.topBar) then
		local _, by = frame.topBar:LocalToScreen(0, 0)
		top = math.max(by + frame.topBar:GetTall(), 0)
	end
	if IsValid(frame.bottomBar) then
		local _, by = frame.bottomBar:LocalToScreen(0, 0)
		bottom = math.min(by, ScrH())
	end
	cam.Start2D()
		if hg.PaintMenuBackgroundMono then
			hg.PaintMenuBackgroundMono(ScrW(), ScrH(), mul, top, bottom, frame.Closing and (1 - mul) or 0)
		else
			surface.SetDrawColor(8, 8, 8, 230 * mul)
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end
	cam.End2D()
end)

-- panel --------------------------------------------------------------------

function PANEL:Init()
	hg.AccountFrame = self
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:SetAlpha(0)
	self:AlphaTo(255, 0.15, 0)
	self.TitleOpen = CurTime()

	local frame = self

	-- top bar
	local barH = AccUnit(64)
	local top = vgui.Create("DPanel", self)
	self.topBar = top
	top:SetSize(ScrW(), barH)
	top:SetPos(0, -barH)
	top:MoveTo(0, 0, 0.35, 0, 0.3)
	top.Paint = function(pnl, w, h)
		surface.SetDrawColor(ACC.bar)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 50)
		surface.DrawRect(0, h - 1, w, 1)
		local title = "ACCOUNT"
		local chars = math.min(#title, math.floor((CurTime() - frame.TitleOpen) * 18))
		draw.SimpleText(title:sub(1, chars) .. string.rep("#", #title - chars), "ZB_Acc_Title", AccUnit(25), h / 2, ACC.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local ply = frame.Player
		if IsValid(ply) then
			local sid = ply:IsBot() and "BOT" or ply:SteamID()
			draw.SimpleText(string.upper(ply:Nick()) .. "  /  " .. sid, "ZB_Acc_Tiny", w - AccUnit(25), h / 2, ACC.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	-- bottom bar
	local botH = AccUnit(56)
	local bottom = vgui.Create("DPanel", self)
	self.bottomBar = bottom
	bottom:SetSize(ScrW(), botH)
	bottom:SetPos(0, ScrH())
	bottom:MoveTo(0, ScrH() - botH, 0.35, 0, 0.3)
	bottom.Paint = function(pnl, w, h)
		surface.SetDrawColor(ACC.bar)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 50)
		surface.DrawRect(0, 0, w, 1)
	end
	local returnBtn = MakeButton(bottom, "<- RETURN", function() frame:Close() end)
	local steamBtn = MakeButton(bottom, "STEAM PROFILE", function()
		local ply = frame.Player
		if not IsValid(ply) then return end
		if ply:IsBot() then chat.AddText(Color(255, 0, 0), "no, you can't") return end
		gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64())
	end)
	bottom.PerformLayout = function(pnl, w, h)
		local pad = AccUnit(10)
		returnBtn:SetPos(pad, pad)
		returnBtn:SetSize(AccUnit(180), h - pad * 2)
		steamBtn:SetSize(AccUnit(200), h - pad * 2)
		steamBtn:SetPos(w - pad - AccUnit(200), pad)
	end

	-- content
	local content = vgui.Create("DPanel", self)
	self.content = content
	content:SetPos(0, barH)
	content:SetSize(ScrW(), ScrH() - barH - botH)
	content.Paint = function() end

	self.profileCard = vgui.Create("DPanel", content)
	self.profileCard.Paint = function(pnl, w, h) frame:PaintProfile(w, h) end

	self.rankCard = vgui.Create("DPanel", content)
	self.rankCard.Paint = function(pnl, w, h) frame:PaintRank(w, h) end

	self.statsCard = vgui.Create("DPanel", content)
	self.statsCard.Paint = function(pnl, w, h) frame:PaintStats(w, h) end

	self.avatar = vgui.Create("AvatarImage", self.profileCard)
	self.avatar:SetMouseInputEnabled(false)
	self.avatar.PaintOver = function(pnl, w, h)
		surface.SetDrawColor(ACC.border.r, ACC.border.g, ACC.border.b, 70)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	content.PerformLayout = function(pnl, w, h)
		local m = AccUnit(22)
		local gap = AccUnit(18)
		local inner = w - m * 2
		local leftW = math.floor(inner * 0.30)
		local rightX = m + leftW + gap
		local rightW = w - m - rightX
		local cardH = h - m * 2
		frame.profileCard:SetPos(m, m)
		frame.profileCard:SetSize(leftW, cardH)
		local rankH = math.floor(cardH * 0.46)
		frame.rankCard:SetPos(rightX, m)
		frame.rankCard:SetSize(rightW, rankH)
		frame.statsCard:SetPos(rightX, m + rankH + gap)
		frame.statsCard:SetSize(rightW, cardH - rankH - gap)

		local ava = math.min(AccUnit(128), leftW - AccUnit(40))
		frame.avatar:SetSize(ava, ava)
		frame.avatar:SetPos(math.floor((leftW - ava) / 2), AccUnit(24))
	end
end

-- kept so existing callers (AcMenu:SetTitle("")) still work
function PANEL:SetTitle() end
function PANEL:ShowCloseButton() end

function PANEL:SetPlayer(ply)
	self.Player = ply
	self.avatar:SetPlayer(ply, 184)
	PG.Request(ply, true)
end

-- called by the get_svPData receiver; we read the cache live, nothing to do
function PANEL:Udpate(ply) end

function PANEL:PaintProfile(w, h)
	PaintCard(w, h)
	local ply = self.Player
	if not IsValid(ply) then return end
	local pad = AccUnit(18)
	local y = AccUnit(24) + self.avatar:GetTall() + AccUnit(26)

	draw.SimpleText(ply:Nick(), "ZB_Acc_Small", w / 2, y, ACC.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local group = string.lower(ply:GetUserGroup() or "user")
	draw.SimpleText(string.upper(group), "ZB_Acc_Tiny", w / 2, y + AccUnit(26), ACC_ROLE_COLORS[group] or ACC.textIdle, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- medal: band with the skill medal on top, with a soft shadow
	local band, medal = zb.Experience.GetAwards(ply)
	local size = math.min(AccUnit(150), w - pad * 2)
	local mx, my = math.floor(w / 2 - size / 2), y + AccUnit(52)
	for _, mat in ipairs({ band and band.icon, medal and medal.icon }) do
		if mat then
			surface.SetMaterial(mat)
			surface.SetDrawColor(0, 0, 0, 155)
			surface.DrawTexturedRect(mx + AccUnit(5), my + AccUnit(5), size, size)
			surface.SetDrawColor(255, 255, 255, 255)
			surface.DrawTexturedRect(mx, my, size, size)
		end
	end

	local rowsY = my + size + AccUnit(24)
	PaintSection("PROFILE", pad, rowsY, w - pad * 2)
	local s = GatherStats(ply)
	local rh = AccUnit(30)
	local ry = rowsY + AccUnit(14)
	local rows = {
		{ "MEDAL", medal and string.upper(medal.name) or "-" },
		{ "BAND", "TIER " .. BandLevel(ply) },
		{ "EXPERIENCE", s.exp .. " XP" },
		{ "SKILL", string.format("%.3f", s.skill) },
	}
	for _, r in ipairs(rows) do
		if ry + rh > h - pad then break end
		PaintStatRow(r[1], r[2], pad, ry, w - pad * 2, rh - AccUnit(2))
		ry = ry + rh
	end
end

function PANEL:PaintRank(w, h)
	PaintCard(w, h)
	PG.PaintCard(self.Player, w, h, "PERSONAL GRADE")
end

function PANEL:PaintStats(w, h)
	PaintCard(w, h)
	local ply = self.Player
	if not IsValid(ply) then return end
	local pad = AccUnit(18)
	local s = GatherStats(ply)

	draw.SimpleText("STATISTICS", "ZB_Acc_Small", pad, pad + AccUnit(10), ACC.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local secY = pad + AccUnit(42)
	PaintSection("COMBAT", pad, secY, w - pad * 2)

	local rows = {
		{ "KILLS", s.kills },
		{ "HEADSHOTS", s.headshots },
		{ "HEADSHOT RATE", math.Round(s.hsRate * 100) .. "%" },
		{ "DEATHS", s.deaths },
		{ "SUICIDES", s.suicides },
		{ "K/D", string.format("%.2f", s.kd) },
	}
	-- two columns of rows
	local colGap = AccUnit(14)
	local colW = math.floor((w - pad * 2 - colGap) / 2)
	local perCol = math.ceil(#rows / 2)
	local startY = secY + AccUnit(14)
	local rowH = math.min(AccUnit(40), (h - startY - pad) / perCol)
	for i, r in ipairs(rows) do
		local col = math.floor((i - 1) / perCol)
		local idx = (i - 1) % perCol
		PaintStatRow(r[1], tostring(r[2]), pad + col * (colW + colGap), startY + idx * rowH, colW, rowH - AccUnit(4))
	end
end

function PANEL:OnKeyCodePressed(key)
	if key == KEY_ESCAPE then self:Close() end
end

function PANEL:Close()
	if self.Closing then return end
	self.Closing = true
	hg.AccountClosing = self
	if zb and zb.Experience then zb.Experience.OpenedAccount = nil end
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	if IsValid(self.topBar) then
		self.topBar:Stop()
		self.topBar:MoveTo(0, -self.topBar:GetTall(), 0.25, 0, 0.3)
	end
	if IsValid(self.bottomBar) then
		self.bottomBar:Stop()
		self.bottomBar:MoveTo(0, ScrH(), 0.25, 0, 0.3)
	end
	self:AlphaTo(0, 0.25, 0, function()
		if IsValid(self) then self:Remove() end
		if hg.AccountClosing == self then hg.AccountClosing = nil end
	end)
end

function PANEL:Paint() end

vgui.Register("ZB_AccountFrame", PANEL, "EditablePanel")

-- ESC closes the account screen instead of opening the pause menu on top of it
-- (the engine eats ESC before the panel sees it, so this goes through the pause menu hook)
hook.Add("OnShowZCityPause", "ZB_AccountEscClose", function()
	local acc = hg.AccountFrame
	if IsValid(acc) and not acc.Closing then
		acc:Close()
		return false
	end
	-- still fading out from the last ESC: don't open the menu behind it either
	if IsValid(hg.AccountClosing) then return false end
end)

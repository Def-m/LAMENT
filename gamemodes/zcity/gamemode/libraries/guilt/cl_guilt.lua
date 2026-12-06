-- Karma / forgiveness menu: a centered box like the original, styled like the account screen and
-- loadout menus (cards, accent strips, mono font). No blur behind it.
-- Opens with F while dead (or hg_guilt_menu). ESC, F again or <- RETURN closes it.

hook.Add("OnNetVarSet", "Guilt", function(index, key, var)
	if key == "Karma" then
		local ent = Entity(index)
		if IsValid(ent) then ent.Karma = var end
	end
end)

net.Receive("karma_down_sound", function()
	surface.PlaySound("karmadown.mp3")
end)

concommand.Add("hg_getkarma", function(ply)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	net.Start("get_karma")
	net.SendToServer()
end)

net.Receive("get_karma", function()
	local tbl = net.ReadTable()
	local out = "\nPlayers karma: \n"
	for id, karma in pairs(tbl) do
		local ply = Player(id)
		out = out .. "\t" .. (IsValid(ply) and ply:Name() or ("#" .. id)) .. "'s karma is " .. math.Round(karma, 2) .. "\n"
	end
	LocalPlayer():PrintMessage(HUD_PRINTCONSOLE, out)
end)

concommand.Add("hg_guilt_menu", function()
	if IsValid(hg.KarmaMenu) then
		hg.KarmaMenu:Close()
		return
	end
	net.Start("open_guilt_menu")
	net.SendToServer()
end)

--\\ style
local K = {
	bg       = Color(10, 10, 10, 238),
	bar      = Color(28, 28, 28, 235),
	panel    = Color(24, 24, 24, 235),
	row      = Color(31, 31, 31, 235),
	rowHover = Color(46, 46, 46, 240),
	border   = Color(180, 180, 180),
	white    = Color(240, 240, 240),
	text     = Color(220, 220, 220),
	textIdle = Color(188, 188, 188),
	textDim  = Color(140, 140, 140),
	label    = Color(132, 132, 132),
	good     = Color(90, 200, 120),
	mid      = Color(230, 190, 70),
	bad      = Color(210, 60, 60),
}
local SOUND_HOVER = "ui/rem_hover.wav"
local SOUND_SELECT = "ui/rem_select.wav"

local function U(n)
	return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
end

local function CreateFonts()
	local scale = math.min(ScrW(), ScrH()) / 1000
	local mono = "IBM Plex Mono"
	surface.CreateFont("ZB_Karma_Title", {font = mono, size = math.max(16, math.floor(32 * scale)), weight = 400, antialias = true})
	surface.CreateFont("ZB_Karma_Huge", {font = mono, size = math.max(30, math.floor(76 * scale)), weight = 600, antialias = true})
	surface.CreateFont("ZB_Karma_Small", {font = mono, size = math.max(14, math.floor(22 * scale)), weight = 400, antialias = true})
	surface.CreateFont("ZB_Karma_Stat", {font = mono, size = math.max(12, math.floor(18 * scale)), weight = 400, antialias = true})
	surface.CreateFont("ZB_Karma_Tiny", {font = mono, size = math.max(11, math.floor(15 * scale)), weight = 400, antialias = true})
end
hook.Add("OnScreenSizeChanged", "ZB_Karma_Fonts", CreateFonts)
CreateFonts()

-- karma number, bar, strip and status are plain white
local function KarmaColor(karma)
	return K.white
end

local function KarmaStatus(karma)
	if karma <= 0 then return "AT ZERO KARMA YOU GET BANNED" end
	if karma < 35 then return "VERY LOW. KEEP HURTING PEOPLE AND YOU'LL BE BANNED" end
	if karma < 70 then return "LOW. PLAY CLEAN TO EARN IT BACK" end
	if karma <= 100 then return "GOOD STANDING" end
	return ""
end

-- how badly someone hurt you, from the harm they did (0 to zb.MaximumHarm)
local function HarmText(harm)
	if harm >= 9 then return "KILLED YOU" end
	if harm >= 5 then return "BASICALLY KILLED YOU" end
	if harm >= 2 then return "SERIOUSLY INJURED YOU" end
	if harm >= 1 then return "MILDLY INJURED YOU" end
	return "DAMAGED YOU A BIT"
end

local function TypeIn(text, since, speed)
	local chars = math.min(#text, math.floor((CurTime() - since) * (speed or 22)))
	return text:sub(1, chars) .. string.rep("#", #text - chars)
end

local function MakeButton(parent, label, onClick, accent)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.HoverLerp = 0
	btn.OpenTime = CurTime()
	btn.Label = label
	function btn:Think()
		local hovered = self:IsHovered() and self:IsEnabled()
		if hovered and not self.WasHovered then surface.PlaySound(SOUND_HOVER) end
		self.WasHovered = hovered
		self.HoverLerp = Lerp(math.min(FrameTime() * 12, 1), self.HoverLerp or 0, hovered and 1 or 0)
	end
	function btn:Paint(w, h)
		local hl = self.HoverLerp or 0
		local enabled = self:IsEnabled()
		draw.RoundedBox(3, 0, 0, w, h, hl > 0.5 and K.rowHover or K.row)
		surface.SetDrawColor(K.border.r, K.border.g, K.border.b, 45 + 100 * hl)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if hl > 0.01 then
			local col = accent or K.white
			surface.SetDrawColor(col.r, col.g, col.b, 210 * hl)
			surface.DrawRect(0, 0, U(3), h)
		end
		draw.SimpleText(TypeIn(self.Label, self.OpenTime), "ZB_Karma_Tiny", w / 2, h / 2, not enabled and K.textDim or (hl > 0.5 and K.white or K.textIdle), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function btn:DoClick()
		surface.PlaySound(SOUND_SELECT)
		onClick(self)
	end
	return btn
end

local function PaintSection(title, x, y, w)
	surface.SetFont("ZB_Karma_Tiny")
	draw.SimpleText(title, "ZB_Karma_Tiny", x, y, K.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local tw = surface.GetTextSize(title)
	surface.SetDrawColor(255, 255, 255, 24)
	surface.DrawLine(x + tw + U(7), math.floor(y), x + w, math.floor(y))
end

local function PaintCard(w, h)
	surface.SetDrawColor(K.panel)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(K.border.r, K.border.g, K.border.b, 50)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
end

--\\ the menu: a centered box like the original, in the other menus' style (no blur)
local PANEL = {}

function PANEL:Init()
	hg.KarmaMenu = self
	self.OpenTime = CurTime()
	self.Karma = 100
	self.Entries = {}
	self:SetAlpha(0)
	self:AlphaTo(255, 0.15, 0)

	local frame = self
	local pad = U(16)
	self.Pad = pad

	-- header: title + close
	local close = MakeButton(self, "X", function() frame:Close() end, K.bad)
	self.closeBtn = close

	-- footer: forgive everyone
	local allBtn = MakeButton(self, "FORGIVE EVERYONE", function()
		if #frame.Entries == 0 then return end
		net.Start("forgive_all")
		net.SendToServer()
	end, K.good)
	self.allBtn = allBtn

	local scroll = vgui.Create("DScrollPanel", self)
	self.scroll = scroll
	scroll.Paint = function() end
	local sbar = scroll:GetVBar()
	sbar:SetHideButtons(true)
	sbar:SetWide(U(6))
	sbar.Paint = function(_, w, h)
		surface.SetDrawColor(14, 14, 14, 200)
		surface.DrawRect(0, 0, w, h)
	end
	sbar.btnGrip.Paint = function(pnl, w, h)
		surface.SetDrawColor(K.border.r, K.border.g, K.border.b, pnl:IsHovered() and 140 or 80)
		surface.DrawRect(0, 0, w, h)
	end

	self:SizeForRows(0)
end

-- header area height: title row, karma bar, status line, section line
local function HeaderH() return U(124) end

function PANEL:SizeForRows(count)
	local pad = self.Pad
	local rowH = U(56)
	local footH = U(44) + pad
	local w = math.Clamp(math.floor(ScrW() * 0.42), math.min(U(560), ScrW() - U(40)), math.min(U(760), ScrW() - U(40)))
	local listH = math.max(count, 3) * (rowH + U(6))
	local h = math.min(HeaderH() + listH + footH + pad, ScrH() - U(80))
	self:SetSize(w, h)
	self:Center()

	self.closeBtn:SetSize(U(34), U(34))
	self.closeBtn:SetPos(w - pad - U(34), pad)
	self.allBtn:SetSize(U(220), U(44))
	self.allBtn:SetPos(w - pad - U(220), h - pad - U(44))
	self.scroll:SetPos(pad, HeaderH())
	self.scroll:SetSize(w - pad * 2, h - HeaderH() - footH - U(6))
end

function PANEL:Paint(w, h)
	-- the box: solid, bordered, no blur
	surface.SetDrawColor(K.panel.r, K.panel.g, K.panel.b, 248)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(K.border.r, K.border.g, K.border.b, 60)
	surface.DrawOutlinedRect(0, 0, w, h, 1)

	local pad = self.Pad
	local karma = self.Karma or 100
	local maxKarma = zb and zb.MaxKarma or 140
	local col = KarmaColor(karma)

	-- left accent in the karma colour
	surface.SetDrawColor(col.r, col.g, col.b, 210)
	surface.DrawRect(0, 0, U(3), h)

	-- title row
	draw.SimpleText(TypeIn("KARMA", self.OpenTime, 18), "ZB_Karma_Title", pad, pad + U(17), K.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	surface.SetFont("ZB_Karma_Title")
	local tw = surface.GetTextSize("KARMA")
	draw.SimpleText(tostring(math.Round(karma, 1)) .. "  / " .. maxKarma, "ZB_Karma_Small", pad + tw + U(16), pad + U(19), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- karma bar with a tick at 100 (normal starting karma)
	local barY = pad + U(48)
	local barW, barH = w - pad * 2, U(8)
	draw.RoundedBox(2, pad, barY, barW, barH, Color(14, 14, 14, 220))
	local frac = math.Clamp(karma / maxKarma, 0, 1)
	if frac > 0 then draw.RoundedBox(2, pad, barY, math.max(U(3), barW * frac), barH, col) end
	local tick = pad + barW * math.Clamp(100 / maxKarma, 0, 1)
	surface.SetDrawColor(255, 255, 255, 90)
	surface.DrawRect(math.floor(tick), barY - U(3), 1, barH + U(6))
	surface.SetDrawColor(K.border.r, K.border.g, K.border.b, 35)
	surface.DrawOutlinedRect(pad, barY, barW, barH, 1)
	draw.SimpleText(KarmaStatus(karma), "ZB_Karma_Tiny", pad, barY + U(24), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- list section
	local n = #self.Entries
	PaintSection(n == 0 and "FORGIVENESS" or (n .. (n == 1 and " PERSON HURT YOU" or " PEOPLE HURT YOU")), pad, HeaderH() - U(16), w - pad * 2)
	if n == 0 then
		draw.SimpleText("NOBODY TO FORGIVE THIS ROUND", "ZB_Karma_Stat", w / 2, HeaderH() + (h - HeaderH() - U(44) - pad * 2) / 2, K.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- footer hint
	draw.SimpleText("FORGIVING GIVES THEM BACK THE KARMA THEY LOST", "ZB_Karma_Tiny", pad, h - pad - U(22), K.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function PANEL:SetData(karma, entries)
	self.Karma = karma
	self.Entries = entries
	if IsValid(self.allBtn) then self.allBtn:SetEnabled(#entries > 0) end

	self:SizeForRows(#entries)
	local canvas = self.scroll:GetCanvas()
	canvas:Clear()

	local frame = self
	local rowH = U(56)
	for i, e in ipairs(entries) do
		local row = vgui.Create("DPanel", self.scroll)
		row:Dock(TOP)
		row:DockMargin(0, 0, U(8), U(6))
		row:SetTall(rowH)
		row.Paint = function(_, w, h)
			surface.SetDrawColor(K.row)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(K.border.r, K.border.g, K.border.b, 30)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			surface.SetDrawColor(K.bad.r, K.bad.g, K.bad.b, 200)
			surface.DrawRect(0, 0, U(3), h)
			local tx = U(14) + h - U(16) + U(12)
			local name = IsValid(e.ply) and e.ply:Name() or e.name
			draw.SimpleText(string.upper(name), "ZB_Karma_Stat", tx, h / 2 - U(9), K.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(HarmText(e.harm) .. "   /   +" .. math.Round(e.karma, 1) .. " KARMA BACK TO THEM IF FORGIVEN", "ZB_Karma_Tiny", tx, h / 2 + U(11), K.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local av = vgui.Create("AvatarImage", row)
		av:SetMouseInputEnabled(false)
		av:SetPos(U(14), U(8))
		av:SetSize(rowH - U(16), rowH - U(16))
		if IsValid(e.ply) then av:SetPlayer(e.ply, 64) end

		local btn = MakeButton(row, "FORGIVE", function(b)
			b:SetEnabled(false)
			-- the list refreshes when the server answers; if it doesn't, let them click again
			timer.Simple(0.6, function() if IsValid(b) then b:SetEnabled(true) end end)
			net.Start("forgive_player")
				net.WriteEntity(e.ply)
			net.SendToServer()
		end, K.good)
		row.PerformLayout = function(_, w, h)
			btn:SetSize(U(150), h - U(20))
			btn:SetPos(w - U(150) - U(10), U(10))
		end
	end
end

function PANEL:Think()
	if self.Closing then return end
	-- respawned while it was open: nothing to forgive from here any more
	local lp = LocalPlayer()
	if IsValid(lp) and lp:Alive() and (CurTime() - self.OpenTime) > 0.5 then self:Close() end
end

function PANEL:Close()
	if self.Closing then return end
	self.Closing = true
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:AlphaTo(0, 0.15, 0, function()
		if IsValid(self) then self:Remove() end
	end)
	if hg.KarmaMenu == self then hg.KarmaMenu = nil end
end

vgui.Register("ZB_KarmaMenu", PANEL, "EditablePanel")

-- ESC closes it instead of opening the pause menu on top
hook.Add("OnShowZCityPause", "ZB_KarmaEscClose", function()
	if IsValid(hg.KarmaMenu) and not hg.KarmaMenu.Closing then
		hg.KarmaMenu:Close()
		return false
	end
end)

-- server sends: karma, count, then (player, karma they'd get back, harm done) per person
net.Receive("open_guilt_menu", function()
	local karma = net.ReadFloat()
	local count = net.ReadUInt(8)
	local entries = {}
	for _ = 1, count do
		local ply = net.ReadEntity()
		local karmaBack = net.ReadFloat()
		local harm = net.ReadFloat()
		if IsValid(ply) and karmaBack > 0.01 then
			entries[#entries + 1] = {ply = ply, name = ply:Name(), karma = karmaBack, harm = harm}
		end
	end
	table.sort(entries, function(a, b) return a.karma > b.karma end)

	local menu = hg.KarmaMenu
	if not IsValid(menu) or menu.Closing then
		menu = vgui.Create("ZB_KarmaMenu")
		menu:MakePopup()
		menu:SetKeyboardInputEnabled(false)
	end
	menu:SetData(karma, entries)
end)

--\\ death prompt
local showPromptUntil = 0
hook.Add("Player_Death", "karmacheck", function(ply)
	if ply ~= LocalPlayer() then return end
	showPromptUntil = CurTime() + 5
end)

local pressed
hook.Add("HUDPaint", "shownotification", function()
	local lp = LocalPlayer()
	if not IsValid(lp) or lp:Alive() then
		pressed = nil
		return
	end

	if showPromptUntil > CurTime() and not IsValid(hg.KarmaMenu) then
		draw.SimpleText("Press F to open the forgiveness menu.", "HomigradFontBig", ScrW() / 2, ScrH() / 25 * 24, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local typing = gui.IsGameUIVisible() or gui.IsConsoleVisible() or IsValid(vgui.GetKeyboardFocus()) or (lp.IsTyping and lp:IsTyping())
	if input.IsKeyDown(KEY_F) and not typing then
		if not pressed then
			pressed = true
			showPromptUntil = 0
			RunConsoleCommand("hg_guilt_menu")
		end
	else
		pressed = nil
	end
end)

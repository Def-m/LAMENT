local MODE = MODE

--\\ round commence (same music + intro screen as homicide)
MODE.RoundCommenceSound = "lament/lam_hmcdroundcommence.mp3"
MODE.RoundCommenceFallback = "rem_newroundcommence.mp3"
MODE.RoundCommenceLayers = 4
MODE.RoundCommenceStart = 0.5

local REVEAL_MUSIC_FADE = 0.35
local IntroStart, IntroRole, IntroEvacType
local ObjCells, ObjEvac = {}, nil
local musicGroup, musicStart, musicRevealFade, musicSequence

local function StopMusic()
	if musicGroup then musicGroup:Stop() end
	musicGroup = nil
end

local function PlayRoundBeginSound(sequence)
	if musicSequence == sequence then return end
	musicSequence = sequence
	StopMusic()

	local lply = LocalPlayer()
	if not IsValid(lply) then return end

	local roundSound = MODE.RoundCommenceSound
	if not file.Exists("sound/" .. roundSound, "GAME") then roundSound = MODE.RoundCommenceFallback end

	lply:SetDSP(0)
	lply:ConCommand("soundfade 0 1")
	musicStart = CurTime()
	musicRevealFade = nil

	local group = {chans = {}, vol = 1}
	function group:Stop()
		for _, c in ipairs(self.chans) do if IsValid(c) then c:Stop() end end
		self.stopped = true
	end
	function group:SetVolume(v)
		self.vol = v
		for _, c in ipairs(self.chans) do if IsValid(c) then c:SetVolume(v) end end
	end
	musicGroup = group

	for _ = 1, math.max(1, MODE.RoundCommenceLayers or 1) do
		sound.PlayFile("sound/" .. roundSound, "noplay noblock", function(channel)
			if not IsValid(channel) then return end
			if musicSequence ~= sequence or group.stopped then channel:Stop() return end
			channel:SetVolume(group.vol)
			if (MODE.RoundCommenceStart or 0) > 0 then channel:SetTime(MODE.RoundCommenceStart) end
			channel:Play()
			group.chans[#group.chans + 1] = channel
		end)
	end
end

hook.Add("LAMENT_RoleRevealed", "VIP_StopRoundBeginMusic", function()
	if zb and zb.CROUND == "vip" then musicRevealFade = CurTime() end
end)

hook.Add("Think", "VIP_RoundBeginMusic", function()
	if not musicGroup then return end
	local duration = MODE.IntroDuration or 7
	local elapsed = CurTime() - (musicStart or CurTime())
	if elapsed > duration then StopMusic() return end
	local vol = math.Clamp((duration - elapsed) / 1.5, 0, 1)
	if musicRevealFade then
		vol = vol * (1 - math.Clamp((CurTime() - musicRevealFade) / REVEAL_MUSIC_FADE, 0, 1))
	end
	if vol <= 0 and musicRevealFade then StopMusic() return end
	musicGroup:SetVolume(vol)
end)

net.Receive("vip_roundbegin", function()
	local sequence = net.ReadUInt(16)
	IntroRole = net.ReadString()
	IntroEvacType = net.ReadString()
	IntroStart = CurTime()
	ObjCells, ObjEvac = {}, nil
	PlayRoundBeginSound(sequence)
end)

-- cell areas only ever reach the VIP (and are never drawn), the evac only arrives once it's here
local function HasObjective(pos) return pos and pos ~= vector_origin end
net.Receive("vip_objectives", function()
	local cells = {}
	for i = 1, net.ReadUInt(4) do cells[i] = net.ReadVector() end
	ObjCells = cells
	ObjEvac = net.ReadVector()
end)

--\ phone signal: beeps faster and higher the closer the VIP is to a hidden cell area
local function PhoneOut(ply)
	local weapon = ply:GetActiveWeapon()
	return IsValid(weapon) and weapon:GetClass() == "weapon_vip_phone"
end

-- 0 = nothing nearby, 1 = standing in a cell area
local function SignalStrength(ply)
	local radius, range = MODE.CallRadius or 220, MODE.SignalRange or 3000
	local pos, best = ply:GetPos(), nil
	for _, cell in ipairs(ObjCells) do
		local dist = pos:Distance(cell)
		if not best or dist < best then best = dist end
	end
	if not best then return 0 end
	if best <= radius then return 1 end
	return 1 - math.Clamp((best - radius) / range, 0, 1)
end

local function SearchingForSignal(ply)
	return zb and zb.CROUND == "vip" and zb.ROUND_STATE == 1 and IsValid(ply) and ply:Alive()
		and GetGlobalEntity("VIP_Player") == ply and GetGlobalInt("VIP_Stage", 0) == VIP_STAGE_CALLPOINT
		and PhoneOut(ply) and #ObjCells > 0
end

local nextBeep = 0
hook.Add("Think", "VIP_PhoneBeeps", function()
	local lply = LocalPlayer()
	if not SearchingForSignal(lply) then return end
	if CurTime() < nextBeep then return end

	local strength = SignalStrength(lply)
	if strength >= 1 then
		-- in a cell area: quick high double chirp
		lply:EmitSound("buttons/blip1.wav", 45, 150, 0.55)
		nextBeep = CurTime() + 0.35
	else
		lply:EmitSound("buttons/blip1.wav", 45, 80 + strength * 55, 0.4 + strength * 0.2)
		nextBeep = CurTime() + Lerp(strength ^ 1.5, 2, 0.18)
	end
end)

local function DrawSignalBars(x, y, strength)
	local bars = strength >= 1 and 4 or math.floor(strength * 4)
	local w, gap = ScreenScale(2.5), ScreenScale(1.2)
	local total = w * 4 + gap * 3
	local left = x - total / 2
	for i = 1, 4 do
		local h = ScreenScale(2.2) * i
		local bx = left + (i - 1) * (w + gap)
		surface.SetDrawColor(10, 10, 12, 200)
		surface.DrawRect(bx - 1, y - h - 1, w + 2, h + 2)
		if i <= bars then
			surface.SetDrawColor(strength >= 1 and Color(90, 230, 120) or Color(235, 235, 235))
		else
			surface.SetDrawColor(70, 70, 70, 200)
		end
		surface.DrawRect(bx, y - h, w, h)
	end
end

-- small centered info text, same as the rest of the game's notifications
net.Receive("vip_notify", function()
	local msg = net.ReadString()
	local color = net.ReadColor(false)
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	if lply.Notify then
		lply:Notify(msg, nil, color)
	else
		chat.AddText(color, msg)
	end
end)

net.Receive("vip_reinforced", function()
	local lply = LocalPlayer()
	local msg = "You've been sent in with the evac team. Hold the evac point until the VIP gets there."
	if IsValid(lply) and lply.Notify then lply:Notify(msg, nil, Color(60, 130, 255)) else chat.AddText(Color(60, 130, 255), msg) end
	surface.PlaySound("snd_jack_hmcd_heli2.mp3")
end)

local INTRO = {
	VIP = {
		role = "the VIP", color = Color(235, 200, 70), pose = "scared", kind = "victim",
		sound = {"lament/lam_victim.mp3", 0},
		objective = "Take out your phone and follow the beeps to find a signal. Call the evac, then reach it alive.",
	},
	Defender = {
		role = "a Defender", color = Color(60, 130, 255), pose = "salute", kind = "protector",
		sound = {"lament/lam_judge.mp3", 2},
		objective = "Keep the VIP alive while they hunt for a phone signal, then get them to the evac.",
	},
	Attacker = {
		role = "an Attacker", color = Color(190, 35, 35), pose = "armed", kind = "killer",
		sound = {"lament/lam_executioner.mp3", 3},
		objective = "Kill the VIP before they make it out.",
	},
}

local function IntroActive()
	return IntroStart and zb and zb.CROUND == "vip" and CurTime() - IntroStart < (MODE.IntroDuration or 7) and INTRO[IntroRole or ""]
end

local function DrawIntro()
	local info = INTRO[IntroRole]
	local evacLine = IntroEvacType == "vehicle" and "Evac: vehicle pickup" or "Evac: extraction point"

	if hg.RoundIntro and hg.RoundIntro.Sync then
		local hit = {info.sound[1], volume = 1, start = info.sound[2], file = true}
		hg.RoundIntro.Sync({
			key = IntroStart,
			startTime = IntroStart,
			duration = MODE.IntroDuration or 7,
			mode = "VIP ESCORT",
			role = info.role,
			roleColor = info.color,
			extra = {{text = evacLine, color = Color(200, 200, 200)}},
			objective = info.objective,
			pose = info.pose,
			roleKind = info.kind,
			sound = {hit, hit, hit, hit},
		})
		return
	end

	-- fallback if the round commence screen library isn't there
	local t = CurTime() - IntroStart
	local fade = math.Clamp(((MODE.IntroDuration or 7) - t) / 1.5, 0, 1) * math.Clamp(t / 0.6, 0, 1)
	surface.SetDrawColor(0, 0, 0, 220 * fade)
	surface.DrawRect(0, 0, ScrW(), ScrH())
	local col = Color(info.color.r, info.color.g, info.color.b, 255 * fade)
	draw.SimpleText("VIP ESCORT", "ZB_HomicideMediumLarge", ScrW() * 0.5, ScrH() * 0.15, Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("You are " .. info.role, "ZB_HomicideMediumLarge", ScrW() * 0.5, ScrH() * 0.5, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(info.objective, "ZB_HomicideMedium", ScrW() * 0.5, ScrH() * 0.88, Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--\\ HUD
local function HUDFonts()
	local font = (isfunction(font) and font()) or "Bahnschrift"
	surface.CreateFont("VIP_HUD_Big", {font = font, size = ScreenScale(13), weight = 500, antialias = true})
	surface.CreateFont("VIP_HUD", {font = font, size = ScreenScale(8), weight = 500, antialias = true})
	surface.CreateFont("VIP_HUD_Small", {font = font, size = ScreenScale(6), weight = 500, antialias = true})
end
HUDFonts()
hook.Add("OnScreenSizeChanged", "VIP_HUDFonts", HUDFonts)

local colWhite, colDim, colBlue, colRed, colGold, colGreen = Color(235, 235, 235), Color(190, 190, 190), Color(60, 130, 255), Color(220, 60, 60), Color(235, 200, 70), Color(90, 230, 120)
local outline = Color(0, 0, 0, 220)

local function Text(text, font, x, y, color, alignY)
	draw.SimpleTextOutlined(text, font, x, y, color or colWhite, TEXT_ALIGN_CENTER, alignY or TEXT_ALIGN_TOP, 1, outline)
end

local function FormatTime(seconds, withMs)
	seconds = math.max(seconds, 0)
	local whole = math.floor(seconds)
	if withMs then
		return string.format("%d:%02d.%02d", math.floor(whole / 60), whole % 60, math.floor((seconds - whole) * 100))
	end
	return string.format("%d:%02d", math.floor(whole / 60), whole % 60)
end

local function Marker(pos, label, color)
	local screen = (pos + Vector(0, 0, 60)):ToScreen()
	if not screen.visible then return end
	local x = math.Clamp(screen.x, 80, ScrW() - 80)
	local y = math.Clamp(screen.y, ScrH() * 0.2, ScrH() - 60)
	local dist = math.Round(LocalPlayer():GetPos():Distance(pos) * 0.01905)
	Text(label, "VIP_HUD", x, y, color, TEXT_ALIGN_BOTTOM)
	Text(dist .. " m", "VIP_HUD_Small", x, y, colDim)
end

local function ProgressBar(x, y, w, fraction, color)
	local h = ScreenScale(2.5)
	surface.SetDrawColor(10, 10, 12, 220)
	surface.DrawRect(x - w / 2, y, w, h)
	surface.SetDrawColor(color)
	surface.DrawRect(x - w / 2, y, w * math.Clamp(fraction, 0, 1), h)
end

function MODE:HUDPaint()
	if IntroActive() then DrawIntro() return end

	local x, y = ScrW() * 0.5, ScreenScale(8)
	local winner = GetGlobalInt("VIP_Winner", 0)

	if zb.ROUND_STATE == 3 then
		local text = winner == 1 and "THE VIP MADE IT OUT" or winner == 0 and "THE ATTACKERS WIN" or "ROUND CANCELLED"
		Text(text, "VIP_HUD_Big", x, y, winner == 1 and colBlue or winner == 0 and colRed or colWhite)
		return
	end
	if zb.ROUND_STATE ~= 1 then return end

	local lply = LocalPlayer()
	-- the spectator screen already shows its own info at the top for dead players
	if not lply:Alive() and lply:Team() ~= TEAM_SPECTATOR then y = y + ScreenScale(4) end

	local stage = GetGlobalInt("VIP_Stage", 0)
	local endAt = GetGlobalFloat("VIP_EndAt", 0)
	local isVIP = GetGlobalEntity("VIP_Player") == lply
	local role = lply:GetNWString("VIPRole", "")
	local vipName = GetGlobalString("VIP_Name", "")
	local evacVehicle = GetGlobalString("VIP_EvacType", "point") == "vehicle"
	local step = ScreenScale(10)

	if endAt > 0 then
		local left = endAt - CurTime()
		Text(FormatTime(left), "VIP_HUD", x, y, left <= 60 and colRed or colWhite)
	end
	if vipName ~= "" then
		Text("VIP: " .. vipName, "VIP_HUD_Small", x, y + step, colGold)
	end

	local line, color = "", colWhite
	local lineY = y + step * 1.8
	if stage == VIP_STAGE_CALLPOINT then
		line = isVIP and "Take out your phone and follow the beeps to find a signal" or role == "Attacker" and "Find the VIP before they call for an evac" or "Keep the VIP safe while they look for a signal"
		color = colGold
	elseif stage == VIP_STAGE_CALLING then
		local left = GetGlobalFloat("VIP_CallEnd", 0) - CurTime()
		line = isVIP and "Calling the evac... stay in the signal area" or role == "Attacker" and "The VIP is calling the evac. Stop them!" or "The VIP is calling the evac. Cover them!"
		color = colGold
		ProgressBar(x, lineY + ScreenScale(10), ScreenScale(90), 1 - left / (MODE.CallDuration or 5), colGold)
	elseif stage == VIP_STAGE_INBOUND then
		local left = GetGlobalFloat("VIP_EvacReadyAt", 0) - CurTime()
		line = (evacVehicle and "THE EVAC VEHICLE ARRIVES IN " or "THE EVAC WILL BE READY IN ") .. FormatTime(left, true)
		color = left <= 10 and colGreen or colWhite
	elseif stage == VIP_STAGE_READY then
		line = isVIP and (evacVehicle and "Get to the evac vehicle!" or "Get to the extraction point!")
			or role == "Attacker" and "The evac is here. Don't let the VIP reach it!"
			or (evacVehicle and "The evac vehicle is here. Get the VIP to it!" or "The evac is ready. Get the VIP to it!")
		color = colGreen
	end
	if line ~= "" then Text(line, "VIP_HUD", x, lineY, color) end

	-- the VIP's phone signal, only while the phone is out
	if SearchingForSignal(lply) then
		local strength = SignalStrength(lply)
		local barsY = lineY + ScreenScale(22)
		DrawSignalBars(x, barsY, strength)
		Text(strength >= 1 and "SIGNAL - PRESS LMB TO CALL" or strength > 0 and "SEARCHING..." or "NO SIGNAL", "VIP_HUD_Small", x, barsY + ScreenScale(2), strength >= 1 and colGreen or colDim)
	end

	-- the evac marker only shows up once the evac is actually here (never for attackers)
	if role ~= "Attacker" then
		if stage == VIP_STAGE_READY and HasObjective(ObjEvac) then
			local vehicle = GetGlobalEntity("VIP_Vehicle")
			Marker(IsValid(vehicle) and vehicle:WorldSpaceCenter() or ObjEvac, "EVAC", colGreen)
		end
	end
	local vip = GetGlobalEntity("VIP_Player")
	if IsValid(vip) and vip ~= lply and vip:Alive() and role ~= "Attacker" then
		local character = hg.GetCurrentCharacter and hg.GetCurrentCharacter(vip) or vip
		if IsValid(character) then
			local screen = (character:GetPos() + Vector(0, 0, 85)):ToScreen()
			if screen.visible then Text("VIP", "VIP_HUD_Small", screen.x, screen.y, colGold, TEXT_ALIGN_BOTTOM) end
		end
	end
end

local beamMat = Material("sprites/physbeama")
function MODE:PostDrawTranslucentRenderables(depth, skybox)
	if depth or skybox or zb.ROUND_STATE ~= 1 then return end
	if LocalPlayer():GetNWString("VIPRole", "") == "Attacker" then return end
	local stage = GetGlobalInt("VIP_Stage", 0)
	if stage == VIP_STAGE_READY and GetGlobalString("VIP_EvacType", "point") == "point" and HasObjective(ObjEvac) then
		local pos = ObjEvac
		render.DrawWireframeSphere(pos, MODE.EvacRadius, 24, 8, Color(90, 230, 120, 110), true)
		render.SetMaterial(beamMat)
		render.DrawBeam(pos, pos + Vector(0, 0, 900), 24, 0, 1, Color(90, 230, 120, 160))
	end
end

--\\ superadmin setup menu (vip_setup / !vipsetup)
local setupPoints = {}
local setupFrame

local GROUP_LABELS = {
	VIP_CallPoint = "Hidden cell signal areas",
	VIP_Evac = "Evac points",
	VIP_Defenders = "VIP + defender spawns",
	VIP_Attackers = "Attacker spawns",
}

local function Action(action, arg)
	net.Start("vip_setup_action")
		net.WriteString(action)
		net.WriteString(arg or "")
	net.SendToServer()
end

local function BuildSetup(settings)
	if IsValid(setupFrame) then setupFrame:Remove() end

	local frame = vgui.Create("DFrame")
	frame:SetTitle("VIP Escort setup - " .. game.GetMap())
	frame:SetSize(ScreenScale(170), ScreenScale(160))
	frame:SetPos(ScrW() - frame:GetWide() - ScreenScale(8), ScrH() * 0.5 - frame:GetTall() * 0.5)
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false)
	setupFrame = frame

	local scroll = vgui.Create("DScrollPanel", frame)
	scroll:Dock(FILL)

	local function Label(text)
		local lbl = scroll:Add("DLabel")
		lbl:SetText(text)
		lbl:SetWrap(true)
		lbl:SetAutoStretchVertical(true)
		lbl:Dock(TOP)
		lbl:DockMargin(4, 6, 4, 2)
		return lbl
	end

	Label("Evac type")
	local evacType = scroll:Add("DComboBox")
	evacType:Dock(TOP)
	evacType:DockMargin(4, 0, 4, 0)
	for id, name in SortedPairs(VIP_EVAC_TYPES) do evacType:AddChoice(name, id, id == settings.evacType) end
	evacType.OnSelect = function(_, _, _, id) Action("evactype", id) end

	Label("Evac vehicle (used when the type is Vehicle pickup)")
	local vehicle = scroll:Add("DComboBox")
	vehicle:Dock(TOP)
	vehicle:DockMargin(4, 0, 4, 0)
	for id, info in SortedPairs(VIP_EVAC_VEHICLES) do vehicle:AddChoice(info.name, id, id == settings.vehicle) end
	vehicle.OnSelect = function(_, _, _, id) Action("vehicle", id) end

	Label("Points are placed on the floor where you stand, facing the way you look. With more than one, the round picks one at random (up to " .. (MODE.CellCount or 3) .. " cell areas). An empty group is picked automatically from walkable spots.")

	for _, group in ipairs(VIP_POINT_GROUPS) do
		local count = #(setupPoints[group] or {})
		Label(GROUP_LABELS[group] .. ": " .. count .. (count == 0 and " (automatic)" or ""))

		local row = scroll:Add("DPanel")
		row:Dock(TOP)
		row:DockMargin(4, 0, 4, 0)
		row:SetTall(ScreenScale(11))
		row.Paint = function() end

		local add = vgui.Create("DButton", row)
		add:SetText("Add here")
		add:Dock(LEFT)
		add:SetWide(ScreenScale(55))
		add.DoClick = function() Action("add", group) end

		local undo = vgui.Create("DButton", row)
		undo:SetText("Remove last")
		undo:Dock(LEFT)
		undo:DockMargin(4, 0, 0, 0)
		undo:SetWide(ScreenScale(50))
		undo.DoClick = function() Action("undo", group) end

		local clear = vgui.Create("DButton", row)
		clear:SetText("Clear")
		clear:Dock(FILL)
		clear:DockMargin(4, 0, 0, 0)
		clear.DoClick = function() Action("clear", group) end
	end
end

net.Receive("vip_setup_open", function()
	local settings = net.ReadTable()
	setupPoints = net.ReadTable()
	BuildSetup(settings)
end)

-- show the saved points in the world while the setup menu is open
hook.Add("PostDrawTranslucentRenderables", "VIP_SetupPoints", function(depth, skybox)
	if depth or skybox or not IsValid(setupFrame) then return end
	for group, list in pairs(setupPoints) do
		local info = zb.Points and zb.Points[group]
		local color = info and info.Color or color_white
		for _, pos in ipairs(list) do
			render.DrawWireframeSphere(pos, group == "VIP_CallPoint" and MODE.CallRadius or group == "VIP_Evac" and MODE.EvacRadius or 24, 16, 6, Color(color.r, color.g, color.b, 160), true)
		end
	end
end)

hook.Add("HUDPaint", "VIP_SetupPointLabels", function()
	if not IsValid(setupFrame) then return end
	for group, list in pairs(setupPoints) do
		local info = zb.Points and zb.Points[group]
		for i, pos in ipairs(list) do
			local screen = (pos + Vector(0, 0, 40)):ToScreen()
			if screen.visible then
				Text((GROUP_LABELS[group] or group) .. " #" .. i, "VIP_HUD_Small", screen.x, screen.y, info and info.Color or colWhite)
			end
		end
	end
end)

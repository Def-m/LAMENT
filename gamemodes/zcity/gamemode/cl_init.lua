zb = zb or {}
include("shared.lua")
include("loader.lua")

if not ConVarExists("hg_newspectate") then
    CreateClientConVar("hg_newspectate", "1", true, false, "Enables smooth spectator camera transitions", 0, 1)
end

function CurrentRound()
	return zb.modes[zb.CROUND]
end

zb.ROUND_STATE = 0
--0 = players can join, 1 = round is active, 2 = endround
local vecZero = Vector(0.2, 0.2, 0.2)
local vecFull = Vector(1, 1, 1)
spect,prevspect,viewmode = nil,nil,1
local hullscale = Vector(0,0,0)
net.Receive("ZB_SpectatePlayer", function(len)
	spect = net.ReadEntity()
	prevspect = net.ReadEntity()
	viewmode = net.ReadInt(4)

	timer.Simple(0.1,function()
		-- LocalPlayer():BoneScaleChange()
		LocalPlayer():SetHull(-hullscale,hullscale)
		LocalPlayer():SetHullDuck(-hullscale,hullscale)

		if viewmode == 3 then
			LocalPlayer():SetMoveType(MOVETYPE_NOCLIP)
		end
	end)
end)

zb.ROUND_TIME = zb.ROUND_TIME or 400
zb.ROUND_START = zb.ROUND_START or CurTime()
zb.ROUND_BEGIN = zb.ROUND_BEGIN or CurTime() + 5

net.Receive("updtime",function()
	local time = net.ReadFloat()
	local time2 = net.ReadFloat()
	local time3 = net.ReadFloat()

	zb.ROUND_TIME = time
	zb.ROUND_START = time2
	zb.ROUND_BEGIN = time3
end)

local blur = Material("pp/blurscreen")
local blur2 = Material("effects/shaders/zb_blur" )
local blursettings = {}
local hg_potatopc
hg = hg or {}
function hg.DrawBlur(panel, amount, passes, alpha)
	if is3d2d then return end
	amount = amount or 5
	hg_potatopc = hg_potatopc or hg.ConVars.potatopc

	// old blur
	if(hg_potatopc:GetBool())then
		surface.SetDrawColor(0, 0, 0, alpha or (amount * 20))
		surface.DrawRect(0, 0, panel:GetWide(), panel:GetTall())
	else
		surface.SetMaterial(blur)
		surface.SetDrawColor(0, 0, 0, alpha or 125)
		surface.DrawRect(0, 0, panel:GetWide(), panel:GetTall())
		local x, y = panel:LocalToScreen(0, 0)
		if blursettings and blursettings[1] == amount and blursettings[2] == passes then
			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(x * -1, y * -1, ScrW(), ScrH())
			return
		end
		blursettings = {amount, passes}
		for i = -(passes or 0.2), 1, 0.2 do
			blur:SetFloat("$blur", i * amount)
			blur:Recompute()

			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(x * -1, y * -1, ScrW(), ScrH())
		end
	end

	--surface.SetMaterial(blur2)
	--surface.SetDrawColor(color_white)
	--local x, y = panel:LocalToScreen(0, 0)
--
	--// those are currently hardcoded cuz it would be too much of a hassle to change this
	--blur2:SetFloat("$c0_x", (amount or 5) * 2500) // density
	--blur2:SetFloat("$c0_y", (passes or 0.2) * 2000) // noise (inverted)
	--blur2:SetFloat("$c0_z", 1) // blending
--
	--render.UpdateScreenEffectTexture()
	--surface.DrawTexturedRect(x * -1, y * -1, ScrW(), ScrH())

	-- surface.SetDrawColor(0, 0, 0, alpha or 125)
	-- surface.DrawRect(0, 0, panel:GetWide(), panel:GetTall())
end

BlurBackground = BlurBackground or hg.DrawBlur

local keydownattack
local keydownattack2
local keydownreload

hook.Add("HUDPaint","FUCKINGSAMENAMEUSEDINHOOKFUCKME",function()
    if LocalPlayer():Alive() then return end
	local round = CurrentRound and CurrentRound()
	if round and round.name == "criresp" and (zb.ROUND_START or 0) + 10 > CurTime() then return end
	local spect = LocalPlayer():GetNWEntity("spect")
	if not IsValid(spect) then return end
	if viewmode == 3 then return end
	
	surface.SetFont("HomigradFont")
	surface.SetTextColor(255, 255, 255, 255)
	local txt = "Spectating player: "..spect:Name()
	local w, h = surface.GetTextSize(txt)
	surface.SetTextPos(ScrW() / 2 - w / 2, ScrH() / 8 * 7)
	surface.DrawText(txt)
	local txt = "In-game name: "..spect:GetPlayerName()
	local w, h = surface.GetTextSize(txt)
	surface.SetTextPos(ScrW() / 2 - w / 2, ScrH() / 8 * 7 + h)
	surface.DrawText(txt)
end)

hook.Add("HG_CalcView", "zzzzzzzUwU", function(ply, pos, angles, fov)
	if not lply:Alive() then
		if lply:KeyDown(IN_ATTACK) then
			if not keydownattack then
				keydownattack = true
				net.Start("ZB_ChooseSpecPly")
				net.WriteInt(IN_ATTACK,32)
				net.SendToServer()
			end
		else
			keydownattack = false
		end

		if lply:KeyDown(IN_ATTACK2) then
			if not keydownattack2 then
				keydownattack2 = true
				net.Start("ZB_ChooseSpecPly")
				net.WriteInt(IN_ATTACK2,32)
				net.SendToServer()
			end
		else
			keydownattack2 = false
		end

		if lply:KeyDown(IN_RELOAD) then
			if not keydownreload then
				keydownreload = true
				net.Start("ZB_ChooseSpecPly")
				net.WriteInt(IN_RELOAD,32)
				net.SendToServer()
			end
		else
			keydownreload = false
		end

		local spect = lply:GetNWEntity("spect",spect)
		if not IsValid(spect) then return end

		local viewmode = lply:GetNWInt("viewmode",viewmode)
		
		if viewmode == 3 then
			if lply:GetMoveType()!=MOVETYPE_NOCLIP then
				lply:SetMoveType(MOVETYPE_NOCLIP)
			end
			lply:SetObserverMode(OBS_MODE_ROAMING)
			return
		else
			lply:SetPos(spect:GetPos())
		end
		
		local ent = hg.GetCurrentCharacter(spect)
		if not IsValid(ent) then return end
		
		local headBone = ent:LookupBone("ValveBiped.Bip01_Head1") or ent:LookupBone("ValveBiped.Bip01_Spine1") or 1
		local bon = ent:GetBoneMatrix(headBone)
		
		if not bon then 
			local eyePos = ent:EyePos()
			if eyePos and eyePos ~= vector_origin then
				pos = eyePos
				ang = ent:EyeAngles()
			else
				pos = ent:GetPos() + Vector(0, 0, 64)
				ang = ent:GetAngles()
			end
		else
			pos, ang = bon:GetTranslation(), bon:GetAngles()
		end

		local eyePos, eyeAng = lply:EyePos(), lply:EyeAngles()
		
		local tr = {}
		tr.start = pos
		tr.endpos = pos + eyeAng:Forward() * -120
		tr.filter = {ent, lply, spect}
		tr.mins = Vector(-4, -4, -4)
		tr.maxs = Vector(4, 4, 4)
		tr = util.TraceHull(tr)

		if viewmode == 2 then
			pos = tr.HitPos + eyeAng:Forward() * 8
			ang = eyeAng
		elseif viewmode == 1 then
			if ent ~= spect and IsValid(ent) then
				local eyeAtt = ent:GetAttachment(ent:LookupAttachment("eyes"))
				if eyeAtt then
					ang = eyeAtt.Ang
				else
					ang = spect:EyeAngles()
				end
			else
				ang = spect:EyeAngles()
			end
			pos = pos + spect:EyeAngles():Forward() * 8
		else
			pos = eyePos
			ang = eyeAng
		end
		
		ang[3] = 0
		
		local view
		local hg_newspectate = GetConVar("hg_newspectate")
		if hg_newspectate and hg_newspectate:GetBool() then
			if not lply.spectLastPos then
				lply.spectLastPos = pos
				lply.spectLastAng = ang
			end
			
			local lerpFactor = FrameTime() * 10
			lply.spectLastPos = LerpVector(lerpFactor, lply.spectLastPos, pos)
			lply.spectLastAng = LerpAngle(lerpFactor, lply.spectLastAng, ang)

			view = {
				origin = lply.spectLastPos,
				angles = lply.spectLastAng,
				fov = fov,
			}
		else
			view = {
				origin = pos,
				angles = ang,
				fov = fov,
			}
		end

		return view
	else
		lply.spectLastPos = nil
		lply.spectLastAng = nil
		lply:SetObserverMode(OBS_MODE_NONE)
	end
end)

zb.fade = zb.fade or 0

hook.Add("RenderScreenspaceEffects", "huyhuyUwU", function()
	if zb.fade > 0 then
		zb.fade = math.Approach(zb.fade, 0, FrameTime() * 1)

		surface.SetDrawColor(0, 0, 0, 255 * math.min(zb.fade, 1))
		surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1 )
	end
end)

zb.ROUND_STATE = 0
net.Receive("RoundInfo", function()
	local rnd = net.ReadString()
	
	hook.Run("RoundInfoCalled", rnd)

	if zb.CROUND ~= rnd then
		if hg.DynaMusic then
			hg.DynaMusic:Stop()
		end
	end

	zb.CROUND = rnd

	zb.ROUND_STATE = net.ReadInt(4)
	
	if zb.ROUND_STATE == 0 then
		zb.fade = 0.75
	end

	if zb.CROUND ~= "" then
		if CurrentRound() then
			if zb.ROUND_STATE == 3 then
				if CurrentRound().EndRound then
					CurrentRound():EndRound()
				end
			elseif zb.ROUND_STATE == 1 then
				if CurrentRound().RoundStart then
					CurrentRound():RoundStart()
				end
			end
		end
	end
end)

if IsValid(scoreBoardMenu) then
	scoreBoardMenu:Remove()
	scoreBoardMenu = nil
end

hook.Add("Player Disconnected","retrymenu",function(data)
	if IsValid(scoreBoardMenu) then
		scoreBoardMenu:Remove()
		scoreBoardMenu = nil
	end
end)

--local hg_coolvetica = ConVarExists("hg_coolvetica") and GetConVar("hg_coolvetica") or CreateClientConVar("hg_coolvetica", "0", true, false, "changes every text to coolvetica because its good", 0, 1)
local hg_font_default = "Lora"
local hg_font_legacy_default = "Courier Prime"
local hg_font = ConVarExists("hg_font") and GetConVar("hg_font") or CreateClientConVar("hg_font", hg_font_default, true, false, "Change UI text font")
local hg_font_value = hg_font:GetString()

if hg_font_value == "" or hg_font_value == hg_font_legacy_default then
	RunConsoleCommand("hg_font", hg_font_default)
	hg_font_value = hg_font_default
end

local font = function() -- hg_coolvetica:GetBool() and "Coolvetica" or "Courier Prime"
    local usefont = hg_font_default

    if hg_font:GetString() != "" then
        usefont = hg_font:GetString()
    end

    return usefont
end

surface.CreateFont("ZB_InterfaceSmall", {
    font = font(),
    size = ScreenScale(6),
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_InterfaceMedium", {
    font = font(),
    size = ScreenScale(10),
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_ScrappersMedium", {
    font = font(),
    size = ScreenScale(10),
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_InterfaceMediumLarge", {
    font = font(),
    size = 35,
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_InterfaceLarge", {
    font = font(),
    size = ScreenScale(20),
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_InterfaceHumongous", {
    font = font(),
    size = 200,
    weight = 400,
    antialias = true
})

hg.playerInfo = hg.playerInfo or {}

local function addToPlayerInfo(ply, muted, volume)
	hg.playerInfo[ply:SteamID()] = {muted and true or false, volume}

	local json = util.TableToJSON(hg.playerInfo)
	file.Write("zcity_muted.txt", json)

	if file.Exists("zcity_muted.txt", "DATA") then
		local json = file.Read("zcity_muted.txt", "DATA")

		if json then
			hg.playerInfo = util.JSONToTable(json)
		end
	end

	//PrintTable(hg.playerInfo)
end

gameevent.Listen("player_connect")
hook.Add("player_connect", "zcityhuy", function(data)
	local ply = Player(data.userid)
	if IsValid(ply) and ply.SetMuted and hg.playerInfo and hg.playerInfo[data.networkid] then
		ply:SetMuted(hg.playerInfo[data.networkid][1])
		ply:SetVoiceVolumeScale(hg.playerInfo[data.networkid][2])
	end
end)

hook.Add("InitPostEntity", "furryhuy", function()
	if file.Exists("zcity_muted.txt", "DATA") then
		local json = file.Read("zcity_muted.txt", "DATA")

		if json then
			hg.playerInfo = util.JSONToTable(json)
		end

		if hg.playerInfo then
			for i, ply in player.Iterator() do
				if not istable(hg.playerInfo[ply:SteamID()]) then
					local muted = hg.playerInfo[ply:SteamID()]
					hg.playerInfo[ply:SteamID()] = {}
					hg.playerInfo[ply:SteamID()][1] = muted
					hg.playerInfo[ply:SteamID()][2] = 1
				end//compatibility with old json

				if hg.playerInfo[ply:SteamID()] then
					ply:SetMuted(hg.playerInfo[ply:SteamID()][1])
					ply:SetVoiceVolumeScale(hg.playerInfo[ply:SteamID()][2])
				end
			end	
		end
	end
end)

local colGray = Color(122,122,122,255)
local colBlue = Color(130,10,10)
local colBlueUp = Color(160,30,30)
local col = Color(255,255,255,255)

local colSpect1 = Color(75,75,75,255)
local colSpect2 = Color(85,85,85,255)

local colorBG = Color(55,55,55,255)
local colorBGBlacky = Color(40,40,40,255)

hg.muteall = false
hg.mutespect = false

local function ApplyScoreboardVoiceMutes()
	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end
		if hg.muteall or (hg.mutespect and (!ply:Alive() or ply:Team() == TEAM_SPECTATOR)) then
			ply:SetVoiceVolumeScale(0)
		else
			ply:SetVoiceVolumeScale(hg.playerInfo[ply:SteamID()] and hg.playerInfo[ply:SteamID()][2] or 1)
		end
	end
end

local function OpenPlayerSoundSettings(selfa, ply)
	local Menu = DermaMenu()
	
	if not hg.playerInfo[ply:SteamID()] or not istable(hg.playerInfo[ply:SteamID()]) then addToPlayerInfo(ply, false, 1) end

	local mute = Menu:AddOption( "Mute", function(self)
		if hg.muteall || hg.mutespect then return end
		
		self:SetChecked(not ply:IsMuted())
		ply:SetMuted( not ply:IsMuted() )
		selfa:SetImage(not ply:IsMuted() && "icon16/sound.png" || "icon16/sound_mute.png")
		addToPlayerInfo(ply, ply:IsMuted(), hg.playerInfo[ply:SteamID()][2])
	end ) -- get your stupid one line ass outta here

	mute:SetIsCheckable( true )
	mute:SetChecked( ply:IsMuted() )
	local volumeSlider = vgui.Create("DSlider", Menu)
	volumeSlider:SetLockY( 0.5 )
	volumeSlider:SetTrapInside( true )
	volumeSlider:SetSlideX(hg.playerInfo[ply:SteamID()][2]) 
	volumeSlider.OnValueChanged = function(self, x, y)
		if not IsValid(ply) then return end
		if hg.muteall or (hg.mutespect && !ply:Alive()) then return end
		hg.playerInfo[ply:SteamID()][2] = x
		ply:SetVoiceVolumeScale(hg.playerInfo[ply:SteamID()][2])
		addToPlayerInfo(ply, ply:IsMuted(), hg.playerInfo[ply:SteamID()][2])
	end

	function volumeSlider:Paint(w,h)
		draw.RoundedBox( 0, 0, 0, w, h, Color( 20, 20, 20, 235 ) )
		draw.RoundedBox( 0, 0, 0, w*self:GetSlideX(), h, Color( 150, 150, 150, 235 ) )
		draw.DrawText( ( math.Round( 100*self:GetSlideX(), 0 ) ).."%", "DermaDefault", w/2, h/4, color_white, TEXT_ALIGN_CENTER )
	end
	function volumeSlider.Knob.Paint(self) end

	Menu:AddPanel(volumeSlider)
	Menu:Open()
end



hook.Add("Player Getup", "nomorespect", function(ply)
	if not hg.mutespect then return end

	//ply:SetMuted(ply.oldmutedspect)
	ply:SetVoiceVolumeScale(!hg.muteall and (hg.playerInfo[ply:SteamID()] and hg.playerInfo[ply:SteamID()][2] or 1) or 0)
	//ply.oldmutedspect = nil

	//if IsValid(ply.soundButton) then
		//ply.soundButton:SetImage(not ply:IsMuted() && "icon16/sound.png" || "icon16/sound_mute.png")
	//end
end)

hook.Add("Player_Death", "fixSpectatorVoiceMute", function(ply)
	if not hg.mutespect then return end

	//ply.oldmutedspect = ply:IsMuted()
	//ply:SetMuted(hg.mutespect)
	ply:SetVoiceVolumeScale(0)
	//if IsValid(ply.soundButton) then
		//ply.soundButton:SetImage(not ply:IsMuted() && "icon16/sound.png" || "icon16/sound_mute.png")
	//end
end)

hook.Add("Player_Death", "fixSpectatorVoiceEffect", function(ply)
	if eightbit and eightbit.EnableEffect and ply.UserID then
		eightbit.EnableEffect(ply:UserID(), 0)
	end
end)

-- scoreboard, styled like the ESC menu / round stats / loadout pages
-- (blurred b&w backdrop, slide-in top + bottom bars, appearance-editor palette)
local SB = {
	bar      = Color(28, 28, 28, 180),
	border   = Color(180, 180, 180),
	btn      = Color(31, 31, 31, 205),
	btnHover = Color(48, 48, 48, 235),
	accent   = Color(225, 225, 225),
	white    = Color(240, 240, 240, 240),
	text     = Color(220, 220, 220),
	textIdle = Color(188, 188, 188),
	textDim  = Color(140, 140, 140),
	label    = Color(132, 132, 132),
	grip     = Color(90, 90, 90, 200),
}
-- ULX role colours (anything else falls back to light grey)
local SB_ROLE_COLORS = {
	user       = Color(80, 150, 255),
	operator   = Color(255, 210, 60),
	admin      = Color(40, 200, 120),
	superadmin = Color(170, 90, 255),
}
local function SB_RoleColor(ply)
	local group = IsValid(ply) and string.lower(ply:GetUserGroup() or "user") or "user"
	return SB_ROLE_COLORS[group] or SB.textIdle
end
local SB_SOUND_HOVER = "ui/rem_hover.wav"
local SB_SOUND_SELECT = "ui/rem_select.wav"

local function SB_Unit(n)
	return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
end

local function CreateScoreboardFonts()
	local scale = math.min(ScrW(), ScrH()) / 1000
	local mono = "IBM Plex Mono"
	surface.CreateFont("ZCity_SB_Header", { font = mono, size = math.max(14, math.floor(24 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZCity_SB_Title", { font = mono, size = math.max(18, math.floor(38 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZCity_SB_Button", { font = mono, size = math.max(14, math.floor(22 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZCity_SB_Row", { font = mono, size = math.max(13, math.floor(19 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZCity_SB_Small", { font = mono, size = math.max(12, math.floor(17 * scale)), weight = 400, antialias = true })
	surface.CreateFont("ZCity_SB_Tiny", { font = mono, size = math.max(11, math.floor(14 * scale)), weight = 400, antialias = true })
end
hook.Add("OnScreenSizeChanged", "ZCity_Scoreboard_Fonts", CreateScoreboardFonts)
CreateScoreboardFonts()

-- same backdrop as the ESC menu: the live game, blurred and drained of colour.
-- drawn in PostDrawHUD (before vgui) so the blur never picks up the scoreboard itself
hook.Add("PostDrawHUD", "ZCity_ScoreboardBackdrop", function()
	local menu = scoreBoardMenu or hg.ScoreboardClosing
	if not IsValid(menu) then return end
	-- the ESC menu / account screen already paint their own backdrop
	if IsValid(hg.MenuBackdropOwner) and IsValid(hg.MenuBackdropOwner.BackgroundLayer) then return end
	if zb and zb.Experience and IsValid(zb.Experience.OpenedAccount) then return end
	local mul = menu:GetAlpha() / 255
	if mul <= 0 then return end

	local top, bottom = 0, ScrH()
	if IsValid(menu.topBar) then
		local _, by = menu.topBar:LocalToScreen(0, 0)
		top = math.max(by + menu.topBar:GetTall(), 0)
	end
	if IsValid(menu.bottomBar) then
		local _, by = menu.bottomBar:LocalToScreen(0, 0)
		bottom = math.min(by, ScrH())
	end

	cam.Start2D()
		if hg.PaintMenuBackgroundMono then
			hg.PaintMenuBackgroundMono(ScrW(), ScrH(), mul, top, bottom, menu.Closing and (1 - mul) or 0)
		else
			surface.SetDrawColor(8, 8, 8, 220 * mul)
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end
	cam.End2D()
end)

local function SB_StyleScrollBar(scroll)
	local bar = scroll:GetVBar()
	bar:SetWide(SB_Unit(4))
	bar:SetHideButtons(true)
	function bar:Paint(w, h)
		surface.SetDrawColor(0, 0, 0, 80)
		surface.DrawRect(0, 0, w, h)
	end
	function bar.btnGrip:Paint(w, h)
		draw.RoundedBox(2, 0, 0, w, h, self:IsHovered() and SB.accent or SB.grip)
	end
end

-- buttons: the ESC menu's look (rounded box, border, accent strip on hover, typed-in label)
-- mixed with the original scoreboard's underline that lights up while a toggle is on.
-- getActive (optional) keeps it lit as a toggle; getLabel (optional) lets the text change
local function SB_MakeButton(parent, label, getActive, onClick, getLabel)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.HoverLerp = 0
	btn.ActiveLerp = 0
	btn.OpenTime = CurTime()
	btn.LastLabel = label

	function btn:Think()
		local hovered = self:IsHovered()
		if hovered and not self.WasHovered then surface.PlaySound(SB_SOUND_HOVER) end
		self.WasHovered = hovered
		self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, hovered and 1 or 0)
		self.ActiveLerp = LerpFT(0.2, self.ActiveLerp or 0, (getActive and getActive()) and 1 or 0)
	end

	function btn:Paint(w, h)
		local hl = self.HoverLerp or 0
		local al = self.ActiveLerp or 0
		local hovered = self:IsHovered()
		draw.RoundedBox(3, 0, 0, w, h, hovered and SB.btnHover or SB.btn)
		if al > 0.01 then
			surface.SetDrawColor(SB.accent.r, SB.accent.g, SB.accent.b, 30 * al)
			surface.DrawRect(0, 0, w, h)
		end
		surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 45 + 100 * math.max(hl, al * 0.6))
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		-- accent strip on the left (menu)
		if hl > 0.01 then
			surface.SetDrawColor(SB.accent.r, SB.accent.g, SB.accent.b, 210 * hl)
			surface.DrawRect(0, 0, SB_Unit(3), h)
		end
		-- underline (original scoreboard), bright while active
		surface.SetDrawColor(SB.accent.r, SB.accent.g, SB.accent.b, 45 + 175 * al)
		surface.DrawRect(1, h - SB_Unit(2), w - 2, SB_Unit(2))

		local text = getLabel and getLabel() or label
		if text ~= self.LastLabel then
			self.LastLabel = text
			self.OpenTime = CurTime()
		end
		local chars = math.min(#text, math.floor((CurTime() - (self.OpenTime or 0)) * 22))
		local shown = text:sub(1, chars) .. string.rep("#", #text - chars)
		draw.SimpleText(shown, "ZCity_SB_Row", w / 2, h / 2, (hovered or al > 0.5) and SB.white or SB.textIdle, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	function btn:DoClick()
		surface.PlaySound(SB_SOUND_SELECT)
		onClick()
	end
	return btn
end

local function SB_Close(instant)
	local menu = scoreBoardMenu
	scoreBoardMenu = nil
	if not IsValid(menu) then return end
	if instant then menu:Remove() return end
	if menu.Closing then return end
	menu.Closing = true
	hg.ScoreboardClosing = menu
	menu:SetMouseInputEnabled(false)
	if IsValid(menu.topBar) then
		menu.topBar:Stop()
		menu.topBar:MoveTo(0, -menu.topBar:GetTall(), 0.25, 0, 0.3)
	end
	if IsValid(menu.bottomBar) then
		menu.bottomBar:Stop()
		menu.bottomBar:MoveTo(0, ScrH(), 0.25, 0, 0.3)
	end
	menu:AlphaTo(0, 0.25, 0, function()
		if IsValid(menu) then menu:Remove() end
		if hg.ScoreboardClosing == menu then hg.ScoreboardClosing = nil end
	end)
end

function GM:ScoreboardShow()
	SB_Close(true)
	if IsValid(hg.ScoreboardClosing) then hg.ScoreboardClosing:Remove() end
	hg.ScoreboardClosing = nil
	Dynamic = 0

	local lp = LocalPlayer()
	local disappearance = lp:GetNetVar("disappearance", nil)
	local round = CurrentRound()
	local roundName = round and round.name or ""
	local serverName = GetHostName() or "LAMENT"
	local mapName = string.upper(game.GetMap())
	local modeName = (round and (round.PrintName or round.name)) and string.upper(round.PrintName or round.name) or ""

	local showingSpectators = false
	local nextSpectators = false
	local pageAlpha = 255
	local switchingPage = false

	local menu = vgui.Create("EditablePanel")
	scoreBoardMenu = menu
	menu:SetSize(ScrW(), ScrH())
	menu:SetPos(0, 0)
	menu:MakePopup()
	menu:SetKeyboardInputEnabled(false)
	menu:SetAlpha(0)
	menu:AlphaTo(255, 0.15, 0)
	menu.Paint = function() end

	-- top bar: server / mode on the left, counts on the right
	local barH = SB_Unit(64)
	local topBar = vgui.Create("DPanel", menu)
	menu.topBar = topBar
	topBar:SetSize(ScrW(), barH)
	topBar:SetPos(0, -barH)
	topBar:MoveTo(0, 0, 0.35, 0, 0.3)
	topBar.Paint = function(pnl, w, h)
		surface.SetDrawColor(SB.bar)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 50)
		surface.DrawRect(0, h - 1, w, 1)

		local pad = SB_Unit(14)
		draw.SimpleText(serverName, "ZCity_SB_Header", pad, h * 0.34, SB.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local sub = modeName ~= "" and (modeName .. "  /  " .. mapName) or mapName
		draw.SimpleText(sub, "ZCity_SB_Small", pad, h * 0.72, SB.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local frame = engine.ServerFrameTime()
		local tick = frame > 0 and math.Round(1 / frame) or 0
		draw.SimpleText(player.GetCount() .. " / " .. game.MaxPlayers() .. " PLAYERS", "ZCity_SB_Header", w - pad, h * 0.34, SB.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText("sv tick: " .. tick, "ZCity_SB_Small", w - pad, h * 0.72, SB.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	-- bottom bar with the actions
	local bottomH = SB_Unit(56)
	local bottomBar = vgui.Create("DPanel", menu)
	menu.bottomBar = bottomBar
	bottomBar:SetSize(ScrW(), bottomH)
	bottomBar:SetPos(0, ScrH())
	bottomBar:MoveTo(0, ScrH() - bottomH, 0.35, 0, 0.3)
	bottomBar.Paint = function(pnl, w, h)
		surface.SetDrawColor(SB.bar)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 50)
		surface.DrawRect(0, 0, w, 1)
	end

	local RefreshRows
	local UpdateDrawer
	local selectedPly
	local viewBtn = SB_MakeButton(bottomBar, "SPECTATORS", function() return showingSpectators end, function()
		if switchingPage then return end
		nextSpectators = not showingSpectators
		switchingPage = true
	end, function() return showingSpectators and "PLAYERS" or "SPECTATORS" end)

	local muteSpectBtn = SB_MakeButton(bottomBar, "MUTE SPECTATORS", function() return hg.mutespect end, function()
		hg.mutespect = !hg.mutespect
		ApplyScoreboardVoiceMutes()
	end)

	local muteAllBtn = SB_MakeButton(bottomBar, "MUTE ALL", function() return hg.muteall end, function()
		hg.muteall = !hg.muteall
		ApplyScoreboardVoiceMutes()
	end)

	local isSpec = lp:Team() == TEAM_SPECTATOR
	local teamBtn = SB_MakeButton(bottomBar, isSpec and "JOIN PLAYERS" or "JOIN SPECTATORS", nil, function()
		net.Start("ZB_SpecMode")
			net.WriteBool(not isSpec)
		net.SendToServer()
		SB_Close()
	end)

	-- original layout: view toggle on the left, mutes centred, team switch on the right
	bottomBar.PerformLayout = function(pnl, w, h)
		local bh = SB_Unit(36)
		local pad = SB_Unit(14)
		local y = (h - bh) * 0.5
		local viewW = SB_Unit(145)
		local teamW = SB_Unit(170)
		local muteSpectW = SB_Unit(190)
		local muteAllW = SB_Unit(130)
		local gap = SB_Unit(10)
		local muteX = math.floor((w - (muteSpectW + muteAllW + gap)) / 2)
		viewBtn:SetSize(viewW, bh)
		viewBtn:SetPos(pad, y)
		muteSpectBtn:SetSize(muteSpectW, bh)
		muteSpectBtn:SetPos(muteX, y)
		muteAllBtn:SetSize(muteAllW, bh)
		muteAllBtn:SetPos(muteX + muteSpectW + gap, y)
		teamBtn:SetSize(teamW, bh)
		teamBtn:SetPos(w - pad - teamW, y)
	end

	-- player list in the middle, between the bars
	local body = vgui.Create("DPanel", menu)
	body:SetPos(0, barH)
	body:SetSize(ScrW(), ScrH() - barH - bottomH)
	body.Paint = function() end
	body.Think = function()
		if switchingPage then
			pageAlpha = math.Approach(pageAlpha, 0, FrameTime() * 1400)
			if pageAlpha <= 0 then
				showingSpectators = nextSpectators
				selectedPly = nil
				RefreshRows()
				switchingPage = false
			end
		else
			pageAlpha = math.Approach(pageAlpha, 255, FrameTime() * 1400)
		end
		if IsValid(body.List) then body.List:SetAlpha(pageAlpha) end
		if UpdateDrawer then UpdateDrawer() end
	end
	-- clicking empty space closes the player options tab
	body.OnMousePressed = function()
		selectedPly = nil
	end

	local function RequestPlayerXP(ply)
		if not IsValid(ply) or ply.exp ~= nil then return false end
		if (ply.zcitySBXPRequested or 0) > CurTime() then return false end
		ply.zcitySBXPRequested = CurTime() + 2
		net.Start("zb_xp_get")
			net.WriteEntity(ply)
		net.SendToServer()
		return true
	end

	local column = vgui.Create("DPanel", body)
	body.List = column
	column.TitleText = ""
	column.Paint = function(pnl, w, h)
		-- title box, like the round stats labels
		local titleH = SB_Unit(34)
		draw.RoundedBox(3, 0, 0, w, titleH, SB.btn)
		surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 45)
		surface.DrawOutlinedRect(0, 0, w, titleH, 1)
		draw.SimpleText(pnl.TitleText, "ZCity_SB_Small", w / 2, titleH / 2, SB.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- column labels as a section line
		local cy = titleH + SB_Unit(22)
		local pad = SB_Unit(6)
		surface.SetFont("ZCity_SB_Tiny")
		-- line the labels up with the values in the rows (row margin + scrollbar taken into account)
		local rowL = SB_Unit(6)
		local canvas = IsValid(pnl.Scroll) and pnl.Scroll:GetCanvas()
		local rowR = (IsValid(canvas) and canvas:GetWide() or w) - SB_Unit(6)
		local nameX = rowL + SB_Unit(10) + (SB_Unit(44) - SB_Unit(14)) + SB_Unit(12)
		local roleX = rowR - SB_Unit(296)
		local xpX = rowR - SB_Unit(176)
		local pingX = rowR - SB_Unit(48)

		draw.SimpleText("NAME", "ZCity_SB_Tiny", nameX, cy, SB.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local tw = surface.GetTextSize("NAME")
		local rlw = surface.GetTextSize("ROLE")
		surface.SetDrawColor(255, 255, 255, 24)
		surface.DrawLine(nameX + tw + SB_Unit(7), math.floor(cy), roleX - rlw - SB_Unit(7), math.floor(cy))
		draw.SimpleText("ROLE", "ZCity_SB_Tiny", roleX, cy, SB.label, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText("XP", "ZCity_SB_Tiny", xpX, cy, SB.label, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText("PING", "ZCity_SB_Tiny", pingX, cy, SB.label, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	local scroll = vgui.Create("DScrollPanel", column)
	scroll:Dock(FILL)
	scroll:DockMargin(0, SB_Unit(68), 0, 0)
	scroll.Paint = function() end
	SB_StyleScrollBar(scroll)
	column.Scroll = scroll

	-- player options tab: slides out from the right edge of the list, next to the clicked row
	local rowsByPly = {}
	local drawerW = math.min(SB_Unit(250), math.floor(ScrW() * 0.18) - SB_Unit(10))
	local drawerClip = vgui.Create("DPanel", body)
	drawerClip:SetVisible(false)
	drawerClip.Paint = function() end
	drawerClip.Frac = 0
	local drawerInner

	local function BuildDrawer(ply)
		if IsValid(drawerInner) then drawerInner:Remove() end
		local sid = ply:SteamID()
		if not hg.playerInfo[sid] or not istable(hg.playerInfo[sid]) then addToPlayerInfo(ply, false, 1) end

		local inner = vgui.Create("DPanel", drawerClip)
		drawerInner = inner
		local pad = SB_Unit(8)
		local headH = SB_Unit(58)
		local bh = SB_Unit(34)
		local gap = SB_Unit(6)

		inner.Paint = function(pnl, w, h)
			draw.RoundedBoxEx(3, 0, 0, w, h, Color(22, 22, 22, 235), false, true, false, true)
			surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 60)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			surface.SetDrawColor(SB.accent.r, SB.accent.g, SB.accent.b, 210)
			surface.DrawRect(0, 0, SB_Unit(3), h)
			if not IsValid(ply) then return end
			draw.SimpleText(ply:Name(), "ZCity_SB_Row", pad + SB_Unit(6), pad + SB_Unit(12), SB.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local group = string.upper(ply:GetUserGroup() or "user")
			local gx = pad + SB_Unit(6)
			surface.SetFont("ZCity_SB_Tiny")
			local gw = surface.GetTextSize(group)
			draw.SimpleText(group, "ZCity_SB_Tiny", gx, pad + SB_Unit(34), SB_RoleColor(ply), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText("  /  " .. (ply:IsBot() and "BOT" or sid), "ZCity_SB_Tiny", gx + gw, pad + SB_Unit(34), SB.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetDrawColor(255, 255, 255, 24)
			surface.DrawLine(pad, headH, w - pad, headH)
		end

		local items = {}
		local function add(pnl) items[#items + 1] = pnl end

		add(SB_MakeButton(inner, "STEAM PROFILE", nil, function()
			if ply:IsBot() then chat.AddText(Color(255, 0, 0), "no, you can't") return end
			gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64())
		end))
		add(SB_MakeButton(inner, "ACCOUNT", nil, function()
			zb.Experience.AccountMenu(ply)
		end))
		add(SB_MakeButton(inner, "COPY STEAMID", nil, function()
			SetClipboardText(sid)
			chat.AddText(SB.textIdle, "Copied " .. ply:Name() .. "'s SteamID.")
		end))

		if ply ~= lp then
			add(SB_MakeButton(inner, "MUTE", function() return IsValid(ply) and ply:IsMuted() end, function()
				if not IsValid(ply) or hg.muteall or hg.mutespect then return end
				ply:SetMuted(not ply:IsMuted())
				if IsValid(ply.soundButton) then
					ply.soundButton:SetImage(not ply:IsMuted() and "icon16/sound.png" or "icon16/sound_mute.png")
				end
				addToPlayerInfo(ply, ply:IsMuted(), hg.playerInfo[sid][2])
			end, function() return (IsValid(ply) and ply:IsMuted()) and "UNMUTE" or "MUTE" end))

			local vol = vgui.Create("DSlider", inner)
			vol:SetLockY(0.5)
			vol:SetTrapInside(true)
			vol:SetSlideX(hg.playerInfo[sid][2] or 1)
			vol.OnValueChanged = function(self, x)
				if not IsValid(ply) then return end
				hg.playerInfo[sid][2] = x
				if not (hg.muteall or (hg.mutespect and not ply:Alive())) then
					ply:SetVoiceVolumeScale(x)
				end
				addToPlayerInfo(ply, ply:IsMuted(), x)
			end
			function vol:Paint(w, h)
				draw.RoundedBox(3, 0, 0, w, h, SB.btn)
				draw.RoundedBox(3, 0, 0, math.max(SB_Unit(6), w * self:GetSlideX()), h, Color(120, 120, 120, 170))
				surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, self:IsHovered() and 145 or 45)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				draw.SimpleText("VOLUME  " .. math.Round(100 * self:GetSlideX()) .. "%", "ZCity_SB_Tiny", w / 2, h / 2, SB.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			function vol.Knob.Paint() end
			add(vol)
		end

		if lp:IsSuperAdmin() then
			add(SB_MakeButton(inner, "SET AS TRAITOR", nil, function()
				net.Start("HMCD_SetNextTraitorRole")
					net.WriteEntity(ply)
					net.WriteString("traitor")
				net.SendToServer()
			end))
			add(SB_MakeButton(inner, "SET AS ASSISTANT", nil, function()
				net.Start("HMCD_SetNextTraitorRole")
					net.WriteEntity(ply)
					net.WriteString("assistant")
				net.SendToServer()
			end))
		end

		local y = headH + pad
		for _, pnl in ipairs(items) do
			pnl:SetPos(pad + SB_Unit(4), y)
			pnl:SetSize(drawerW - pad * 2 - SB_Unit(4), bh)
			y = y + bh + gap
		end
		local totalH = y - gap + pad
		inner:SetSize(drawerW, totalH)
		drawerClip:SetSize(drawerW, totalH)
	end

	UpdateDrawer = function()
		local row = IsValid(selectedPly) and rowsByPly[selectedPly]
		local want = IsValid(row) and not switchingPage
		if not want then selectedPly = nil end
		drawerClip.Frac = LerpFT(0.25, drawerClip.Frac, want and 1 or 0)

		if want then
			local _, ry = row:LocalToScreen(0, 0)
			local _, by = body:LocalToScreen(0, 0)
			local ty = math.Clamp(ry - by, 0, math.max(0, body:GetTall() - drawerClip:GetTall()))
			drawerClip.TargetY = ty
			drawerClip.CurY = drawerClip.CurY and LerpFT(0.3, drawerClip.CurY, ty) or ty
		elseif drawerClip.Frac < 0.01 then
			drawerClip:SetVisible(false)
			drawerClip.CurY = nil
			if IsValid(drawerInner) then drawerInner:Remove() end
			return
		end

		drawerClip:SetVisible(true)
		drawerClip:SetPos(column:GetX() + column:GetWide() + SB_Unit(4), math.Round(drawerClip.CurY or 0))
		if IsValid(drawerInner) then
			drawerInner:SetPos(math.Round(Lerp(drawerClip.Frac, -drawerW, 0)), 0)
			drawerInner:SetAlpha(255 * drawerClip.Frac)
		end
	end

	local function SelectPlayer(ply)
		if selectedPly == ply then
			selectedPly = nil
			return
		end
		selectedPly = ply
		BuildDrawer(ply)
	end

	local function AddPlayerRow(ply, spectator)
		local rowH = SB_Unit(44)
		local avaSize = rowH - SB_Unit(14)

		local row = vgui.Create("DButton", scroll)
		row:Dock(TOP)
		row:DockMargin(SB_Unit(6), 0, SB_Unit(6), SB_Unit(4))
		row:SetTall(rowH)
		row:SetText("")
		row.HoverLerp = 0

		function row:Think()
			local hovered = self:IsHovered()
			if hovered and not self.WasHovered then surface.PlaySound(SB_SOUND_HOVER) end
			self.WasHovered = hovered
			self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, hovered and 1 or 0)
		end

		local nameX = SB_Unit(10) + avaSize + SB_Unit(12)

		function row:Paint(w, h)
			if not IsValid(ply) then return end
			local selected = selectedPly == ply
			local hl = math.max(self.HoverLerp or 0, selected and 1 or 0)
			local hovered = self:IsHovered() or selected
			draw.RoundedBox(3, 0, 0, w, h, hovered and SB.btnHover or SB.btn)
			surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 30 + 100 * hl)
			surface.DrawOutlinedRect(0, 0, w, h, 1)

			-- accent strip: you, on hover / selected, or a dim one for spectators
			local strip = math.max(hl, ply == lp and 1 or 0)
			if strip > 0.01 then
				surface.SetDrawColor(SB.accent.r, SB.accent.g, SB.accent.b, 210 * strip)
				surface.DrawRect(0, 0, SB_Unit(3), h)
			elseif spectator then
				surface.SetDrawColor(120, 120, 120, 120)
				surface.DrawRect(0, 0, SB_Unit(3), h)
			end

			local nameCol = spectator and SB.textDim or (hovered and SB.white or SB.text)
			draw.SimpleText(ply:Name(), "ZCity_SB_Row", nameX, h / 2, nameCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			-- band + medal, then xp
			local band, medal = zb.Experience.GetAwards(ply)
			local icon = SB_Unit(22)
			local iconX = w - SB_Unit(176) - SB_Unit(90)
			local iconY = h / 2 - icon / 2
			if band and band.icon then
				surface.SetMaterial(band.icon)
				surface.SetDrawColor(255, 255, 255, 255)
				surface.DrawTexturedRect(iconX, iconY, icon, icon)
			end
			if medal and medal.icon then
				surface.SetMaterial(medal.icon)
				surface.SetDrawColor(255, 255, 255, 255)
				surface.DrawTexturedRect(iconX, iconY, icon, icon)
			end
			local group = string.upper(ply:GetUserGroup() or "user")
			draw.SimpleText(group, "ZCity_SB_Small", w - SB_Unit(296), h / 2, SB_RoleColor(ply), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(tostring(ply.exp or 0), "ZCity_SB_Small", w - SB_Unit(176), h / 2, SB.textIdle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(tostring(ply:Ping()), "ZCity_SB_Small", w - SB_Unit(48), h / 2, SB.textIdle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		local avatar = vgui.Create("AvatarImage", row)
		avatar:SetSize(avaSize, avaSize)
		avatar:SetPos(SB_Unit(10), math.floor((rowH - avaSize) / 2))
		avatar:SetMouseInputEnabled(false)
		avatar:SetPlayer(ply, 64)
		avatar.PaintOver = function(self, w, h)
			surface.SetDrawColor(SB.border.r, SB.border.g, SB.border.b, 60)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		local snd = vgui.Create("DImageButton", row)
		snd:Dock(RIGHT)
		snd:DockMargin(SB_Unit(6), SB_Unit(13), SB_Unit(12), SB_Unit(13))
		snd:SetWide(SB_Unit(18))
		snd:SetImage(not ply:IsMuted() and "icon16/sound.png" or "icon16/sound_mute.png")
		snd.DoClick = function(self)
			surface.PlaySound(SB_SOUND_SELECT)
			OpenPlayerSoundSettings(self, ply)
		end
		ply.soundButton = snd

		function row:DoClick()
			surface.PlaySound(SB_SOUND_SELECT)
			SelectPlayer(ply)
		end
		row.DoRightClick = row.DoClick

		rowsByPly[ply] = row
	end

	RefreshRows = function()
		if not IsValid(column) or not IsValid(scroll) then return end
		scroll:Clear()
		table.Empty(rowsByPly)
		local players = {}
		local requestedXP = false

		for _, ply in player.Iterator() do
			if not IsValid(ply) then continue end
			if roundName == "fear" and not ply:Alive() then continue end
			if disappearance and ply ~= lp then continue end
			if showingSpectators ~= (ply:Team() == TEAM_SPECTATOR) then continue end

			requestedXP = RequestPlayerXP(ply) or requestedXP
			players[#players + 1] = ply
		end

		table.sort(players, function(a, b)
			local axp = a.exp or 0
			local bxp = b.exp or 0
			if axp == bxp then return a:Name():lower() < b:Name():lower() end
			return axp > bxp
		end)

		for _, ply in ipairs(players) do
			AddPlayerRow(ply, showingSpectators)
		end

		if requestedXP then
			timer.Simple(0.35, function()
				if IsValid(scoreBoardMenu) then RefreshRows() end
			end)
		end

		column.TitleText = (showingSpectators and "SPECTATORS" or "PLAYERS") .. "  /  " .. #players
	end
	RefreshRows()

	body.PerformLayout = function(pnl, w, h)
		local cw = math.floor(w * 0.64)
		local m = SB_Unit(18)
		column:SetPos(math.floor((w - cw) / 2), m)
		column:SetSize(cw, h - m * 2)
	end

	return true
end

function GM:ScoreboardHide()
	SB_Close()
end
local AdminShowVoiceChat = CreateClientConVar("zb_admin_show_voicechat","0",false,false,"Show voicechat panels for admins",0,1)
hook.Add("PlayerStartVoice", "showVoicePanels", function(ply)
	if !IsValid(ply) then return end
	local lp = LocalPlayer()
	if (lp:IsAdmin() or (lp.CheckGroup and (lp:CheckGroup("admin") or lp:CheckGroup("superadmin")))) and AdminShowVoiceChat:GetBool() then return end

	local other_alive = (ply:Alive() and LocalPlayer() != ply) or (ply.organism and (ply.organism.otrub or (ply.organism.brain and ply.organism.brain > 0.05)))

	return other_alive or nil
end)

-- свет от молнии а саму молнию я не сделал skill issue
if CLIENT then
	net.Receive("PunishLightningEffect", function()
		local target = net.ReadEntity()
		if not IsValid(target) then return end
		local dlight = DynamicLight(target:EntIndex())
		if dlight then
			dlight.pos = target:GetPos()
			dlight.r = 126
			dlight.g = 139
			dlight.b = 212
			dlight.brightness = 1
			dlight.Decay = 1000
			dlight.Size = 500
			dlight.DieTime = CurTime() + 1
		end
	end)
end

/*  -- а кстати зачем здесь нэт, это же можно было на клиенте полностью сделать...
	if CLIENT then
		net.Receive("PluvCommand", function()
			local specialSteamID = "STEAM_0:1:81850653" 
			local playerSteamID = LocalPlayer():SteamID() 

			local imageURLs = {"https://sadsalat.github.io/salatis/music/boof.gif", "https://i.ibb.co/drt1Lks/KtvCLSs.webp", "https://media.tenor.com/kG4PmVvJuRIAAAAC/rain-world-rain-world-saint.gif"} 
			local soundURLs = {"https://sadsalat.github.io/salatis/music/sus-rock.mp3", "https://sadsalat.github.io/salatis/music/tiktok-raaaah-scream.mp3", "https://sadsalat.github.io/salatis/music/sus-rock.mp3"} 

			local chosenImage = imageURLs[math.random(#imageURLs)]
			local chosenSound = soundURLs[math.random(#soundURLs)]

			sound.PlayURL(chosenSound, "", function(station)
				if IsValid(station) then
					station:Play()
				else
					print("Unable to play the sound.")
				end
			end)

			local html = vgui.Create("HTML")
			html:OpenURL(chosenImage)
			html:SetSize(ScrW(), ScrH())
			html:Center()
			html:MakePopup()

			timer.Simple(3, function()
				if IsValid(html) then
					html:Remove()
				end
			end)
		end)
	end
*/

local lightningMaterial = Material("sprites/lgtning")

net.Receive("AnotherLightningEffect", function()
    local target = net.ReadEntity()
	if not IsValid(target) then return end
    local points = {}
    for i = 1, 27 do
        points[i] = target:GetPos() + Vector(0, 0, i * 50) + Vector(math.Rand(-20,20),math.Rand(-20,20),math.Rand(-20,20))
    end
    hook.Add( "PreDrawTranslucentRenderables", "LightningExample", function(isDrawingDepth, isDrawingSkybox)
        if isDrawingDepth or isDrawingSkybox then return end
        local uv = math.Rand(0, 1)
        render.OverrideBlend( true, BLEND_SRC_COLOR, BLEND_SRC_ALPHA, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD )
        render.SetMaterial(lightningMaterial)
        render.StartBeam(27)
        for i = 1, 27 do
            render.AddBeam(points[i], 20, uv * i, Color(255,255,255,255))
        end
        render.EndBeam()
        render.OverrideBlend( false )
    end )
    timer.Simple(0.1, function()
        hook.Remove("PreDrawTranslucentRenderables", "LightningExample")
    end)
end)

function GM:AddHint( name, delay )
	return false
end

local snakeGameOpen = false

concommand.Add("zb_snake", function() -- вот как здесь!
    if snakeGameOpen then
        print("[Snake Game] Игра уже запущена!")
        return
    end

    local frame = vgui.Create("ZFrame")
    frame:SetTitle("Snake Game")
    frame:SetSize(400, 400)
    frame:Center()
    frame:MakePopup()
    frame:SetDeleteOnClose(true)  
    snakeGameOpen = true  

    local gridSize = 20
    local gridWidth = 19  
    local gridHeight = 19  
    local snakePanel = vgui.Create("DPanel", frame)
    snakePanel:SetSize(380, 380)
    snakePanel:SetPos(10, 10)

    
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)

    local snake = {
        {x = 10, y = 10},
    }
	
    local snakeDirection = "RIGHT"
    local food = nil
    local score = 0
    local gameRunning = true

  
    local function spawnFood()
        local validPosition = false
        while not validPosition do
            local newFood = {
                x = math.random(0, gridWidth - 1), 
                y = math.random(0, gridHeight - 1)
            }
            validPosition = true

        
            for _, segment in ipairs(snake) do
                if segment.x == newFood.x and segment.y == newFood.y then
                    validPosition = false  
                    break
                end
            end

            
            if validPosition then
                food = newFood
            end
        end
    end

    
    local function drawSnake()
        surface.SetDrawColor(0, 255, 0, 255)
        for _, segment in ipairs(snake) do
            surface.DrawRect(segment.x * gridSize, segment.y * gridSize, gridSize - 1, gridSize - 1)
        end
    end

  
    local function drawFood()
        if food then
            surface.SetDrawColor(255, 0, 0, 255)
            surface.DrawRect(food.x * gridSize, food.y * gridSize, gridSize - 1, gridSize - 1)
        end
    end

   
    local function moveSnake()
        if not gameRunning then return end

        local head = table.Copy(snake[1])

        if snakeDirection == "UP" then
            head.y = head.y - 1
        elseif snakeDirection == "DOWN" then
            head.y = head.y + 1
        elseif snakeDirection == "LEFT" then
            head.x = head.x - 1
        elseif snakeDirection == "RIGHT" then
            head.x = head.x + 1
        end

        
        if head.x < 0 or head.x >= gridWidth or head.y < 0 or head.y >= gridHeight then
            gameRunning = false
        end

       
        for _, segment in ipairs(snake) do
            if segment.x == head.x and segment.y == head.y then
                gameRunning = false
            end
        end

       
        table.insert(snake, 1, head)


        if food and head.x == food.x and head.y == food.y then
            score = score + 1
            spawnFood()  
        else
            
            table.remove(snake)
        end
    end


    local function resetGame()
        snake = {{x = 10, y = 10}}
        snakeDirection = "RIGHT"
        score = 0
        gameRunning = true
        spawnFood()  
    end


    function snakePanel:Paint(w, h)
        surface.SetDrawColor(50, 50, 50, 255)
        surface.DrawRect(0, 0, w, h)

        if gameRunning then
            drawSnake()
            drawFood()
        else
            draw.SimpleText("Game Over! Press R to restart", "DermaDefault", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        draw.SimpleText("Score: " .. score, "DermaDefault", 10, 10, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end


    function frame:OnKeyCodePressed(key) -- ФУРИ МУВ теперь понятно почему лагает змейка
        if key == KEY_W and snakeDirection ~= "DOWN" then
            snakeDirection = "UP"
        elseif key == KEY_S and snakeDirection ~= "UP" then
            snakeDirection = "DOWN"
        elseif key == KEY_A and snakeDirection ~= "RIGHT" then
            snakeDirection = "LEFT"
        elseif key == KEY_D and snakeDirection ~= "LEFT" then
            snakeDirection = "RIGHT"
        elseif key == KEY_R then
            resetGame()
        end
    end


    timer.Create("SnakeGameTimer", 0.2, 0, function()
        if gameRunning then
            moveSnake()
        end
        snakePanel:InvalidateLayout(true)
    end)


    frame.OnClose = function()
        timer.Remove("SnakeGameTimer")
        snakeGameOpen = false  
        print("[Snake Game] Игра закрыта.") -- НЕ РАБОТАЕТ
    end


    resetGame()
end)

hook.Add("Player Spawn", "GuiltKnown",function(ply)
	if ply == LocalPlayer() then
		system.FlashWindow()
	end
end)

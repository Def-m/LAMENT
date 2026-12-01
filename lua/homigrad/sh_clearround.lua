-- LAMENT: end of round screen. Big "ROUND CLEAR" (sometimes "ROUND OVER") with the outcome
-- underneath, faded in like the thoughts are. The game slows down and the view zooms in while it shows.
local DURATION   = 8
local TARGET_FOV = 40
local SLOW_SCALE = 0.25
local ROUND_OVER_CHANCE = 0.3 -- chance the main text says "ROUND OVER" instead of "ROUND CLEAR"
local TYPE_SOUND = "buttons/lightswitch2.wav" -- key click played for each letter while the text types out

-- sounds slow down with everything else (lower pitch) while the screen is up. runs on both sides,
-- since sounds are played from both.
local soundSlowStart = -100
local function SoundScale()
	local e = SysTime() - soundSlowStart
	if e < 0 or e >= DURATION then return 1 end
	if e < 0.4 then return Lerp(e / 0.4, 1, SLOW_SCALE) end
	if e > DURATION - 0.6 then return Lerp((e - (DURATION - 0.6)) / 0.6, SLOW_SCALE, 1) end
	return SLOW_SCALE
end
hook.Add("EntityEmitSound", "rem_clearround_slowsounds", function(data)
	local scale = SoundScale()
	if scale >= 1 then return end
	if data.SoundName == TYPE_SOUND or string.find(data.SoundName or "", "rem_clearround", 1, true) then return end
	data.Pitch = math.Clamp(math.floor((data.Pitch or 100) * math.max(scale, 0.5)), 1, 255)
	return true
end)

if SERVER then
	util.AddNetworkString("rem_clearround")

	local startSys
	local pendingText, pendingColor


	local function TimeScaleThink()
		local e = SysTime() - (startSys or 0)
		local scale

		if e >= DURATION then
			game.SetTimeScale(1)
			hook.Remove("Think", "rem_clearround_timescale")
			return
		elseif e < 0.4 then
			-- slow down fast
			scale = Lerp(e / 0.4, 1, SLOW_SCALE)
		elseif e < DURATION - 0.6 then
			scale = SLOW_SCALE
		else
			-- everything stays slowed for the whole screen, then snaps back over the last moment
			scale = Lerp((e - (DURATION - 0.6)) / 0.6, SLOW_SCALE, 1)
		end

		game.SetTimeScale(scale)
	end

	local WHITE = Color(235, 235, 235)
	local RED = Color(220, 60, 60)
	local BLUE = Color(80, 140, 255)

	-- what a team gets called on the clear screen, from the player class most of its players have
	local CLASS_TEAM_NAMES = {
		swat = "The SWAT Team",
		police = "The Police",
		terrorist = "The Terrorists",
		combine = "The Combine",
		metrocop = "The Metrocops",
		rebel = "The Rebels",
		refuge = "The Rebels",
		bloodz = "The Bloodz",
		groove = "Grove Street",
		nationalguard = "The National Guard",
		commanderforces = "The Commander's Forces",
		arena_red = "The Red Team",
		arena_blue = "The Blue Team",
		headcrabzombie = "The Zombies",
	}

	local function TeamName(teamIndex)
		local counts, best, bestCount = {}, nil, 0
		for _, ply in player.Iterator() do
			if ply:Team() ~= teamIndex then continue end
			local class = ply.PlayerClassName
			if class and CLASS_TEAM_NAMES[class] then
				counts[class] = (counts[class] or 0) + 1
				if counts[class] > bestCount then best, bestCount = class, counts[class] end
			end
		end
		if best then return CLASS_TEAM_NAMES[best] end
		return teamIndex == 1 and "The Blue Team" or "The Red Team"
	end

	-- works out the line under ROUND CLEAR. Modes can supply their own with MODE:GetRoundEndText()
	-- returning text, color. Runs before the mode's EndRound so the round's state is still there.
	local function ResolveResult()
		local mode = CurrentRound and CurrentRound()
		if not mode then return end

		if mode.GetRoundEndText then
			local ok, text, color = pcall(mode.GetRoundEndText, mode)
			if ok and isstring(text) then return text, color end
		end

		local winner
		if mode.CheckAlivePlayers then
			local ok, alive = pcall(mode.CheckAlivePlayers, mode)
			if ok and istable(alive) then
				local _, w = zb:CheckWinner(alive)
				winner = w
			end
		end

		-- homicide: did the executioners get everyone or not
		if mode.name == "hmcd" then
			local count = 0
			for _, ply in player.Iterator() do
				if ply.isTraitor and ply:Team() ~= TEAM_SPECTATOR then count = count + 1 end
			end
			local who = count > 1 and "The Executioners have" or "The Executioner has"
			if winner == 1 then return who .. " Succeeded", RED end
			return who .. " Failed", WHITE
		end

		-- team modes: just say who won
		if winner == 0 or winner == 1 then
			local name = TeamName(winner)
			return name .. " Won The Round", winner == 1 and BLUE or RED
		end

		-- free for all: last one standing
		local last, alive = nil, 0
		for _, ply in player.Iterator() do
			if ply:Alive() and ply:Team() ~= TEAM_SPECTATOR then
				alive = alive + 1
				last = ply
			end
		end
		if alive == 1 and IsValid(last) then return last:Name() .. " Is The Last One Standing", WHITE end
		if winner == 3 or alive == 0 then return "Nobody Made It", WHITE end
	end

	hook.Add("ZB_PreEndRound", "rem_clearround_result", function()
		local ok, text, color = pcall(ResolveResult)
		pendingText = ok and text or ""
		pendingColor = ok and IsColor(color) and color or WHITE
	end)

	hook.Add("ZB_EndRound", "rem_clearround", function()
		net.Start("rem_clearround")
			net.WriteString(math.random() < ROUND_OVER_CHANCE and "ROUND OVER" or "ROUND CLEAR")
			net.WriteString(pendingText or "")
			net.WriteColor(pendingColor or WHITE, false)
		net.Broadcast()
		pendingText, pendingColor = nil, nil

		startSys = SysTime()
		soundSlowStart = startSys
		hook.Add("Think", "rem_clearround_timescale", TimeScaleThink)
	end)

	return
end

local function CreateFonts()
	-- serif title (Georgia ships with Windows)
	surface.CreateFont("Rem_ClearRound", {
		font      = "Georgia",
		size      = math.floor(ScrH() * 0.14),
		weight    = 400,
		antialias = true,
		extended  = true,
	})
	-- same look as the thoughts (BudgetLabel), a bit bigger
	surface.CreateFont("Rem_ClearRoundSub", {
		font      = "BudgetLabel",
		size      = ScreenScale(14),
		weight    = 0,
		antialias = true,
		extended  = true,
	})
end
CreateFonts()
hook.Add("OnScreenSizeChanged", "rem_clearround_fonts", CreateFonts)

local hg_fov = ConVarExists("hg_fov") and GetConVar("hg_fov")

local active   = false
local cutFired = false
local cutSoundPlayed = false
local startSys = 0
local channel  = nil
local mainText, subText, subColor = "ROUND CLEAR", "", Color(235, 235, 235)

local MAIN_LETTER = 0.05 -- seconds per letter for ROUND CLEAR / ROUND OVER
local SUB_GAP     = 0.25 -- pause between the main text finishing and the outcome starting
local SUB_LETTER  = 0.1 -- seconds per letter for the outcome line
local typedCount  = {}

-- when the text runs out it cuts off hard into VHS static/tracking until the round summary
-- (traitor screen) has faded in. VHS_MAX is the longest it runs if no summary shows up.
local VHS_MAX = 2.5
local CUT_HOLD = 1.2      -- how long the black + static plays on its own before the traitor screen comes in
local HANDOFF = 1.4       -- the static carries on over the traitor screen and fades out over this long
local HANDOFF_BLACK = 0   -- the traitor screen's black is up instantly, so the cut's black goes right away

--\\ round end sounds. Drop the files into any addon (defchudimages works) at:
--   sound/lament/roundend/start.(wav/mp3/ogg)  music under the text (lam_clear) when the screen starts
--   sound/lament/roundend/loop.(wav/mp3/ogg)   background bed while the text is up (loops)
--   sound/lament/roundend/cut.(wav/mp3/ogg)    VHS static (lam_static) when it cuts to black
-- any that are missing fall back to the old sound (start) or are just skipped (loop, cut)
local ROUNDEND_SOUNDS = {
	start = {"sound/lament/roundend/start", fallback = "sound/rem_clearround.wav", volume = 1},
	loop = {"sound/lament/roundend/loop", volume = 0.55},
	cut = {"sound/lament/roundend/cut", volume = 1},
}

local function FindSound(entry)
	for _, ext in ipairs({".wav", ".mp3", ".ogg"}) do
		if file.Exists(entry[1] .. ext, "GAME") then return entry[1] .. ext end
	end
	return entry.fallback
end

local loopChannel
local function StopChannel(chan)
	if IsValid(chan) then chan:Stop() end
end

local function PlayRoundEndSound(key, onPlay)
	local entry = ROUNDEND_SOUNDS[key]
	local path = entry and FindSound(entry)
	if not path then return end
	sound.PlayFile(path, "noblock", function(chan)
		if not IsValid(chan) then return end
		chan:SetVolume(entry.volume or 1)
		if onPlay then onPlay(chan) end
		chan:Play()
	end)
end

local function PlayClearSound()
	StopChannel(channel)
	channel = nil
	StopChannel(loopChannel)
	loopChannel = nil

	PlayRoundEndSound("start", function(chan) channel = chan end)

	local sequence = startSys
	PlayRoundEndSound("loop", function(chan)
		-- a new round end may have started while this was loading
		if sequence ~= startSys or not active then chan:Stop() return end
		chan:EnableLooping(true)
		chan:SetVolume(0)
		loopChannel = chan
	end)
end

net.Receive("rem_clearround", function()
	mainText = net.ReadString()
	subText = net.ReadString()
	subColor = net.ReadColor(false)
	if mainText == "" then mainText = "ROUND CLEAR" end

	active   = true
	cutFired = false
	cutSoundPlayed = false
	typedCount = {}
	startSys = SysTime()
	soundSlowStart = startSys
	lastTyped = 0
	PlayClearSound()
end)

local function FovFraction(e)
	if e < 0.35 then
		return math.ease.OutQuad(e / 0.35)
	elseif e < 0.7 then
		return 1
	elseif e < DURATION then
		return 1 - math.ease.InOutSine((e - 0.7) / (DURATION - 0.7))
	end
	return 0
end

hook.Add("HG_CalcView", "rem_clearround_fov", function(ply, origin, angles, fova)
	if not active then return end

	if not istable(fova) then return end

	local frac = FovFraction(SysTime() - startSys)
	if frac <= 0 then return end

	local base = hg_fov and math.Clamp(hg_fov:GetFloat(), 75, 115) or 90
	fova[1] = fova[1] + (TARGET_FOV - base) * frac
end)

hook.Add("Think", "rem_clearround_tick", function()
	if not active then return end

	local e = SysTime() - startSys

	-- the start sound (lam_clear) plays at full volume until the cut stops it dead
	if IsValid(channel) then
		channel:SetVolume(ROUNDEND_SOUNDS.start.volume)
	end

	-- the background bed fades in, then gets cut off dead with everything else
	if IsValid(loopChannel) then
		loopChannel:SetVolume(math.Clamp(e / 0.8, 0, 1) * ROUNDEND_SOUNDS.loop.volume)
	end

	if e >= DURATION then
		if IsValid(channel) then channel:Stop() channel = nil end
		if IsValid(loopChannel) then loopChannel:Stop() loopChannel = nil end
		if not cutSoundPlayed then
			cutSoundPlayed = true
			PlayRoundEndSound("cut")
		end
	end

	-- tell the traitor screen to come in once the cut has played for CUT_HOLD
	if e >= DURATION + CUT_HOLD and not cutFired then
		cutFired = true
		hook.Run("LAMENT_ClearRoundCut")
	end

	-- done once the summary is fully up, or after VHS_MAX if there's no summary
	local shown = hg.RoundSummaryShownSys
	local summaryUp = shown and shown >= startSys and SysTime() >= shown + HANDOFF
	if e >= DURATION and (summaryUp or e >= DURATION + VHS_MAX) then
		active = false
	end
end)

--\\ VHS cut

-- t: time since the cut. noiseMul / blackMul fade the static and the black out during the handoff.
local function DrawVHS(t, noiseMul, blackMul, glitch)
	local sw, sh = ScrW(), ScrH()
	-- strongest right at the cut (and at the handoff), settling into a steady fuzz
	local hit = math.max(math.Clamp(1 - t / 0.35, 0, 1), glitch or 0)
	local strength = (0.55 + hit * 0.45) * noiseMul

	-- the screen cuts to black; the tape noise plays over the black
	if blackMul > 0 then
		surface.SetDrawColor(0, 0, 0, 255 * blackMul)
		surface.DrawRect(0, 0, sw, sh)
	end
	if strength <= 0.01 then return end

	-- tracking bands rolling down the screen
	local now = SysTime()
	for i = 0, 1 do
		local bandY = ((now * (0.35 + i * 0.22) + i * 0.5) % 1.2 - 0.1) * sh
		local bandH = sh * (0.04 + i * 0.03)
		surface.SetDrawColor(255, 255, 255, 30 * strength)
		surface.DrawRect(0, bandY, sw, bandH)
		for _ = 1, 14 do
			surface.SetDrawColor(255, 255, 255, math.random(60, 160) * strength)
			surface.DrawRect(math.random(0, sw), bandY + math.random(0, bandH), math.random(10, sw * 0.2), 1)
		end
	end

	-- a burst of torn lines right at the cut
	for _ = 1, math.floor(40 * hit) do
		local c = math.random(120, 255)
		surface.SetDrawColor(c, c, c, 200 * hit * noiseMul)
		surface.DrawRect(math.random(-sw * 0.2, sw * 0.5), math.random(0, sh), math.random(sw * 0.2, sw), math.random(1, 4))
	end

	-- snow
	for _ = 1, math.floor(260 * strength) do
		local c = math.random(150, 255)
		surface.SetDrawColor(c, c, c, math.random(40, 140) * noiseMul)
		surface.DrawRect(math.random(0, sw), math.random(0, sh), math.random(1, 3), 1)
	end

	-- scanlines
	surface.SetDrawColor(0, 0, 0, 70 * noiseMul)
	for line = 0, sh, 3 do
		surface.DrawRect(0, line, sw, 1)
	end

end

local subOutline = Color(20, 20, 20)

-- types a line out letter by letter with a key click per letter, thought style:
-- colored text with a thin dark outline. key keeps each line's typing progress separate.
local function DrawTyped(key, text, font, startTime, perLetter, x, y, color, alpha)
	local t = SysTime() - startSys - startTime
	if t < 0 or text == "" then return end

	local total = utf8.len(text) or #text
	local typed = math.min(math.floor(t / perLetter) + 1, total)
	if typed > (typedCount[key] or 0) then
		typedCount[key] = typed
		local ch = utf8.sub(text, typed, typed)
		if ch ~= " " then
			local lply = LocalPlayer()
			if IsValid(lply) then lply:EmitSound(TYPE_SOUND, 75, math.random(150, 175), 0.35, CHAN_AUTO) end
		end
	end

	-- centered on the full line so it doesn't slide around while typing
	surface.SetFont(font)
	local fullW = surface.GetTextSize(text)
	subOutline.a = alpha
	draw.SimpleTextOutlined(
		utf8.sub(text, 1, typed), font, x - fullW / 2, y,
		Color(color.r, color.g, color.b, alpha),
		TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER,
		1, subOutline
	)
end

local mainColor = Color(235, 235, 235)

hook.Add("HUDPaint", "rem_clearround_hud", function()
	if not active then return end

	local e = SysTime() - startSys
	if e >= DURATION then return end -- the cut is drawn in DrawOverlay, above the traitor screen

	local alpha = 255
	local x, y = ScrW() * 0.5, ScrH() * 0.45

	DrawTyped("main", mainText, "Rem_ClearRound", 0, MAIN_LETTER, x, y, mainColor, alpha)

	local subStart = (utf8.len(mainText) or #mainText) * MAIN_LETTER + SUB_GAP
	DrawTyped("sub", subText, "Rem_ClearRoundSub", subStart, SUB_LETTER, x, y + ScrH() * 0.1, subColor, alpha)
end)

-- the cut: black + VHS static, drawn above everything so it can carry on over the traitor screen
-- as it comes in, then fade away to reveal it
hook.Add("DrawOverlay", "rem_clearround_vhs", function()
	if not active then return end
	local now = SysTime()
	local e = now - startSys
	if e < DURATION then return end

	local noiseMul, blackMul, glitch = 1, 1, 0
	local shown = hg.RoundSummaryShownSys
	if shown and shown >= startSys then
		local h = now - shown
		noiseMul = 1 - math.Clamp(h / HANDOFF, 0, 1)
		blackMul = HANDOFF_BLACK > 0 and (1 - math.Clamp(h / HANDOFF_BLACK, 0, 1)) or 0
		glitch = math.Clamp(1 - h / 0.3, 0, 1) -- a tracking jolt as the tape switches over
	else
		-- no traitor screen coming: fade out over the last half second instead
		local left = DURATION + VHS_MAX - e
		noiseMul = math.Clamp(left / 0.5, 0, 1)
		blackMul = noiseMul
	end

	DrawVHS(e - DURATION, noiseMul, blackMul, glitch)
end)

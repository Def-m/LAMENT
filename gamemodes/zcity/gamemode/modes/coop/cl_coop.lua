MODE.name = "coop"

local MODE = MODE

-- (cl_ files load before sh_coop.lua on the client, so the campaign table is looked up when used)
local function Campaign() return hg and hg.CoopCampaign end

local PendingIntro = false
local Intro = nil

net.Receive("coop_start",function()
	zb.RemoveFade()
	if hg.DynaMusic then hg.DynaMusic:Start("hl_coop") end

	-- black until the round commence screen takes over
	MODE.DynamicFadeScreenEndTime = CurTime() + 6.5
	PendingIntro = true
	Intro = nil

	-- the homicide round commence music (into the bystander reveal sound), see cl_br.lua
	if hg.LamentCommence then hg.LamentCommence.Play() end
end)

net.Receive("coop_notify", function()
	local msg = net.ReadString()
	local color = net.ReadColor(false)
	local lply = LocalPlayer()
	if IsValid(lply) and lply.Notify then
		lply:Notify(msg, nil, color)
	else
		chat.AddText(color, msg)
	end
end)

function MODE:RenderScreenspaceEffects()
	if Intro then return end
	local fade_end_time = MODE.DynamicFadeScreenEndTime or 0
	local time_diff = fade_end_time - CurTime()

	if time_diff > 0 then
		zb.RemoveFade()

		local fade = math.min(time_diff / 2.5, 1)

		surface.SetDrawColor(0, 0, 0, 255 * fade)
		surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
	end
end

--\\ round commence (LAMENT's intro screen, same as homicide / VIP)
local ROLE_TEXT = {
	Freeman = "Gordon Freeman",
	Medic = "a Medic",
	Grenadier = "a Grenadier",
	Bulldozer = "a Bulldozer",
	Rebel = "a Rebel",
	Refugee = "a Refugee",
	Combine = "the Combine",
	Metrocop = "a Metrocop",
	Zombie = "a Zombie",
}

function MODE:RoundStart()
	if IsValid(hmcdEndMenu) then
		hmcdEndMenu:Remove()
		hmcdEndMenu = nil
	end

	if not PendingIntro then return end
	PendingIntro = false

	local COOP = Campaign()
	local map = string.lower(game.GetMap())
	local index = COOP and COOP.ChapterIndex(map)
	local chapterStart = index and COOP.ChapterStartMap(index) == map
	Intro = {start = CurTime(), duration = chapterStart and 8 or 5, index = index, map = map}
end

local function IntroInfo()
	local lply = LocalPlayer()
	local COOP = Campaign()
	local roleName = (lply.role and lply.role.name) or "Rebel"
	local roleColor = (lply.role and lply.role.color) or Color(255, 155, 0)
	local isFreeman = lply.PlayerClassName == "Gordon" or roleName == "Freeman"

	local extra = {}
	local chapter = COOP and COOP.Chapters[Intro.index or 0]
	if chapter then
		local position
		for i, m in ipairs(chapter.maps) do
			if m == Intro.map then position = i break end
		end
		if position then
			extra[#extra + 1] = {text = "Map " .. position .. " of " .. #chapter.maps .. "  ·  " .. Intro.map, color = Color(170, 170, 170)}
		end
	end

	return {
		key = Intro.start,
		startTime = Intro.start,
		duration = Intro.duration,
		mode = "HALF-LIFE 2 CO-OP",
		submode = (COOP and Intro.index) and COOP.ChapterLongTitle(Intro.index) or Intro.map,
		role = ROLE_TEXT[roleName] or ("a " .. roleName),
		roleColor = roleColor,
		extra = extra,
		objective = isFreeman and "Lead the resistance to the end of the map." or "Stay with Freeman and get everyone to the end of the map.",
		pose = isFreeman and "salute" or (roleName == "Refugee" and "idle" or "armed"),
		roleKind = "victim",
		sound = hg.LamentCommence and hg.LamentCommence.RevealSound() or nil,
	}
end

--\\ HUD
local function HUDFonts()
	local font = "Bahnschrift"
	surface.CreateFont("Coop_HUD_Big", {font = font, size = ScreenScale(13), weight = 500, antialias = true})
	surface.CreateFont("Coop_HUD", {font = font, size = ScreenScale(8), weight = 500, antialias = true})
	surface.CreateFont("Coop_HUD_Small", {font = font, size = ScreenScale(6), weight = 500, antialias = true})
end
HUDFonts()
hook.Add("OnScreenSizeChanged", "Coop_HUDFonts", HUDFonts)

local outline = Color(0, 0, 0, 220)
local function Text(text, font, x, y, color, alignY)
	draw.SimpleTextOutlined(text, font, x, y, color or color_white, TEXT_ALIGN_CENTER, alignY or TEXT_ALIGN_TOP, 1, outline)
end

function MODE:HUDPaint()
	local lply = LocalPlayer()

	-- waiting for everyone to load in after a map change
	local startTimer = GetGlobalVar("coop_first_round_timer", 0)
	if startTimer > CurTime() and zb.ROUND_STATE ~= 1 then
		local x, y = ScrW() * 0.5, ScreenScale(10)
		Text("WAITING FOR PLAYERS TO LOAD IN", "Coop_HUD", x, y, Color(0, 162, 255))
		Text(string.FormattedTime(startTimer - CurTime(), "%02i:%02i"), "Coop_HUD_Big", x, y + ScreenScale(10), color_white)
		local loaded, expected = GetGlobalInt("coop_loaded", 0), GetGlobalInt("coop_expected", 0)
		if expected > 0 then
			Text(loaded .. " / " .. expected .. " ready", "Coop_HUD_Small", x, y + ScreenScale(26), Color(190, 190, 190))
		end
	end

	if Intro then
		local t = CurTime() - Intro.start
		if t > Intro.duration + 1 then
			Intro = nil
			if hg.LamentCommence then hg.LamentCommence.Stop() end
		elseif lply:Alive() and hg.RoundIntro and hg.RoundIntro.Sync then
			if hg.LamentCommence then hg.LamentCommence.SetVolume(math.Clamp((Intro.duration - t) / 1.5, 0, 1)) end
			zb.RemoveFade()
			hg.RoundIntro.Sync(IntroInfo())
			return
		end
	end
end

--\\ end of chapter vote
local Vote = nil

local function U(n) return math.floor(n * ScrH() / 1080 + 0.5) end

local C = {
	bg = Color(12, 12, 14, 245),
	card = Color(30, 30, 33, 235),
	cardHover = Color(46, 46, 51, 245),
	red = Color(200, 30, 36),
	orange = Color(255, 150, 30),
	text = Color(236, 236, 236),
	dim = Color(150, 150, 154),
	silver = Color(215, 215, 220),
	badge = Color(8, 8, 9, 235),
}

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

local function Wrap(text, font, maxw)
	surface.SetFont(font)
	local lines, line = {}, ""
	for word in string.gmatch(text, "%S+") do
		local try = line == "" and word or (line .. " " .. word)
		if surface.GetTextSize(try) <= maxw then
			line = try
		else
			if line ~= "" then lines[#lines + 1] = line end
			line = word
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local voteCD = 0
local function CastVote(choice)
	if not Vote or Vote.result or Vote.myChoice == choice or voteCD > CurTime() then return end
	voteCD = CurTime() + 0.3
	Vote.myChoice = choice
	net.Start("coop_chapter_ballot")
		net.WriteUInt(choice, 2)
	net.SendToServer()
	surface.PlaySound("garrysmod/ui_click.wav")
end

local function CloseVote()
	if Vote and IsValid(Vote.frame) then Vote.frame:Remove() end
	Vote = nil
end

local function FontOK(name)
	surface.SetFont(name)
	return select(1, surface.GetTextSize("A")) > 0
end

local function BuildVote()
	if not Vote then return end
	if IsValid(Vote.frame) then Vote.frame:Remove() end

	local COOP = Campaign()
	local fontLabel = FontOK("ChudMV_Label") and "ChudMV_Label" or "Coop_HUD_Small"
	local fontTitle = FontOK("ChudMV_Title") and "ChudMV_Title" or "Coop_HUD"
	local fontBig = FontOK("ChudMV_Spot") and "ChudMV_Spot" or "Coop_HUD_Big"
	local fontSmall = FontOK("ChudMV_Small") and "ChudMV_Small" or "Coop_HUD_Small"
	local fontPct = FontOK("ChudMV_Pct") and "ChudMV_Pct" or "Coop_HUD"
	local fontNum = FontOK("ChudMV_Num") and "ChudMV_Num" or "Coop_HUD_Small"

	local W = math.min(U(820), ScrW() - U(40))
	local H = U(380)
	local f = vgui.Create("EditablePanel")
	f:SetSize(W, H)
	f:Center()
	f:MakePopup()
	f:SetKeyboardInputEnabled(false)
	f:SetAlpha(0)
	f:AlphaTo(255, 0.25)
	Vote.frame = f

	local pad = U(22)
	local fromTitle = COOP and COOP.ChapterLongTitle(Vote.from) or ""
	local nextChapter = COOP and COOP.Chapters[Vote.to] or nil

	f.Paint = function(s, w, h)
		if hg and hg.DrawBlur then hg.DrawBlur(s, 4) end
		surface.SetDrawColor(C.bg)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(255, 255, 255, 22)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		surface.SetDrawColor(C.orange)
		surface.DrawRect(0, 0, w, U(3))

		draw.SimpleText("CHAPTER COMPLETE", fontLabel, pad, pad + U(8), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(fromTitle, fontTitle, pad, pad + U(34), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local voted = (Vote.goOn or 0) + (Vote.quit or 0)
		local sub = voted .. "/" .. math.max(Vote.players or 0, voted) .. " voted  ·  click or press 1 / 2  ·  a tie keeps going"
		if Vote.result == COOP_VOTE_CONTINUE then sub = "Continuing to the next chapter..." end
		if Vote.result == COOP_VOTE_QUIT then sub = "Saved. Pick a Z-City map next..." end
		draw.SimpleText(sub, fontSmall, pad, pad + U(60), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local left = math.max(0, (Vote.endTime or 0) - CurTime())
		local frac = Vote.result and 0 or math.Clamp(left / math.max(Vote.duration or 1, 1), 0, 1)
		local cr = U(30)
		local cx, cy = w - pad - cr, pad + U(32)
		Ring(cx, cy, cr, U(4), 1, Color(255, 255, 255, 18))
		Ring(cx, cy, cr, U(4), frac, left <= 5 and C.red or C.silver)
		draw.SimpleText(Vote.result and "-" or tostring(math.ceil(left)), fontPct, cx, cy, left <= 5 and C.red or C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local cardY = pad + U(90)
	local cardW = math.floor((W - pad * 2 - U(14)) / 2)
	local cardH = H - cardY - pad

	local function Card(x, choice, key, label, title, desc)
		local b = vgui.Create("DButton", f)
		b:SetText("")
		b:SetPos(x, cardY)
		b:SetSize(cardW, cardH)
		b.DoClick = function() CastVote(choice) end
		b.Paint = function(s, w, h)
			local hov = s:IsHovered() and not Vote.result
			s.hf = Lerp(FrameTime() * 12, s.hf or 0, hov and 1 or 0)
			local bg = C.card
			surface.SetDrawColor(Lerp(s.hf, bg.r, C.cardHover.r), Lerp(s.hf, bg.g, C.cardHover.g), Lerp(s.hf, bg.b, C.cardHover.b), bg.a)
			surface.DrawRect(0, 0, w, h)

			local count = choice == COOP_VOTE_QUIT and (Vote.quit or 0) or (Vote.goOn or 0)
			local total = (Vote.goOn or 0) + (Vote.quit or 0)
			s.bar = Lerp(FrameTime() * 7, s.bar or 0, total > 0 and count / total or 0)
			surface.SetDrawColor(255, 255, 255, 16)
			surface.DrawRect(0, h - U(44), w * s.bar, U(44))

			local mine = Vote.myChoice == choice
			surface.SetDrawColor(mine and C.red or Color(255, 255, 255, 25))
			surface.DrawRect(0, 0, U(3), h)

			local bs = U(22)
			surface.SetDrawColor(C.badge)
			surface.DrawRect(U(14), U(14), bs, bs)
			draw.SimpleText(key, fontNum, U(14) + bs / 2, U(14) + bs / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(label, fontLabel, U(14) + bs + U(10), U(14) + bs / 2, choice == COOP_VOTE_CONTINUE and C.orange or C.silver, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			draw.SimpleText(title, fontBig, U(16), U(70), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local ly = U(98)
			for _, line in ipairs(Wrap(desc, fontSmall, w - U(32))) do
				draw.SimpleText(line, fontSmall, U(16), ly, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				ly = ly + U(18)
			end

			local pct = total > 0 and math.Round(count / total * 100) or 0
			draw.SimpleText(pct .. "%", fontPct, w - U(16), h - U(22), C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(count == 1 and "1 vote" or (count .. " votes"), fontSmall, U(16), h - U(22), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			if Vote.result == choice then
				surface.SetDrawColor(255, 255, 255, 150 + math.sin(CurTime() * 6) * 100)
				surface.DrawOutlinedRect(0, 0, w, h, 2)
			elseif hov then
				surface.SetDrawColor(255, 255, 255, 70 * s.hf)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
			end
			if Vote.result and Vote.result ~= choice then
				surface.SetDrawColor(6, 6, 7, 190)
				surface.DrawRect(0, 0, w, h)
			end
			return true
		end
		return b
	end

	local nextTitle = nextChapter and (nextChapter.game == (COOP.Chapters[Vote.from] or {}).game and ("Chapter " .. nextChapter.number .. ": " .. nextChapter.name) or (nextChapter.game .. ": " .. nextChapter.name)) or Vote.dest
	Card(pad, COOP_VOTE_CONTINUE, "1", "CONTINUE", nextTitle, "Keep going straight into the next chapter (" .. (Vote.dest or "") .. "). Everyone keeps the gear they finished with.")
	Card(pad + cardW + U(14), COOP_VOTE_QUIT, "2", "SAVE & QUIT", "Back to Z-City", "The campaign and everyone's gear are saved. Pick it back up any time from the FEATURED row of the map vote.")
end

net.Receive("coop_chapter_vote", function()
	CloseVote()
	Vote = {
		dest = net.ReadString(),
		from = net.ReadUInt(8),
		to = net.ReadUInt(8),
		endTime = net.ReadFloat(),
		duration = net.ReadFloat(),
		goOn = 0,
		quit = 0,
		players = 0,
		pending = true,
	}
	system.FlashWindow()
	surface.PlaySound("buttons/blip1.wav")
end)

net.Receive("coop_chapter_tally", function()
	if not Vote then return end
	Vote.goOn = net.ReadUInt(8)
	Vote.quit = net.ReadUInt(8)
	Vote.players = net.ReadUInt(8)
end)

net.Receive("coop_chapter_result", function()
	if not Vote then return end
	Vote.result = net.ReadUInt(2)
	if Vote.pending then
		Vote.pending = false
		BuildVote()
	end
	surface.PlaySound("buttons/blip1.wav")
	timer.Create("Coop_CloseChapterVote", 4.5, 1, CloseVote)
end)

-- the vote waits for the round summary (MVP screen) to go away, and takes 1 / 2 from the keyboard
local keyWas = {}
local function JustPressed(key)
	local down = input.IsKeyDown(key)
	local was = keyWas[key]
	keyWas[key] = down
	return down and not was
end

hook.Add("Think", "Coop_ChapterVote", function()
	if not Vote then return end
	if Vote.pending then
		if hg.RoundSummaryIsActive and hg.RoundSummaryIsActive() then return end
		Vote.pending = false
		BuildVote()
	end

	local one, two = JustPressed(KEY_1), JustPressed(KEY_2)
	if gui.IsGameUIVisible() or gui.IsConsoleVisible() or IsValid(vgui.GetKeyboardFocus()) then return end
	if one then CastVote(COOP_VOTE_CONTINUE) end
	if two then CastVote(COOP_VOTE_QUIT) end
end)

hook.Add("PlayerBindPress", "Coop_ChapterVoteKeys", function(ply, bind, pressed)
	if Vote and not Vote.pending and not Vote.result and (bind:find("^slot1") or bind:find("^slot2")) then return true end
end)

-- old co-op end of round player list (replaced by LAMENT's round summary)
if IsValid(hmcdEndMenu) then
    hmcdEndMenu:Remove()
    hmcdEndMenu = nil
end

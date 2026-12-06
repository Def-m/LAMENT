-- LAMENT: minimalist stamina bar
-- Thin bar at the bottom centre. Only shows while stamina is below full
-- (draining, sitting under 100%, or refilling) and fades out once it's full again.
if SERVER then return end

local BAR = {
	track = Color(14, 14, 14, 170),
	fill  = Color(225, 225, 225),
	ghost = Color(150, 150, 150),
	low   = Color(200, 70, 60),
	edge  = Color(180, 180, 180, 40),
}
local LOW_FRAC = 0.2       -- below this the bar tints red
local HIDE_DELAY = 0.6     -- seconds to stay visible after hitting full

local alpha = 0
local shown = 0            -- smoothed fill
local ghost = 0            -- lagging bar that shows what was just drained
local fullSince = 0

-- stamina only reaches the client in network ticks, so between updates we keep moving
-- the value at the rate it was last changing (extrapolation), then ease onto the next update
local lastRaw, lastRawTime = nil, 0
local rate = 0             -- fraction per second, smoothed
local predicted = 1
-- on a dedicated server stamina only arrives about once a second, so keep guessing that long
local MAX_EXTRAPOLATE = 1.4 -- stop guessing if no update for this long

local shownVel = 0         -- speed of the displayed fill (for the spring)
local SMOOTH_DOWN = 0.38   -- seconds-ish to settle when stamina drops (slide, don't snap)
local SMOOTH_UP = 0.28     -- seconds-ish to settle when stamina refills

-- critically damped spring: eases in and out with no overshoot
local function SmoothDamp(cur, target, vel, smoothTime, dt)
	smoothTime = math.max(0.0001, smoothTime)
	local omega = 2 / smoothTime
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local change = cur - target
	local temp = (vel + omega * change) * dt
	vel = (vel - omega * temp) * decay
	return target + (change + temp) * decay, vel
end

local function Unit(n)
	return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
end

hook.Add("HUDPaint", "LAMENT_StaminaBar", function()
	local ply = LocalPlayer()
	-- stamina comes from the server as its own networked value (sv_lament_staminabar.lua), which
	-- works on dedicated servers; the organism table is only a fallback if that isn't there yet
	local raw
	if IsValid(ply) and ply:Alive() then
		local synced = ply:GetNW2Float("lament_stamina", -1)
		if synced >= 0 then
			raw = math.Clamp(synced, 0, 1)
		else
			local org = ply.new_organism or ply.organism
			local st = org and org.stamina
			if st and st[1] and (st.max or st.range) then
				raw = math.Clamp(st[1] / math.max(st.max or st.range, 1), 0, 1)
			end
		end
	end
	local frac, visible = 1, false

	if raw then
		local now = CurTime()

		if lastRaw == nil then
			lastRaw, lastRawTime, predicted, rate = raw, now, raw, 0
		elseif raw ~= lastRaw then
			local dt = math.max(now - lastRawTime, 0.01)
			local newRate = (raw - lastRaw) / dt
			-- a sign flip (started/stopped running) takes over immediately
			rate = Lerp(0.4, rate, newRate)
			lastRaw, lastRawTime = raw, now
		end

		local since = now - lastRawTime
		if since < MAX_EXTRAPOLATE then
			predicted = predicted + rate * FrameTime()
		else
			rate = Lerp(math.min(FrameTime() * 4, 1), rate, 0)
			predicted = Lerp(math.min(FrameTime() * 3, 1), predicted, raw)
		end
		-- never run too far ahead of the last real value
		-- keep the guess near the real value, but drift back softly instead of clamping hard
		local lo, hi = math.max(raw - 0.15, 0), math.min(raw + 0.15, 1)
		if predicted < lo then predicted = Lerp(math.min(FrameTime() * 6, 1), predicted, lo)
		elseif predicted > hi then predicted = Lerp(math.min(FrameTime() * 6, 1), predicted, hi) end
		if raw >= 0.999 then predicted = math.max(predicted, raw) end
		frac = predicted

		if raw < 0.995 then
			visible = true
			fullSince = CurTime()
		elseif CurTime() - fullSince < HIDE_DELAY then
			visible = true
		end
	end

	local ft = FrameTime()
	alpha = math.Approach(alpha, visible and 1 or 0, ft * (visible and 6 or 3))
	if alpha <= 0 then
		shown, ghost, shownVel = frac, frac, 0
		if not visible then lastRaw = nil end
		return
	end

	shown, shownVel = SmoothDamp(shown, frac, shownVel, frac < shown and SMOOTH_DOWN or SMOOTH_UP, ft)
	shown = math.Clamp(shown, 0, 1)
	if shown >= ghost then
		ghost = shown
	else
		ghost = Lerp(math.min(ft * 1.5, 1), ghost, shown)
	end

	local w, h = math.floor(ScrW() * 0.16), math.max(Unit(4), 2)
	local x, y = math.floor(ScrW() / 2 - w / 2), ScrH() - Unit(34)

	local fillCol = BAR.fill
	if frac < LOW_FRAC then
		local t = 1 - frac / LOW_FRAC
		fillCol = Color(Lerp(t, BAR.fill.r, BAR.low.r), Lerp(t, BAR.fill.g, BAR.low.g), Lerp(t, BAR.fill.b, BAR.low.b))
	end

	surface.SetDrawColor(BAR.track.r, BAR.track.g, BAR.track.b, BAR.track.a * alpha)
	surface.DrawRect(x, y, w, h)
	if ghost > shown then
		surface.SetDrawColor(BAR.ghost.r, BAR.ghost.g, BAR.ghost.b, 120 * alpha)
		surface.DrawRect(x, y, math.floor(w * ghost), h)
	end
	local fillW = w * shown
	local whole = math.floor(fillW)
	surface.SetDrawColor(fillCol.r, fillCol.g, fillCol.b, 230 * alpha)
	surface.DrawRect(x, y, whole, h)
	-- partial last pixel, faded by how much of it is covered
	local part = fillW - whole
	if part > 0.01 and whole < w then
		surface.SetDrawColor(fillCol.r, fillCol.g, fillCol.b, 230 * alpha * part)
		surface.DrawRect(x + whole, y, 1, h)
	end
	surface.SetDrawColor(BAR.edge.r, BAR.edge.g, BAR.edge.b, BAR.edge.a * alpha)
	surface.DrawOutlinedRect(x - 1, y - 1, w + 2, h + 2, 1)
end)

-- lament_stamina_debug: prints what the bar sees, to find out why it isn't showing
concommand.Add("lament_stamina_debug", function()
	local ply = LocalPlayer()
	local org = IsValid(ply) and (ply.new_organism or ply.organism)
	local st = org and org.stamina
	print("[LAMENT stamina bar] file loaded: yes")
	print("  hook registered:", hook.GetTable().HUDPaint and hook.GetTable().HUDPaint.LAMENT_StaminaBar ~= nil)
	print("  alive:", IsValid(ply) and ply:Alive())
	print("  synced value (lament_stamina, -1 = server file not running):", IsValid(ply) and ply:GetNW2Float("lament_stamina", -1))
	print("  organism stamina:", st and st[1], "max:", st and (st.max or st.range))
	print("  bar alpha now:", alpha)
end)

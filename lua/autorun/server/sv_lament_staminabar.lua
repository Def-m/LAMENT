-- LAMENT: stamina for the stamina bar (cl_lament_staminabar.lua)
-- The client normally gets stamina inside the big organism net message, but on a dedicated
-- server that message can arrive late, rarely, or not at all (hg_unreliable_nets, size), so the
-- bar never moved. This sends just the stamina fraction (0-1) on its own as a networked var.
if CLIENT then return end

local SEND_INTERVAL = 0.1 -- seconds between checks
local MIN_CHANGE = 0.004  -- don't resend tiny changes
local nextSend = 0

hook.Add("Think", "LAMENT_StaminaBarSync", function()
	local now = CurTime()
	if now < nextSend then return end
	nextSend = now + SEND_INTERVAL

	for _, ply in player.Iterator() do
		local st = ply:Alive() and ply.organism and ply.organism.stamina
		local frac = 1
		if st and st[1] and (st.max or st.range) then
			frac = math.Clamp(st[1] / math.max(st.max or st.range, 1), 0, 1)
		end
		local last = ply:GetNW2Float("lament_stamina", -1)
		if math.abs(last - frac) >= MIN_CHANGE or (frac >= 1 and last < 1) or (frac <= 0 and last > 0) then
			ply:SetNW2Float("lament_stamina", frac)
		end
	end
end)

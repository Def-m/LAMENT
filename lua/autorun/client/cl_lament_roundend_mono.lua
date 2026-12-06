-- LAMENT: everything goes monochrome while the round is ending (zb.ROUND_STATE == 3)
-- Fades the colour out when the round ends and back in when the next round starts.
-- Only the 3D world is affected: HUD, UI text and menus are drawn after it and keep their colour.
if SERVER then return end

local MONO_IN   = 0.45  -- seconds for the monochrome to set in at round end
local MONO_OUT  = 0.8   -- seconds for the colour to come back next round

local mono = 0         -- 0 = normal colour, 1 = fully monochrome

local function Ending()
	return zb and zb.ROUND_STATE == 3
end

local tab = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

local function Apply(amount)
	local m = math.ease and math.ease.InOutSine(amount) or amount
	tab["$pp_colour_colour"] = 1 - m
	tab["$pp_colour_contrast"] = 1 + 0.06 * m
	tab["$pp_colour_brightness"] = -0.02 * m
	DrawColorModify(tab)
end

hook.Add("Think", "LAMENT_RoundEndMono", function()
	local ft = FrameTime()
	if Ending() then
		mono = math.min(mono + ft / MONO_IN, 1)
	else
		mono = math.max(mono - ft / MONO_OUT, 0)
	end
end)

-- world
hook.Add("RenderScreenspaceEffects", "LAMENT_RoundEndMono", function()
	if mono <= 0 then return end
	Apply(mono)
end)

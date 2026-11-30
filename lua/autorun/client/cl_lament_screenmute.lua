-- keeps the game world silent while the round's full-screen sequences are up:
--   round commence / role reveal (and its white flash), the ROUND CLEAR screen, the traitor
--   reveal and the MVP round summary.
-- only sounds coming from the world (gunshots, footsteps, doors, props...) are blocked. the screens'
-- own music and stings still play: they're file channels / UI sounds, which this never touches.
--
-- other screens can join in with:
--   hook.Add("LAMENT_ShouldMuteWorld", "my_screen", function() if myScreenIsUp then return true end end)

local function ScreenUp()
	local RI = hg and hg.RoundIntro
	if RI and ((RI.IsActive and RI.IsActive()) or RI.WakeStart) then return true end
	if hg and hg.RoundSummaryIsActive and hg.RoundSummaryIsActive() then return true end
	if hook.Run("LAMENT_ShouldMuteWorld") then return true end
	return false
end

hook.Add("EntityEmitSound", "LAMENT_ScreenMute", function(data)
	if not ScreenUp() then return end
	-- the role reveal sting is emitted on you (CHAN_STATIC, sound level 0): let it through
	local lp = LocalPlayer()
	if IsValid(lp) and data.Entity == lp and data.Channel == CHAN_STATIC and (data.SoundLevel or 75) == 0 then return end
	return false
end)

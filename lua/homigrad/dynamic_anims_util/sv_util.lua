--

util.AddNetworkString("DynamicAnims_SendGesture")

local PLAYER = FindMetaTable("Player")
function PLAYER:PlayCustomAnims(anim, autoStop, speed, needForceLook, autostopAdjust, tSvCallbacks)
	self:SetNWString("hg_CustomAnim", anim)
	self:SetNWFloat("hg_CustomAnimDelay", speed or select(2, self:LookupSequence(anim)))
	self:SetNWFloat("hg_CustomAnimStartTime", CurTime())
	self:SetNWBool("hg_NeedAutoStop", autoStop)
	self:SetNWFloat("hg_AutoStopAdjust", autostopAdjust or 0)
	self:SetCycle(0)
	self:DoAnimationEvent(0)

	self.CustomAnimCallbacks = tSvCallbacks or nil
	self.CustomAnimFired = {}

    if needForceLook then
        local ang = self:EyeAngles()
        ang[1] = 0
        self:SetVelocity(ang:Forward() * 15)
    end

	return select(2, self:LookupSequence(anim))
end

hook.Add("PlayerDeath", "StopWhenDieCustomAnim", function(ply)
	ply:PlayCustomAnims("")
end)

hook.Add("CalcMainActivity", "CustomAnim_Activity", function(ply, vel)
	local str = ply:GetNWString("hg_CustomAnim", "")
	local num = ply:GetNWFloat("hg_CustomAnimDelay")
	local st = ply:GetNWFloat("hg_CustomAnimStartTime")
	local needAutoStop = ply:GetNWBool("hg_NeedAutoStop", false)
	local autostopAdjust = ply:GetNWFloat("hg_AutoStopAdjust", 0)

	if str ~= nil and str ~= "" then
		local progress = (CurTime() - st) / num
		ply:SetCycle(progress)
		-- fire every callback whose time has passed, in order, even if this update skipped
		-- over its exact moment (fast animations used to miss them)
		local callbacks = ply.CustomAnimCallbacks
		if callbacks then
			ply.CustomAnimFired = ply.CustomAnimFired or {}
			local due = {}
			for t in pairs(callbacks) do
				if progress >= t and not ply.CustomAnimFired[t] then due[#due + 1] = t end
			end
			table.sort(due)
			for _, t in ipairs(due) do
				if ply.CustomAnimCallbacks ~= callbacks then break end -- a callback stopped / replaced the anim
				ply.CustomAnimFired[t] = true
				callbacks[t](ply)
			end
		end

		if needAutoStop and st + (num - autostopAdjust) < CurTime() then
			ply:PlayCustomAnims("")
		end

		return -1, ply:LookupSequence(str)
	end
end)

-- PlayAnimAsGesture
-- https://gmodwiki.com/Player:AddVCDSequenceToGestureSlot
-- https://gmodwiki.com/Entity:SetLayerBlendIn
function PLAYER:PlayCustomAnimAsGesture(anim, weight, anim_time, start_time, autokill)
	local AnimID, AnimDuration = self:LookupSequence(anim)
	anim_time = anim_time or AnimDuration

	if !AnimID then ErrorNoHalt("[Dynamic Anim] No sequence!\n") return end

	self:AnimResetGestureSlot(GESTURE_SLOT_CUSTOM)
	self:AddVCDSequenceToGestureSlot(GESTURE_SLOT_CUSTOM, AnimID, start_time or 0, autokill)
	self:AnimSetGestureWeight(GESTURE_SLOT_CUSTOM, weight or 1)

	net.Start("DynamicAnims_SendGesture")
		net.WriteEntity(self)
		net.WriteInt(AnimID, 16)
		net.WriteFloat(weight or 1)
		net.WriteFloat(CurTime())
		net.WriteFloat(start_time or 0)
		net.WriteFloat(anim_time)
		net.WriteFloat(AnimDuration)
		net.WriteBool(autokill or false)
	net.SendPVS(self:GetPos())
end
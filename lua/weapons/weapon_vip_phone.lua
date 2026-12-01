-- LAMENT: the VIP's phone for VIP Escort. Uses the IED's detonator phone.
if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_tpik_base"
SWEP.PrintName = "VIP Phone"
SWEP.Instructions = "Hold the phone out and follow the beeps: faster means closer to a signal. Once you have signal, press LMB to call the evac and stay there until the call goes through."
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.AdminOnly = true
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "normal"
-- same icon as the traitor Trap Activator
SWEP.WepSelectIcon2 = Material("vgui/weapon_cof_mobile.png")
SWEP.WepSelectIcon = "vgui/weapon_cof_mobile.png"
SWEP.IconOverride = "vgui/weapon_cof_mobile.png"
SWEP.BounceWeaponIcon = false

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 4
SWEP.SlotPos = 2
SWEP.WorkWithFake = true
SWEP.ViewModel = ""
SWEP.WorldModel = "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl"
SWEP.WorldModelReal = "models/weapons/v_ied_ins.mdl"
SWEP.WorldModelExchange = false
SWEP.setlh = false
SWEP.setrh = true
SWEP.HoldPos = Vector(2, 0.2, -1.5)
SWEP.HoldAng = Angle(0, 0, 0)

-- the call uses the IED's phone animation in two halves: raise it to the ear and hold it there
-- for the whole call, then lower it once the call is over.
SWEP.CallHoldCycle = 0.5  -- how far into the phone animation the phone is at the ear
SWEP.CallRaiseTime = 0.6
SWEP.CallLowerTime = 0.6

SWEP.AnimList = {
	["det_draw"] = {"det_draw", 1, false, false, function(self)
		self:PlayAnim("det_idle")
	end},
	["det_idle"] = {"det_idle", 1, true},
	["call_raise"] = {"det_detonate", 0.6, false},
	["call_lower"] = {"det_detonate", 0.6, false, false, function(self)
		self:PlayAnim("det_idle")
	end},
}



if CLIENT then
	local hiddenBoneScale = Vector(0.0001, 0.0001, 0.0001)
	local visibleBoneScale = Vector(1, 1, 1)
	-- the IED viewmodel has the bomb and the phone in one model, only the phone is shown
	local bombBones = {
		"INSEXP",
		"INS_EXP_Wire_A_0",
		"INS_EXP_Wire_A_01",
		"INS_EXP_Wire_A_02",
		"INS_EXP_Wire_A_03",
		"INS_EXP_Wire_A_04",
		"INS_EXP_Wire_A_05",
		"INS_EXP_Wire_B_02",
		"INS_EXP_Wire_B_03",
		"INS_EXP_Wire_B_04"
	}

	function SWEP:SetHandPos()
		local ply = self:GetOwner()
		local model = self:GetWM()
		if not IsValid(ply) or not IsValid(model) then return end
		if not ply.shouldTransmit or ply.NotSeen then return end

		local ent = hg.GetCurrentCharacter(ply)
		if not IsValid(ent) then return end

		self.rhandik = self.setrh
		self.lhandik = false

		local canUseRight = self.rhandik and hg.CanUseRightHand(ply)
		local rightBones = hg.TPIKBonesRHDict

		for _, boneName in ipairs(bombBones) do
			local bone = model:LookupBone(boneName)
			if bone then model:ManipulateBoneScale(bone, hiddenBoneScale) end
		end

		local detonatorBone = model:LookupBone("INS_DET")
		if detonatorBone then model:ManipulateBoneScale(detonatorBone, visibleBoneScale) end

		if not canUseRight then return end
		for modelBone = 0, model:GetBoneCount() - 1 do
			local playerBoneName = rightBones[model:GetBoneName(modelBone)]
			if not playerBoneName then continue end

			local modelMatrix = model:GetBoneMatrix(modelBone)
			local playerBone = ent:LookupBone(playerBoneName)
			if not modelMatrix or not playerBone then continue end

			ent:SetBoneMatrix(playerBone, modelMatrix)
		end
	end

	function SWEP:PrimaryAttack()
	end
end

function SWEP:CreateFake() end

function SWEP:InitAdd()
	self:PlayAnim("det_idle")
end

function SWEP:Deploy()
	self:SetHold(self.HoldType)
	if self.InCall then
		self:PlayAnim("call_raise", self.CallRaiseTime, false, nil, false, nil, 0, self.CallHoldCycle)
	else
		self:PlayAnim("det_draw")
	end
	return true
end

function SWEP:SecondaryAttack()
end

if SERVER then
	function SWEP:PrimaryAttack()
		if self.InCall or (self.NextCall or 0) > CurTime() then return end
		self.NextCall = CurTime() + 1

		-- only bring the phone up if the call actually goes through
		local mode = CurrentRound and CurrentRound()
		if not (mode and mode.name == "vip" and mode.TryStartCall) then return end
		if not mode:TryStartCall(self:GetOwner(), self) then return end

		self.InCall = true
		self:EmitSound("buttons/blip1.wav", 60, 110)
		self:PlayAnim("call_raise", self.CallRaiseTime, false, nil, false, nil, 0, self.CallHoldCycle)
	end

	-- called by the mode when the call goes through or drops
	function SWEP:EndCallAnim()
		if not self.InCall then return end
		self.InCall = false
		self.NextCall = CurTime() + 1
		local owner = self:GetOwner()
		if IsValid(owner) and owner:GetActiveWeapon() == self then
			self:PlayAnim("call_lower", self.CallLowerTime, false, nil, false, nil, self.CallHoldCycle, 1)
		end
	end

	function SWEP:Reload()
	end
end

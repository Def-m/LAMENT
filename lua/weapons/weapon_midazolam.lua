if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_tpik_base"
SWEP.PrintName = "Midazolam Autoinjector"
SWEP.Instructions = "Stops seizures. Must be administered to someone else. Hold RMB on someone to inject them."
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.AdminOnly = false

-- model/anims from weapon_eft_injectoretg (eTG-c) (eftshit addon), skin 5
SWEP.WorldModel = "models/weapons/sweps/eft/injector/w_meds_injector.mdl"
-- deploy/idle: NMRIH gene therapy draw/idle (defchudimages), with the EFT injector held in the right fist
-- where the gene therapy injector would be (see InjectorFistPos and SWEP:DrawWorldModel2)
-- use: EFT injector injection anim (see SWEP:PlayAnim below)
SWEP.WorldModelReal = "models/weapons/nmrih/items/genetherapy/v_item_genetherapy.mdl"
SWEP.WorldModelExchange = "models/weapons/sweps/eft/injector/w_meds_injector.mdl"
SWEP.InjectorUseModel = "models/weapons/sweps/eft/injector/v_meds_injector.mdl"
SWEP.InjectorIdleModel = "models/weapons/nmrih/items/genetherapy/v_item_genetherapy.mdl"
SWEP.InjectorPropModel = "models/weapons/sweps/eft/injector/w_meds_injector.mdl"
-- the injector in the right fist, relative to ValveBiped.Bip01_R_Hand: lined up on the gene therapy injector
-- in the NMRIH idle, button end out of the thumb side (toward you), needle out of the little-finger side.
SWEP.InjectorFistPos = Vector(3.404, -1.323, 0.028) -- middle of the fist, on the injector's centre line
SWEP.InjectorGripAng = Angle(0.01, 2.45, -176.42)
SWEP.InjectorFistAt = 0.5 -- where the fist holds it, 0 = needle tip .. 1 = button end; lower = more of the button end sticks out
SWEP.InjectorScale = 0.9 -- 1 = the world model's own size, 1/1.3 = the size in EFT's first-person anims
-- the prop runs along its local Z, needle tip at 0.21 to button end at 8.17; size changes keep the fist in place
SWEP.InjectorLength = 0.65 -- squashes it lengthwise only, 1 = normal length
SWEP.InjectorHoldPos = SWEP.InjectorFistPos - SWEP.InjectorGripAng:Up() * ((0.21 + 7.96 * SWEP.InjectorFistAt) * SWEP.InjectorScale * SWEP.InjectorLength)
SWEP.weaponPos = SWEP.InjectorHoldPos
SWEP.weaponAng = SWEP.InjectorGripAng
SWEP.AnimBlendTime = 0.15
SWEP.WMSkin = 5
SWEP.WMSkinV = 5

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/seizurestopper.png")
	SWEP.IconOverride = "vgui/seizurestopper.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.WorkWithFake = true

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Ammo = "none"

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Ammo = "none"

SWEP.setlh = true
SWEP.setrh = true

SWEP.healingOther = false

function SWEP:SetupDataTables()
	self:NetworkVar("Bool", 0, "HealingOther")
	self:NetworkVar("Float", 0, "InjStart")
end

SWEP.HoldPos = Vector(2, -1.5, -2) -- EFT use rig
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.InjectorIdleHoldPos = Vector(1.5, -1, -0.5) -- NMRIH draw/idle rig, same as the other NMRIH items

-- the NMRIH and EFT rigs sit differently in front of the camera
function SWEP:GetTPIKHoldPos(holdPos)
	if self.WorldModelReal == self.InjectorIdleModel then return self.InjectorIdleHoldPos end
	return holdPos
end

SWEP.offsetVec = Vector(0, 0, 0)
SWEP.offsetAng = Angle(0, 0, 0)

SWEP.lpos = Vector(0, 0, 0)
SWEP.lang = Angle(0, 0, 0)

SWEP.handPosOffset = Vector(0, 0, 0)
SWEP.handAngOffset = Angle(0, 0, 0)

SWEP.modeNames = {
	[1] = "midazolam"
}

-- v_meds_injector "use" is ~2.03s native and plays at normal speed, with the needle held in so the
-- whole injection takes UseSpeed seconds. The button has to be held until the animation ends:
-- letting go at any point before that cancels it and no dose is given (see Think).
SWEP.UseSpeed = 2.5
SWEP.CallbackTimeAdjust = 0

SWEP.AnimList = {
	["deploy"] = { "Draw", 20 / 30, false }, -- NMRIH gene therapy rig, native speed
	["use"] = { "use", 3, false }, -- EFT injector rig; dose handled in Think when the animation finishes
	["idle"] = { "Idle", 401 / 30, true } -- NMRIH gene therapy rig, native speed
}

-- MedsInjector.* event times before the needle goes in (native speed);
-- the put-away sound plays when the needle comes out (see Think)
SWEP.TimedSoundsSelf = {
	{"weapons/eft/injector/item_injector_00_draw.wav", 0.20},
	{"weapons/eft/injector/item_injector_01_kolpachok.wav", 0.87},
	{"weapons/eft/injector/item_injector_02_injection.wav", 1.68},
}

SWEP.TimedSoundsOther = SWEP.TimedSoundsSelf

SWEP.modeValuesdef = {
	[1] = 1,
}

SWEP.showstats = false
SWEP.FallSnd = ""

SWEP.HoldType = "slam"

-- swap the animated model per anim: EFT injector rig for "use", syringe rig + injector prop otherwise
function SWEP:SetInjectorAnimModel(anim)
	if anim == "use" then
		self.WorldModelReal = self.InjectorUseModel
		self.WorldModelExchange = false
	else
		self.WorldModelReal = self.InjectorIdleModel
		self.WorldModelExchange = self.InjectorPropModel
	end
end

-- "use" timing. Cycle points come from the MedsInjector.* events in the sequence:
-- 0 -> 0.417 draw + cap off, 0.417 -> 0.667 needle in, 0.667 -> 1 put away
local INJ_NATIVE = 61 / 30
local INJ_START, INJ_END = 0.417, 0.667
local INJ_PRE = INJ_START * INJ_NATIVE
local INJ_NEEDLE = (INJ_END - INJ_START) * INJ_NATIVE
local INJ_POST = (1 - INJ_END) * INJ_NATIVE
local INJ_RATE = (INJ_END - INJ_START) / INJ_NEEDLE
local INJ_PUTAWAY_SND = "weapons/eft/injector/item_injector_03_putaway.wav"

-- returns the "use" cycle at time t, and whether the animation has finished
function SWEP:GetInjectorCycleAt(t)
	local start = self:GetInjStart()
	if start <= 0 then return 0, false end


	local elapsed = t - start
	-- draw + cap off, native speed
	if elapsed <= INJ_PRE then
		return INJ_START * math.max(elapsed, 0) / INJ_PRE, false
	end

	-- needle in, native speed
	local needleIn = start + INJ_PRE + INJ_NEEDLE
	if t <= needleIn then
		return INJ_START + (t - start - INJ_PRE) * INJ_RATE, false
	end

	-- needle stays in until it's time to put it away (UseSpeed seconds in total)
	local release = math.max(start + (self.UseSpeed or 2.5) - INJ_POST, needleIn)
	if t <= release then return INJ_END, false end

	-- put away, native speed
	local p = (t - release) / INJ_POST
	if p < 1 then return Lerp(p, INJ_END, 1), false end
	return 1, true
end

function SWEP:IsForwardInjecting()
	return self.anim == "use" and not self.reverseanim and self:GetInjStart() > 0
end

-- used by the tpik base when drawing (client)
function SWEP:CustomTiming()
	if not self:IsForwardInjecting() then return end
	return (self:GetInjectorCycleAt(CurTime()))
end

-- keeps the release-to-reverse starting from the cycle actually on screen
function SWEP:GetCurrentAnimCycle(curTime)
	curTime = curTime or CurTime()
	if self:IsForwardInjecting() then
		return (self:GetInjectorCycleAt(curTime))
	end
	return self.BaseClass.GetCurrentAnimCycle(self, curTime)
end

function SWEP:PlayAnim(anim, ...)
	self:SetInjectorAnimModel(anim)
	return self.BaseClass.PlayAnim(self, anim, ...)
end

if CLIENT then
	-- ValveBiped.Bip01_R_Hand index per rig model (the rig swaps between the syringe and the EFT injector)
	local handBones = {}
	local function RightHandBone(mdl)
		local idx = handBones[mdl]
		if idx == nil then
			local tmp = ClientsideModel(mdl)
			idx = IsValid(tmp) and tmp:LookupBone("ValveBiped.Bip01_R_Hand") or false
			if IsValid(tmp) then tmp:Remove() end
			handBones[mdl] = idx
		end
		return idx or nil
	end

	-- same check the tpik base makes: the animated rig while standing, the ragdoll's hand while faking
	local function UsesRig(owner)
		return hg.GetTPIKCharacter(owner) == owner or hg.KeyDown(owner, IN_USE) or owner:GetNetVar("lastFake", 0) > CurTime()
	end

	-- the base draws the prop at weaponPos/weaponAng from the rig's self.basebone: point that at the right
	-- hand and hold the injector in the fist at InjectorScale (normal size once it's dropped)
	-- shorten the injector in the EFT use animation too (InjectorLength), around the point the fist holds,
	-- so it matches the shortened prop in the idle
	local USE_PIVOT = 1.17 -- along bone_item_syringe's Y (its length): where the fist holds it
	local USE_PARTS = { bone_item_syringe_cap = 2.642, bone_item_syringe_needle = 4.1 } -- resting offsets along Y
	local function ShortenUseInjector(ent)
		local wep = ent.lamentInjector
		if not IsValid(wep) or ent:GetModel() ~= wep.InjectorUseModel then return end
		local len = wep.InjectorLength or 1
		if len == 1 then return end
		local bS = ent:LookupBone("bone_item_syringe")
		local S = bS and ent:GetBoneMatrix(bS)
		if not S then return end
		local Sinv = S:GetInverseTR()
		-- cap and needle: move with the shortened body while they sit on it, and shrink along their length
		for name, rest in pairs(USE_PARTS) do
			local b = ent:LookupBone(name)
			local C = b and ent:GetBoneMatrix(b)
			if C then
				local m = Sinv * C
				local t = m:GetTranslation()
				local fade = math.Clamp(1 - t:Distance(Vector(0, rest, 0)) / 1.5, 0, 1) -- the cap fades this out as it's pulled off
				m:SetTranslation(t + Vector(0, (rest - USE_PIVOT) * (len - 1) * fade, 0))
				m = S * m
				m:Scale(Vector(1, len, 1))
				ent:SetBoneMatrix(b, m)
			end
		end
		-- body: squash along its length around the grip
		local sc = Matrix()
		sc:Translate(Vector(0, USE_PIVOT, 0))
		sc:Scale(Vector(1, len, 1))
		sc:Translate(Vector(0, -USE_PIVOT, 0))
		ent:SetBoneMatrix(bS, S * sc)
	end

	function SWEP:DrawWorldModel2(prepareOnly)
		local wm = self.worldModel
		if IsValid(wm) and wm.lamentInjector ~= self then
			wm.lamentInjector = self
			wm:AddCallback("BuildBonePositions", ShortenUseInjector)
		end
		if self.WorldModelExchange then
			local owner = self:GetOwner()
			if IsValid(owner) then
				self.basebone = UsesRig(owner) and RightHandBone(self.WorldModelReal) or 0
				self.modelscale = self.InjectorScale
				self.weaponPos = self.InjectorHoldPos
				self.weaponAng = self.InjectorGripAng
			else
				self.basebone = 0
				self.modelscale = 1
			end
		end
		return self.BaseClass.DrawWorldModel2(self, prepareOnly)
	end

	-- injecting someone else: the left hand isn't animated, so the cap disappears as it comes off
	local INJ_CAP_OFF = 15 / 60 -- cycle where the cap starts sliding off in the EFT "use" anim
	local capBones = { "bone_item_syringe_cap" }
	function SWEP:GetHideMeshBones()
		if self.anim == "use" and self:GetHealingOther() and (self:GetInjectorCycleAt(CurTime())) >= INJ_CAP_OFF then
			return capBones
		end
	end

	function SWEP:DrawPostWorldModel()
		local prop = self.worldModel2
		-- shorter injector: scale along the prop's length (its local Z) only
		if IsValid(prop) and prop.lamentLength ~= self.InjectorLength then
			prop.lamentLength = self.InjectorLength
			local m = Matrix()
			m:Scale(Vector(1, 1, self.InjectorLength or 1))
			prop:EnableMatrix("RenderMultiply", m)
		end
		if IsValid(prop) and prop:GetSkin() ~= (self.WMSkin or 0) then
			prop:SetSkin(self.WMSkin or 0)
		end
	end
end

local hg_healanims = ConVarExists("hg_healanims") and GetConVar("hg_healanims") or CreateConVar("hg_healanims", 0, FCVAR_REPLICATED + FCVAR_ARCHIVE, "Toggle heal/food animations", 0, 1)

function SWEP:CanPrimaryAttack()
	return true
end

function SWEP:InitAdd()
	self.modeValues = {
		[1] = 1
	}
end



function SWEP:Deploy()
	if self.DeploySounds and #self.DeploySounds > 0 then
		self.DeploySnd = self.DeploySounds[math.random(#self.DeploySounds)]
	end
	local snd = self.DeploySnd
	self.DeploySnd = ""
	local base = weapons.GetStored(self.Base)
	if base and base.Deploy then
		local ret = base.Deploy(self)
		if SERVER and snd and snd ~= "" and not self._deploySndPlayed and self:GetOwner() and not self:GetOwner().noSound then
			self._deploySndPlayed = true
			self:GetOwner():EmitSound(snd, 65, math.random(95, 105))
		end
		return ret
	end
	return true
end

function SWEP:Holster()
	self._deploySndPlayed = false
	if SERVER then
		self:SetInjStart(0)
	end
	self:SetHealingOther(false)
	self.setlh = true
	self._animStarted = false
	self.reverseanim = false

	if self.healing then
		self.healing = false
		self.callback = nil
		hook.Remove("Think", "AnimCallback" .. self:EntIndex())
		self._wasInUse = false
	end
	return true
end

function SWEP:Think()
	if hg.SWEPEditor_Apply then hg.SWEPEditor_Apply(self) end

	local curTime = CurTime()
	local anim = self.anim

	local inUse = anim == "use" and self.animtime and self.animtime > curTime

	if not IsFirstTimePredicted() then return end

	if inUse ~= self._wasInUse then
		self._wasInUse = inUse
		if inUse then
			self._timedApplied = {}
			self._soundIdx = 1

			self.TimedSounds = self:GetHealingOther() and self.TimedSoundsOther or self.TimedSoundsSelf
			self._timedSndCache = nil

			if self.TimedSounds and #self.TimedSounds > 0 then
				local sorted = {}
				for i, data in ipairs(self.TimedSounds) do
					if data[1] ~= "" then
						sorted[#sorted + 1] = {data[1], data[2]}
					end
				end
				table.sort(sorted, function(a, b) return a[2] < b[2] end)
				self._timedSndCache = sorted
				self._timedSndCount = #sorted
			end
		end
	end

	if inUse and self.animtime and self.animspeed then
		local elapsed = self.animspeed - (self.animtime - curTime)

		if self._timedSndCache then
			local idx = self._soundIdx or 1
			local cache = self._timedSndCache
			local count = self._timedSndCount
			while idx <= count and elapsed >= cache[idx][2] do
				local data = cache[idx]
				idx = idx + 1
				if CLIENT then
					local owner = self:GetOwner()
					if IsValid(owner) then
						owner:EmitSound(data[1], 60, math.random(95, 105), 1, CHAN_STATIC)
					end
				end
			end
			self._soundIdx = idx
		end
	end

	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	if not self.healing and anim == "deploy" and self.animtime and self.animtime <= curTime then
		if SERVER then
			self:PlayAnim("idle")
		end
	end

	if self.healing and not self._animStarted then
		local buttonHeld = owner:KeyDown(IN_ATTACK) or owner:KeyDown(IN_ATTACK2)
		if buttonHeld and self.modeValues[1] > 0 then
			self._animStarted = true
			if SERVER then
				self:SetInjStart(curTime)
				self:PlayAnim("use", self.UseSpeed, false, nil, false)
			end
		elseif not buttonHeld then
			self.healing = false
			self:SetHealingOther(false)
			self.setlh = true
		end
	end

	local injStart = self:GetInjStart()
	local buttonDown = owner:KeyDown(IN_ATTACK) or owner:KeyDown(IN_ATTACK2)
	local needleIn = self.healing and self._animStarted and injStart > 0 and (curTime - injStart) > INJ_PRE

	-- put-away sound when the needle comes out
	if CLIENT and self:IsForwardInjecting() and self._putawaySndFor ~= injStart then
		local cycle = self:GetInjectorCycleAt(curTime)
		if cycle > INJ_END + 0.001 then
			self._putawaySndFor = injStart
			owner:EmitSound(INJ_PUTAWAY_SND, 60, math.random(95, 105), 1, CHAN_STATIC)
		end
	end

	-- dose lands at the end of the animation
	if SERVER and needleIn then
		local _, finished = self:GetInjectorCycleAt(curTime)
		if finished then
			self:SetInjStart(0)
			self._animStarted = false
			if self:GetHealingOther() and IsValid(self.healbuddy) then
				self:Heal(self.healbuddy)
			else
				self:Heal(owner)
			end
			if IsValid(self) and self.healing then
				self.healing = false
				self:SetHealingOther(false)
				self.setlh = true
				self:PlayAnim("idle")
			end
			return
		end
	end

	-- let go before the animation ended: cancel (no dose) and reverse back to idle
	if self.healing and self._animStarted and not buttonDown then
		self.healing = false
		self:SetHealingOther(false)
		self.setlh = true
		self._animStarted = false
		self.callback = nil
		hook.Remove("Think", "AnimCallback" .. self:EntIndex())
		if SERVER then
			if self.modeValues[1] > 0 and self.anim == "use" then
				self.animspeed = INJ_NATIVE
				self:ReverseAnimToIdle("use")
			else
				self:PlayAnim("idle")
			end
			self:SetInjStart(0)
		end
	end

	self:ThinkReverseAnimToIdle(curTime)
end

function SWEP:SetHandPos(noset)
	if self:GetHealingOther() then
		self.setlh = false
	else
		self.setlh = true
	end

	return self.BaseClass.SetHandPos(self, noset)
end

function SWEP:PostSetHandPos()
	local ply = self:GetOwner()
	if not IsValid(ply) then return end

	local ent = hg.GetCurrentCharacter(ply)
	if not IsValid(ent) then return end

	local rhBone = ent:LookupBone("ValveBiped.Bip01_R_Hand")
	if rhBone then
		local mat = ent:GetBoneMatrix(rhBone)
		if mat then
			local pos = mat:GetTranslation() + self.handPosOffset
			local ang = mat:GetAngles()
			ang.p = ang.p + self.handAngOffset.p
			ang.y = ang.y + self.handAngOffset.y
			ang.r = ang.r + self.handAngOffset.r
			mat:SetTranslation(pos)
			mat:SetAngles(ang)
			ent:SetBoneMatrix(rhBone, mat)
		end
	end

	if not self.lhandik then return end

	local lhBone = ent:LookupBone("ValveBiped.Bip01_L_Hand")
	if lhBone then
		local mat = ent:GetBoneMatrix(lhBone)
		if mat then
			local pos = mat:GetTranslation()
			local offset = self.handPosOffset
			pos.x = pos.x - offset.x
			pos.y = pos.y - offset.y
			pos.z = pos.z + offset.z
			local ang = mat:GetAngles()
			ang.p = ang.p - self.handAngOffset.p
			ang.y = ang.y - self.handAngOffset.y
			ang.r = ang.r + self.handAngOffset.r
			mat:SetTranslation(pos)
			mat:SetAngles(ang)
			ent:SetBoneMatrix(lhBone, mat)
		end
	end
end

local colWhite = Color(255, 255, 255, 255)
local colGray = Color(200, 200, 200, 200)
local lerpthing = 1

if CLIENT then
	function SWEP:DrawHUD()
		local owner = self:GetOwner()
		if !owner:IsPlayer() then return end
		if GetViewEntity() ~= owner then return end
		if owner:InVehicle() then return end
		local Tr = hg.eyeTrace(owner)
		if !Tr then return end
		local Size = math.max(math.min(1 - Tr.Fraction, 0.5), 0.1)
		local x, y = Tr.HitPos:ToScreen().x, Tr.HitPos:ToScreen().y
		if Tr.Hit then
			lerpthing = Lerp(0.1, lerpthing or 1, 1)
			colWhite.a = 255 * Size
			surface.SetDrawColor(colGray)
			draw.NoTexture()
			surface.SetDrawColor(colWhite)
			draw.NoTexture()
			surface.DrawRect(x - 25 * lerpthing, y - 2.5, 50 * lerpthing, 5)
			surface.DrawRect(x - 2.5, y - 25 * lerpthing, 5, 50 * lerpthing)
			local col = Tr.Entity:GetPlayerColor():ToColor()
			local coloutline = (col.r < 50 and col.g < 50 and col.b < 50) and Color(255,255,255) or Color(0,0,0)
			coloutline.a = 255 * Size * 2
			draw.DrawText(Tr.Entity:IsPlayer() and Tr.Entity:GetPlayerName() or Tr.Entity:IsRagdoll() and Tr.Entity:GetPlayerName() or "", "HomigradFontLarge", x + 1, y + 31, coloutline, TEXT_ALIGN_CENTER)
			draw.DrawText(Tr.Entity:IsPlayer() and Tr.Entity:GetPlayerName() or Tr.Entity:IsRagdoll() and Tr.Entity:GetPlayerName() or "", "HomigradFontLarge", x, y + 30, col, TEXT_ALIGN_CENTER)
		end
	end
end

function SWEP:NPCHeal(npc, mul, snd)
	npc = npc or self:GetOwner()
	if not IsValid(npc) or not npc:IsNPC() then return end

	self:SetHold("melee")
	mul = mul or 0.3
	npc:SetHealth(math.Clamp(npc:Health() + npc:GetMaxHealth() * mul, 0, npc:GetMaxHealth() * math.Clamp(2 * mul, 2, 100)))
	npc:EmitSound(snd or "snd_jack_hmcd_bandage.wav", 75, math.random(95, 105))
	if SERVER then self:Remove() end
end

function SWEP:OwnerChanged()
	local owner = self:GetOwner()
	if IsValid(owner) and owner:IsNPC() then
		self:SpawnGarbage("models/bloocobalt/l4d/items/w_eq_adrenaline.mdl", nil, nil, nil, "2211")
		self:NPCHeal(owner, 0.1, "snd_jack_hmcd_needleprick.wav")
		return
	end

	local base = weapons.GetStored(self.Base)
	if base and base.OwnerChanged then base.OwnerChanged(self) end
end

if SERVER then
	util.AddNetworkString("rem_midazolam_seizure")

	function SWEP:PrimaryAttack()
	end

	function SWEP:SecondaryAttack()
		if self.healing then return end
		local owner = self:GetOwner()
		if not IsValid(owner) or self.modeValues[1] <= 0 then return end

		local tr = hg.eyeTrace(owner)
		if not tr or not IsValid(tr.Entity) then return end

		local ent = tr.Entity
		if hg.GetCurrentCharacter(ent) == hg.GetCurrentCharacter(owner) then return end
		if not (ent:IsPlayer() or hg.RagdollOwner(ent)) then return end

		self.healbuddy = ent
		self:SetHealingOther(true)
		self.setlh = false
		self.healing = true
	end

	function SWEP:Heal(ent)
		local org = ent.organism
		if not org then return end

		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		if not IsValid(org.owner) or not org.owner:IsPlayer() then return end
		if org.owner == owner then return end

		local victim = org.owner
		local victimDeaths = victim:Deaths()
		local entOwner = IsValid(victim.FakeRagdoll) and victim.FakeRagdoll or victim
		entOwner:EmitSound("snd_jack_hmcd_needleprick.wav", 60, math.random(95, 105))

		if org.seizureActive then
			org.seizureEnd = math.max(org.seizureEnd or 0, CurTime() + 16)
			net.Start("rem_midazolam_seizure")
			net.Send(victim)

			timer.Simple(15, function()
				if not IsValid(victim) or not victim:Alive() or victim:Deaths() ~= victimDeaths or victim.organism ~= org then return end
				org.seizure = 0
				org.seizureActive = false
				org.seizureStart = 0
				org.seizureEnd = 0
				org.nextSeizureSpasm = 0
				org.consciousness = 0
				victim.fakecd = 0
				victim.fullsend = true
				if hg.send_organism then hg.send_organism(org, victim) end
			end)
		else
			for i = 1, 12 do
				timer.Simple(i * 2, function()
					if not IsValid(victim) or not victim:Alive() or victim:Deaths() ~= victimDeaths or victim.organism ~= org then return end
					local frac = i / 12
					org.bloodPressure = math.min(org.bloodPressure or 90, Lerp(frac, 90, 18))
					org.pulse = math.min(org.pulse or 70, Lerp(frac, 70, 18))
					org.hypotension = math.max(org.hypotension or 0, frac)
					if org.o2 then org.o2[1] = math.min(org.o2[1] or 30, Lerp(frac, 30, 4)) end
					if i == 12 and hg.organism.StartFibrillation then hg.organism.StartFibrillation(org) end
				end)
			end
		end

		self.healing = false
		self:SetHealingOther(false)
		self.setlh = true
		self.modeValues[1] = 0

		if self.poisoned2 then
			org.poison4 = CurTime()
			self.poisoned2 = nil
		end

		owner:SelectWeapon("weapon_hands_sh")
		self:Remove()
		return true
	end
end

if CLIENT then
	local midazolamSnd

	net.Receive("rem_midazolam_seizure", function()
		if REM_MidazolamSeizureFade then REM_MidazolamSeizureFade(15) end

		if IsValid(midazolamSnd) then midazolamSnd:Stop() end
		midazolamSnd = CreateSound(LocalPlayer(), "rem_youarebetteroffdead.mp3")
		midazolamSnd:PlayEx(0, 100)
		midazolamSnd:ChangeVolume(1, 15)
		LocalPlayer():ScreenFade(SCREENFADE.OUT, Color(255, 255, 255, 255), 15, 1)
	end)
end

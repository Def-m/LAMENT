--
local PLAYER = FindMetaTable("Player")

local vpang = Angle(2, -1, 1)
local LEG_KICK_DAMAGE_MUL = 0.85
local LEG_KICK_RAG_FORCE_MUL = 650
local LEG_KICK_PROP_FORCE_MUL = 90
local LEG_KICK_PLAYER_PUSH = 85
local LEG_KICK_FAKE_CHANCE = 0.65
local LEG_KICK_TRACE_RANGE = 28
local LEG_KICK_TRACE_SIZE = Vector(5, 5, 5)
local LEG_KICK_SEGMENT_SIZE = Vector(6, 6, 6)
local CURBSTOMP_DAMAGE_MUL = 1
local CURBSTOMP_RAG_FORCE_MUL = 120
local CURBSTOMP_PROP_FORCE_MUL = 20
local CURBSTOMP_PLAYER_PUSH = 12
local CURBSTOMP_FAKE_CHANCE = 0.15
local CURBSTOMP_TRACE_RANGE = 24
local CURBSTOMP_TRACE_SIZE = Vector(6, 6, 6)
local CURBSTOMP_SEGMENT_SIZE = Vector(7, 7, 7)
local CURBSTOMP_HEAD_RADIUS = 16
local CURBSTOMP_HEAD_STOMPS_TO_POP = 7
local CURBSTOMP_HEAD_RESET = 8

local function getBoneWorld(ent, boneName)
    if not IsValid(ent) then return end
    local bone = ent:LookupBone(boneName)
    if not bone then return end

    local matrix = ent:GetBoneMatrix(bone)
    if matrix then
        return matrix:GetTranslation(), matrix:GetAngles(), bone
    end

    local pos, ang = ent:GetBonePosition(bone)
    if pos and not pos:IsEqualTol(ent:GetPos(), 0.01) then
        return pos, ang, bone
    end

    return nil, nil, bone
end

local function getHeadPos(ent)
    local pos = getBoneWorld(ent, "ValveBiped.Bip01_Head1")
    if pos then return pos end
    return ent:LocalToWorld(ent:OBBCenter() + Vector(0, 0, ent:OBBMaxs().z * 0.75))
end

local function getHeadBone(ent)
    if not IsValid(ent) then return end
    return ent:LookupBone("ValveBiped.Bip01_Head1")
end

local function getHeadPhysBone(ent)
    local bone = getHeadBone(ent)
    if not bone then return end
    local physBone = ent:TranslateBoneToPhysBone(bone)
    if isnumber(physBone) and physBone >= 0 then
        return physBone
    end
end

local function traceLegSegment(self, startPos, endPos, size)
    local tr = util.TraceHull({
        start = startPos,
        endpos = endPos,
        filter = {hg.GetCurrentCharacter(self), self},
        maxs = size,
        mins = -size
    })

    return tr
end

local function getStompHeadCandidate(self, footPos)
    local bestEnt
    local bestHeadPos
    local bestDist = math.huge

    for _, ent in ipairs(ents.FindInSphere(footPos, CURBSTOMP_HEAD_RADIUS * 1.5)) do
        if not IsValid(ent) or ent == self or ent == hg.GetCurrentCharacter(self) then continue end
        if not (ent:IsPlayer() or ent:IsNPC() or ent:GetClass() == "prop_ragdoll") then continue end

        local headPos = getHeadPos(ent)
        if not headPos then continue end

        local dist = footPos:DistToSqr(headPos)
        if dist > CURBSTOMP_HEAD_RADIUS * CURBSTOMP_HEAD_RADIUS then continue end

        if dist < bestDist then
            bestDist = dist
            bestEnt = ent
            bestHeadPos = headPos
        end
    end

    if not IsValid(bestEnt) then return end

    return {
        Hit = true,
        Entity = bestEnt,
        HitPos = bestHeadPos,
        PhysicsBone = getHeadPhysBone(bestEnt) or 0
    }
end

local function getKickTrace(self, inDuck, isCurbstomp)
    local eyeAng = self:EyeAngles()
    local forward = eyeAng:Forward()
    local up = self:GetUp()
    local thighPos = getBoneWorld(self, "ValveBiped.Bip01_R_Thigh")
    local footPos = getBoneWorld(self, "ValveBiped.Bip01_R_Foot")
    local calfPos = getBoneWorld(self, "ValveBiped.Bip01_R_Calf")
    local size = isCurbstomp and CURBSTOMP_TRACE_SIZE or LEG_KICK_TRACE_SIZE
    local segmentSize = isCurbstomp and CURBSTOMP_SEGMENT_SIZE or LEG_KICK_SEGMENT_SIZE
    local fallbackPos = self:GetPos() + self:OBBCenter() + up * -5

    thighPos = thighPos or fallbackPos + up * 14
    calfPos = calfPos or fallbackPos + up * 3
    footPos = footPos or ((inDuck and fallbackPos) or self:EyePos())

    local kickDir
    if isCurbstomp then
        kickDir = (forward * 0.2 - up):GetNormalized()
    else
        kickDir = (forward + up * 0.12):GetNormalized()
    end

    local traces = {
        traceLegSegment(self, thighPos, calfPos, segmentSize),
        traceLegSegment(self, calfPos, footPos, segmentSize),
        traceLegSegment(self, footPos, footPos + kickDir * (isCurbstomp and CURBSTOMP_TRACE_RANGE or LEG_KICK_TRACE_RANGE), size)
    }

    for _, tr in ipairs(traces) do
        if tr.Hit and IsValid(tr.Entity) then
            return tr, kickDir, footPos
        end
    end

    if isCurbstomp then
        local headTr = getStompHeadCandidate(self, footPos)
        if headTr then
            return headTr, kickDir, footPos
        end
    end

    return traces[#traces], kickDir, footPos
end

local function getHeadCounterTarget(ent)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then return ent end
    if ent.IsRagdoll and ent:IsRagdoll() then
        local owner = hg.RagdollOwner(ent)
        if IsValid(owner) then return owner end
    end
    return ent
end

local function canExplodeHead(ent)
    if not IsValid(ent) then return false end
    if ent.headexploded or ent.noHead then return false end
    if ent.organism and (ent.organism.noHead or ent.organism.headamputated) then return false end
    return ent:LookupBone("ValveBiped.Bip01_Head1") ~= nil
end

local function handleCurbstompHead(ent, hitPos)
    if not canExplodeHead(ent) then return end

    local headPos = getHeadPos(ent)
    if not headPos or headPos:DistToSqr(hitPos) > CURBSTOMP_HEAD_RADIUS * CURBSTOMP_HEAD_RADIUS then return end

    local counterEnt = getHeadCounterTarget(ent)
    if not IsValid(counterEnt) then return end

    local hits = ((counterEnt.CurbstompHeadExpire or 0) > CurTime()) and (counterEnt.CurbstompHeadHits or 0) or 0
    hits = hits + 1

    counterEnt.CurbstompHeadHits = hits
    counterEnt.CurbstompHeadExpire = CurTime() + CURBSTOMP_HEAD_RESET

    if hits >= CURBSTOMP_HEAD_STOMPS_TO_POP then
        counterEnt.CurbstompHeadHits = 0
        counterEnt.CurbstompHeadExpire = 0
        hg.ExplodeHead(ent)
    end
end

-- ============================================================
-- Kick variants
--   normal kick   : standing / walking (unchanged)
--   running kick  : while sprinting - same kick but faster, you slide a little going into it;
<<<<<<< HEAD
--                   a miss ragdolls you instantly, a hit keeps you on your feet
=======
--                   a miss ragdolls you instantly, a hit can still knock you off balance
>>>>>>> ac58ccb8ce6870fd5d639be224dab681f10c4250
--   dropkick      : while in the air - kick feet first with the momentum you already have,
--                   you ragdoll as soon as the kick lands or misses
-- ============================================================
local RUNNING_KICK_SPEED_MUL = 0.65      -- animation time multiplier (lower = faster)
local RUNNING_KICK_SLIDE = 150           -- forward push when starting the kick
local RUNNING_KICK_MIN_SPEED = 140       -- horizontal speed needed to count as running
<<<<<<< HEAD
=======
local RUNNING_KICK_FALL_CHANCE = 0.25    -- chance to fall over after a running kick that lands (a miss always ragdolls)
local RUNNING_KICK_FALL_TIRED_ADD = 0.25 -- extra chance at zero stamina (scales with tiredness)
>>>>>>> ac58ccb8ce6870fd5d639be224dab681f10c4250
local RUNNING_KICK_DAMAGE_MUL = 1.25     -- running kick hits a bit harder
local RUNNING_KICK_FORCE_MUL = 1.3       -- and shoves a bit further

-- push back from something too close. While running, cancel the forward speed first so the
-- push actually wins over your momentum (plain SetVelocity only adds on top of it)
local function KickPushBack(self, fwd, amount)
    local forwardSpeed = self:GetVelocity():Dot(fwd)
    if forwardSpeed > 0 then
        self:SetVelocity(fwd * -(forwardSpeed + amount))
    else
        self:SetVelocity(fwd * -amount)
    end
end

local DROPKICK_WINDOW = 0.55             -- how long the kick can connect
local DROPKICK_ARM_TIME = 0.06           -- tiny delay before the first hit check
local DROPKICK_DAMAGE = 18
local DROPKICK_RAG_FORCE_MUL = 950
local DROPKICK_PROP_FORCE_MUL = 150
local DROPKICK_PLAYER_PUSH = 280
local DROPKICK_FAKE_CHANCE = 0.9
local DROPKICK_STAMINA = 30
local DROPKICK_HIT_KEEP_VEL = 0.35       -- how much of your speed you keep after connecting

-- shared hit handling for every kick type. returns true if something was actually hit
local function ApplyKickHit(self, tr, normal, footPos, dmg, cfg)
    local org = self.organism
    local handClass = cfg.handClass
    local hitSomething = false

    local entss = {}
    if !table.HasValue(entss, tr.Entity) then
        entss[#entss+1] = tr.Entity
    end
    local soundplayed = false
    local blacklist = {[self] = true, [hg.GetCurrentCharacter(self)] = true}
    if tr.Hit then
        soundplayed = true
        if org.rleg == 1 or org.rlegdislocation then
            org.painadd = org.painadd + 20
        end
        self:EmitSound("weapons/melee/blunt_light" .. math.random(1,8) .. ".wav")
    end

    if IsValid(tr.Entity) and tr.Entity.fires then
        local key, fire = next(tr.Entity.fires)

        if key then
            tr.Entity.fires[key] = nil

            if IsValid(key) then
                key:Remove()
            end
        end
    end

    for k,ent in ipairs(entss) do
        if IsValid(ent) and not blacklist[ent] then
            local phys = ent:GetPhysicsObjectNum(tr.PhysicsBone or 0)
            if !ent:IsPlayer() and not IsValid(phys) then continue end

            local shieldTarget = hg.RagdollOwner(ent) or ent
            local inflictor = self:GetWeapon(handClass)
            if IsValid(shieldTarget) and shieldTarget:IsPlayer() and hook.Run("hg_ShieldKickBlock", shieldTarget, self, inflictor, self:EyePos(), tr.HitPos) then continue end

            hitSomething = true

            if not soundplayed then
                soundplayed = true

                if org.rleg == 1 or org.rlegdislocation then
                    org.painadd = org.painadd + 20
                end

                self:EmitSound("weapons/melee/blunt_light" .. math.random(1,8) .. ".wav")
            end

            local dmginfo = DamageInfo()

            dmginfo:SetAttacker(self)
            dmginfo:SetInflictor(inflictor)
            dmginfo:SetDamage(dmg)
            local force = normal * dmg * cfg.ragForce

            dmginfo:SetDamageForce(force)
            dmginfo:SetDamageType((ent:GetClass() == "func_breakable_surf") and DMG_SLASH or DMG_CLUB)
            dmginfo:SetDamagePosition(tr.HitPos)

            PenetrationGlobal = 1
            MaxPenLenGlobal = 1
            hg.AddForceRag(ent, tr.PhysicsBone or 0, force, 0.25)
            ent:TakeDamageInfo(dmginfo)

            if IsValid(phys) then
                phys:ApplyForceOffset(normal * dmg * cfg.propForce, tr.HitPos)
            end

            if ent:IsPlayer() or ent:GetClass() == "prop_ragdoll" then
                ent:EmitSound("physics/body/body_medium_impact_hard"..math.random(6)..".wav", 60, math.random(85, 105), 0.6)
            end

            if ent:IsPlayer() then
                if math.Rand(0, 1) <= cfg.fakeChance then
                    timer.Simple(0,function()
                        if IsValid(ent) then hg.Fake(ent) end
                    end)
                end

                ent:SetVelocity(normal * cfg.push)
            end

            if cfg.isCurbstomp then
                handleCurbstompHead(ent, footPos or tr.HitPos)
            end
            if hgIsDoor(ent) and !ent:GetNoDraw() then
                ent.HP = ent.HP or 200
                ent.HP = ent.HP - dmg * (tr.MatType == MAT_METAL and 1 or 2)
                ent:EmitSound( "physics/wood/wood_crate_impact_hard" .. math.random(1,4) .. ".wav" )

                if DoorIsOpen(ent) then
                    if !DoorIsOpen2(ent) then
                        ent:FastOpenDoor(self, 5, true)
                        local oldname = self:GetName()
                        self:SetName(oldname..self:EntIndex())
                        if ent:GetClass() == "func_door_rotating" then
                            ent:Fire("open", self:GetName(), 0, self, self)
                        elseif ent:GetClass() == "prop_door_rotating" then
                            ent:Fire("openawayfrom", self:GetName(), 0, self, self)
                        end
                        self:SetName(oldname)
                    else
                        ent:FastOpenDoor(self, 2, true)
                        ent:Fire("Close", oldname, 0, self, self)
                    end

                    ent:EmitSound("physics/wood/wood_box_impact_hard3.wav")
                end

                if ent.HP <= 0 then
                    hgBlastThatDoor(ent, normal * 125)
                end
            end
        end
    end

    return hitSomething
end

local function GetKickHands(self)
    local handClass = self:HasWeapon("weapon_hg_coolhands") and "weapon_hg_coolhands" or "weapon_hands_sh"
    local hands = self:GetWeapon(handClass)
    if not IsValid(hands) then
        self:Notify("Where is your hands swep???", 1, "WHERE YOUR HANDS AT??", 0)
        return
    end
    return handClass
end

-- ---------- dropkick ----------
function PLAYER:DropKick(handClass)
    local org = self.organism
    if not org or not org.stamina then return end

    org.stamina.subadd = org.stamina.subadd + DROPKICK_STAMINA / (org.superfighter and 2 or 1)

    local speedFactor = math.Clamp(self:GetVelocity():Length() / 300, 0.8, 1.6)
    local dmg = DROPKICK_DAMAGE * speedFactor
    dmg = dmg * (self:IsBerserk() and org.berserk * 5 or 1)
    dmg = dmg * (org.legstrength or 1)

    local ang = self:EyeAngles()
    ang[1] = 0
    local dir = ang:Forward()

    hook.Run("HomigradLegKick", self)
    self:EmitSound("player/clothes_generic_foley_0" .. math.random(1,5) .. ".wav", 65)
    self:PlayCustomAnims("kick_pistol_base", true, 0.7, false, 0)
    self:ViewPunch(Angle(-4, 0, 0))

    self.InLegKick = CurTime() + DROPKICK_WINDOW + 0.1
    self:SetNWFloat("InLegKick", CurTime() + DROPKICK_WINDOW + 0.1)
    self.DropKickState = {
        start = CurTime(),
        finish = CurTime() + DROPKICK_WINDOW,
        dmg = dmg,
        dir = dir,
        handClass = handClass,
    }
end

local function EndDropKick(ply, hit)
    ply.DropKickState = nil
    if not IsValid(ply) or not ply:Alive() then return end
    ply:PlayCustomAnims("")
    ply.InLegKick = 0
    ply:SetNWFloat("InLegKick", 0)

    local vel = ply:GetVelocity()
    if hit then vel = vel * DROPKICK_HIT_KEEP_VEL end

    hg.Fake(ply)
    -- carry the flight into the ragdoll
    timer.Simple(0, function()
        if not IsValid(ply) then return end
        local rag = ply.FakeRagdoll
        if not IsValid(rag) then return end
        for i = 0, rag:GetPhysicsObjectCount() - 1 do
            local phys = rag:GetPhysicsObjectNum(i)
            if IsValid(phys) then phys:SetVelocity(vel) end
        end
    end)
end

hook.Add("Think", "HG-DropKick", function()
    for _, ply in player.Iterator() do
        local st = ply.DropKickState
        if not st then continue end
        if not ply:Alive() or hg.GetCurrentCharacter(ply):IsRagdoll() then
            ply.DropKickState = nil
            continue
        end

        local now = CurTime()
        if now < st.start + DROPKICK_ARM_TIME then continue end

        local tr, _, footPos = getKickTrace(ply, false, false)
        local normal = (st.dir + vector_up * 0.15):GetNormalized()

        if tr and tr.Hit and IsValid(tr.Entity) and tr.Entity ~= ply and tr.Entity ~= hg.GetCurrentCharacter(ply) then
            ply:EmitSound("player/shove_0" .. math.random(1,5) .. ".wav", 65)
            local landed = ApplyKickHit(ply, tr, normal, footPos, st.dmg, {
                handClass = st.handClass,
                ragForce = DROPKICK_RAG_FORCE_MUL,
                propForce = DROPKICK_PROP_FORCE_MUL,
                push = DROPKICK_PLAYER_PUSH,
                fakeChance = DROPKICK_FAKE_CHANCE,
            })
            ply:ViewPunch(Angle(-8, math.Rand(-2, 2), 0))
            EndDropKick(ply, landed)
        elseif ply:IsOnGround() or now >= st.finish or (tr and tr.HitWorld) then
            -- missed: landed, ran out of time or hit a wall feet first
            EndDropKick(ply, false)
        end
    end
end)

hook.Add("PlayerDeath", "HG-DropKick", function(ply)
    ply.DropKickState = nil
end)

-- ---------- normal / running kick ----------
function PLAYER:LegAttack()
    if not self:Alive() or hg.GetCurrentCharacter(self):IsRagdoll() or self:GetNWFloat("InLegKick",0) > CurTime() then return end
    if self.InLegKick and self.InLegKick > CurTime() then return end
    if self.DropKickState then return end
    if self:GetNWBool("TauntStopMoving", false) then return end
    if hook.Run( "PlayerCanLegAttack", self ) == false then return end

    local handClass = GetKickHands(self)
    if not handClass then return end

    -- in the air: dropkick
    if not self:IsOnGround() then
        if self:WaterLevel() >= 2 or self:GetMoveType() ~= MOVETYPE_WALK then return end
        self:DropKick(handClass)
        return
    end

    local running = self:IsSprinting() and self:GetVelocity():Length2D() >= RUNNING_KICK_MIN_SPEED

    local anim = "kick_pistol_base"
    anim = (self:KeyDown(IN_DUCK) or self:Crouching()) and "kick_pistol_base_crouch" or self:EyeAngles()[1] > 60 and "curbstomp_base" or self:EyeAngles()[1] > 35 and "kick_pistol_25_base" or self:EyeAngles()[1] > 20 and "kick_pistol_45_base" or anim
    if running and (anim == "curbstomp_base" or anim == "kick_pistol_base_crouch") then
        anim = "kick_pistol_base"
    end

    self:EmitSound("player/clothes_generic_foley_0" .. math.random(1,5) .. ".wav",65)

    local org = self.organism
    org.stamina.subadd = org.stamina.subadd + (anim == "curbstomp_base" and 12 or 20) / (org.superfighter and 2 or 1)
    local speedmul = (2 - (org.stamina[1] / org.stamina.max))
    local speed = 1.5 * speedmul
    local animstopAdjust = 0.3 * speedmul
    if running then
        speed = speed * RUNNING_KICK_SPEED_MUL
        animstopAdjust = animstopAdjust * RUNNING_KICK_SPEED_MUL
    end
    local isCurbstomp = anim == "curbstomp_base"
    local dmg = isCurbstomp and 22 or 10 * (2 - speedmul)
    dmg = dmg * (self:IsBerserk() and org.berserk * 5 or 1)
    dmg = dmg * (org.legstrength or 1)
    dmg = dmg * (isCurbstomp and CURBSTOMP_DAMAGE_MUL or LEG_KICK_DAMAGE_MUL)
    if running then dmg = dmg * RUNNING_KICK_DAMAGE_MUL end
    local forceMul = running and RUNNING_KICK_FORCE_MUL or 1

    if running then
        -- slide a little going into the kick
        local ang = self:EyeAngles()
        ang[1] = 0
        self:SetVelocity(ang:Forward() * RUNNING_KICK_SLIDE)
    end

    hook.Run("HomigradLegKick", self)
    self:PlayCustomAnims(anim, true, speed, true, animstopAdjust, {
        [0.12] = function(self)
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end
            local ang = self:EyeAngles()
            ang[1] = 0

            local reportPos = self:GetPos() + self:OBBCenter()
            local tr = util.TraceLine({
                start = reportPos,
                endpos = reportPos + ang:Forward() * 32,
                filter = {hg.GetCurrentCharacter(self),self}
            })
            if tr.Hit and self:IsOnGround() then
                KickPushBack(self, ang:Forward(), 300)
            end
        end,
        [0.21] = function(self)
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end
            local ang = self:EyeAngles()
            if ang[1] > 55 and not (self:KeyDown(IN_DUCK) or self:Crouching()) then
                self:ViewPunch(vpang)
                return
            else
                self:ViewPunch(-vpang)
            end
            ang[1] = 0
            local reportPos = self:GetPos() + self:OBBCenter()
            local tr = util.TraceLine({
                start = reportPos,
                endpos = reportPos + ang:Forward() * 72,
                filter = {hg.GetCurrentCharacter(self),self}
            })
            if tr.Hit and self:IsOnGround() then
                KickPushBack(self, ang:Forward(), 150)
            end
        end,
        [0.33] = function(self) -- kick moment
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end

            self:EmitSound("player/shove_0" .. math.random(1,5) .. ".wav",65)

            local inDuck = (self:KeyDown(IN_DUCK) or self:Crouching())
            local tr, normal, footPos = getKickTrace(self, inDuck, isCurbstomp)

            local org = self.organism
            if org.rleg == 1 or org.rlegdislocation then
                org.painadd = org.painadd + 20
            end

            local landed = ApplyKickHit(self, tr, normal, footPos, dmg, {
                handClass = handClass,
                ragForce = (isCurbstomp and CURBSTOMP_RAG_FORCE_MUL or LEG_KICK_RAG_FORCE_MUL) * forceMul,
                propForce = (isCurbstomp and CURBSTOMP_PROP_FORCE_MUL or LEG_KICK_PROP_FORCE_MUL) * forceMul,
                push = (isCurbstomp and CURBSTOMP_PLAYER_PUSH or LEG_KICK_PLAYER_PUSH) * forceMul,
                fakeChance = isCurbstomp and CURBSTOMP_FAKE_CHANCE or LEG_KICK_FAKE_CHANCE,
                isCurbstomp = isCurbstomp,
            })

<<<<<<< HEAD
            -- running kick: a miss ragdolls you instantly, a hit never knocks you over
            if running and not landed then
                do
                    timer.Simple(0, function()
=======
            -- running kick: a miss ragdolls you instantly, a hit can still knock you off balance
            if running then
                local tired = 1 - math.Clamp(org.stamina[1] / org.stamina.max, 0, 1)
                local chance = RUNNING_KICK_FALL_CHANCE + tired * RUNNING_KICK_FALL_TIRED_ADD
                if not landed or math.Rand(0, 1) <= chance then
                    timer.Simple(landed and 0.12 or 0, function()
>>>>>>> ac58ccb8ce6870fd5d639be224dab681f10c4250
                        if IsValid(self) and self:Alive() and not hg.GetCurrentCharacter(self):IsRagdoll() then
                            self:PlayCustomAnims("")
                            hg.Fake(self)
                        end
                    end)
                end
            end
        end
    })
    self.InLegKick = CurTime() + speed - animstopAdjust
    self:SetNWFloat("InLegKick",CurTime() + speed - animstopAdjust)
end

hook.Add("HG_MovementCalc_2","HG-LegKickAnim",function(mul, ply, cmd, mv)
    if ply:GetNWFloat("InLegKick",0) > CurTime() then
        cmd:RemoveKey(IN_MOVELEFT)
        cmd:RemoveKey(IN_MOVERIGHT)
        cmd:RemoveKey(IN_JUMP)

        mv:RemoveKey(IN_MOVELEFT)
        mv:RemoveKey(IN_MOVERIGHT)
        mv:RemoveKey(IN_JUMP)

        mul[1] = math.min(math.max(0.001,1 - (ply:GetNWFloat("InLegKick",0) - CurTime()) * 2 ),1)

        if cmd:KeyDown(IN_DUCK) or ply:Crouching() then
            cmd:AddKey(IN_DUCK)
            mv:AddKey(IN_DUCK)
        else
            cmd:RemoveKey(IN_DUCK)
            mv:RemoveKey(IN_DUCK)
        end
    end
end)

concommand.Add("hg_kick",function(ply)
	if IsValid(ply.FakeRagdoll) and hg.FakeLegAttack then
		hg.FakeLegAttack(ply)
		return
	end

	ply:LegAttack()
end)

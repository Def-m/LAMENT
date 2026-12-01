ENT.Base = "base_brush"
ENT.Type = "brush"


-- Called when the entity first spawns
function ENT:Initialize()

	local w = self.max.x - self.min.x
	local l = self.max.y - self.min.y
	local h = self.max.z - self.min.z

	local min = Vector( 0 - ( w / 2 ), 0 - ( l / 2 ), 0 - ( h / 2 ) )
	local max = Vector( w / 2, l / 2, h / 2 )

	self:DrawShadow( false )
	self:SetCollisionBounds( min, max )
	self:SetSolid( SOLID_BBOX )
	self:SetCollisionGroup( COLLISION_GROUP_WORLD )
	self:SetMoveType( 0 )
	self:SetTrigger( true )

end

hg = hg or {}

local ENEMY_SIDE = {Combine = true, Metrocop = true, headcrabzombie = true}

-- the players something touching the exit stands for: a player, a fake ragdoll's owner,
-- or everyone sitting in a vehicle (driving the buggy through the exit used to do nothing)
local function PlayersFor(ent)
	if not IsValid(ent) then return {} end
	if ent:IsPlayer() then return {ent} end

	if ent:IsRagdoll() then
		local owner = hg.RagdollOwner and hg.RagdollOwner(ent)
		return IsValid(owner) and {owner} or {}
	end

	local list = {}
	for _, ply in player.Iterator() do
		local vehicle = ply:GetVehicle()
		if not IsValid(vehicle) then continue end
		if vehicle == ent or vehicle:GetParent() == ent or (ent.GetDriver and ent:GetDriver() == ply) then
			list[#list + 1] = ply
		end
	end
	return list
end

function ENT:Finish(ply)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.CoopFinished then return end

	-- Remove their vehicle
	if IsValid(ply:GetVehicle()) then
		ply:ExitVehicle()
	end

	if hg.CoopPersistence and hg.CoopPersistence.SavePlayerData then
		hg.CoopPersistence.SavePlayerData(ply)
	end

	ply.CoopFinished = true
	hg.MapCompleted = true
	hg.NextMap = self.map or ""

	-- Freeze them and make sure they don't push people away
	ply:KillSilent()

	local through, total = 0, 0
	for _, other in player.Iterator() do
		if other:Team() == TEAM_SPECTATOR or ENEMY_SIDE[other.PlayerClassName] then continue end
		if other.CoopFinished then through = through + 1 total = total + 1 elseif other:Alive() then total = total + 1 end
	end
	PrintMessage(HUD_PRINTTALK, ply:Nick() .. " reached the exit (" .. through .. "/" .. total .. ").")

	-- the first one through starts the countdown for the rest
	if hg.CoopCampaign and hg.CoopCampaign.ExitReached then
		hg.CoopCampaign.ExitReached(ply)
	end
end

-- Called when an entity touches me :D
function ENT:StartTouch( ent )
	for _, ply in ipairs(PlayersFor(ent)) do
		self:Finish(ply)
	end
end

-- backup for anything the touch misses (players in vehicles, noclip, ragdolled into the exit)
function ENT:Think()
	if not self.min or not self.max then return end
	for _, ent in ipairs(ents.FindInBox(self.min, self.max)) do
		if ent:IsPlayer() or ent:IsVehicle() then
			for _, ply in ipairs(PlayersFor(ent)) do
				self:Finish(ply)
			end
		end
	end
	self:NextThink(CurTime() + 0.5)
	return true
end

-- LAMENT: client-side FPS limiter for gWeather.
-- gWeather's server sends a particle message to each player many times a second, and every
-- message creates a whole new particle system (two on "extreme"), with no cap on how many are
-- alive at once. Impact splashes work the same way. This replaces those two receivers with the
-- same logic plus:
--   * a rate cap (particle systems / impacts per second)
--   * a cap on how many weather particle systems are alive at once (oldest stop emitting first)
--   * adaptive thinning: when your FPS drops under the target, fewer effects are created
--   * nothing is created while the game window isn't focused
-- Players can tune it with the lament_weather_* client convars below.

if SERVER then return end

local cv_rate     = CreateClientConVar("lament_weather_particle_rate", "18", true, false, "Max gWeather particle systems created per second", 1, 100)
local cv_live     = CreateClientConVar("lament_weather_max_particles", "20", true, false, "Max gWeather particle systems alive at once", 2, 200)
local cv_impacts  = CreateClientConVar("lament_weather_impact_rate", "10", true, false, "Max gWeather impact effects (splashes) per second", 0, 100)
local cv_adaptive = CreateClientConVar("lament_weather_adaptive", "1", true, false, "Thin out weather effects when FPS drops (1/0)")
local cv_target   = CreateClientConVar("lament_weather_fps_target", "60", true, false, "FPS the adaptive thinning tries to hold", 20, 300)

-- smoothed FPS -> 0.25..1 multiplier for the rates above
local smoothFPS = 60
local scale = 1
hook.Add("Think", "LAMENT_gWeather_FPS", function()
	if not gWeather or not IsValid(gWeather.CurrentWeather) then scale = 1 return end
	local ft = RealFrameTime()
	if ft <= 0 then return end
	smoothFPS = smoothFPS + (1 / ft - smoothFPS) * 0.05
	if cv_adaptive:GetBool() then
		scale = math.Clamp(smoothFPS / cv_target:GetFloat(), 0.25, 1)
	else
		scale = 1
	end
end)

local nextParticle, nextImpact = 0, 0

local function Allow(nextTime, rate)
	local now = RealTime()
	if now < nextTime then return false, nextTime end
	return true, now + 1 / math.max(rate * scale, 0.01)
end

-- live particle systems we created, oldest first
local live = {}

local function Track(p)
	if not IsValid(p) then return end
	live[#live + 1] = p

	-- drop dead ones, then stop the oldest past the cap
	local j = 0
	for i = 1, #live do
		if IsValid(live[i]) then j = j + 1 live[j] = live[i] end
	end
	for i = j + 1, #live do live[i] = nil end

	local max = cv_live:GetInt()
	while #live > max do
		local old = table.remove(live, 1)
		if IsValid(old) then old:StopEmission() end -- lets existing drops finish, no pop
	end
end

local function SetupParticle(p, pos)
	local lp = LocalPlayer()
	p:SetControlPoint(2, lp:GetPos())
	if lp:WaterLevel() > 2 then
		p:SetControlPoint(1, pos + Vector(0, 0, 400))
	else
		p:SetControlPoint(1, lp:GetPos() - Vector(0, 0, 1500 - lp:GetVelocity().z))
	end
	Track(p)
end

local cv_level -- gWeather's gw_particle_level, looked up once

local function ParticleAttach()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end

	local effect = net.ReadString()
	local pos = net.ReadVector() or lp:GetPos()
	local angles = net.ReadAngle()

	-- gWeather uses this elsewhere, keep it updated even when we skip drawing
	if lp.gWeather then lp.gWeather.ParticlePos = pos end

	if not system.HasFocus() then return end
	if not util.IsSkyboxVisibleFromPoint(lp:EyePos()) then return end

	cv_level = cv_level or GetConVar("gw_particle_level")
	local level = cv_level and cv_level:GetString() or "high"
	local rate = cv_rate:GetFloat()
	if level == "low" then rate = rate * 0.5 end

	local ok
	ok, nextParticle = Allow(nextParticle, rate)
	if not ok then return end

	local p = CreateParticleSystemNoEntity(effect, pos, angles)
	if IsValid(p) then SetupParticle(p, pos) end

	if level == "extreme" then
		local p2 = CreateParticleSystemNoEntity(effect, pos, angles)
		if IsValid(p2) then SetupParticle(p2, pos) end
	end
end

local cv_impactfx

local function ImpactEffect()
	cv_impactfx = cv_impactfx or GetConVar("gw_impacteffects")
	if cv_impactfx and cv_impactfx:GetInt() == 0 then return end
	if cv_impacts:GetFloat() <= 0 then return end
	if not system.HasFocus() then return end

	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if not util.IsSkyboxVisibleFromPoint(lp:EyePos()) then return end

	local ok
	ok, nextImpact = Allow(nextImpact, cv_impacts:GetFloat())
	if not ok then return end

	local particle = net.ReadString()
	local size = net.ReadFloat()
	local pos = net.ReadVector()
	local angle = net.ReadAngle()

	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetAngles(angle)
	fx:SetScale(size)
	util.Effect(particle, fx, nil, true)
end

-- gWeather registers its receivers when it loads; LAMENT may load before or after it,
-- so take over once the game is running and again if gWeather ever re-registers.
local function Install()
	if not gWeatherInstalled then return end
	if net.Receivers["gw_particleattach"] ~= ParticleAttach then
		net.Receive("gw_particleattach", ParticleAttach)
	end
	if net.Receivers["gw_luaparticleimapct"] ~= ImpactEffect then
		net.Receive("gw_luaparticleimapct", ImpactEffect)
	end
end

hook.Add("InitPostEntity", "LAMENT_gWeather_ClientInstall", Install)
timer.Create("LAMENT_gWeather_ClientInstall", 5, 0, Install)

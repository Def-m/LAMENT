-- VIP Escort setup for superadmins: evac type, vehicle, and where the call/evac/spawn points are.
-- Open it with the console command  vip_setup  or by typing  !vipsetup  in chat.
local MODE = MODE

util.AddNetworkString("vip_setup_open")
util.AddNetworkString("vip_setup_action")

local SETTINGS_FILE = "zbattle/vip_settings.json"

local function ReadAll()
	local data = util.JSONToTable(file.Read(SETTINGS_FILE, "DATA") or "") or {}
	return istable(data) and data or {}
end

function MODE:LoadSettings()
	local entry = ReadAll()[game.GetMap()] or {}
	return {
		evacType = VIP_EVAC_TYPES[entry.evacType] and entry.evacType or "point",
		vehicle = VIP_EVAC_VEHICLES[entry.vehicle] and entry.vehicle or "van",
	}
end

local function SaveSettings(settings)
	local all = ReadAll()
	all[game.GetMap()] = settings
	file.CreateDir("zbattle")
	file.Write(SETTINGS_FILE, util.TableToJSON(all, true))
end

local function SendMenu(ply)
	local points = {}
	for _, group in ipairs(VIP_POINT_GROUPS) do
		points[group] = {}
		for _, point in ipairs(zb.GetMapPoints(group) or {}) do
			if isvector(point.pos) then points[group][#points[group] + 1] = point.pos end
		end
	end
	net.Start("vip_setup_open")
		net.WriteTable(MODE:LoadSettings())
		net.WriteTable(points)
	net.Send(ply)
end

local function Open(ply)
	if not IsValid(ply) or not ply:IsSuperAdmin() then
		if IsValid(ply) then ply:ChatPrint("Only superadmins can set up VIP Escort.") end
		return
	end
	SendMenu(ply)
end

concommand.Add("vip_setup", function(ply) Open(ply) end)

hook.Add("PlayerSay", "VIP_SetupChat", function(ply, text)
	local cmd = string.lower(string.Trim(text or ""))
	if cmd == "!vipsetup" or cmd == "/vipsetup" then
		Open(ply)
		return ""
	end
end)

net.Receive("vip_setup_action", function(_, ply)
	if not IsValid(ply) or not ply:IsSuperAdmin() then return end
	if (ply.VIPSetupNext or 0) > CurTime() then return end
	ply.VIPSetupNext = CurTime() + 0.2

	local action = net.ReadString()
	local arg = net.ReadString()
	local settings = MODE:LoadSettings()

	if action == "evactype" and VIP_EVAC_TYPES[arg] then
		settings.evacType = arg
		SaveSettings(settings)
		ply:ChatPrint("VIP evac type set to: " .. VIP_EVAC_TYPES[arg] .. " (from the next VIP round).")
	elseif action == "vehicle" and VIP_EVAC_VEHICLES[arg] then
		settings.vehicle = arg
		SaveSettings(settings)
		ply:ChatPrint("VIP evac vehicle set to: " .. VIP_EVAC_VEHICLES[arg].name .. ".")
	elseif action == "add" and table.HasValue(VIP_POINT_GROUPS, arg) then
		-- drop it to the floor under the admin so a point placed while noclipping isn't left in the air
		local pos = ply:GetPos()
		local tr = util.TraceLine({start = pos + Vector(0, 0, 8), endpos = pos - Vector(0, 0, 2048), mask = MASK_PLAYERSOLID_BRUSHONLY})
		if tr.Hit and not tr.StartSolid then pos = tr.HitPos end
		local point = {pos = pos, ang = Angle(0, ply:EyeAngles().y, 0)}
		zb.CreateMapPoint(arg, point, true)
		ply:ChatPrint("Added a " .. zb.Points[arg].Name .. " at your position.")
	elseif action == "clear" and table.HasValue(VIP_POINT_GROUPS, arg) then
		zb.RemoveMapPoint(arg, nil, true, true)
		ply:ChatPrint("Cleared all " .. zb.Points[arg].Name .. " points. The mode picks one on its own when a group is empty.")
	elseif action == "undo" and table.HasValue(VIP_POINT_GROUPS, arg) then
		local points = zb.GetMapPoints(arg) or {}
		if #points > 0 then
			zb.RemoveMapPoint(arg, #points, true)
			ply:ChatPrint("Removed the last " .. zb.Points[arg].Name .. " point.")
		end
	else
		return
	end

	SendMenu(ply)
end)

-- vip_autopoints: works out good VIP points for the current map (the same way a round does when the
-- map has none) and saves them as admin points, so they can be checked with vip_setup and moved or
-- removed by hand. Replaces this map's existing VIP points.
concommand.Add("vip_autopoints", function(ply)
	if IsValid(ply) and not ply:IsSuperAdmin() then
		ply:ChatPrint("Only superadmins can do that.")
		return
	end
	local function Say(msg) if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end end

	local settings = MODE:LoadSettings()
	MODE.EvacType = settings.evacType
	MODE.EvacVehicle = settings.vehicle

	for _, group in ipairs(VIP_POINT_GROUPS) do zb.RemoveMapPoint(group, nil, true, true) end

	local found = {VIP_Defenders = {}, VIP_Attackers = {}, VIP_CallPoint = {}, VIP_Evac = {}}
	local function Add(group, pos, ang)
		if not isvector(pos) then return end
		for _, p in ipairs(found[group]) do
			if p.pos:DistToSqr(pos) < 300 * 300 then return end
		end
		table.insert(found[group], {pos = pos, ang = ang or Angle(0, 0, 0)})
	end

	local layout
	for _ = 1, 4 do
		layout = MODE:BuildLayout()
		Add("VIP_Defenders", layout.defend)
		Add("VIP_Attackers", layout.attack)
		for _, cell in ipairs(layout.cells) do Add("VIP_CallPoint", cell) end
		Add("VIP_Evac", layout.evac, layout.evacAng)
	end

	for group, points in pairs(found) do
		for _, point in ipairs(points) do zb.CreateMapPoint(group, point, true) end
	end

	Say(string.format("VIP points for %s: %d VIP/SWAT spawns, %d anarchist spawns, %d call points, %d evac points (%s, %d usable spots).",
		game.GetMap(), #found.VIP_Defenders, #found.VIP_Attackers, #found.VIP_CallPoint, #found.VIP_Evac,
		layout and layout.nav and "navmesh" or "no navmesh", layout and layout.spotCount or 0))
	Say("Check them with vip_setup. Clear a group there to go back to automatic picking for it.")
	if IsValid(ply) then SendMenu(ply) end
end)

-- LAMENT: VIP Escort
-- The VIP carries a phone. Get them to the call point, call the evac, survive the 30 second
-- wait (4 reinforcements land at the evac), then get the VIP onto the evac.
local MODE = MODE

MODE.name = "vip"
MODE.PrintName = "VIP Escort"
MODE.Chance = 0.04

MODE.LootSpawn = false
MODE.GuiltDisabled = true
MODE.OverrideSpawn = true
MODE.randomSpawns = false
MODE.shouldfreeze = false
MODE.start_time = 1
MODE.end_time = 7
MODE.ROUND_TIME = 600

MODE.IntroDuration = 7       -- round commence screen length (same as homicide)
MODE.CallRadius = 220        -- size of each hidden cell signal area (the VIP has to be inside one to call)
MODE.CellCount = 3           -- how many hidden cell areas there are each round (the VIP only needs one)
MODE.SignalRange = 3000      -- the phone starts beeping faster once a cell area is closer than this
MODE.CallDuration = 5        -- seconds the VIP has to stay on the line
MODE.EvacDelay = 30          -- seconds from the call until the evac is ready
MODE.EvacRadius = 170        -- point evac: how close the VIP has to get
MODE.VehicleRadius = 220     -- vehicle evac: how close to the vehicle the VIP has to get
MODE.Reinforcements = 4      -- extra defenders that spawn at the evac point after the call
MODE.MinPlayers = 3

-- stages (GetGlobalInt("VIP_Stage"))
VIP_STAGE_PREP = 0
VIP_STAGE_CALLPOINT = 1   -- get the VIP to the call point
VIP_STAGE_CALLING = 2     -- VIP is on the phone
VIP_STAGE_INBOUND = 3     -- evac is on its way (30 seconds)
VIP_STAGE_READY = 4       -- evac is here, get the VIP to it
VIP_STAGE_DONE = 5

VIP_EVAC_TYPES = {
	point = "Extraction point",
	vehicle = "Vehicle pickup",
}

-- vehicle evac options. class is tried first, the model is used as a static prop if the class is missing
VIP_EVAC_VEHICLES = {
	van = {name = "Van", class = "gtav_speedo", model = "models/props_vehicles/van001a_physics.mdl"},
	heli = {name = "Helicopter", class = "glide_gtav_polmav", model = "models/props_vehicles/van001a_physics.mdl"},
	hl2van = {name = "Old van (static prop)", model = "models/props_vehicles/van001a_physics.mdl"},
}

zb = zb or {}
zb.Points = zb.Points or {}
local groups = {
	VIP_Defenders = {"VIP: VIP and defender spawn", Color(60, 130, 255)},
	VIP_Attackers = {"VIP: attacker spawn", Color(190, 35, 35)},
	VIP_CallPoint = {"VIP: phone call point", Color(230, 210, 90)},
	VIP_Evac = {"VIP: evac point", Color(90, 230, 120)},
}
VIP_POINT_GROUPS = {"VIP_CallPoint", "VIP_Evac", "VIP_Defenders", "VIP_Attackers"}
for key, info in pairs(groups) do
	zb.Points[key] = zb.Points[key] or {}
	zb.Points[key].Name = info[1]
	zb.Points[key].Color = info[2]
end

--\\ Loadouts (edited in the ESC menu loadout screen, same editor as the homicide loadouts)
-- group: items that share a group can't be taken together (one primary, one vest, ...)
-- addons: type "ammo" gives extra magazines, type "attachment" installs an attachment
local function Ammo(parent, cost)
	return {cost = cost or 2, name = "Extra Magazines", parent = parent, type = "ammo", extraClips = 2, desc = "Start with two extra magazines."}
end
local function Att(parent, attachment, name, group, cost)
	return {cost = cost or 2, name = name, parent = parent, type = "attachment", attachment = attachment, attachmentGroup = group}
end

local medical = {
	["weapon_bandage_sh"] = {cost = 1, name = "Bandage", group = nil},
	["weapon_bigbandage_sh"] = {cost = 2, name = "Big Bandage"},
	["weapon_tourniquet"] = {cost = 1, name = "Tourniquet"},
	["weapon_painkillers_tpik"] = {cost = 1, name = "Painkillers"},
	["weapon_adrenaline"] = {cost = 2, name = "Epipen"},
	["weapon_medkit_sh"] = {cost = 4, name = "Medkit"},
}

local function With(base, extra)
	local out = {}
	for k, v in pairs(base) do out[k] = table.Copy(v) end
	for k, v in pairs(extra) do out[k] = v end
	return out
end

-- the VIP doesn't pick a loadout, they always get this (plus the phone)
MODE.VIPKit = {
	weapons = {"weapon_m9beretta"},
	armor = {"ent_armor_vest3", "ent_armor_helmet3"}, -- UNTAR body armor + UNTAR helmet
}

-- defenders and the evac team always get the SWAT armor and helmet
MODE.DefenderArmor = {"vest_sobr3", "helmet_sobr1"} -- SOBR Kora-Kulon Armor III + SOBR LShZ-2DTM Helmet III

MODE.LoadoutRoles = {
	defender = {
		-- defenders always wear the SWAT vest and helmet (see MODE.DefenderArmor), so no armor to buy here
		title = "DEFENDER",
		maxPoints = 30,
		convar = "lament_vip_defender_loadout",
		items = With(medical, {
			["weapon_m4a1"] = {cost = 14, name = "M4A1", group = "primary"},
			["weapon_hk416"] = {cost = 15, name = "HK416", group = "primary"},
			["weapon_mk18"] = {cost = 14, name = "Mk18", group = "primary"},
			["weapon_mp5"] = {cost = 10, name = "MP5", group = "primary"},
			["weapon_mp7"] = {cost = 11, name = "MP7", group = "primary"},
			["weapon_ump45"] = {cost = 10, name = "UMP-45", group = "primary"},
			["weapon_sr25"] = {cost = 16, name = "SR-25", group = "primary"},
			["weapon_m590a1"] = {cost = 10, name = "M590A1", group = "primary"},
			["weapon_spas12"] = {cost = 11, name = "SPAS-12", group = "primary"},
			["weapon_glock17"] = {cost = 4, name = "Glock 17", group = "secondary"},
			["weapon_m9beretta"] = {cost = 4, name = "Beretta M9", group = "secondary"},
			["weapon_fn45"] = {cost = 4, name = "FNX-45", group = "secondary"},
			["weapon_usp"] = {cost = 4, name = "HK USP", group = "secondary"},
			["weapon_deagle"] = {cost = 6, name = "Desert Eagle", group = "secondary"},
			["weapon_combatknife"] = {cost = 1, name = "Combat Knife"},
			["weapon_taser"] = {cost = 3, name = "Taser"},
			["weapon_handcuffs"] = {cost = 2, name = "Handcuffs"},
			["weapon_hg_flashbang_tpik"] = {cost = 3, name = "Flashbang"},
			["weapon_hg_smokenade_tpik"] = {cost = 2, name = "Smoke Grenade"},
			["weapon_ballistic_shield"] = {cost = 6, name = "Ballistic Shield"},
			["weapon_ram"] = {cost = 3, name = "Battering Ram"},
			["weapon_walkie_talkie"] = {cost = 1, name = "Walkie-Talkie"},
			["weapon_morphine"] = {cost = 2, name = "Morphine"},
			["ent_armor_mask1"] = {cost = 2, name = "Ballistic Mask", icon = "entities/ent_jack_gmod_ezarmor_ballisticmask.png", group = "mask"},
		}),
		addons = {
			["vip_m4a1_ammo"] = Ammo("weapon_m4a1"),
			["vip_m4a1_holo"] = Att("weapon_m4a1", "holo14", "Holo Sight", "optic"),
			["vip_m4a1_laser"] = Att("weapon_m4a1", "laser2", "Laser", "laser", 1),
			["vip_hk416_ammo"] = Ammo("weapon_hk416"),
			["vip_mk18_ammo"] = Ammo("weapon_mk18"),
			["vip_mp5_ammo"] = Ammo("weapon_mp5"),
			["vip_mp7_ammo"] = Ammo("weapon_mp7"),
			["vip_ump45_ammo"] = Ammo("weapon_ump45"),
			["vip_sr25_ammo"] = Ammo("weapon_sr25"),
			["vip_sr25_scope"] = Att("weapon_sr25", "optic6", "Scope", "optic"),
			["vip_m590a1_ammo"] = Ammo("weapon_m590a1"),
			["vip_spas12_ammo"] = Ammo("weapon_spas12"),
			["vip_glock_ammo"] = Ammo("weapon_glock17", 1),
			["vip_glock_silencer"] = Att("weapon_glock17", "supressor2", "Suppressor", "suppressor"),
			["vip_m9_ammo"] = Ammo("weapon_m9beretta", 1),
			["vip_fn45_ammo"] = Ammo("weapon_fn45", 1),
			["vip_usp_ammo"] = Ammo("weapon_usp", 1),
			["vip_deagle_ammo"] = Ammo("weapon_deagle", 1),
		},
		default = {weapons = {"weapon_m4a1", "weapon_glock17", "weapon_medkit_sh"}},
		presets = {
			{name = "Rifleman", loadout = {weapons = {"weapon_m4a1", "vip_m4a1_holo", "vip_m4a1_ammo", "weapon_glock17", "weapon_bandage_sh"}}},
			{name = "Breacher", loadout = {weapons = {"weapon_m590a1", "vip_m590a1_ammo", "weapon_glock17", "weapon_ram", "weapon_hg_flashbang_tpik"}}},
			{name = "Medic", loadout = {weapons = {"weapon_mp5", "weapon_m9beretta", "weapon_medkit_sh", "weapon_bigbandage_sh", "weapon_tourniquet", "weapon_morphine", "weapon_adrenaline"}}},
			{name = "Shield", loadout = {weapons = {"weapon_ballistic_shield", "weapon_deagle", "vip_deagle_ammo", "weapon_mp5"}}},
		},
	},
	attacker = {
		title = "ATTACKER",
		maxPoints = 30,
		convar = "lament_vip_attacker_loadout",
		items = With(medical, {
			["weapon_akm"] = {cost = 13, name = "AKM", group = "primary"},
			["weapon_ak74"] = {cost = 13, name = "AK-74", group = "primary"},
			["weapon_ak74u"] = {cost = 11, name = "AKS-74U", group = "primary"},
			["weapon_sks"] = {cost = 10, name = "SKS", group = "primary"},
			["weapon_mosinnagant"] = {cost = 9, name = "Mosin-Nagant", group = "primary"},
			["weapon_svd"] = {cost = 17, name = "SVD", group = "primary"},
			["weapon_rpk"] = {cost = 16, name = "RPK", group = "primary"},
			["weapon_saiga12"] = {cost = 11, name = "Saiga-12", group = "primary"},
			["weapon_remington870_sawed_off"] = {cost = 7, name = "Sawed-off 870", group = "primary"},
			["weapon_mac11"] = {cost = 8, name = "MAC-11", group = "primary"},
			["weapon_uzi"] = {cost = 8, name = "Uzi", group = "primary"},
			["weapon_draco"] = {cost = 10, name = "Draco", group = "primary"},
			["weapon_pm"] = {cost = 3, name = "Makarov PM", group = "secondary"},
			["weapon_cz75"] = {cost = 4, name = "CZ 75", group = "secondary"},
			["weapon_glock17"] = {cost = 4, name = "Glock 17", group = "secondary"},
			["weapon_revolver2"] = {cost = 5, name = "Revolver", group = "secondary"},
			["weapon_deagle"] = {cost = 6, name = "Desert Eagle", group = "secondary"},
			["weapon_pocketknife"] = {cost = 1, name = "Pocket Knife"},
			["weapon_hg_machete"] = {cost = 2, name = "Machete"},
			["weapon_hg_molotov_tpik"] = {cost = 3, name = "Molotov"},
			["weapon_hg_eft_rgd5"] = {cost = 4, name = "RGD-5 Grenade"},
			["weapon_hg_pipebomb_tpik"] = {cost = 4, name = "Pipe Bomb"},
			["weapon_hg_smokenade_tpik"] = {cost = 2, name = "Smoke Grenade"},
			["weapon_hg_jam"] = {cost = 1, name = "Door Jam"},
			["weapon_walkie_talkie"] = {cost = 1, name = "Walkie-Talkie"},
			["ent_armor_vest4"] = {cost = 4, name = "Body Armor", group = "vest"},
			["ent_armor_vest_riot"] = {cost = 2, name = "MVD Riot Vest", icon = "entities/ent_jack_gmod_ezarmor_stab.png", group = "vest"},
			["ent_armor_helmet1"] = {cost = 2, name = "Helmet", group = "helmet"},
			["ent_armor_mask2"] = {cost = 2, name = "M40 Gas Mask", icon = "vgui/icons/gasmask", group = "mask"},
		}),
		addons = {
			["vip_akm_ammo"] = Ammo("weapon_akm"),
			["vip_ak74_ammo"] = Ammo("weapon_ak74"),
			["vip_ak74u_ammo"] = Ammo("weapon_ak74u"),
			["vip_sks_ammo"] = Ammo("weapon_sks"),
			["vip_mosin_ammo"] = Ammo("weapon_mosinnagant"),
			["vip_svd_ammo"] = Ammo("weapon_svd"),
			["vip_rpk_ammo"] = Ammo("weapon_rpk"),
			["vip_saiga_ammo"] = Ammo("weapon_saiga12"),
			["vip_sawedoff_ammo"] = Ammo("weapon_remington870_sawed_off"),
			["vip_mac11_ammo"] = Ammo("weapon_mac11"),
			["vip_uzi_ammo"] = Ammo("weapon_uzi"),
			["vip_draco_ammo"] = Ammo("weapon_draco"),
			["vip_pm_ammo"] = Ammo("weapon_pm", 1),
			["vip_cz75_ammo"] = Ammo("weapon_cz75", 1),
			["vip_glock_ammo"] = Ammo("weapon_glock17", 1),
			["vip_revolver_ammo"] = Ammo("weapon_revolver2", 1),
			["vip_deagle_ammo"] = Ammo("weapon_deagle", 1),
		},
		default = {weapons = {"weapon_akm", "weapon_pm", "weapon_bandage_sh", "ent_armor_vest4"}},
		presets = {
			{name = "Gunman", loadout = {weapons = {"weapon_akm", "vip_akm_ammo", "weapon_pm", "ent_armor_vest4", "ent_armor_helmet1", "weapon_bandage_sh"}}},
			{name = "Marksman", loadout = {weapons = {"weapon_svd", "weapon_pm", "weapon_bandage_sh", "weapon_tourniquet", "ent_armor_vest_riot"}}},
			{name = "Rusher", loadout = {weapons = {"weapon_uzi", "vip_uzi_ammo", "weapon_hg_molotov_tpik", "weapon_hg_eft_rgd5", "weapon_hg_machete", "ent_armor_vest4", "weapon_bandage_sh"}}},
		},
	},
}

-- builds the exclusion table (items in the same group exclude each other) the loadout editor uses
function MODE.GetLoadoutExclusions(def)
	local exclusions = {}
	for id, info in pairs(def.items) do
		if not info.group then continue end
		for otherId, otherInfo in pairs(def.items) do
			if otherId ~= id and otherInfo.group == info.group then
				exclusions[id] = exclusions[id] or {}
				exclusions[id][otherId] = true
			end
		end
	end
	return exclusions
end

function MODE.GetLoadoutAddonOrder(def)
	local order = {}
	for addonId, info in SortedPairs(def.addons) do
		order[info.parent] = order[info.parent] or {}
		table.insert(order[info.parent], addonId)
	end
	return order
end

-- same rules as the loadout editor: known ids, no clashing groups, addons need their parent, under budget
function MODE.SanitizeLoadout(def, raw)
	local result = {}
	if not istable(raw) or not istable(raw.weapons) then return result end
	local points, taken, groupsUsed, attachmentGroups = 0, {}, {}, {}

	for _, id in ipairs(raw.weapons) do
		local info = isstring(id) and def.items[id]
		if not info or taken[id] then continue end
		if info.group and groupsUsed[info.group] then continue end
		if points + info.cost > def.maxPoints then continue end
		taken[id] = true
		if info.group then groupsUsed[info.group] = true end
		points = points + info.cost
		result[#result + 1] = id
	end

	for _, id in ipairs(raw.weapons) do
		local info = isstring(id) and def.addons[id]
		if not info or taken[id] or not taken[info.parent] then continue end
		local groupKey = info.attachmentGroup and (info.parent .. ":" .. info.attachmentGroup)
		if groupKey and attachmentGroups[groupKey] then continue end
		if points + info.cost > def.maxPoints then continue end
		taken[id] = true
		if groupKey then attachmentGroups[groupKey] = true end
		points = points + info.cost
		result[#result + 1] = id
	end

	return result
end

if CLIENT then
	for _, def in pairs(MODE.LoadoutRoles) do
		if not ConVarExists(def.convar) then
			CreateClientConVar(def.convar, "", true, true, "Saved VIP Escort " .. string.lower(def.title) .. " loadout")
		end
	end
end

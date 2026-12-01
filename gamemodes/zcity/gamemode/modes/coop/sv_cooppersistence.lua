

hg = hg or {}
hg.CoopPersistence = hg.CoopPersistence or {}
local COOP = hg.CoopCampaign

local SAVE_PATH = "coop_persistence/"


file.CreateDir(SAVE_PATH)

function hg.CoopPersistence.GetSavePath()
    return SAVE_PATH .. "session_data.json"
end

function hg.CoopPersistence.SaveAllPlayers()
    local data = {}

    for steamid, playerData in pairs(hg.CoopPersistence.PendingSave or {}) do
        data[steamid] = playerData
    end

    if table.Count(data) > 0 then
        file.Write(hg.CoopPersistence.GetSavePath(), util.TableToJSON(data, true))
    end
end

function hg.CoopPersistence.LoadAllPlayers()
    local path = hg.CoopPersistence.GetSavePath()
    local content = file.Read(path, "DATA")
    local data = content and util.JSONToTable(content) or nil

    hg.CoopPersistence.Expected = {}
    hg.CoopPersistence.ResumedCampaign = nil

    if istable(data) and next(data) then
        hg.CoopPersistence.LoadedData = data
        -- everyone who made it through the last map is on their way: wait for them
        for steamid in pairs(data) do hg.CoopPersistence.Expected[steamid] = true end
        return data
    end

    -- nothing carried over from a map change: if the saved campaign continues on this map, use its gear
    local save = COOP and COOP.LoadCampaignSave and COOP.LoadCampaignSave()
    if save and save.map == string.lower(game.GetMap()) and istable(save.players) then
        hg.CoopPersistence.LoadedData = table.Copy(save.players)
        hg.CoopPersistence.ResumedCampaign = true
        return hg.CoopPersistence.LoadedData
    end

    hg.CoopPersistence.LoadedData = {}
    return {}
end

-- SteamIDs of the players who finished the last map (the co-op start waits for them to load in)
function hg.CoopPersistence.ExpectedPlayers()
    return hg.CoopPersistence.Expected or {}
end


function hg.CoopPersistence.ClearSavedData()
    hg.CoopPersistence.PendingSave = {}
    hg.CoopPersistence.LoadedData = {}
    hg.CoopPersistence.Expected = {}
    file.Delete(hg.CoopPersistence.GetSavePath())
end


function hg.CoopPersistence.SavePlayerData(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local steamid = ply:SteamID()
    hg.CoopPersistence.PendingSave = hg.CoopPersistence.PendingSave or {}

    local weaponsData = {}
    local inv = ply:GetNetVar("Inventory", {})

    if inv.Weapons then
        for wepClass, wepData in pairs(inv.Weapons) do
            if wepClass == "hg_sling" or wepClass == "hg_brassknuckles" or wepClass == "hg_flashlight" then
                weaponsData[wepClass] = true
            elseif IsValid(wepData) and wepData:IsWeapon() then
                if wepData.GetInfo then
                    weaponsData[wepClass] = wepData:GetInfo()
                else
                    weaponsData[wepClass] = {
                        Clip1 = wepData:Clip1(),
                        Clip2 = wepData:Clip2()
                    }
                end
            else
                weaponsData[wepClass] = true
            end
        end
    end

    for _, wep in ipairs(ply:GetWeapons()) do
        local wepClass = wep:GetClass()
        if wepClass == "weapon_hands_sh" or wepClass == "weapon_zombclaws" then continue end

        if not weaponsData[wepClass] then
            if wep.GetInfo then
                weaponsData[wepClass] = wep:GetInfo()
            else
                weaponsData[wepClass] = {
                    Clip1 = wep:Clip1(),
                    Clip2 = wep:Clip2()
                }
            end
        end
    end

    local ammoData = {}
    for ammoID, count in pairs(ply:GetAmmo()) do
        if count > 0 then
            local ammoName = game.GetAmmoName(ammoID)
            if ammoName then
                ammoData[ammoName] = count
            end
        end
    end

    local armorData = {}
    if ply.armors then
        for placement, armorName in pairs(ply.armors) do
            armorData[placement] = armorName
        end
    end

    local armorHealthData = {}
    if ply.armors_health then
        for placement, health in pairs(ply.armors_health) do
            armorHealthData[placement] = health
        end
    end

    -- zb.GiveRole only tells the client, so the server keeps its own copy of the role (ply.CoopRole).
    -- The old code read ply.role here, which is never set on the server: everyone came back as "Refugee".
    local roleName = ply.CoopRole or (ply.PlayerClassName == "Gordon" and "Freeman") or ply.PlayerClassName or "Rebel"
    local roleColor = (ply.PlayerClassName == "Gordon" and Color(255, 155, 0)) or Color(255, 155, 0)

    local playerClass = ply.PlayerClassName or "Refugee"
    -- the classes clear ply.subClass as soon as they're set up, so co-op tracks it in ply.CoopSubClass
    local subClass = ply.CoopSubClass

    local hevData = nil
    if ply.HEV and ply:GetNetVar("HEVSuit") then
        hevData = {
            Power = ply.HEV.Power,
            Medicine = ply.HEV.Medicine,
            Morphine = ply.HEV.Morphine
        }
    end

    hg.CoopPersistence.PendingSave[steamid] = {
        Weapons = weaponsData,
        Ammo = ammoData,
        Armor = armorData,
        Armor_health = armorHealthData,
        Attachments = inv.Attachments or {},
        Role = roleName,
        RoleColor = {roleColor.r, roleColor.g, roleColor.b},
        PlayerClass = playerClass,
        SubClass = subClass,
        Health = ply:Health(),
        MaxHealth = ply:GetMaxHealth(),
        HEV = hevData,
        Nick = ply:Nick()
    }
end


function hg.CoopPersistence.RestorePlayerData(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end

    local steamid = ply:SteamID()
    local data = hg.CoopPersistence.LoadedData and hg.CoopPersistence.LoadedData[steamid]

    if not data then return false end
    data.Weapons = data.Weapons or {}

    ply:SetSuppressPickupNotices(true)
    ply.noSound = true

    local inv = ply:GetNetVar("Inventory", {})
    inv.Weapons = inv.Weapons or {}
    inv.Ammo = inv.Ammo or {}
    inv.Attachments = data.Attachments or {}

    if data.Weapons["hg_sling"] then
        inv.Weapons["hg_sling"] = true
    end
    if data.Weapons["hg_brassknuckles"] then
        inv.Weapons["hg_brassknuckles"] = true
    end
    if data.Weapons["hg_flashlight"] then
        inv.Weapons["hg_flashlight"] = true
    end

    ply:SetNetVar("Inventory", inv)

    for wepClass, wepData in pairs(data.Weapons) do
        if wepClass == "hg_sling" or wepClass == "hg_brassknuckles" or wepClass == "hg_flashlight" then
            continue
        end

        -- saves made before the weapon renames still load
        wepClass = hg.CanonicalWeaponClass and hg.CanonicalWeaponClass(wepClass) or wepClass
        if not weapons.GetStored(wepClass) then continue end

        local wep = ply:Give(wepClass)
        if IsValid(wep) then
            if istable(wepData) then
                if wep.SetInfo then
                    wep:SetInfo(wepData)
                else
                    if wepData.Clip1 then wep:SetClip1(wepData.Clip1) end
                    if wepData.Clip2 then wep:SetClip2(wepData.Clip2) end
                end
            end
        end
    end

    for ammoName, count in pairs(data.Ammo or {}) do
        ply:GiveAmmo(count, ammoName, true)
    end

    if data.Armor and hg.AddArmor then
        for placement, armorName in pairs(data.Armor) do
            hg.AddArmor(ply, armorName)
        end
    end

    if data.Armor_health then
        ply.armors_health = ply.armors_health or {}
        for placement, health in pairs(data.Armor_health) do
            ply.armors_health[placement] = health
        end
    end

    if data.Health then
        ply:SetHealth(math.max(data.Health, 50))
    end

    if data.HEV then
        ply.HEV = ply.HEV or {}
        ply.HEV.Power = data.HEV.Power or 75
        ply.HEV.Medicine = data.HEV.Medicine or 600
        ply.HEV.Morphine = data.HEV.Morphine or 4
    end

    timer.Simple(0.1, function()
        if IsValid(ply) then
            ply.noSound = false
            ply:SetSuppressPickupNotices(false)
        end
    end)

    return true, data
end

function hg.CoopPersistence.HasSurvivedGordon()
    local loadedData = hg.CoopPersistence.LoadedData or {}

    for steamid, data in pairs(loadedData) do
        if data.PlayerClass == "Gordon" or data.Role == "Freeman" then
            return true, steamid
        end
    end

    return false, nil
end

function hg.CoopPersistence.GetPlayerData(steamid)
    return hg.CoopPersistence.LoadedData and hg.CoopPersistence.LoadedData[steamid]
end

function hg.CoopPersistence.MarkPlayerRestored(steamid)
    if hg.CoopPersistence.LoadedData then
        hg.CoopPersistence.LoadedData[steamid] = nil
    end
end

--\\ campaign save: written at the end of every chapter, used by "Save & Quit" and the RTV FEATURED row
local CAMPAIGN_FILE = SAVE_PATH .. "campaign.json"

function COOP.SaveCampaign(map)
    if not isstring(map) or map == "" then return end
    local data = {
        map = string.lower(map),
        chapter = COOP.ChapterIndex(map),
        saved = os.time(),
        players = table.Copy(hg.CoopPersistence.PendingSave or {}),
    }
    file.CreateDir(SAVE_PATH)
    file.Write(CAMPAIGN_FILE, util.TableToJSON(data, true))
end

function COOP.LoadCampaignSave()
    local content = file.Read(CAMPAIGN_FILE, "DATA")
    if not content then return end
    local data = util.JSONToTable(content)
    if not istable(data) or not isstring(data.map) or data.map == "" then return end
    data.map = string.lower(data.map)
    return data
end

function COOP.ClearCampaignSave()
    if file.Exists(CAMPAIGN_FILE, "DATA") then file.Delete(CAMPAIGN_FILE) end
end

hook.Add("ShutDown", "CoopPersistence_SaveOnShutdown", function()
    if CurrentRound and CurrentRound().name == "coop" and hg.MapCompleted then
        hg.CoopPersistence.SaveAllPlayers()
    end
end)

hook.Add("InitPostEntity", "CoopPersistence_LoadOnStart", function()
    timer.Simple(1, function()
        hg.CoopPersistence.LoadAllPlayers()
    end)
end)

-- the session file only carries gear from one co-op map to the next; anything else wipes it
-- (the campaign save in campaign.json stays)
hook.Add("ZB_PreRoundStart", "CoopPersistence_ClearOnModeChange", function()
    local nextRound = zb.nextround or "hmcd"
    local nextMode = zb:GetMode(nextRound)

    if nextMode ~= "coop" then
        hg.CoopPersistence.ClearSavedData()
    end
end)

hook.Add("ZB_StartRound", "CoopPersistence_ClearPending", function()
    if CurrentRound and CurrentRound().name == "coop" then
        hg.CoopPersistence.PendingSave = {}
    end
end)

-- (late joiners are spawned and equipped by the mode itself now, see MODE:SpawnLateJoiner in sv_coop.lua.
-- The old PlayerSpawn hook here also caught players who had just possessed an unarmed NPC and
-- teleported them back to the start of the map.)

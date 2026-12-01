local MODE = MODE

zb = zb or {}
zb.Points = zb.Points or {}

zb.Points.HMCD_COOP_SPAWN = zb.Points.HMCD_COOP_SPAWN or {}
zb.Points.HMCD_COOP_SPAWN.Color = Color(255,255,255)
zb.Points.HMCD_COOP_SPAWN.Name = "HMCD_COOP_SPAWN"

-- LAMENT: HL2 co-op only runs on Half-Life 2 maps (plus Episode One and Two), and it is the only
-- mode those maps run. See libraries/sh_mapmodes.lua.
if zb.RegisterMapMode then
	zb.RegisterMapMode("coop", {prefixes = {"d1_", "d2_", "d3_", "ep1_", "ep2_"}})
end

-- what everyone starts with on a map: "citizen" (nothing), "refugee" (light), "rebel" (full kit)
MODE.Maps = {
    ["d1_trainstation_01"] = {PlayerEqipment = "citizen"},
    ["d1_trainstation_02"] = {PlayerEqipment = "citizen"},
    ["d1_trainstation_03"] = {PlayerEqipment = "citizen"},
    ["d1_trainstation_04"] = {PlayerEqipment = "citizen"},
    ["d1_trainstation_05"] = {PlayerEqipment = "citizen"},
    ["d1_trainstation_06"] = {PlayerEqipment = "refugee"},
    ["d1_canals_01"] = {PlayerEqipment = "refugee"},
    ["d1_canals_01a"] = {PlayerEqipment = "refugee"},
    ["d1_canals_02"] = {PlayerEqipment = "refugee"},
    ["d1_canals_03"] = {PlayerEqipment = "refugee"},
    ["d1_canals_05"] = {PlayerEqipment = "refugee"},
    ["d1_canals_06"] = {PlayerEqipment = "refugee"},
    ["d1_canals_07"] = {PlayerEqipment = "refugee"},
    ["d1_canals_08"] = {PlayerEqipment = "refugee"},
    ["d1_canals_09"] = {PlayerEqipment = "refugee"},
    ["d1_canals_10"] = {PlayerEqipment = "refugee"},
    ["d1_canals_11"] = {PlayerEqipment = "refugee"},
    ["d1_canals_12"] = {PlayerEqipment = "refugee"},
    ["d1_canals_13"] = {PlayerEqipment = "refugee"},
    ["d1_eli_01"] = {PlayerEqipment = "refugee"},
    ["d1_eli_02"] = {PlayerEqipment = "refugee"},
    ["d1_town_01"] = {PlayerEqipment = "rebel"},
    ["d1_town_01a"] = {PlayerEqipment = "rebel"},
    ["d1_town_02"] = {PlayerEqipment = "rebel"},
    ["d1_town_02a"] = {PlayerEqipment = "rebel"},
    ["d1_town_03"] = {PlayerEqipment = "rebel"},
    ["d1_town_04"] = {PlayerEqipment = "rebel"},
    ["d1_town_05"] = {PlayerEqipment = "rebel"},
}

-- every other HL2 / episode map: matched by prefix (the old "d2_*" key was never looked up)
MODE.MapPrefixes = {
    {"d2_", "rebel"},
    {"d3_", "rebel"},
    {"ep1_", "rebel"},
    {"ep2_", "rebel"},
}

function MODE:GetMapData(map)
    map = string.lower(map or game.GetMap())
    if self.Maps[map] then return self.Maps[map] end
    for _, rule in ipairs(self.MapPrefixes or {}) do
        if string.sub(map, 1, #rule[1]) == rule[1] then return {PlayerEqipment = rule[2]} end
    end
    return {PlayerEqipment = "rebel"}
end

--\\ campaign: chapters in play order.
-- Maps that the real game sends you back to (d1_town_02, d2_coast_07, ep2_outland_02) are only listed
-- once; when an exit leads back to a map that was already played, co-op moves on to the next map here.
hg = hg or {}
hg.CoopCampaign = hg.CoopCampaign or {}
local COOP = hg.CoopCampaign

COOP.Chapters = {
    -- Point Insertion stays in the list so the chapter numbers match the game, but the campaign skips it
    {game = "Half-Life 2", name = "Point Insertion", maps = {}},
    {game = "Half-Life 2", name = "\"A Red Letter Day\"", maps = {"d1_trainstation_05", "d1_trainstation_06"}},
    {game = "Half-Life 2", name = "Route Kanal", maps = {"d1_canals_01", "d1_canals_01a", "d1_canals_02", "d1_canals_03", "d1_canals_05"}},
    {game = "Half-Life 2", name = "Water Hazard", maps = {"d1_canals_06", "d1_canals_07", "d1_canals_08", "d1_canals_09", "d1_canals_10", "d1_canals_11", "d1_canals_12", "d1_canals_13"}},
    {game = "Half-Life 2", name = "Black Mesa East", maps = {"d1_eli_01", "d1_eli_02"}},
    {game = "Half-Life 2", name = "\"We Don't Go To Ravenholm...\"", maps = {"d1_town_01", "d1_town_01a", "d1_town_02", "d1_town_03", "d1_town_02a", "d1_town_04", "d1_town_05"}},
    {game = "Half-Life 2", name = "Highway 17", maps = {"d2_coast_01", "d2_coast_03", "d2_coast_04", "d2_coast_05", "d2_coast_07", "d2_coast_08"}},
    {game = "Half-Life 2", name = "Sandtraps", maps = {"d2_coast_09", "d2_coast_10", "d2_coast_11", "d2_coast_12", "d2_prison_01"}},
    {game = "Half-Life 2", name = "Nova Prospekt", maps = {"d2_prison_02", "d2_prison_03", "d2_prison_04", "d2_prison_05"}},
    {game = "Half-Life 2", name = "Entanglement", maps = {"d2_prison_06", "d2_prison_07", "d2_prison_08", "d3_c17_01"}},
    {game = "Half-Life 2", name = "Anticitizen One", maps = {"d3_c17_02", "d3_c17_03", "d3_c17_04", "d3_c17_05", "d3_c17_06a", "d3_c17_06b", "d3_c17_07", "d3_c17_08"}},
    {game = "Half-Life 2", name = "\"Follow Freeman!\"", maps = {"d3_c17_09", "d3_c17_10a", "d3_c17_10b", "d3_c17_11", "d3_c17_12", "d3_c17_12b", "d3_c17_13"}},
    {game = "Half-Life 2", name = "Our Benefactors", maps = {"d3_citadel_01", "d3_citadel_02", "d3_citadel_03", "d3_citadel_04", "d3_citadel_05"}},
    {game = "Half-Life 2", name = "Dark Energy", maps = {"d3_breen_01"}},

    {game = "Episode One", name = "Undue Alarm", maps = {"ep1_citadel_00", "ep1_citadel_01", "ep1_citadel_02", "ep1_citadel_02b"}},
    {game = "Episode One", name = "Direct Intervention", maps = {"ep1_citadel_03", "ep1_citadel_04"}},
    {game = "Episode One", name = "Lowlife", maps = {"ep1_c17_00", "ep1_c17_00a"}},
    {game = "Episode One", name = "Urban Flight", maps = {"ep1_c17_01", "ep1_c17_01a", "ep1_c17_02", "ep1_c17_02b", "ep1_c17_02a"}},
    {game = "Episode One", name = "Exit 17", maps = {"ep1_c17_05", "ep1_c17_06"}},

    {game = "Episode Two", name = "To the White Forest", maps = {"ep2_outland_01", "ep2_outland_01a"}},
    {game = "Episode Two", name = "This Vortal Coil", maps = {"ep2_outland_02", "ep2_outland_03", "ep2_outland_04"}},
    {game = "Episode Two", name = "Freeman Pontifex", maps = {"ep2_outland_05", "ep2_outland_06"}},
    {game = "Episode Two", name = "Riding Shotgun", maps = {"ep2_outland_06a", "ep2_outland_07", "ep2_outland_08"}},
    {game = "Episode Two", name = "Under the Radar", maps = {"ep2_outland_09", "ep2_outland_10", "ep2_outland_10a"}},
    {game = "Episode Two", name = "Our Mutual Fiend", maps = {"ep2_outland_11", "ep2_outland_11a", "ep2_outland_11b", "ep2_outland_12"}},
    {game = "Episode Two", name = "T-Minus One", maps = {"ep2_outland_12a"}},
}

-- maps the campaign skips: loading one in co-op sends everyone on to the map given here
COOP.SkipMaps = {
    ["d1_trainstation_01"] = "d1_trainstation_05",
    ["d1_trainstation_02"] = "d1_trainstation_05",
    ["d1_trainstation_03"] = "d1_trainstation_05",
    ["d1_trainstation_04"] = "d1_trainstation_05",
}

-- a new campaign starts here (Chapter 2: "A Red Letter Day")
COOP.FirstChapter = 2

-- flat play order + lookups
COOP.MapList = {}
COOP.MapIndexOf = {}
COOP.MapChapterOf = {}
do
    local numberInGame = {}
    for chapterIndex, chapter in ipairs(COOP.Chapters) do
        numberInGame[chapter.game] = (numberInGame[chapter.game] or 0) + 1
        chapter.number = numberInGame[chapter.game]
        for _, map in ipairs(chapter.maps) do
            COOP.MapList[#COOP.MapList + 1] = map
            COOP.MapIndexOf[map] = #COOP.MapList
            COOP.MapChapterOf[map] = chapterIndex
        end
    end
end

function COOP.MapIndex(map)
    return map and COOP.MapIndexOf[string.lower(map)]
end

function COOP.ChapterIndex(map)
    return map and COOP.MapChapterOf[string.lower(map)]
end

-- "Chapter 4: Water Hazard"
function COOP.ChapterTitle(index)
    local chapter = COOP.Chapters[index or 0]
    if not chapter then return "" end
    return "Chapter " .. chapter.number .. ": " .. chapter.name
end

-- "Half-Life 2 · Chapter 4: Water Hazard"
function COOP.ChapterLongTitle(index)
    local chapter = COOP.Chapters[index or 0]
    if not chapter then return "" end
    return chapter.game .. " · " .. COOP.ChapterTitle(index)
end

local function Installed(map)
    return isstring(map) and map ~= "" and file.Exists("maps/" .. map .. ".bsp", "GAME")
end
COOP.Installed = Installed

-- the next installed map after this one in the campaign
function COOP.NextMapInCampaign(map)
    local index = COOP.MapIndex(map)
    if not index then return end
    for i = index + 1, #COOP.MapList do
        if Installed(COOP.MapList[i]) then return COOP.MapList[i] end
    end
end

-- the first installed map of a chapter
function COOP.ChapterStartMap(index)
    local chapter = COOP.Chapters[index or 0]
    if not chapter then return end
    for _, map in ipairs(chapter.maps) do
        if Installed(map) then return map end
    end
end

-- true when going from `from` to `to` starts a new chapter
function COOP.IsChapterBoundary(from, to)
    local a, b = COOP.ChapterIndex(from), COOP.ChapterIndex(to)
    return a ~= nil and b ~= nil and a ~= b
end

-- votes at the end of a chapter
COOP_VOTE_CONTINUE = 1
COOP_VOTE_QUIT = 2

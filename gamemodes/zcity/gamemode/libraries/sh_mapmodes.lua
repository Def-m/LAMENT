-- LAMENT: map-locked game modes.
-- Some modes only make sense on their own maps, and those maps only run that mode:
--   HL2 CO-OP      -> Half-Life 2 / Episode One / Episode Two campaign maps (d1_, d2_, d3_, ep1_, ep2_)
--   Battle Royale  -> dz_blacksite, gm_blacksite, dz_county, gm_county (and any other dz_ map)
--
-- A mode registers its maps from its own sh_ file:
--   zb.RegisterMapMode("br", {maps = {"gm_county", ...}, prefixes = {"dz_"}})
-- Server owners can add maps later (any shared/server file that loads after the modes):
--   zb.AddMapModeMap("br", "gm_mynewbrmap")
--
-- The round system uses zb.GetMapLockedMode() to force the mode on its maps and to keep it off
-- every other map. The map vote uses the same list to keep these maps out of the normal map
-- pool and show them in the FEATURED row instead.
zb = zb or {}
zb.MapModes = zb.MapModes or {}

local lockCache = {}

local function ToSet(list)
	local set = {}
	for k, v in pairs(list or {}) do
		if isstring(k) and v == true then
			set[string.lower(k)] = true
		elseif isstring(v) then
			set[string.lower(v)] = true
		end
	end
	return set
end

function zb.RegisterMapMode(name, def)
	def = def or {}

	local old = zb.MapModes[name]
	local maps = ToSet(def.maps)
	-- maps added with zb.AddMapModeMap before a reload stay in
	if old and old.extra then
		for map in pairs(old.extra) do maps[map] = true end
	end

	local prefixes = {}
	for _, prefix in ipairs(def.prefixes or {}) do prefixes[#prefixes + 1] = string.lower(prefix) end

	def.name = name
	def.maps = maps
	def.prefixes = prefixes
	def.extra = old and old.extra or {}

	-- keep server-side extras (featured entries etc.) a mode may have attached on an earlier load
	if old then
		for k, v in pairs(old) do
			if def[k] == nil then def[k] = v end
		end
	end

	zb.MapModes[name] = def
	lockCache = {}
	return def
end

function zb.AddMapModeMap(name, map)
	local def = zb.MapModes[name]
	if not def or not isstring(map) then return end
	map = string.lower(map)
	def.maps[map] = true
	def.extra[map] = true
	lockCache = {}
end

function zb.MapModeMatches(def, map)
	if not def then return false end
	map = string.lower(map or "")
	if map == "" then return false end
	if def.maps[map] then return true end
	for _, prefix in ipairs(def.prefixes) do
		if string.sub(map, 1, #prefix) == prefix then return true end
	end
	if isfunction(def.match) and def.match(map) then return true end
	return false
end

-- the mode this map belongs to (nil for normal maps)
function zb.GetMapLockedMode(map)
	map = string.lower(map or game.GetMap())
	local hit = lockCache[map]
	if hit ~= nil then return hit or nil end

	local found = false
	for name, def in SortedPairs(zb.MapModes) do
		if zb.MapModeMatches(def, map) then
			found = name
			break
		end
	end

	lockCache[map] = found
	return found or nil
end

function zb.IsMapLockedModeName(name)
	return isstring(name) and zb.MapModes[name] ~= nil
end

function zb.IsMapModeMap(map)
	return zb.GetMapLockedMode(map) ~= nil
end

function zb.MapInstalled(map)
	return isstring(map) and map ~= "" and file.Exists("maps/" .. map .. ".bsp", "GAME")
end

-- every installed map that belongs to this mode (sorted)
function zb.GetMapModeMaps(name)
	local def = zb.MapModes[name]
	local list = {}
	if not def then return list end
	for _, path in ipairs(file.Find("maps/*.bsp", "GAME")) do
		local map = string.lower(string.sub(path, 1, -5))
		if zb.MapModeMatches(def, map) then list[#list + 1] = map end
	end
	table.sort(list)
	return list
end

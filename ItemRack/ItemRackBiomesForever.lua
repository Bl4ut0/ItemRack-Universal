-- Forever (1.60.1+) biome/area-tag provider.
-- Exits immediately on non-Forever clients without allocating tables.
if not ItemRack or not ItemRack.IsForever or not ItemRack.IsForever() then
	return
end

ItemRack.Biomes = ItemRack.Biomes or {}
local Biomes = ItemRack.Biomes

Biomes.Known = {
	"Swamp",
	"Haunted",
	"Wasteland",
	"Desert",
	"Snow",
	"Mountainous",
	"Forest",
	"Grassland",
	"City",
	"Stronghold",
	"Underground",
}

-- Curated Forever zone/subzone -> biome tag mappings.
-- Zones and raid wings can carry multiple biome tags simultaneously.
Biomes.ZoneTags = {
	-- Swamp
	["Dustwallow Marsh"] = { Swamp = true },
	["Swamp of Sorrows"] = { Forest = true, Swamp = true, Haunted = true },
	["Un'Goro Crater"] = { Swamp = true, Forest = true },
	["Wailing Caverns"] = { Swamp = true, Underground = true },
	["Maraudon"] = { Swamp = true, Underground = true },
	-- Haunted / Wasteland
	["Tirisfal Glades"] = { Forest = true, Wasteland = true, Haunted = true },
	["Silverpine Forest"] = { Forest = true, Haunted = true },
	["Western Plaguelands"] = { Haunted = true, Wasteland = true },
	["Eastern Plaguelands"] = { Haunted = true, Wasteland = true },
	["Deadwind Pass"] = { Haunted = true, Wasteland = true },
	["Duskwood"] = { Forest = true, Haunted = true },
	["Scholomance"] = { Haunted = true, Stronghold = true, Underground = true },
	["Stratholme"] = { Haunted = true, City = true },
	["Naxxramas"] = { Haunted = true, Stronghold = true },
	-- Desert
	["The Barrens"] = { Desert = true, Wasteland = true, Grassland = true },
	["Desolace"] = { Desert = true, Wasteland = true },
	["Thousand Needles"] = { Desert = true },
	["Badlands"] = { Desert = true, Wasteland = true },
	["Tanaris"] = { Desert = true },
	["Silithus"] = { Desert = true, Wasteland = true },
	["Zul'Farrak"] = { Desert = true },
	["Uldaman"] = { Desert = true, Underground = true },
	-- Snow / Mountainous
	["Dun Morogh"] = { Snow = true, Mountainous = true },
	["Winterspring"] = { Snow = true, Forest = true },
	["Alterac Mountains"] = { Snow = true, Mountainous = true },
	["Alterac Valley"] = { Snow = true, Mountainous = true },
	["Searing Gorge"] = { Mountainous = true, Wasteland = true },
	["Burning Steppes"] = { Mountainous = true, Wasteland = true },
	["Blackrock Mountain"] = { Mountainous = true, Underground = true },
	-- Forest / Grassland
	["Elwynn Forest"] = { Forest = true },
	["Teldrassil"] = { Forest = true },
	["Darkshore"] = { Forest = true },
	["Ashenvale"] = { Forest = true },
	["Feralas"] = { Forest = true },
	["Felwood"] = { Forest = true, Haunted = true },
	["Stranglethorn Vale"] = { Forest = true, Grassland = true },
	["Arathi Highlands"] = { Grassland = true },
	["Mulgore"] = { Grassland = true },
	["Westfall"] = { Grassland = true },
	["Loch Modan"] = { Grassland = true, Mountainous = true },
	["Redridge Mountains"] = { Mountainous = true, Forest = true },
	["Wetlands"] = { Swamp = true, Grassland = true },
	["Hillsbrad Foothills"] = { Grassland = true },
	["The Hinterlands"] = { Forest = true, Mountainous = true },
	["Azshara"] = { Forest = true },
	["Stonetalon Mountains"] = { Mountainous = true, Wasteland = true },
	["Blasted Lands"] = { Wasteland = true },
	-- Cities / Strongholds
	["Undercity"] = { City = true, Wasteland = true, Haunted = true, Underground = true },
	["Stormwind City"] = { City = true, Stronghold = true },
	["Ironforge"] = { City = true, Stronghold = true, Underground = true },
	["Darnassus"] = { City = true, Forest = true },
	["Orgrimmar"] = { City = true, Stronghold = true, Desert = true },
	["Thunder Bluff"] = { City = true, Grassland = true },
}

function ItemRack.GetKnownBiomes()
	return Biomes.Known
end

-- Returns a set table { [biomeTag] = true, ... } for the player's current location.
-- Checks any native Forever C_Biome API if present, then merges curated zone/subzone tags.
function ItemRack.GetActiveBiomes(zoneText, subZoneText)
	local active = {}
	if C_Biome and type(C_Biome.GetActiveBiomes) == "function" then
		local ok, list = pcall(C_Biome.GetActiveBiomes)
		if ok and type(list) == "table" then
			for k, v in pairs(list) do
				if type(k) == "string" and v then
					active[k] = true
				elseif type(v) == "string" then
					active[v] = true
				end
			end
		end
	end
	local z = zoneText or (GetRealZoneText and GetRealZoneText()) or ""
	local sz = subZoneText or (GetSubZoneText and GetSubZoneText()) or ""
	local zTags = Biomes.ZoneTags[z]
	if zTags then
		for tag, enabled in pairs(zTags) do
			if enabled then active[tag] = true end
		end
	end
	local szTags = Biomes.ZoneTags[sz]
	if szTags then
		for tag, enabled in pairs(szTags) do
			if enabled then active[tag] = true end
		end
	end
	return active
end

function ItemRack.HasBiomeMatch(requiredBiomes, activeBiomes)
	if type(requiredBiomes) ~= "table" or type(activeBiomes) ~= "table" then
		return false
	end
	for biome, enabled in pairs(requiredBiomes) do
		if enabled and activeBiomes[biome] then
			return true
		end
	end
	return false
end

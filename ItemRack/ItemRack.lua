local addonName, addon = ...
_G[addonName] = addon
addon.DisplayName = "ItemRack Universal"

local _

-- Blizzard Keybinding UI localization strings
-- These globals provide the human-readable names displayed in ESC > Keybindings > AddOns > ItemRack
-- CLICK bindings require _G["BINDING_NAME_<full action string>"] format (spaces/colons included)
BINDING_HEADER_ITEMRACK = addon.DisplayName
_G["BINDING_NAME_CLICK ItemRackButton0:LeftButton"]  = "Ammo (Slot 0)"
_G["BINDING_NAME_CLICK ItemRackButton1:LeftButton"]  = "Head (Slot 1)"
_G["BINDING_NAME_CLICK ItemRackButton2:LeftButton"]  = "Neck (Slot 2)"
_G["BINDING_NAME_CLICK ItemRackButton3:LeftButton"]  = "Shoulder (Slot 3)"
_G["BINDING_NAME_CLICK ItemRackButton4:LeftButton"]  = "Shirt (Slot 4)"
_G["BINDING_NAME_CLICK ItemRackButton5:LeftButton"]  = "Chest / Robe (Slot 5)"
_G["BINDING_NAME_CLICK ItemRackButton6:LeftButton"]  = "Waist (Slot 6)"
_G["BINDING_NAME_CLICK ItemRackButton7:LeftButton"]  = "Legs (Slot 7)"
_G["BINDING_NAME_CLICK ItemRackButton8:LeftButton"]  = "Feet (Slot 8)"
_G["BINDING_NAME_CLICK ItemRackButton9:LeftButton"]  = "Wrist (Slot 9)"
_G["BINDING_NAME_CLICK ItemRackButton10:LeftButton"] = "Hands (Slot 10)"
_G["BINDING_NAME_CLICK ItemRackButton11:LeftButton"] = "Finger 1 (Slot 11)"
_G["BINDING_NAME_CLICK ItemRackButton12:LeftButton"] = "Finger 2 (Slot 12)"
_G["BINDING_NAME_CLICK ItemRackButton13:LeftButton"] = "Trinket 1 (Slot 13)"
_G["BINDING_NAME_CLICK ItemRackButton14:LeftButton"] = "Trinket 2 (Slot 14)"
_G["BINDING_NAME_CLICK ItemRackButton15:LeftButton"] = "Back / Cloak (Slot 15)"
_G["BINDING_NAME_CLICK ItemRackButton16:LeftButton"] = "Main Hand / Two-Hand (Slot 16)"
_G["BINDING_NAME_CLICK ItemRackButton17:LeftButton"] = "Off Hand / Shield / Held In Off-hand (Slot 17)"
_G["BINDING_NAME_CLICK ItemRackButton18:LeftButton"] = "Ranged / Wand / Thrown / Relic (Slot 18)"
_G["BINDING_NAME_CLICK ItemRackButton19:LeftButton"] = "Tabard (Slot 19)"

-- Compatibility shims for addon management APIs (moved to C_AddOns in TBC 2.5.5+)
local GetAddOnMetadata = GetAddOnMetadata or (C_AddOns and C_AddOns.GetAddOnMetadata)
local EnableAddOn = EnableAddOn or (C_AddOns and C_AddOns.EnableAddOn)
local DisableAddOn = DisableAddOn or (C_AddOns and C_AddOns.DisableAddOn)
local LoadAddOn = LoadAddOn or (C_AddOns and C_AddOns.LoadAddOn)
local IsAddOnLoaded = IsAddOnLoaded or (C_AddOns and C_AddOns.IsAddOnLoaded)
local GetAddOnInfo = GetAddOnInfo or (C_AddOns and C_AddOns.GetAddOnInfo)
local GetNumAddOns = GetNumAddOns or (C_AddOns and C_AddOns.GetNumAddOns)

local wowver, wowbuild, wowbuilddate, wowtoc = GetBuildInfo()
ItemRack.Version = GetAddOnMetadata(addonName, "Version") or "Dev"
-- Derive the diagnostic build identifier from the packaged TOC so source,
-- tags, and release archives cannot drift through a missed manual edit.
ItemRack.BuildID = ItemRack.Version == "Dev" and "Dev" or ("v"..ItemRack.Version)

-- Global Debug System
-- Usage: ItemRack.Debug("Queue", "some message", someVar)
-- Enable:  /script ItemRack.DebugTags.Queue = true
-- Disable: /script ItemRack.DebugTags.Queue = false
-- Enable all: /script ItemRack.DebugAll = true
ItemRack.DebugTags = { -- per-tag toggles; explicit defaults allow /itemrack debug <tag> before master debug is enabled
	Events = false,
	Equip = false,
	Queue = false,
	CombatQueue = false,
	API = false,
	UI = false,
	Combat = false,
	Breakouts = false,
	SpecialItems = false
}
ItemRack.DebugAll = false -- master override to enable all tags

ItemRack.DebugChat = false -- whether to print debug messages to the chat frame

function ItemRack.Debug(tag, ...)
	if not ItemRack.DebugAll and not ItemRack.DebugTags[tag] then return end
	if ItemRack.DebugChat then
		local text = "|cff00ff00[IR-" .. tag .. "]|r"
		for i=1, select("#", ...) do
			local val = select(i, ...)
			text = text .. " " .. tostring(val)
		end
		ItemRack.Print(text)
	end
	if ItemRack.DebugAll or ItemRack.DebugTags[tag] then
		if not ItemRack.LogBuffer then ItemRack.LogBuffer = {} end
		local text = "[IR-" .. tag .. "]"
		for i=1, select("#", ...) do
			local val = select(i, ...)
			text = text .. " " .. tostring(val)
		end
		table.insert(ItemRack.LogBuffer, date("[%H:%M:%S] ") .. text)
		if #ItemRack.LogBuffer > 5000 then table.remove(ItemRack.LogBuffer, 1) end
	end
end

function ItemRack.PrintDebugStatus()
	local states = {}
	local sortedTags = { "Events", "Equip", "Queue", "CombatQueue", "API", "UI", "Combat", "Breakouts", "SpecialItems" }
	for _, tag in ipairs(sortedTags) do
		local state = ItemRack.DebugTags[tag] and "|cff00ff00ON|r" or "|cffff0000OFF|r"
		table.insert(states, tag .. "=" .. state)
	end
	ItemRack.Print("Debug Status: MasterAll=" .. (ItemRack.DebugAll and "|cff00ff00ON|r" or "|cffff0000OFF|r") .. ", Chat=" .. (ItemRack.DebugChat and "|cff00ff00ON|r" or "|cffff0000OFF|r"))
	ItemRack.Print("Layers: " .. table.concat(states, ", "))
	if ItemRack.SpecialItems then
		local active=ItemRack.SpecialItems.IsTraceActive()
		ItemRack.Print("Special-item capture: "..(active and (math.ceil(ItemRack.SpecialItems.TraceUntil-GetTime()).." seconds remaining") or "OFF/expired"))
	end
end

-- by Mikinho - Fix for latest update for Classic Era/SoD v11504 & Modern/Camelot 1.60+
local GetMouseFocus = GetMouseFocus
if not GetMouseFocus and GetMouseFoci then
	GetMouseFocus = function()
		local foci = GetMouseFoci()
		return foci and foci[1]
	end
	_G.GetMouseFocus = GetMouseFocus
end

-- Compatibility shim for MouseIsOver (removed in Modern/Camelot 1.60+)
if not MouseIsOver then
	MouseIsOver = function(frame, ...)
		return (frame and frame.IsMouseOver and frame:IsMouseOver(...)) and true or false
	end
	_G.MouseIsOver = MouseIsOver
end



-- Compatibility shim for CastingInfo/ChannelInfo (moved to UnitCastingInfo/UnitChannelInfo in some versions)
local CastingInfo = CastingInfo or function() return UnitCastingInfo("player") end
local ChannelInfo = ChannelInfo or function() return UnitChannelInfo("player") end

-- Compatibility shims for Talent APIs (Modern/Cata+ uses C_SpecializationInfo namespace)
-- These MUST be global (not local) so other ItemRack files can access them
if not GetActiveTalentGroup and C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
	GetActiveTalentGroup = C_SpecializationInfo.GetActiveSpecGroup
end
if not SetActiveTalentGroup and C_SpecializationInfo and C_SpecializationInfo.SetActiveSpecGroup then
	SetActiveTalentGroup = C_SpecializationInfo.SetActiveSpecGroup
end
if not GetNumTalentGroups then
	if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups then
		GetNumTalentGroups = C_SpecializationInfo.GetNumSpecGroups
	elseif _G.GetNumSpecGroups then
		GetNumTalentGroups = _G.GetNumSpecGroups
	end
end
if not GetTalentTabInfo and C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
	GetTalentTabInfo = function(specializationIndex, isInspect, isPet, groupIndex)
		local specId, name, description, icon, role, primaryStat, pointsSpent, background, previewPointsSpent, isUnlocked = C_SpecializationInfo.GetSpecializationInfo(specializationIndex, isInspect, isPet, nil, nil, groupIndex)
		return specId, name, description, icon, pointsSpent, background, previewPointsSpent, isUnlocked
	end
end
if not GetNumTalentTabs and C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID then
	GetNumTalentTabs = function()
		local _, _, classID = UnitClass("player")
		return classID and C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 3
	end
end

-- Safe aura lookup for player across all client versions (Retail/Classic/TBC/Wrath/Cata).
-- Protected against nil-unpack errors in Blizzard's AuraUtil during Edit Mode or UI transitions,
-- and shielded against modern client secret number values during tainted execution.
function ItemRack.FindPlayerAura(buff, spellID)
	if not buff then return nil end
	-- Ordinary on-use effects use this shared reader, including clients without
	-- UnitBuff. An item catalog entry is not needed for a normal player aura.
	local function public(value)
		return not issecretvalue or not issecretvalue(value)
	end
	if not public(buff) then return nil end
	spellID = public(spellID) and type(spellID)=="number" and spellID or nil
	-- Item-linked self effects may be helpful or harmful. Existing event callers
	-- that supply only a buff name keep their helpful-only lookup semantics.
	local filters
	if spellID then
		filters = ItemRack.AuraFiltersBoth
		if not filters then
			filters = {"HELPFUL","HARMFUL"}
			ItemRack.AuraFiltersBoth = filters
		end
	else
		filters = ItemRack.AuraFiltersHelpful
		if not filters then
			filters = {"HELPFUL"}
			ItemRack.AuraFiltersHelpful = filters
		end
	end
	if C_UnitAuras then
		if spellID and C_UnitAuras.GetUnitAuraBySpellID then
			local ok,aura=pcall(C_UnitAuras.GetUnitAuraBySpellID,"player",spellID)
			if ok and public(aura) and type(aura)=="table" then return buff end
		end
		if C_UnitAuras.GetAuraDataBySpellName then
			for _,filter in ipairs(filters) do
				local ok,aura=pcall(C_UnitAuras.GetAuraDataBySpellName,"player",buff,filter)
				if ok and public(aura) and type(aura)=="table" then return buff end
			end
		end
		if C_UnitAuras.GetAuraDataByIndex then
			for _,filter in ipairs(filters) do
				for index=1,40 do
					local ok,aura=pcall(C_UnitAuras.GetAuraDataByIndex,"player",index,filter)
					if not ok or not public(aura) or type(aura)~="table" then break end
					if (public(aura.name) and aura.name==buff)
						or (spellID and public(aura.spellId) and aura.spellId==spellID) then return buff end
				end
			end
		end
	end
	if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellName then
		local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellName, buff)
		if ok and aura then
			if issecretvalue and issecretvalue(aura) then
				return buff
			end
			local auraName = type(aura) == "table" and aura.name or nil
			if auraName then
				if issecretvalue and issecretvalue(auraName) then
					return buff
				end
				return auraName
			end
			return buff
		end
	end
	if AuraUtil and AuraUtil.FindAuraByName and AuraUtil.FindAuraByName ~= ItemRack.FindAuraByName then
		local ok, result = pcall(AuraUtil.FindAuraByName, buff, "player")
		if ok and result then
			if issecretvalue and issecretvalue(result) then
				return buff
			end
			return result
		end
	end
	if UnitBuff then
		for i = 1, 40 do
			local ok, name = pcall(UnitBuff, "player", i)
			if not ok or not name then break end
			if issecretvalue and issecretvalue(name) then
				-- Cannot compare secret values directly
			elseif name == buff then
				return name
			end
		end
	end
	if spellID and UnitDebuff then
		for index=1,40 do
			local ok,name=pcall(UnitDebuff,"player",index)
			if not ok or not public(name) or not name then break end
			if name==buff then return name end
		end
	end
	return nil
end

-- Safe internal aura search by name and unit across all client versions.
-- Completely self-contained within ItemRack to prevent tainting Blizzard's secure AuraUtil table.
function ItemRack.FindAuraByName(name, unit, filter)
	if not name then return nil end
	unit = unit or "player"
	if unit == "player" then
		return ItemRack.FindPlayerAura(name)
	end
	if UnitBuff then
		for i = 1, 40 do
			local ok, buffName = pcall(UnitBuff, unit, i, filter)
			if not ok or not buffName then break end
			if issecretvalue and issecretvalue(buffName) then
				-- Cannot compare secret values directly
			elseif buffName == name then
				return buffName
			end
		end
	end
	if UnitDebuff then
		for i = 1, 40 do
			local ok, debuffName = pcall(UnitDebuff, unit, i, filter)
			if not ok or not debuffName then break end
			if issecretvalue and issecretvalue(debuffName) then
				-- Cannot compare secret values directly
			elseif debuffName == name then
				return debuffName
			end
		end
	end
	return nil
end

-- Backward compatibility for legacy custom event scripts only in clients where Blizzard does NOT provide AuraUtil (e.g. TBC 2.5.5).
-- NEVER touch, add fields to, or modify _G.AuraUtil if it already exists, as doing so taints Blizzard's aura library in modern clients.
if not _G.AuraUtil then
	_G.AuraUtil = {
		FindAuraByName = ItemRack.FindAuraByName
	}
end

-- Compatibility shims for Item APIs (may not have globals if deprecation fallbacks disabled)
local GetItemInfo = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo)
local GetItemCount = _G.GetItemCount or (C_Item and C_Item.GetItemCount)
if not GetItemFamily then
	GetItemFamily = function(item)
		if not item then return 0 end
		if C_Item and C_Item.GetItemFamily then
			local num = tonumber(item)
			local ok, family = pcall(C_Item.GetItemFamily, num or item)
			if ok and type(family) == "number" then
				return family
			end
		end
		return 0
	end
	_G.GetItemFamily = GetItemFamily
end
local GetItemFamily = _G.GetItemFamily
local IsEquippableItem = _G.IsEquippableItem or (C_Item and C_Item.IsEquippableItem)

if not IsEquippableItem then
	IsEquippableItem = function(item)
		if not item or item == 0 or item == "0" then return false end
		if C_Item and C_Item.IsEquippableItem then
			local num = tonumber(item)
			local ok, isEquippable = pcall(C_Item.IsEquippableItem, num or item)
			if ok then return isEquippable and true or false end
		end
		return false
	end
	_G.IsEquippableItem = IsEquippableItem
end
local IsEquippableItem = _G.IsEquippableItem

if not IsEquippedItem then
	IsEquippedItem = function(item)
		if not item or item == 0 or item == "0" then return false end
		if C_Item and C_Item.IsEquippedItem then
			local num = tonumber(item)
			local ok, isEquipped = pcall(C_Item.IsEquippedItem, num or item)
			if ok then return isEquipped and true or false end
		end
		return false
	end
	_G.IsEquippedItem = IsEquippedItem
end
local IsEquippedItem = _G.IsEquippedItem

function ItemRack.IsPlayerMoving()
	local ok, moving = pcall(function()
		local speed = GetUnitSpeed and GetUnitSpeed("player")
		-- Forever: GetUnitSpeed can return a secret number while tainted; comparing it is blocked.
		if issecretvalue and issecretvalue(speed) then
			return nil
		end
		if speed ~= nil then
			return speed > 0
		end
		return nil
	end)
	if ok and moving ~= nil then
		ItemRack.PlayerIsMoving = moving
		return moving
	end
	return ItemRack.PlayerIsMoving or false
end

function ItemRack.IsClassic()
	-- Classic Era / Forever: legacy 1.x and modern six-digit 1.x TOCs.
	if (wowtoc >= 10000 and wowtoc < 20000) or (wowtoc >= 100000 and wowtoc < 200000) then
		return true
	end
	return WOW_PROJECT_CLASSIC and WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
end

function ItemRack.IsForever()
	return wowtoc >= 16000 and wowtoc < 17000
end

function ItemRack.IsBCC()
	-- TBC 2.5.5 Anniversary Edition: check TOC version (20000-29999) or project ID
	if wowtoc >= 20000 and wowtoc < 30000 then
		return true
	end
	return WOW_PROJECT_BURNING_CRUSADE_CLASSIC and WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
end

function ItemRack.IsWrath()
	-- WotLK: TOC version 30000-39999
	if wowtoc >= 30000 and wowtoc < 40000 then
		return true
	end
	return WOW_PROJECT_WRATH_CLASSIC and WOW_PROJECT_ID == WOW_PROJECT_WRATH_CLASSIC
end

function ItemRack.IsCata()
	return wowtoc >= 40000 and wowtoc < 50000
end

-- [[ Season of Discovery Runes ]]
function ItemRack.IsEngravingActive()
	return C_Engraving and C_Engraving.IsEngravingEnabled()
end

ItemRack.RuneIconCache = {}
ItemRack.RuneIconsCVar = "alwaysShowRuneIcons"
ItemRack.RuneIconSettings = { ShowRuneIcons = "OFF" }

function ItemRack.GetRuneIconsEnabled()
	if not ItemRack.IsEngravingActive() then return false end
	if C_CVar and C_CVar.GetCVarBool then
		return C_CVar.GetCVarBool(ItemRack.RuneIconsCVar)
	end
	return GetCVar and GetCVar(ItemRack.RuneIconsCVar) == "1"
end

function ItemRack.SyncRuneIconSetting()
	ItemRack.RuneIconSettings.ShowRuneIcons = ItemRack.GetRuneIconsEnabled() and "ON" or "OFF"
	return ItemRack.RuneIconSettings.ShowRuneIcons
end

function ItemRack.SetRuneIconsEnabled(enabled)
	local value = (enabled == true or enabled == "ON") and "1" or "0"
	ItemRack.RuneIconSettings.ShowRuneIcons = value == "1" and "ON" or "OFF"
	if C_CVar and C_CVar.SetCVar then
		C_CVar.SetCVar(ItemRack.RuneIconsCVar,value)
	elseif SetCVar then
		SetCVar(ItemRack.RuneIconsCVar,value)
	end
	ItemRack.SyncRuneIconSetting()
	if ItemRack.RefreshRuneIconOverlays then
		ItemRack.RefreshRuneIconOverlays()
	end
end

function ItemRack.CacheRuneInfo(runeInfo)
	if runeInfo and runeInfo.skillLineAbilityID and runeInfo.skillLineAbilityID ~= 0 and runeInfo.iconTexture then
		ItemRack.RuneIconCache[runeInfo.skillLineAbilityID] = runeInfo.iconTexture
	end
end

do
	if ItemRack.IsEngravingActive() then
		local function GetRuneSuffix(rune_info)
			local runeID = rune_info and rune_info.skillLineAbilityID or 0
			ItemRack.CacheRuneInfo(rune_info)
			return ":runeid:"..tostring(runeID)
		end

		function ItemRack.GetRuneInfoAtLocation(bag, slot)
			if slot then
				-- The main bank uses a negative container ID, which the engraving
				-- inventory APIs reject. Convert it to its inventory-slot equivalent.
				if bag == BANK_CONTAINER then
					local inventorySlot = BankButtonIDToInvSlotID and BankButtonIDToInvSlotID(slot)
					if inventorySlot and C_Engraving.GetRuneForEquipmentSlot then
						local ok,runeInfo = pcall(C_Engraving.GetRuneForEquipmentSlot,inventorySlot)
						if ok then return runeInfo end
					end
					return nil
				elseif type(bag) ~= "number" or bag < 0 then
					return nil
				end
				if C_Engraving.GetRuneForInventorySlot then
					local ok,runeInfo = pcall(C_Engraving.GetRuneForInventorySlot,bag,slot)
					if ok then return runeInfo end
				end
				return nil
			else
				if type(bag) == "number" and bag >= 0 and C_Engraving.GetRuneForEquipmentSlot then
					local ok,runeInfo = pcall(C_Engraving.GetRuneForEquipmentSlot,bag)
					if ok then return runeInfo end
				end
				return nil
			end
		end

		function ItemRack.AppendRuneID(bag, slot)
			-- Read the nilable rune getter first. During bank initialization SoD's
			-- engravable predicate can lag behind rune data that is already readable.
			local runeInfo = ItemRack.GetRuneInfoAtLocation(bag,slot)
			if runeInfo then
				return GetRuneSuffix(runeInfo)
			end

			local isEngravable
			if slot then
				if bag == BANK_CONTAINER then
					local inventorySlot = BankButtonIDToInvSlotID and BankButtonIDToInvSlotID(slot)
					if inventorySlot and C_Engraving.IsEquipmentSlotEngravable then
						local ok,result = pcall(C_Engraving.IsEquipmentSlotEngravable,inventorySlot)
						isEngravable = ok and result
					end
				elseif type(bag) == "number" and bag >= 0 then
					if C_Engraving.IsInventorySlotEngravable then
						local ok,result = pcall(C_Engraving.IsInventorySlotEngravable,bag,slot)
						isEngravable = ok and result
					end
				end
			elseif type(bag) == "number" and bag >= 0 and C_Engraving.IsEquipmentSlotEngravable then
				local ok,result = pcall(C_Engraving.IsEquipmentSlotEngravable,bag)
				isEngravable = ok and result
			end

			if isEngravable then
				return GetRuneSuffix(nil)
			end
			return ""
		end
	end
end

local GetContainerNumSlots, GetContainerNumFreeSlots, GetContainerItemLink, GetContainerItemID, GetContainerItemCooldown, GetContainerItemInfo, GetItemCooldown, PickupContainerItem, ContainerIDToInventoryID
if C_Container then
	GetContainerNumSlots = C_Container.GetContainerNumSlots
	GetContainerNumFreeSlots = C_Container.GetContainerNumFreeSlots
	GetContainerItemLink = C_Container.GetContainerItemLink
	GetContainerItemID = C_Container.GetContainerItemID
	GetContainerItemCooldown = C_Container.GetContainerItemCooldown
	GetItemCooldown = C_Container.GetItemCooldown
	PickupContainerItem = C_Container.PickupContainerItem
	ContainerIDToInventoryID = C_Container.ContainerIDToInventoryID
	GetContainerItemInfo = function(bag, slot)
		local info = C_Container.GetContainerItemInfo(bag, slot)
		if info then
			return info.iconFileID, info.stackCount, info.isLocked, info.quality, info.isReadable, info.hasLoot, info.hyperlink, info.isFiltered, info.hasNoValue, info.itemID, info.isBound
		else
			return
		end
	end
else
	GetContainerNumSlots, GetContainerNumFreeSlots, GetContainerItemLink, GetContainerItemID, GetContainerItemCooldown, GetContainerItemInfo, GetItemCooldown, PickupContainerItem, ContainerIDToInventoryID =
	_G.GetContainerNumSlots, _G.GetContainerNumFreeSlots, _G.GetContainerItemLink, _G.GetContainerItemID, _G.GetContainerItemCooldown, _G.GetContainerItemInfo, _G.GetItemCooldown, _G.PickupContainerItem, _G.ContainerIDToInventoryID
end

local LDB = LibStub("LibDataBroker-1.1")
local LDBIcon = LibStub("LibDBIcon-1.0")

ItemRackUser = {
	Sets = {}, -- user's sets
	ItemsUsed = {}, -- items that have been used (for notify purposes)
	Hidden = {}, -- items the user chooses to hide in menus
	Queues = {}, -- item auto queue sorts
	QueuesEnabled = {}, -- which queues are enabled
	Locked = "OFF", -- buttons locked
	EnableEvents = "ON", -- whether all events enabled
	EnableQueues = "ON", -- whether all auto queues enabled
	EnablePerSetQueues = "OFF",
	CustomCharacterIcons = "OFF",
	CustomMenuIcons = "OFF",
	EnableQueueContextCheck = "ON",
	ButtonSpacing = 4, -- padding between docked buttons
	BreakoutSpacing = 4, -- independent padding between item breakout buttons
	QuickAccessMenuDir = "Saved", -- preserve each button group's dragged direction by default
	Alpha = 1, -- alpha of buttons
	MainScale = 1, -- scale of the dockable buttons
	Equip20Scale = 1, -- independent scale of the set button (slot 20)
	MenuScale = .85, -- scale of the menu in relation to docked buttons
	OptScale = 1, -- scale of the options frame
	OptSizeDefault = "ON",
	OptSizeBigger = "OFF",
	OptSizeBiggest = "OFF",
	SetMenuWrap = "OFF", -- whether user defines when to wrap the menu
	SetMenuWrapValue = 3, -- when to wrap the menu if user defined
	CharMenuWrap = "OFF", -- whether user defines when to wrap the character sheet menu
	CharMenuWrapValue = 3, -- when to wrap the character sheet menu if user defined
}

ItemRackSettings = {
	CombatSetWeapons = "OFF", -- full-set hotkeys may submit weapons before deferred armor
	KeepMenuOpen = "OFF", -- Shift+Left-Click toggles a quick-access item breakout open until unlocked
	MenuOnShift = "OFF", -- open menus on shift only
	MenuOnRight = "OFF", -- open menus on right-click only
	RightClickUse = "OFF", -- use the item on right-click instead of manually advancing the queue
	HideOOC = "OFF", -- hide dockable buttons when out of combat
	HidePetBattle = "ON", -- hide dockable buttons during pet battles
	HideArena = "OFF", -- hide dockable buttons in arena instances
	Notify = "ON", -- notify when a used item comes off cooldown
	NotifyThirty = "OFF", -- notify when a used item reaches 30 seconds cooldown
	NotifyChatAlso = "OFF", -- send cooldown notifications to chat also
	ShowTooltips = "ON", -- show all itemrack tooltips
	AlwaysCompareBreakoutItems = "OFF", -- show equipped-item comparisons for ItemRack flyout rows
	TinyTooltips = "OFF", -- whether to condense tooltips to most important info
	TinyTooltipsQuickAccess = "OFF", -- whether to apply tiny tooltips only to quick access (not character sheet menus)
	TinyTooltipsSubMenusOnly = "OFF", -- whether to restrict tiny tooltips to popup sub-menu items only (not the main slot button)
	DisableTooltipsInCombat = "OFF", -- whether to hide item tooltips on ItemRack menus/buttons during combat
	TooltipFollow = "OFF", -- anchor beside hovered buttons instead of default placement
	CooldownCount = "OFF", -- whether cooldowns displayed numerically over buttons
	LargeNumbers = "OFF", -- whether cooldown numbers displayed in large font
	CooldownFont = "FRIZQT__.TTF", -- client font file for large cooldown numbers
	AllowEmpty = "ON", -- allow empty slot as a choice in menus
	HideTradables = "OFF", -- allow non-soulbound gear to appear in menu
	HideEquipped = "OFF", -- hide bag/bank items identical to the item already equipped in that slot
	AllowHidden = "ON", -- allow the ability to hide items/sets in the menu with alt+click
	ShowMinimap = "ON", -- whether to show the minimap button
	TrinketMenuMode = "OFF", -- whether to merge top/bottom trinkets to one menu (leftclick=top,rightclick=bottom)
	AnchorOther = "OFF", -- whether to dock the merged trinket menu to bottom trinket
	EquipToggle = "OFF", -- whether to toggle equipping a set when choosing to equip it
	ShowHotKeys = "OFF", -- show key bindings on dockable buttons
	Cooldown90 = "OFF", -- whether to count cooldown in seconds at 90 instead of 60
	EquipOnSetPick = "OFF", -- whether to equip a set when picked in the set tab of options
	MinimapTooltip = "ON", -- whether to display the minimap button tooltip to explain clicks
	MinimapMenuDir = "Auto", -- which way the minimap set menu opens: Auto, Up, Down, Left or Right
	QueuePauseAllSets = "ON", -- ON: /itemrack pause applies to every set; OFF: only to the set it was used in
	CharacterSheetMenus = "ON", -- whether to display slot menus on mouseover of the character sheet
	LeftSlotsGoRight = "ON", -- whether left-side character slots dock their menus to the RIGHT instead of left
	LeftSlotsGoRightDefaultSet = true, -- whether the default has been set/migrated to ON to fix off-screen issue
	RightSlotsGoLeft = "OFF", -- whether right-side character slots dock their menus to the LEFT instead of right
	DisableAltClick = "OFF", -- whether to disable Alt+click from toggling auto queue (to allow self cast through)
	TooltipColorUnEquipped = "OFF", -- whether to highlight unequipped set items in orange
	DisableSwapSound = "OFF", -- whether to silence audio when ItemRack automatically swaps gear
	ShowSetInTooltip = "OFF", -- whether to show set info in tooltips
}

ItemRack.NoTitansGrip = {
	["Polearms"] = 1, -- reverted in 3.4.1 to block Polearms from Titan's Grip again
	["Fishing Poles"] = 1,
	["Staves"] = 1
}

-- Items whose usefulness is gated by another item's cooldown (e.g. Serpent-Coil
-- Braid keys off mana gems). id = the gating item. buff = the aura the pairing
-- grants. The queue's existing "hold while this item's buff runs" check keys on
-- GetItemSpell, which cannot see an equip effect, so the aura has to be named
-- here. Give buff as a spell ID so the name resolves in the client's own locale.
-- Mana gem ranks share one cooldown category tracked independent of possession,
-- so any single rank ID is a valid probe.
ItemRack.CooldownProxies = {} -- compatibility overrides; built-in rules are client-specific

ItemRack.Menu = {}
ItemRack.PinnedMenu = {}
ItemRack.MenuSnapshots = {}
ItemRack.LockList = {} -- reservations by container ID and slot, with -2 for equipped items
-- Bank containers to scan. Forever (retail-style character bank tabs; TOC 16001 also
-- falls in the Classic TOC range, so it is checked first) uses bank tabs 6-14, where tab 6 is
-- the main bank. Classic/BCC/Wrath/Cata use container -1 plus bank bags.
function ItemRack.ResolveBankSlots()
	if ItemRack.IsForever() then
		return { 6,7,8,9,10,11,12,13,14 }
	elseif ItemRack.IsClassic() then
		return { -1,5,6,7,8,9,10 }
	elseif ItemRack.IsBCC() or ItemRack.IsWrath() or ItemRack.IsCata() then
		return { -1,5,6,7,8,9,10,11 }
	end
end
ItemRack.BankSlots = ItemRack.ResolveBankSlots()

local function InitializeLockList()
	for i=-2,11 do
		ItemRack.LockList[i] = {}
	end
	for _,bag in ipairs(ItemRack.BankSlots or {}) do
		ItemRack.LockList[bag] = ItemRack.LockList[bag] or {}
	end
end
ItemRack.KnownItems = {} -- cache of known item locations for fast lookup

ItemRack.SlotInfo = {
	[0] = { name="AmmoSlot", real="Ammo", INVTYPE_AMMO=1 },
	[1] = { name="HeadSlot", real="Head", INVTYPE_HEAD=1 },
	[2] = { name="NeckSlot", real="Neck", INVTYPE_NECK=1 },
	[3] = { name="ShoulderSlot", real="Shoulder", INVTYPE_SHOULDER=1 },
	[4] = { name="ShirtSlot", real="Shirt", INVTYPE_BODY=1 },
	[5] = { name="ChestSlot", real="Chest", INVTYPE_CHEST=1, INVTYPE_ROBE=1 },
	[6] = { name="WaistSlot", real="Waist", INVTYPE_WAIST=1 },
	[7] = { name="LegsSlot", real="Legs", INVTYPE_LEGS=1 },
	[8] = { name="FeetSlot", real="Feet", INVTYPE_FEET=1 },
	[9] = { name="WristSlot", real="Wrist", INVTYPE_WRIST=1 },
	[10] = { name="HandsSlot", real="Hands", INVTYPE_HAND=1 },
	[11] = { name="Finger0Slot", real="Top Finger", INVTYPE_FINGER=1, other=12 },
	[12] = { name="Finger1Slot", real="Bottom Finger", INVTYPE_FINGER=1, other=11 },
	[13] = { name="Trinket0Slot", real="Top Trinket", INVTYPE_TRINKET=1, other=14 },
	[14] = { name="Trinket1Slot", real="Bottom Trinket", INVTYPE_TRINKET=1, other=13 },
	[15] = { name="BackSlot", real="Cloak", INVTYPE_CLOAK=1 },
	[16] = { name="MainHandSlot", real="Main hand", INVTYPE_WEAPONMAINHAND=1, INVTYPE_2HWEAPON=1, INVTYPE_WEAPON=1, other=17},
	[17] = { name="SecondaryHandSlot", real="Off hand", INVTYPE_WEAPON=1, INVTYPE_WEAPONOFFHAND=1, INVTYPE_SHIELD=1, INVTYPE_HOLDABLE=1, other=16},
	[18] = { name="RangedSlot", real="Ranged", INVTYPE_RANGED=1, INVTYPE_RANGEDRIGHT=1, INVTYPE_THROWN=1, INVTYPE_RELIC=1},
	[19] = { name="TabardSlot", real="Tabard", INVTYPE_TABARD=1 },
}

ItemRack.DockInfo = {  -- docking-dependent values
	LEFT = { xoff=1, yoff=0, menuSide="TOP", menuDir="TOP", orient="VERT", xadd=40, yadd=0 },
	RIGHT = { xoff=-1, yoff=0, menuSide="TOP", menuDir="TOP", orient="VERT", xadd=40, yadd=0 },
	TOP = { xoff=0, yoff=-1, menuSide="LEFT", menuDir="LEFT", orient="HORZ", xadd=0, yadd=40 },
	BOTTOM = { xoff=0, yoff=1, menuSide="LEFT", menuDir="LEFT", orient="HORZ", xadd=0, yadd=40 },
	TOPRIGHTTOPLEFT = { xoff=0, yoff=8,  xdir=1,  ydir=-1, xstart=8,   ystart=-8 },
	BOTTOMRIGHTBOTTOMLEFT = { xoff=0, yoff=-8,  xdir=1,  ydir=1,  xstart=8,   ystart=44 },
	TOPLEFTTOPRIGHT = { xoff=0,  yoff=8,  xdir=-1, ydir=-1, xstart=-44, ystart=-8 },
	BOTTOMLEFTBOTTOMRIGHT = { xoff=0,  yoff=-8,  xdir=-1, ydir=1,  xstart=-44, ystart=44 },
	TOPRIGHTBOTTOMRIGHT = { xoff=8,  yoff=0, xdir=-1, ydir=1,  xstart=-44,  ystart=44 },
	BOTTOMRIGHTTOPRIGHT = { xoff=8,  yoff=0, xdir=-1, ydir=-1, xstart=-44,  ystart=-8 },
	TOPLEFTBOTTOMLEFT =	{ xoff=-8,  yoff=0, xdir=1,  ydir=1,  xstart=8,   ystart=44 },
	BOTTOMLEFTTOPLEFT =	{ xoff=-8,  yoff=0,  xdir=1,  ydir=-1, xstart=8,   ystart=-8 },
}
ItemRack.OppositeSide = { LEFT="RIGHT", RIGHT="LEFT", TOP="BOTTOM", BOTTOM="TOP" }

ItemRack.MenuMouseoverFrames = {PaperDollFrame=1,CharacterTrinket1Slot=1} -- frames besides ItemRackMenuFrame that can keep menu open on mouseover

ItemRack.CombatQueue = {} -- items waiting to swap in
ItemRack.RunAfterCombat = {} -- functions to run when player drops out of combat

-- miscellaneous tooltips ElementName, Line1, Line2
ItemRack.TooltipInfo = {
	{"ItemRackButtonMenuLock","Lock Buttons","Toggle locked state to prevent buttons/menus from moving and to hide borders and control buttons.\n\nHold ALT while you open a menu to access these control buttons while locked."},
	{"ItemRackButtonMenuQueue","Auto Queue","Set up the auto queue for this slot.\n\nAlt+click the slot this menu opened from to toggle its auto queue on/off."},
	{"ItemRackButtonMenuOptions","Options","Open Options window to change settings, configure sets or auto queues."},
	{"ItemRackButtonMenuClose","Remove","Remove the slot this menu opened from."},
	{"ItemRackOptSetsHideCheckButton","Hide Set","Check this to make the set hidden in menus."},
	{"ItemRackOptItemStatsPriority","Priority","Check this to make this item auto equip when it comes off cooldown even if the equipped item is off cooldown and waiting to be used."},
	{"ItemRackOptItemStatsKeepEquipped","Pause Queue","Check this to suspend the auto queue for this slot until the item is unequipped. (For instance if you have another mod handling the auto equip of a riding crop."},
	{"ItemRackOptItemStatsSwapOnUse","Burn on Use","Check this to permanently ignore this item in the queue for the rest of the play session once its cooldown is triggered. It will not be equipped again until you manually re-equip the set."},
	{"ItemRackOptItemStatsSwapInEnable","Custom Swap In","Override the default remaining-cooldown threshold (30s for trinkets, 0s for others) at which this item becomes eligible to swap back in. Larger values allow earlier eligibility. This does not extend temporary manual protection after verified use; active buffs, Pause Queue and delay settings still apply."},
	{"ItemRackOptQueueEnable","Auto Queue This Slot","Check this to allow this slot to auto queue.  When an item goes on cooldown, it will swap for an item higher on the list that's off cooldown."},
	{"ItemRackOptSetsHideCheckButton","Hide","Hide this set in menus. (Equivalent of Alt+clicking the set in the menu)"},
	{"ItemRackOptSetsSaveButton","Save Set","Save this set. Some settings like key binding, cloak/helm visibility and whether it's hidden can only be changed to a saved set."},
	{"ItemRackOptSetsDeleteButton","Delete Set","Delete this set definition. If you want to remove it from the menu and may want it again in the future, check 'Hide' to the left."},
	{"ItemRackOptSetsBindButton","Bind Key to Set","This will let you bind a key or key combination to equip a set."},
	{"ItemRackOptEventNew","New Event","Create a new event."},
	{"ItemRackOptEventEdit","Edit Event","Edit this event. Note: if you edit the name and save, it will create a copy of the event with the new name."},
	{"ItemRackOptEventDelete","Delete Event","If this event is enabled or has a set associated with it, it will remove the tags and drop it in the list.  If this is an untagged event, it will delete it entirely."},
	{"ItemRackOptEventEditSave","Save Event","Saves changes to this event.  Note: if you edit the name and save, it will create a copy of the event with the new name."},
	{"ItemRackOptEventEditCancel","Cancel Changes","Cancel any changes just made to this event and return to event list."},
	{"ItemRackOptEventEditBuffAnyMount","Any mount","Checking this will check if any mount is active instead of a specific buff."},
	{"ItemRackOptEventEditExpand","Edit in Editor","This will detach the script edit box above to a resizable text editor."},
	{"ItemRackFloatingEditorUndo","Undo","Revert the text to its last saved state."},
	{"ItemRackFloatingEditorTest","Test","Run the text below as a script to make sure there are no syntax errors. (Script Errors in Interface Options should be enabled to see any)\nNote: This test cannot simulate any condition or test for expected behavior other than the ability to run."},
	{"ItemRackFloatingEditorSave","Save Event","Save changes to this event and return to the event list."},
	{"ItemRackOptToggleInvAll","Toggle All","This will toggle between selecting all slots and selecting no slots."}
}

ItemRack.BankOpen = nil -- 1 if bank is open, nil if not

ItemRack.EventHandlers = {}
ItemRack.ExternalEventHandlers = {}

function ItemRack.InitEventHandlers()
	local handler = ItemRack.EventHandlers
	handler.ADDON_ACTION_BLOCKED = ItemRack.OnBlockedAction
	handler.ADDON_ACTION_FORBIDDEN = ItemRack.OnBlockedAction
	handler.ITEM_LOCK_CHANGED = ItemRack.OnItemLockChanged
	handler.ACTIONBAR_UPDATE_COOLDOWN = ItemRack.UpdateButtonCooldowns
	handler.UNIT_AURA = ItemRack.OnUnitAura
	handler.UNIT_INVENTORY_CHANGED = ItemRack.OnUnitInventoryChanged
	handler.PLAYER_EQUIPMENT_CHANGED = ItemRack.OnPlayerEquipmentChanged
	handler.UPDATE_BINDINGS = ItemRack.OnBindingsChanged
	handler.PLAYER_REGEN_ENABLED = ItemRack.OnLeavingCombatOrDeath
	handler.PLAYER_UNGHOST = ItemRack.OnLeavingCombatOrDeath
	handler.PLAYER_ALIVE = ItemRack.OnLeavingCombatOrDeath
	handler.PLAYER_REGEN_DISABLED = ItemRack.OnEnteringCombat
	handler.BANKFRAME_CLOSED = ItemRack.OnBankClose
	handler.BANKFRAME_OPENED = ItemRack.OnBankOpen
	handler.UNIT_SPELLCAST_START = ItemRack.OnCastingStart
	handler.UNIT_SPELLCAST_STOP = ItemRack.OnCastingStop
	handler.UNIT_SPELLCAST_SUCCEEDED = ItemRack.OnCastingStop
	handler.UNIT_SPELLCAST_INTERRUPTED = ItemRack.OnCastingStop
	handler.UNIT_SPELLCAST_FAILED = ItemRack.OnCastingStop
	handler.UNIT_SPELLCAST_CHANNEL_START = ItemRack.OnCastingStart
	handler.UNIT_SPELLCAST_CHANNEL_STOP = ItemRack.OnCastingStop
	handler.CHARACTER_POINTS_CHANGED = ItemRack.UpdateClassSpecificStuff
	handler.PLAYER_TALENT_UPDATE = ItemRack.UpdateClassSpecificStuff
	handler.PLAYER_ENTERING_WORLD = ItemRack.OnEnterWorld
	handler.PLAYER_LEAVING_WORLD = ItemRack.OnLeavingWorld
	handler.ZONE_CHANGED_NEW_AREA = ItemRack.OnZoneChanged
	handler.ZONE_CHANGED_INDOORS = ItemRack.OnZoneChanged
	handler.CONFIRM_SUMMON = ItemRack.OnSummonPending
	handler.CANCEL_SUMMON = ItemRack.OnSummonCanceled
	handler.PLAYER_LOGOUT = ItemRack.OnPlayerLogout
	handler.ACTIVE_TALENT_GROUP_CHANGED = ItemRack.OnActiveTalentGroupChanged
	handler.ACTIVE_COMBAT_CONFIG_CHANGED = ItemRack.OnActiveTalentGroupChanged
	if ItemRack.IsEngravingActive() then
		handler.RUNE_UPDATED = ItemRack.OnRuneUpdated
		handler.ENGRAVING_MODE_CHANGED = ItemRack.OnRuneUpdated
		handler.CVAR_UPDATE = ItemRack.OnRuneIconsCVarUpdate
	end
	handler.MODIFIER_STATE_CHANGED = ItemRack.OnModifierStateChanged
--	handler.PET_BATTLE_OPENING_START = ItemRack.OnEnteringPetBattle
--	handler.PET_BATTLE_CLOSE = ItemRack.OnLeavingPetBattle
end

do
	local Masque = LibStub("Masque", true) or (LibMasque and LibMasque("Button"))
	if Masque then
		ItemRack.MasqueGroups = {}
		ItemRack.MasqueGroups[1] = Masque:Group("ItemRack", "On screen panels")
		ItemRack.MasqueGroups[2] = Masque:Group("ItemRack", "On screen menus")
		ItemRack.MasqueGroups[3] = Masque:Group("ItemRack", "Character info menus")
		ItemRack.MasqueGroups[4] = Masque:Group("ItemRack", "Map icon menu")
	end
end

function ItemRack.OnBlockedAction(self,event,addonName,functionName)
	if not ItemRack.DebugAll and not (ItemRack.DebugTags and ItemRack.DebugTags.Queue) then return end
	local function readable(value)
		if issecretvalue and issecretvalue(value) then return "<secret>" end
		return type(value)=="string" and value or "<unavailable>"
	end
	-- Attribution is evidence, not proof of the original taint source. Keep other
	-- addons' names too so reports do not silently blame ItemRack for every block.
	ItemRack.QueueDiagnostic("blocked_action",{
		event=event,addon=readable(addonName),action=readable(functionName),
		set=ItemRackUser and ItemRackUser.CurrentSet or "<none>",
		swapping=ItemRack.SetSwapping or "<none>",
		transaction=ItemRack.ActiveEquipmentTransaction and true or false,
		automatic=ItemRack.IsEventEquipment and true or false,
		combat=InCombatLockdown() and true or false,
	})
end

function ItemRack.OnEvent(self,event,...)
	ItemRack.EventHandlers[event](self,event,...)
end

--- Allows third-party addons to listen to ItemRack events, like saving and deleting a set.
function ItemRack.RegisterExternalEventListener(self,event,handler)
	local handlers = ItemRack.ExternalEventHandlers[event]
	if handlers == nil then
		handlers = {}
		ItemRack.ExternalEventHandlers[event] = handlers
	end

	table.insert(handlers, handler)
end

function ItemRack.FireItemRackEvent(self,event,...)
	local handlers = ItemRack.ExternalEventHandlers[event]
	if handlers ~= nil then
		for _, handler in pairs(handlers) do
			handler(event,...)
		end
	end
end

StaticPopupDialogs["ITEMRACK_MISSING_LSI"] = {
	text = "ItemRack: 'Disable swap sounds' requires a version of LibSoundIndex with item sound data for this client.\n\nSwaps will play with normal game audio until that support is available.",
	button1 = "OK",
	OnAccept = function()
		ItemRackSettings.LSIWarningSeen = true
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function ItemRack.AuditSavedVariables(printToChat)
	local prefix = "[Audit] "
	local issuesFound = 0
	local fixedCount = 0
	local details = {}

	local function LogIssue(msg, fixed)
		issuesFound = issuesFound + 1
		if fixed then fixedCount = fixedCount + 1 end
		local text = msg .. (fixed and " (AUTO-FIXED)" or " (Requires Manual Fix)")
		table.insert(details, text)
		ItemRack.Debug("API", prefix .. text)
		if printToChat then
			ItemRack.Print("|cffffa500" .. prefix .. "|r" .. text)
		end
	end

	-- Ensure base tables exist
	if not ItemRackSettings then
		ItemRackSettings = {}
		LogIssue("ItemRackSettings was completely missing. Initialized.", true)
	end
	if not ItemRackUser then
		ItemRackUser = {}
		LogIssue("ItemRackUser was completely missing. Initialized.", true)
	end
	if not ItemRackUser.Sets then
		ItemRackUser.Sets = {}
		LogIssue("ItemRackUser.Sets was missing. Initialized.", true)
	end
	if not ItemRack.QueueSchemaUnsupported then
		if not ItemRackUser.Queues then
			ItemRackUser.Queues = {}
			LogIssue("ItemRackUser.Queues was missing. Initialized.", true)
		end
		if not ItemRackUser.QueuesEnabled then
			ItemRackUser.QueuesEnabled = {}
			LogIssue("ItemRackUser.QueuesEnabled was missing. Initialized.", true)
		end
	end
	if not ItemRackUser.EventStack then
		ItemRackUser.EventStack = {}
		LogIssue("ItemRackUser.EventStack was missing. Initialized.", true)
	end
	if not ItemRackUser.ItemsUsed then
		ItemRackUser.ItemsUsed = {}
	end
	if not ItemRackUser.Hidden then
		ItemRackUser.Hidden = {}
	end

	-- Ensure default settings in ItemRackUser
	local userDefaults = {
		Locked = "OFF",
		EnableEvents = "ON",
		EnableQueues = "ON",
		EnablePerSetQueues = "OFF",
		CustomCharacterIcons = "OFF",
		CustomMenuIcons = "OFF",
		EnableQueueContextCheck = "ON",
		ButtonSpacing = 4,
		BreakoutSpacing = 4,
		QuickAccessMenuSide = "Saved",
		QuickAccessMenuDir = "Saved",
		Alpha = 1,
		MainScale = 1,
		-- Preserve the set button's current apparent size when upgrading an
		-- existing profile; the new control becomes independent afterward.
		Equip20Scale = ItemRackUser.MainScale or 1,
		MenuScale = .85,
		OptScale = 1,
		OptSizeDefault = "ON",
		OptSizeBigger = "OFF",
		OptSizeBiggest = "OFF",
		SetMenuWrap = "OFF",
		SetMenuWrapValue = 3,
		CharMenuWrap = "OFF",
		CharMenuWrapValue = 3,
	}
	for k, v in pairs(userDefaults) do
		if ItemRackUser[k] == nil then
			ItemRackUser[k] = v
		end
	end

	-- Sync checkboxes with OptScale if they are inconsistent
	if ItemRackUser.OptScale then
		if ItemRackUser.OptScale > 1.45 then
			ItemRackUser.OptSizeDefault = "OFF"
			ItemRackUser.OptSizeBigger = "OFF"
			ItemRackUser.OptSizeBiggest = "ON"
			ItemRackUser.OptScale = 1.6
		elseif ItemRackUser.OptScale > 1.15 then
			ItemRackUser.OptSizeDefault = "OFF"
			ItemRackUser.OptSizeBigger = "ON"
			ItemRackUser.OptSizeBiggest = "OFF"
			ItemRackUser.OptScale = 1.3
		else
			ItemRackUser.OptSizeDefault = "ON"
			ItemRackUser.OptSizeBigger = "OFF"
			ItemRackUser.OptSizeBiggest = "OFF"
			ItemRackUser.OptScale = 1.0
		end
	end

	-- 1. Check CurrentSet
	if ItemRackUser.CurrentSet and not ItemRackUser.Sets[ItemRackUser.CurrentSet] then
		LogIssue("CurrentSet '" .. tostring(ItemRackUser.CurrentSet) .. "' does not exist. Resetting.", true)
		ItemRackUser.CurrentSet = nil
	end

	-- 2. Audit Sets
	-- Identify active sets in the current session and silently wipe stale restoration data on inactive sets
	local activeSets = {}
	if ItemRackUser.CurrentSet then
		activeSets[ItemRackUser.CurrentSet] = true
	end
	if ItemRack.SetSwapping then
		activeSets[ItemRack.SetSwapping] = true
	end
	if ItemRack.SetsWaiting then
		for _, q in ipairs(ItemRack.SetsWaiting) do
			if q[1] then
				activeSets[q[1]] = true
			end
		end
	end
	if ItemRackUser.EventStack then
		for _, eventName in ipairs(ItemRackUser.EventStack) do
			local setname = ItemRackUser.Events and ItemRackUser.Events.Set and ItemRackUser.Events.Set[eventName]
			if setname then
				activeSets[setname] = true
			end
		end
	end

	for setName, setData in pairs(ItemRackUser.Sets) do
		-- Clear stale restore trails on inactive sets (excluding the special "Custom" set)
		if not activeSets[setName] and setName ~= "Custom" then
			if setData.oldset or (setData.old and next(setData.old)) then
				setData.oldset = nil
				if setData.old then
					for k in pairs(setData.old) do
						setData.old[k] = nil
					end
				end
			end
		end
	end

	for setName, setData in pairs(ItemRackUser.Sets) do
		-- Self-referential oldset
		if setData.oldset == setName then
			LogIssue("Set '" .. setName .. "' has self-referential oldset. Cleared.", true)
			setData.oldset = nil
		end
		-- Orphaned oldset
		if setData.oldset and not ItemRackUser.Sets[setData.oldset] then
			LogIssue("Set '" .. setName .. "' references non-existent oldset '" .. setData.oldset .. "'. Cleared.", true)
			setData.oldset = nil
		end
		-- Circular references (A -> B -> A, etc.)
		if setData.oldset then
			local path = { [setName] = true }
			local current = setData.oldset
			local loopDetected = false
			while current do
				if current == setName then
					loopDetected = true
					break
				end
				if path[current] then
					-- Visited before but doesn't contain setName (cycle is further down the chain)
					break
				end
				path[current] = true
				current = ItemRackUser.Sets[current] and ItemRackUser.Sets[current].oldset
			end
			if loopDetected then
				LogIssue("Circular oldset reference detected for set '" .. setName .. "'. Cleared.", true)
				setData.oldset = nil
			end
		end
	end

	-- 3. Audit Event Stack
	if ItemRackUser.EventStack then
		local uniqueStack = {}
		local seen = {}
		for _, eventName in ipairs(ItemRackUser.EventStack) do
			if not seen[eventName] then
				-- Check if event exists and is active
				local eventData = ItemRackUser.Events and ItemRackUser.Events.Set and ItemRackUser.Events.Set[eventName]
				if eventData then
					table.insert(uniqueStack, eventName)
					seen[eventName] = true
				else
					LogIssue("EventStack contained non-existent event '" .. tostring(eventName) .. "'. Removed.", true)
				end
			else
				LogIssue("EventStack contained duplicate event '" .. tostring(eventName) .. "'. Pruned.", true)
			end
		end
		ItemRackUser.EventStack = uniqueStack
	end

	-- 4. Audit Queues & QueuesEnabled
	if not ItemRack.QueueSchemaUnsupported and ItemRackUser.Queues then
		for slot in pairs(ItemRackUser.Queues) do
			local numSlot = tonumber(slot)
			if not numSlot or numSlot < 0 or numSlot > 19 then
				LogIssue("Queues contained invalid slot reference '" .. tostring(slot) .. "'. Cleared.", true)
				ItemRackUser.Queues[slot] = nil
			end
		end
	end
	if not ItemRack.QueueSchemaUnsupported and ItemRackUser.QueuesEnabled then
		for slot in pairs(ItemRackUser.QueuesEnabled) do
			local numSlot = tonumber(slot)
			if not numSlot or numSlot < 0 or numSlot > 19 then
				LogIssue("QueuesEnabled contained invalid slot reference '" .. tostring(slot) .. "'. Cleared.", true)
				ItemRackUser.QueuesEnabled[slot] = nil
			end
		end
	end

	-- 5. Audit Buttons
	if ItemRackUser.Buttons then
		for slot in pairs(ItemRackUser.Buttons) do
			local numSlot = tonumber(slot)
			if not numSlot or numSlot < 0 or numSlot > 20 then
				LogIssue("Buttons list contained invalid slot reference '" .. tostring(slot) .. "'. Cleared.", true)
				ItemRackUser.Buttons[slot] = nil
			end
		end
	end

	-- 6. Audit & Sync ItemRackSettings
	if ItemRack.DefaultSettings then
		-- Merge missing defaults
		for k, v in pairs(ItemRack.DefaultSettings) do
			if ItemRackSettings[k] == nil then
				LogIssue("ItemRackSettings was missing default setting '" .. tostring(k) .. "'. Restored default.", true)
				ItemRackSettings[k] = v
			end
		end
	end

	-- 7. Audit custom events scripts syntax
	if ItemRackEvents then
		for eventName, eventData in pairs(ItemRackEvents) do
			if eventData.Enabled and eventData.Script then
				local method, err = loadstring("local event,arg1,arg2,arg3,arg4,arg5,arg6,arg7,arg8,arg9,arg10 = ...;" .. eventData.Script)
				if not method then
					LogIssue("Event '" .. tostring(eventName) .. "' has syntax error in script: " .. tostring(err), false)
				end
			end
		end
	end

	-- 8. Persist results
	local auditData = {
		Timestamp = date("%Y-%m-%d %H:%M:%S"),
		IssuesFound = issuesFound,
		FixedCount = fixedCount,
		Details = details
	}
	ItemRackUser.LastAudit = auditData
	if issuesFound > 0 then
		ItemRackUser.LastRepair = auditData
	end

	if issuesFound > 0 and not printToChat then
		ItemRack.Print("Automatically repaired " .. issuesFound .. " configuration issue(s). Details saved in ItemRackUser.LastRepair.")
	elseif printToChat then
		ItemRack.Print("Audit completed. Issues found: " .. issuesFound .. ", Auto-fixed: " .. fixedCount)
	end
end

function ItemRack.OnPlayerLogin()
	-- Keep automation quiescent until the first PLAYER_ENTERING_WORLD has
	-- completed and the inventory APIs have had time to settle.
	ItemRack.WorldTransitioning = true
	ItemRack.SummonPending = nil
	ItemRack.PendingSpecSet = nil
	ItemRack.AutomaticSwapResumeAt = nil
	ItemRack.ClearQueueDiagnostics()
	ItemRack.QueueDiagnostic("login_reset", { generation = (ItemRack.QueueStateGeneration or 0) + 1 })
	ItemRack.QueueStateReady = false
	ItemRack.QueueLifecycleKnown = false
	ItemRack.QueueStateGeneration = (ItemRack.QueueStateGeneration or 0) + 1
	ItemRack.QueueStateRetryPending = nil
	ItemRack.EquippedStateRetryPending = nil
	ItemRack.QueueStateReadyNotified = nil
	ItemRack.QueueInitWasReload = false
	ItemRack.QueueFreshStateCleared = false
	ItemRack.QueueStateInitStarted = nil
	ItemRack.PendingQueueStateEventReason = nil
	ItemRack.PendingQueueEquipSet = nil
	ItemRack.UnresolvedEquippedSlots = {}
	ItemRack.PendingEquipTransitionTimes = {}
	ItemRack.PreReadyInventoryEventTime = nil
	ItemRack.PreReadyEquippedObservations = {}
	ItemRack.LastActivation = nil
	ItemRack.LastProcessedItemUse = {}
	ItemRack.PendingReflectItemUse = {}
	ItemRack.ReflectItemUseRetrySequence = 0

	ItemRackUser = ItemRackUser or {}
	if type(ItemRackUser.EquipTimers) ~= "table" then
		ItemRackUser.EquipTimers = {}
	end
	if type(ItemRackUser.BurntQueueItems) ~= "table" then
		ItemRackUser.BurntQueueItems = {}
	end

	ItemRack.EquipTimers = ItemRackUser.EquipTimers
	ItemRack.BurntQueueItems = ItemRackUser.BurntQueueItems

	-- Audit SavedVariables on startup before subsystems initialize
	ItemRack.AuditSavedVariables(false)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.RefreshCatalog(); ItemRack.SpecialItems.LoadSaved() end

	-- Normally some of these methods cannot be called in combat without causing errors, but since we run these IMMEDIATELY
	-- on PLAYER_LOGIN event we get a grace period where it allows us to run secure code in combat.
	ItemRack.InitBroker()
	ItemRack.InitEventHandlers()
	ItemRack.InitTimers()
	ItemRack.InitCore()
	if ItemRack.InitEquipmentManagerSync then ItemRack.InitEquipmentManagerSync() end
	ItemRack.InitButtons()
	ItemRack.InitEvents()
	
	-- Check LibSoundIndex presence
	C_Timer.After(3, function()
		if ItemRackSettings.DisableSwapSound == "ON" and not ItemRackSettings.LSIWarningSeen and not ItemRack.GetSwapSoundLibrary() then
			StaticPopup_Show("ITEMRACK_MISSING_LSI")
		end
	end)
end

function ItemRack.OnPlayerLogout()
	if ItemRack.SpecialItems then ItemRack.SpecialItems.SaveHistory() end
	-- Keep exact scripts saved by other characters while filtering unapproved changes.
	if ItemRack.RemoveUnapprovedScriptEvents then
		ItemRack.RemoveUnapprovedScriptEvents()
	end
	-- ItemRack binding changes are saved when they are made. Set keys are also
	-- mirrored in ItemRackUser so older profiles can be reconciled on login.
end

ItemRack.AutomaticSwapSettleDelay = 3

function ItemRack.IsAutomaticSwapBlocked()
	if ItemRack.QueueSchemaUnsupported then
		return true, "unsupported queue schema"
	end
	if ItemRack.EventStateSchemaUnsupported then
		return true, "unsupported event-state schema"
	end
	if ItemRack.WorldTransitioning then
		return true, "world transition"
	end
	if ItemRack.SummonPending then
		return true, "summon pending"
	end
	if ItemRack.AutomaticSwapResumeAt then
		local remaining = ItemRack.AutomaticSwapResumeAt - GetTime()
		if remaining > 0 then
			return true, "inventory settling", remaining
		end
		ItemRack.AutomaticSwapResumeAt = nil
	end
	return false
end

function ItemRack.ScheduleAutomaticSwapResume(reason, delay)
	if ItemRack.AutomaticSwapResumeTimer then
		ItemRack.AutomaticSwapResumeTimer:Cancel()
		ItemRack.AutomaticSwapResumeTimer = nil
	end
	if ItemRack.WorldTransitioning or ItemRack.SummonPending then
		return
	end
	delay = math.max(tonumber(delay) or 0, 0.05)
	ItemRack.AutomaticSwapResumeTimer = C_Timer.NewTimer(delay, function()
		ItemRack.AutomaticSwapResumeTimer = nil
		local blocked, _, remaining = ItemRack.IsAutomaticSwapBlocked()
		if blocked then
			if remaining then
				ItemRack.ScheduleAutomaticSwapResume(reason, remaining)
			end
			return
		end

		ItemRack.Debug("Equip", "Automatic swaps resumed after:", reason or "transition")
		if ItemRack.SetSwapping then
			ItemRack.LockChangedDuringSetSwap()
		elseif not ItemRack.AnythingLocked() and not ItemRack.NowCasting then
			if next(ItemRack.CombatQueue) and not InCombatLockdown() then
				ItemRack.ProcessCombatQueue()
			end
			if #ItemRack.SetsWaiting > 0 and not ItemRack.AnythingLocked() then
				ItemRack.ProcessSetsWaiting()
			end
		end
		ItemRack.RunAllEvents(reason or "automatic swap resume")
		if ItemRack.ProcessPendingSetBinding then
			ItemRack.ProcessPendingSetBinding("automatic swap resume")
		end
		if ItemRack.PeriodicQueueCheck then
			ItemRack.PeriodicQueueCheck()
		end
	end)
end

function ItemRack.OnSummonPending()
	ItemRack.SummonPending = true
	ItemRack.SummonPendingStartedAt = GetTime()
	ItemRack.SummonWatchGeneration = (ItemRack.SummonWatchGeneration or 0) + 1
	local generation = ItemRack.SummonWatchGeneration
	ItemRack.AutomaticSwapResumeAt = nil
	if ItemRack.AutomaticSwapResumeTimer then
		ItemRack.AutomaticSwapResumeTimer:Cancel()
		ItemRack.AutomaticSwapResumeTimer = nil
	end
	ItemRack.Debug("Equip", "Automatic swaps suspended: summon pending")
	if ItemRack.PauseAutomaticSwapForWorldTransition then
		ItemRack.PauseAutomaticSwapForWorldTransition("summon pending")
	end

	-- CANCEL_SUMMON is not emitted consistently by every supported client when
	-- the prompt expires. Poll its native countdown so automation cannot remain
	-- suspended forever after a declined or expired summon.
	local function CheckSummonPending()
		if generation ~= ItemRack.SummonWatchGeneration or not ItemRack.SummonPending then return end
		if ItemRack.WorldTransitioning then return end
		local elapsed = GetTime() - ItemRack.SummonPendingStartedAt
		if type(GetSummonConfirmTimeLeft) == "function" then
			local ok, timeLeft = pcall(GetSummonConfirmTimeLeft)
			if ok and tonumber(timeLeft) and tonumber(timeLeft) <= 0 and elapsed >= 1 then
				ItemRack.OnSummonCanceled()
				return
			end
		elseif elapsed >= 120 then
			ItemRack.OnSummonCanceled()
			return
		end
		C_Timer.After(0.5, CheckSummonPending)
	end
	C_Timer.After(0.5, CheckSummonPending)
end

function ItemRack.OnSummonCanceled()
	if not ItemRack.SummonPending then return end
	ItemRack.SummonPending = nil
	ItemRack.SummonPendingStartedAt = nil
	ItemRack.SummonWatchGeneration = (ItemRack.SummonWatchGeneration or 0) + 1
	ItemRack.AutomaticSwapResumeAt = GetTime() + 0.5
	ItemRack.Debug("Equip", "Summon canceled; automatic swaps will resume after inventory settles")
	ItemRack.ScheduleAutomaticSwapResume("summon canceled", 0.5)
end

function ItemRack.OnLeavingWorld()
	ItemRack.WorldTransitioning = true
	ItemRack.AutomaticSwapResumeAt = nil
	if ItemRack.AutomaticSwapResumeTimer then
		ItemRack.AutomaticSwapResumeTimer:Cancel()
		ItemRack.AutomaticSwapResumeTimer = nil
	end
	ItemRack.Debug("Equip", "Automatic swaps suspended: PLAYER_LEAVING_WORLD")
	if ItemRack.PauseAutomaticSwapForWorldTransition then
		ItemRack.PauseAutomaticSwapForWorldTransition("PLAYER_LEAVING_WORLD")
	end
end

function ItemRack.RunAllEvents(reason, forceSpecialization)
	if forceSpecialization then
		-- Keep this request across queue, bag-data, and world-transition deferrals
		-- so re-enabling a spec event works without requiring a spec change.
		ItemRack.ForceSpecializationCheck = true
	end
	if ItemRackUser.EnableEvents ~= "ON" then
		ItemRack.Debug("Events", "RunAllEvents skipped (events disabled):", reason)
		return
	end
	local automaticSwapBlocked, blockReason, remaining = ItemRack.IsAutomaticSwapBlocked()
	if automaticSwapBlocked then
		ItemRack.Debug("Events", "RunAllEvents deferred while automatic swaps are suspended:", blockReason, reason or "")
		if remaining then
			ItemRack.ScheduleAutomaticSwapResume(reason or blockReason, remaining)
		end
		return
	end
	if ItemRackUser.EnableQueues == "ON" and ItemRack.QueueLifecycleKnown and ItemRack.QueueStateReady ~= true then
		ItemRack.PendingQueueStateEventReason = reason or "Queue state ready"
		if ItemRack.ScheduleQueueStateRetry then
			ItemRack.ScheduleQueueStateRetry()
		end
		ItemRack.Debug("Events", "RunAllEvents deferred until queue state is ready:", reason)
		return
	end
	local getSlots = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
	local numSlots = getSlots and getSlots(0)
	if not numSlots or numSlots == 0 then
		ItemRack.Debug("Events", "RunAllEvents aborted (bag data not ready), rescheduling...")
		ItemRack.ScheduleEventRecheck((reason or "Event readiness") .. " (retry)", 0.5)
		return
	end
	if ItemRack.ReplayDeferredScriptEvents then
		ItemRack.ReplayDeferredScriptEvents()
	end
	ItemRack.Debug("Events", "RunAllEvents triggered by:", reason)
	local zoneDeferred = ItemRack.ProcessZoneEvent and ItemRack.ProcessZoneEvent(reason) == false
	if zoneDeferred then
		ItemRack.Debug("Events", "RunAllEvents paused while mount/zone transition is deferred:", reason)
	else
		if ItemRack.ProcessBuffEvent then ItemRack.ProcessBuffEvent() end
	end
	if ItemRack.ProcessStanceEvent then ItemRack.ProcessStanceEvent() end
	if ItemRack.ProcessSpecializationEvent then
		local forceSpec = ItemRack.ForceSpecializationCheck
		ItemRack.ForceSpecializationCheck = nil
		ItemRack.ProcessSpecializationEvent(forceSpec)
	end
	if ItemRack.ProcessSwimmingEvent then ItemRack.ProcessSwimmingEvent() end
	if ItemRack.ProcessBiomeEvent then ItemRack.ProcessBiomeEvent(reason) end
	if ItemRack.EvaluateDualStateEvents then ItemRack.EvaluateDualStateEvents() end
end

function ItemRack.ScheduleEventRecheck(reason, delay)
	delay = delay or 0.5
	ItemRack.Debug("Events", "Scheduling event recheck for reason:", reason, "in", delay, "seconds")
	C_Timer.After(delay, function()
		ItemRack.RunAllEvents(reason)
	end)
end

-- AutoQueue is driven by asynchronous inventory and cooldown updates. Keep a
-- bounded, runtime-only flight recorder only while the existing Queue debug
-- tag is enabled; normal play should not allocate trace entries.
function ItemRack.QueueDiagnostic(event, details)
	if not ItemRack.DebugAll and not ItemRack.DebugTags.Queue then
		return
	end
	ItemRack.QueueDiagnosticBuffer = ItemRack.QueueDiagnosticBuffer or {}
	local parts = {}
	if type(details) == "table" then
		local keys = {}
		for key in pairs(details) do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for _, key in ipairs(keys) do
			table.insert(parts, tostring(key) .. "=" .. tostring(details[key]))
		end
	elseif details ~= nil then
		table.insert(parts, tostring(details))
	end

	local text = "[IR-Queue] " .. tostring(event)
	if #parts > 0 then
		text = text .. " " .. table.concat(parts, " ")
	end
	table.insert(ItemRack.QueueDiagnosticBuffer, date("[%H:%M:%S] ") .. text)
	if #ItemRack.QueueDiagnosticBuffer > 250 then
		table.remove(ItemRack.QueueDiagnosticBuffer, 1)
	end

	-- The normal Queue tag remains the opt-in live trace mechanism.
	ItemRack.Debug("Queue", "DIAG", event, table.concat(parts, " "))
end

function ItemRack.ClearQueueDiagnostics()
	-- Release the table entirely when tracing is disabled rather than retaining
	-- an empty buffer for the rest of the session.
	ItemRack.QueueDiagnosticBuffer = nil
end

function ItemRack.GetEquippedSlotState(slot)
	-- Secure hooks may supply a numeric slot as text; runtime tables use numbers.
	if issecretvalue and issecretvalue(slot) then return "unresolved" end
	slot = (type(slot)=="number" or type(slot)=="string") and tonumber(slot) or nil
	if not slot or slot<0 or slot>19 or slot~=math.floor(slot) then return "unresolved" end
	local exactID = ItemRack.GetID(slot)
	local inventoryID = GetInventoryItemID and GetInventoryItemID("player", slot)
	local texture = GetInventoryItemTexture and GetInventoryItemTexture("player", slot)

	if exactID and exactID ~= 0 then
		-- During an asynchronous inventory update, the item link can briefly
		-- describe the previous item while the numeric inventory ID is already
		-- current. Never publish that mixed state as a resolved exact ID.
		if inventoryID and inventoryID ~= 0 then
			local exactBaseID = tonumber(ItemRack.GetIRString(exactID, true))
			if not exactBaseID or exactBaseID ~= tonumber(inventoryID) then
				return "unresolved"
			end
		elseif GetInventoryItemID and not texture then
			return "unresolved"
		end
		return "resolved", exactID
	end

	if (inventoryID and inventoryID ~= 0) or texture then
		return "unresolved"
	end

	return "empty", 0
end

function ItemRack.IsEquippedSlotStateReady(slot)
	-- Secure hooks may supply a numeric slot as text; runtime tables use numbers.
	if issecretvalue and issecretvalue(slot) then return false end
	slot = (type(slot)=="number" or type(slot)=="string") and tonumber(slot) or nil
	if not slot or slot<0 or slot>19 or slot~=math.floor(slot) then return false end
	if ItemRack.QueueStateReady ~= true or type(ItemRack.EquippedSnapshot) ~= "table"
	or ItemRack.EquippedSnapshot[slot] == false
	or (ItemRack.UnresolvedEquippedSlots and ItemRack.UnresolvedEquippedSlots[slot]) then
		return false
	end

	-- Discard obsolete text-key quarantines created by older use hooks. The
	-- numeric quarantine and live identity check remain authoritative.
	if ItemRack.UnresolvedEquippedSlots then ItemRack.UnresolvedEquippedSlots[tostring(slot)] = nil end
	if ItemRack.PendingEquipTransitionTimes then ItemRack.PendingEquipTransitionTimes[tostring(slot)] = nil end
	local state, currentID = ItemRack.GetEquippedSlotState(slot)
	local snapshotID = ItemRack.EquippedSnapshot[slot]
	local matchesSnapshot = (state == "resolved" and ItemRack.SameExactID(snapshotID, currentID))
	or (state == "empty" and snapshotID == 0)
	if matchesSnapshot then
		return true
	end

	-- Quarantine a transition immediately, even if its inventory event has not
	-- reached our handler yet. Reconciliation preserves the old ID/timer until
	-- the new exact state is reliable.
	ItemRack.UnresolvedEquippedSlots = ItemRack.UnresolvedEquippedSlots or {}
	ItemRack.PendingEquipTransitionTimes = ItemRack.PendingEquipTransitionTimes or {}
	ItemRack.UnresolvedEquippedSlots[slot] = true
	ItemRack.PendingEquipTransitionTimes[slot] = ItemRack.PendingEquipTransitionTimes[slot] or GetTime()
	if ItemRack.ScheduleEquippedStateRetry then
		ItemRack.ScheduleEquippedStateRetry()
	end
	return false
end

function ItemRack.CancelPendingQueueEquipSet(pendingSet,reason)
	pendingSet = pendingSet or ItemRack.PendingQueueEquipSet
	if not pendingSet or ItemRack.PendingQueueEquipSet ~= pendingSet then return false end
	ItemRack.PendingQueueEquipSet = nil
	ItemRack.Debug("Equip", "Canceled pending queue-state set:", pendingSet.setname or "nil", reason or "superseded")
	if pendingSet.eventFrameRevision and ItemRack.EventFramePlanFinished then
		ItemRack.EventFramePlanFinished(pendingSet.setname,false,reason or "pending_intent_canceled")
	end
	return true
end

function ItemRack.IsPendingQueueEquipSetCurrent(pendingSet)
	if not pendingSet or not pendingSet.setname or not ItemRackUser.Sets
	or not ItemRackUser.Sets[pendingSet.setname] then
		return false,"set_missing"
	end
	if pendingSet.eventFrameRevision then
		local state = ItemRackUser.EventState
		local plan = ItemRack.EventFramePlans and ItemRack.EventFramePlans[pendingSet.setname]
		if not state or state.revision ~= pendingSet.eventFrameRevision
		or not plan or plan.revision ~= pendingSet.eventFrameRevision
		or ItemRack.EventFramePlanActive ~= pendingSet.setname then
			return false,"stale_event_frame_revision"
		end
	end
	return true
end

function ItemRack.TryEquipPendingQueueSet()
	local pendingSet = ItemRack.PendingQueueEquipSet
	if not pendingSet or not ItemRack.EquipSet then
		return false
	end
	local current,reason = ItemRack.IsPendingQueueEquipSetCurrent(pendingSet)
	if not current then
		ItemRack.CancelPendingQueueEquipSet(pendingSet,reason)
		return false
	end
	if (pendingSet.isEventEquipment or pendingSet.isDeferredEquipment)
	and ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		return false
	end

	if ItemRackUser.EnableQueues == "ON" then
		if ItemRack.QueueStateReady ~= true then
			return false
		end
		for slot in pairs(ItemRackUser.Sets[pendingSet.setname].equip) do
			if type(slot) == "number" and not ItemRack.IsEquippedSlotStateReady(slot) then
				return false
			end
		end
	end

	ItemRack.PendingQueueEquipSet = nil
	local previousEventEquipment = ItemRack.IsEventEquipment
	local previousDeferredEquipment = ItemRack.IsDeferredEquipment
	if pendingSet.isEventEquipment then
		ItemRack.IsEventEquipment = true
	end
	if pendingSet.isDeferredEquipment then
		ItemRack.IsDeferredEquipment = true
	end
	ItemRack.EquipSet(pendingSet.setname, pendingSet.disableSound, pendingSet.isSecureKeybind)
	ItemRack.IsEventEquipment = previousEventEquipment
	ItemRack.IsDeferredEquipment = previousDeferredEquipment
	return true
end

function ItemRack.NotifyQueueStateReady()
	if ItemRack.QueueStateReadyNotified or ItemRack.QueueStateReady ~= true then
		return
	end
	ItemRack.QueueStateReadyNotified = true

	local generation = ItemRack.QueueStateGeneration
	C_Timer.After(0, function()
		if generation ~= ItemRack.QueueStateGeneration or ItemRack.QueueStateReady ~= true then
			return
		end

		local reason = ItemRack.PendingQueueStateEventReason or "Queue state ready"
		ItemRack.PendingQueueStateEventReason = nil
		if ItemRack.RunAllEvents then
			ItemRack.RunAllEvents(reason)
		end
		-- Built-in events are reconciled first so a stale automatic request can
		-- be canceled before any equipment API call. Manual pending intent retains
		-- precedence when both become ready in the same frame.
		ItemRack.TryEquipPendingQueueSet()
		if ItemRack.PeriodicQueueCheck then
			-- Give UNIT_INVENTORY_CHANGED one frame to record any equip penalty
			-- produced by a deferred set before AutoQueue evaluates it.
			C_Timer.After(0.05, function()
				if generation == ItemRack.QueueStateGeneration and ItemRack.QueueStateReady == true then
					ItemRack.PeriodicQueueCheck()
				end
			end)
		end
	end)
end

function ItemRack.TryInitializeQueueState(isLogin, isReload, inventoryEventTime)
	if ItemRack.QueueStateReady then
		return true
	end
	ItemRack.QueueDiagnostic("state_init_attempt", {
		inventoryEvent = inventoryEventTime and true or false,
		login = isLogin and true or false,
		reload = isReload and true or false
	})

	ItemRackUser = ItemRackUser or {}

	if isLogin and not ItemRack.QueueFreshStateCleared then
		ItemRackUser.EquipTimers = {}
		if ItemRack.ClearBurntQueueItems then
			ItemRack.ClearBurntQueueItems()
		end
		ItemRack.QueueFreshStateCleared = true
	end

	if type(ItemRackUser.EquipTimers) ~= "table" then
		ItemRackUser.EquipTimers = {}
	end
	ItemRack.EquipTimers = ItemRackUser.EquipTimers
	if type(ItemRackUser.BurntQueueItems) ~= "table" then
		ItemRackUser.BurntQueueItems = {}
	end
	ItemRack.BurntQueueItems = ItemRackUser.BurntQueueItems

	local tempSnapshot = {}
	local tempUnresolvedSlots = {}
	local now = GetTime()
	ItemRack.QueueStateInitStarted = ItemRack.QueueStateInitStarted or now
	local hasUnresolvedSlot = false
	ItemRack.PreReadyEquippedObservations = ItemRack.PreReadyEquippedObservations or {}

	for i = 0, 19 do
		local state, exactID = ItemRack.GetEquippedSlotState(i)
		local observedID = ItemRack.PreReadyEquippedObservations[i]
		if state == "unresolved" then
			tempSnapshot[i] = false
			tempUnresolvedSlots[i] = true
			if observedID == nil then
				ItemRack.PreReadyEquippedObservations[i] = false
			end
			if inventoryEventTime then
				ItemRack.PendingEquipTransitionTimes[i] = ItemRack.PendingEquipTransitionTimes[i]
				or inventoryEventTime
			end
			hasUnresolvedSlot = true
		elseif state == "resolved" then
			tempSnapshot[i] = exactID
			if observedID == false and inventoryEventTime then
				-- The slot was previously occupied but its exact item data was
				-- unavailable. A resolution delivered by an inventory event may
				-- be the completed equip transition, so preserve that event as
				-- provenance and let RecordEquipTime verify the cooldown.
				ItemRack.PendingEquipTransitionTimes[i] = ItemRack.PendingEquipTransitionTimes[i]
				or inventoryEventTime
			elseif observedID ~= nil and observedID ~= false
			and (observedID == 0 or not ItemRack.SameExactID(observedID, exactID)) then
				ItemRack.PendingEquipTransitionTimes[i] = ItemRack.PendingEquipTransitionTimes[i]
				or inventoryEventTime or ItemRack.PreReadyInventoryEventTime
			end
			ItemRack.PreReadyEquippedObservations[i] = exactID
		else
			tempSnapshot[i] = 0
			if observedID and observedID ~= false and observedID ~= 0 then
				ItemRack.PendingEquipTransitionTimes[i] = ItemRack.PendingEquipTransitionTimes[i]
				or inventoryEventTime or ItemRack.PreReadyInventoryEventTime
			end
			ItemRack.PreReadyEquippedObservations[i] = 0
		end
	end

	-- Allow a short cache-settling window before degrading to per-slot
	-- suspension. A permanently unresolved/unsupported item must not disable
	-- every ItemRack set and event for the entire session.
	if hasUnresolvedSlot and (now - ItemRack.QueueStateInitStarted) < 2 then
		ItemRack.QueueDiagnostic("state_init_waiting_for_items", {
			elapsed = string.format("%.2f", now - ItemRack.QueueStateInitStarted)
		})
		ItemRack.Debug("Queue", "TryInitializeQueueState: equipped item data is unresolved; retrying before partial initialization")
		return false
	end

	-- Validate saved EquipTimers on reload / existing state. A pending record
	-- means the reload interrupted its short cooldown-publication check, so
	-- restart that check after validation.
	local pendingTimerRestarts = {}
	for slot, record in pairs(ItemRackUser.EquipTimers) do
		local currentExactID = tempSnapshot[slot]
		if currentExactID == false then
			-- Preserve provenance until this one slot resolves.
		elseif type(record) ~= "table" or not record.id or type(record.time) ~= "number" then
			ItemRackUser.EquipTimers[slot] = nil
		else
			local elapsed = now - record.time
			if elapsed < 0 or elapsed > 30 or not currentExactID or currentExactID == 0 or not ItemRack.SameExactID(record.id, currentExactID) then
				ItemRackUser.EquipTimers[slot] = nil
			elseif record.pending then
				pendingTimerRestarts[slot] = {
					id = currentExactID,
					time = tonumber(record.transitionTime) or record.time
				}
			end
		end
	end
	if ItemRack.RecordEquipTime then
		for slot, pending in pairs(pendingTimerRestarts) do
			ItemRack.RecordEquipTime(slot, pending.id, pending.time)
		end
	end

	-- If an inventory event occurred before the first reliable baseline, retain
	-- its per-slot transition provenance. RecordEquipTime briefly keeps an
	-- unknown cooldown fail-closed while Blizzard publishes the final state.
	if ItemRack.RecordEquipTime then
		for slot = 0, 19 do
			local currentExactID = tempSnapshot[slot]
			local transitionTime = ItemRack.PendingEquipTransitionTimes[slot]
			if currentExactID and currentExactID ~= false and currentExactID ~= 0
			and transitionTime and not ItemRackUser.EquipTimers[slot] then
				ItemRack.RecordEquipTime(slot, currentExactID, transitionTime)
			end
		end
	end

	for slot = 0, 19 do
		if tempSnapshot[slot] ~= false then
			ItemRack.PendingEquipTransitionTimes[slot] = nil
		end
	end

	ItemRack.EquippedSnapshot = tempSnapshot
	ItemRack.UnresolvedEquippedSlots = tempUnresolvedSlots
	ItemRack.QueueStateReady = true
	if ItemRack.SpecialItems then ItemRack.SpecialItems.RestoreSaved() end
	ItemRack.QueueStateInitStarted = nil
	ItemRack.PreReadyInventoryEventTime = nil
	ItemRack.PreReadyEquippedObservations = nil
	if hasUnresolvedSlot then
		ItemRack.QueueDiagnostic("state_ready_partial", { unresolved = true })
		ItemRack.Debug("Queue", "TryInitializeQueueState: initialization complete with unresolved slots suspended")
		ItemRack.ScheduleEquippedStateRetry()
	else
		ItemRack.QueueDiagnostic("state_ready", { unresolved = false })
		ItemRack.Debug("Queue", "TryInitializeQueueState: initialization complete")
	end
	ItemRack.NotifyQueueStateReady()
	return true
end

function ItemRack.ScheduleQueueStateRetry(delay)
	if ItemRack.QueueStateReady == true or ItemRack.QueueStateRetryPending or not ItemRack.QueueLifecycleKnown then
		return
	end

	delay = delay or 0.25
	ItemRack.QueueStateRetryPending = true
	local generation = ItemRack.QueueStateGeneration

	C_Timer.After(delay, function()
		if generation ~= ItemRack.QueueStateGeneration then
			return
		end
		ItemRack.QueueStateRetryPending = nil
		if ItemRack.QueueStateReady == true or not ItemRack.QueueLifecycleKnown then
			return
		end

		if not ItemRack.TryInitializeQueueState(false, ItemRack.QueueInitWasReload) then
			ItemRack.ScheduleQueueStateRetry(math.min(delay * 1.5, 1))
		end
	end)
end

function ItemRack.ClearEquipTimer(slot)
	if ItemRack.EquipTimers then
		ItemRack.EquipTimers[slot] = nil
	end
	if ItemRackUser and ItemRackUser.EquipTimers then
		ItemRackUser.EquipTimers[slot] = nil
	end
end

function ItemRack.ReconcileEquippedSnapshot(fromInventoryEvent,finishedTransaction)
	if ItemRack.QueueStateReady ~= true or type(ItemRack.EquippedSnapshot) ~= "table" then
		return false, false
	end

	local hasUnresolvedSlot = false
	local stateChanged = false
	local readinessRestored = false
	-- FinishRequest clears ActiveEquipmentTransaction before this callback.
	-- Keep its touched slots attributed to the internal request, including rollback.
	local transactionSlots = {}
	if finishedTransaction then
		for _,steps in ipairs({finishedTransaction.steps or {},finishedTransaction.originalSteps or {}}) do
			for _,step in ipairs(steps) do
				for _,location in ipairs({step.from,step.to}) do
					if location and location.slot == nil then transactionSlots[location.bag] = true end
				end
			end
		end
	end
	local now = GetTime()
	ItemRack.UnresolvedEquippedSlots = ItemRack.UnresolvedEquippedSlots or {}
	ItemRack.PendingEquipTransitionTimes = ItemRack.PendingEquipTransitionTimes or {}

	for i = 0, 19 do
		local state, currentID = ItemRack.GetEquippedSlotState(i)
		local previousID = ItemRack.EquippedSnapshot[i]
		local wasUnresolved = ItemRack.UnresolvedEquippedSlots[i]

		if state == "unresolved" then
			hasUnresolvedSlot = true
			if not wasUnresolved then
				ItemRack.QueueDiagnostic("slot_unresolved", { inventoryEvent = fromInventoryEvent and true or false, slot = i })
			end
			ItemRack.UnresolvedEquippedSlots[i] = true
			if fromInventoryEvent and not ItemRack.PendingEquipTransitionTimes[i] then
				ItemRack.PendingEquipTransitionTimes[i] = now
			end
		elseif state == "resolved" then
			ItemRack.UnresolvedEquippedSlots[i] = nil
			local runeIdentityChanged = ItemRack.IsRuneOnlyIdentityChange
			and ItemRack.IsRuneOnlyIdentityChange(previousID,currentID)
			if not runeIdentityChanged and ItemRack.GetRecentRuneOnlyEquipTransition then
				-- Preserve a recent record while duplicate inventory notifications
				-- report the same exact item, but discard it if this slot moved on.
				ItemRack.GetRecentRuneOnlyEquipTransition(i,currentID)
			end
			local priorRuneEquipTimer = runeIdentityChanged and ItemRack.EquipTimers
			and ItemRack.EquipTimers[i]
			if wasUnresolved then
				ItemRack.QueueDiagnostic("slot_resolved", { current = currentID, previous = previousID, slot = i })
				stateChanged = true
				readinessRestored = true
			end
			local transitionTime = ItemRack.PendingEquipTransitionTimes[i]
			ItemRack.PendingEquipTransitionTimes[i] = nil
			if previousID == false then
				-- This slot was unresolved when the baseline was committed. Adopt
				-- its first reliable exact ID without inventing an equip event.
				local record = ItemRack.EquipTimers and ItemRack.EquipTimers[i]
				local validRecord
				if record then
					validRecord = type(record) == "table"
					and record.id
					and type(record.time) == "number"
					local elapsed = validRecord and (now - record.time)
					if not validRecord or elapsed < 0 or elapsed > 30 or not ItemRack.SameExactID(record.id, currentID) then
						ItemRack.ClearEquipTimer(i)
						validRecord = false
					end
				end
				if not validRecord and ItemRack.RecordEquipTime then
					-- A known transition is checked against the published
					-- cooldown; an unknown transition is held only while the
					-- cooldown settles.
					ItemRack.RecordEquipTime(i, currentID, transitionTime)
				elseif validRecord and record.pending and ItemRack.RecordEquipTime then
					ItemRack.RecordEquipTime(i, currentID, record.transitionTime or record.time)
				end
				ItemRack.EquippedSnapshot[i] = currentID
				stateChanged = true
			else
				local isNewTransition = false
				if not previousID or previousID == 0 or not ItemRack.SameExactID(previousID, currentID) then
					ItemRack.QueueDiagnostic("equip_transition", { current = currentID, previous = previousID, slot = i })
					if ItemRack.RecordEquipTime then
						ItemRack.RecordEquipTime(i, currentID, transitionTime)
					end
					stateChanged = true
					isNewTransition = true
					if currentID and currentID ~= 0 and not transactionSlots[i] and not ItemRack.ActiveEquipmentTransaction and not ItemRack.SetSwapping then
						if ItemRack.GetQueuesEnabled and ItemRack.GetQueuesEnabled()[i] and ItemRack.SetManualQueueChoice then
							ItemRack.ClearManualQueueChoice(i)
							ItemRack.SetManualQueueChoice(i, currentID)
						end
					elseif currentID == 0 and not transactionSlots[i] and not ItemRack.ActiveEquipmentTransaction and not ItemRack.SetSwapping then
						if ItemRack.ClearManualQueueChoice then
							ItemRack.ClearManualQueueChoice(i)
						end
					end
				end
				ItemRack.EquippedSnapshot[i] = currentID
				local record = ItemRack.EquipTimers and ItemRack.EquipTimers[i]
				if not isNewTransition and record and record.pending and ItemRack.SameExactID(record.id, currentID)
				and ItemRack.RecordEquipTime then
					ItemRack.RecordEquipTime(i, currentID, record.transitionTime or record.time)
				end
				if runeIdentityChanged and ItemRack.RememberRuneOnlyEquipTransition then
					ItemRack.RememberRuneOnlyEquipTransition(i,previousID,currentID,priorRuneEquipTimer)
				end
			end
		else
			ItemRack.UnresolvedEquippedSlots[i] = nil
			if ItemRack.RecentRuneOnlyEquipTransitions then
				ItemRack.RecentRuneOnlyEquipTransitions[i] = nil
			end
			if wasUnresolved then
				stateChanged = true
				readinessRestored = true
			end
			ItemRack.PendingEquipTransitionTimes[i] = nil
			if previousID ~= 0 then
				ItemRack.QueueDiagnostic("slot_emptied", { previous = previousID, slot = i })
				stateChanged = true
			end
			ItemRack.EquippedSnapshot[i] = 0
			ItemRack.ClearEquipTimer(i)
		end
	end

	return hasUnresolvedSlot, stateChanged, readinessRestored
end

-- Inventory notifications are intentionally split into immediate state
-- reconciliation and deferred presentation work. A multi-slot set swap can
-- emit many UNIT_INVENTORY_CHANGED events; rebuilding buttons, popup contents,
-- cooldowns, set identity, options, and Masque state for every one is both
-- redundant and a major hitch amplifier.
function ItemRack.RequestInventoryRefresh(reason)
	local refresh = ItemRack.InventoryRefreshState
	if type(refresh) ~= "table" then
		refresh = { dirtyEvents=0, batches=0, totalMilliseconds=0 }
		ItemRack.InventoryRefreshState = refresh
	end
	refresh.dirty = true
	refresh.dirtyEvents = (refresh.dirtyEvents or 0) + 1
	refresh.lastReason = reason or "inventory"

	-- Chained set steps each create an observed transaction. Keep presentation
	-- dirty across the chain; FinishRequest calls OnEquipmentTransactionFinalized
	-- after any completion callback has had a chance to submit the next step.
	if ItemRack.ActiveEquipmentTransaction or refresh.scheduled then
		return false
	end
	refresh.scheduled = true
	C_Timer.After(0,ItemRack.FlushInventoryRefresh)
	return true
end

function ItemRack.FlushInventoryRefresh()
	local refresh = ItemRack.InventoryRefreshState
	if type(refresh) ~= "table" then return false,"clean" end
	refresh.scheduled = nil
	if ItemRack.ActiveEquipmentTransaction then
		return false,"transaction_active"
	end
	if not refresh.dirty then return false,"clean" end

	local started = debugprofilestop and debugprofilestop()
	local eventCount = refresh.dirtyEvents or 0
	local reason = refresh.lastReason
	refresh.dirty = nil
	refresh.dirtyEvents = 0

	if ItemRack.UpdateButtons then ItemRack.UpdateButtons() end
	if ItemRack.RefreshQuickAccessMenuSnapshots and not InCombatLockdown() then
		ItemRack.RefreshQuickAccessMenuSnapshots(nil,"inventory_refresh")
	end
	if ItemRackMenuFrame and ItemRackMenuFrame:IsVisible() and ItemRack.BuildMenu then
		ItemRack.BuildMenu()
	end
	if ItemRack.RefreshPinnedMenu then
		ItemRack.RefreshPinnedMenu()
	end
	if ItemRackOptFrame and ItemRackOptFrame:IsVisible()
	and ItemRackOpt and ItemRackOpt.Inv and ItemRackOpt.UpdateInv then
		for i=0,19 do
			if ItemRackOpt.Inv[i] and not ItemRackOpt.Inv[i].selected then
				ItemRackOpt.Inv[i].id = ItemRack.GetID(i)
			end
		end
		ItemRackOpt.UpdateInv()
	end

	local elapsed = started and math.max((debugprofilestop() - started),0) or 0
	refresh.batches = (refresh.batches or 0) + 1
	refresh.lastBatchEvents = eventCount
	refresh.lastMilliseconds = elapsed
	refresh.totalMilliseconds = (refresh.totalMilliseconds or 0) + elapsed
	if ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Performance) then
		ItemRack.Debug("Performance", "Inventory refresh batch:", eventCount,
			"events", string.format("%.2fms",elapsed), reason or "")
	end

	-- A nested callback may have dirtied presentation again while this batch ran.
	if refresh.dirty then ItemRack.RequestInventoryRefresh("nested_refresh") end
	return true
end

function ItemRack.CheckCombatQueue()
	if not ItemRack.CombatQueue or not next(ItemRack.CombatQueue) then
		return
	end
	ItemRack.Debug("CombatQueue", "checking CombatQueue entries")
	local dirty = false
	for slot, queuedID in pairs(ItemRack.CombatQueue) do
		local equippedState, equippedID = ItemRack.GetEquippedSlotState(slot)
		local match = equippedState == "resolved" and queuedID and ItemRack.MatchesStoredItemID(queuedID, equippedID)
		ItemRack.Debug("CombatQueue", "  slot="..tostring(slot).." queued="..tostring(queuedID).." equipped="..tostring(equippedID).." match="..tostring(match))
		if match then
			ItemRack.CombatQueue[slot] = nil
			ItemRack.ClearCombatQueueMetadata(slot)
			dirty = true
		end
	end
	if dirty then
		ItemRack.Debug("CombatQueue", "cleared fulfilled entries")
		ItemRack.UpdateCombatQueue()
	end
end

function ItemRack.OnEquipmentTransactionFinalized(request)
	if ItemRack.QueueStateReady == true and ItemRack.ReconcileEquippedSnapshot then
		local unresolved, changed, readinessRestored = ItemRack.ReconcileEquippedSnapshot(false,request)
		if unresolved and ItemRack.ScheduleEquippedStateRetry then
			ItemRack.ScheduleEquippedStateRetry()
		end
		if readinessRestored then
			if ItemRack.TryEquipPendingQueueSet then
				ItemRack.TryEquipPendingQueueSet()
			end
			if ItemRack.RunAllEvents then
				ItemRack.RunAllEvents("Equipped item data resolved")
			end
		end
	end
	if ItemRack.CheckCombatQueue then
		ItemRack.CheckCombatQueue()
	end
	if request and request.status == "complete"
	and not ItemRack.ActiveEquipmentTransaction
	and not ItemRack.SetSwapping
	and type(ItemRack.CombatQueue) == "table" and next(ItemRack.CombatQueue)
	and ItemRack.ProcessCombatQueue
	and not (InCombatLockdown and InCombatLockdown())
	and not ItemRack.NowCasting
	and not (CursorHasItem and CursorHasItem())
	and not (ItemRack.AnythingLocked and ItemRack.AnythingLocked())
	and not (ItemRack.IsPlayerReallyDead and ItemRack.IsPlayerReallyDead())
	and not (ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked()) then
		-- Immediately chain out-of-combat deferred swaps (e.g. multiple AutoQueue slots after Set swaps)
		-- rather than waiting for the periodic tick and leaving intermediate inventory settled.
		ItemRack.ProcessCombatQueue()
	end
	ItemRack.RequestInventoryRefresh("transaction_"..tostring(request and request.status or "finished"))
end

function ItemRack.ScheduleEquippedStateRetry(delay)
	if ItemRack.EquippedStateRetryPending or ItemRack.QueueStateReady ~= true then
		return
	end

	delay = delay or 0.2
	ItemRack.EquippedStateRetryPending = true
	local generation = ItemRack.QueueStateGeneration

	C_Timer.After(delay, function()
		if generation ~= ItemRack.QueueStateGeneration then
			return
		end
		ItemRack.EquippedStateRetryPending = nil
		if ItemRack.QueueStateReady == true and ItemRack.ReconcileEquippedSnapshot then
			local unresolved, changed, readinessRestored = ItemRack.ReconcileEquippedSnapshot(false)
			if changed then
				ItemRack.RequestInventoryRefresh("equipped_state_resolved")
				ItemRack.TryEquipPendingQueueSet()
				ItemRack.UpdateCombatQueue()
				if readinessRestored and ItemRack.RunAllEvents then
					ItemRack.RunAllEvents("Equipped item data resolved")
				end
				if ItemRack.PeriodicQueueCheck then
					C_Timer.After(0.05, function()
						if generation == ItemRack.QueueStateGeneration and ItemRack.QueueStateReady == true then
							ItemRack.PeriodicQueueCheck()
						end
					end)
				end
			end
			if unresolved then
				ItemRack.ScheduleEquippedStateRetry(math.min(delay * 1.5, 1))
			end
		end
	end)
end

function ItemRack.OnEnterWorld(self,event,...)
	if ItemRack.SpecialItems then
		ItemRack.SpecialItems.Intents={}
		ItemRack.SpecialItems.RefreshCatalog()
	end
	local isLogin,isReload = ...
	ItemRack.WorldTransitioning = nil
	ItemRack.SummonPending = nil
	ItemRack.SummonPendingStartedAt = nil
	ItemRack.SummonWatchGeneration = (ItemRack.SummonWatchGeneration or 0) + 1
	ItemRack.AutomaticSwapResumeAt = GetTime() + ItemRack.AutomaticSwapSettleDelay
	if ItemRack.ResetMountEventStability then
		ItemRack.ResetMountEventStability()
	end
	ItemRack.Debug("Equip", "Entered world; holding automatic swaps for", ItemRack.AutomaticSwapSettleDelay, "seconds")
	ItemRack.UpdateArenaVisibilityState()
	ItemRack.QueueLifecycleKnown = true
	ItemRack.QueueInitWasReload = isReload and true or false

	if isLogin or isReload or ItemRack.QueueStateReady == false then
		if not ItemRack.TryInitializeQueueState(isLogin, isReload) then
			ItemRack.ScheduleQueueStateRetry()
		end
	end

	-- Resume event sets and AutoQueue only after equipment/bag state has remained
	-- available for a short post-loading-screen settlement window.
	ItemRack.ScheduleAutomaticSwapResume("PLAYER_ENTERING_WORLD", ItemRack.AutomaticSwapSettleDelay)

	if isLogin or isReload then
		-- Force a set update shortly after loading to ensure minimap icon/current set is correct
		-- This fixes the issue where the set appears as "Custom" until interaction
		C_Timer.After(2, function() 
			ItemRack.UpdateButtons() 
			ItemRack.UpdateCurrentSet()
		end)

	end
end

function ItemRack.ResetCooldownCaches()
	if ItemRack.CooldownState and ItemRack.CooldownState.Reset then
		ItemRack.CooldownState.Reset(ItemRack.EnsureCooldownState())
	end
	ItemRack.CooldownCache = {}
	ItemRack.MenuCooldownCache = {}
	ItemRack.CooldownDebugLast = {}
	if ItemRackUser and ItemRackUser.ItemsUsed then
		for itemID in pairs(ItemRackUser.ItemsUsed) do
			ItemRackUser.ItemsUsed[itemID] = nil
		end
	end
	ItemRack.ItemsUsedCooldownGeneration = {}
	if ItemRack.UpdateButtonCooldowns then
		ItemRack.UpdateButtonCooldowns()
	end
	if ItemRack.UpdateMenuCooldowns then
		ItemRack.UpdateMenuCooldowns()
	end
end

function ItemRack.UpdateArenaVisibilityState()
	local wasInArena = ItemRack.inArena
	local _, instanceType = IsInInstance()
	ItemRack.inArena = (instanceType == "arena") and 1 or nil
	if not wasInArena and ItemRack.inArena then
		-- Arena entry is a generation boundary. Blizzard can briefly publish the
		-- pre-arena cooldown after this event, so the observer rejects samples
		-- whose start predates the boundary instead of relying on a timed re-clear.
		ItemRack.CooldownState.BeginArena(ItemRack.EnsureCooldownState(),GetTime())
		ItemRack.CooldownCache = {}
		ItemRack.MenuCooldownCache = {}
		ItemRack.CooldownDebugLast = {}
		if ItemRack.UpdateButtonCooldowns then ItemRack.UpdateButtonCooldowns() end
		if ItemRack.UpdateMenuCooldowns then ItemRack.UpdateMenuCooldowns() end
	elseif wasInArena and not ItemRack.inArena then
		ItemRack.CooldownState.EndArena(ItemRack.EnsureCooldownState())
	end
	if ItemRack.RefreshButtonVisibility then
		ItemRack.RefreshButtonVisibility()
	end
end

function ItemRack.OnZoneChanged()
	ItemRack.UpdateArenaVisibilityState()
	ItemRack.ScheduleEventRecheck("ZONE_CHANGED", 0.5)
end

local loader = CreateFrame("Frame",nil, self, BackdropTemplateMixin and "BackdropTemplate") -- need a new temp frame here, ItemRackFrame is not created yet

loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", ItemRack.OnPlayerLogin)

function ItemRack.OnCastingStart(self,event,unit,castID,spellID)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.OnSpellEvent(event,unit,castID,spellID) end
	if unit=="player" then
		if CastingInfo() or ChannelInfo() then
			ItemRack.NowCasting = castID or true
			--If channeled, let's store the spellName to match it up to the UNIT_SPELLCAST_SUCCEEDED event that immediately gets fired after starting.
			if ChannelInfo() then
				local spellName = UnitChannelInfo("player")
				ItemRack.NowChannelingSpell = spellName
				ItemRack.Debug("Equip", "Casting BLOCKED (channel start): spell=" .. tostring(spellName) .. " castID=" .. tostring(castID) .. " pendingCQ=" .. tostring(next(ItemRack.CombatQueue) ~= nil) .. " setsWaiting=" .. #ItemRack.SetsWaiting)
			else
				ItemRack.NowChannelingSpell = nil
				local spellName = UnitCastingInfo("player")
				ItemRack.Debug("Equip", "Casting BLOCKED (cast start): spell=" .. tostring(spellName) .. " castID=" .. tostring(castID) .. " pendingCQ=" .. tostring(next(ItemRack.CombatQueue) ~= nil) .. " setsWaiting=" .. #ItemRack.SetsWaiting)
			end
		end
	end
end

function ItemRack.OnCastingStop(self,event,unit,castID,spellID)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.OnSpellEvent(event,unit,castID,spellID) end
	if unit=="player" then
		-- Use castID to ensure we only clear the current cast. 
		-- If a new cast has already started, its castID will differ.
		if not ItemRack.NowCasting or (castID and ItemRack.NowCasting ~= castID and ItemRack.NowCasting ~= true) then
			return
		else
			if ItemRack.NowChannelingSpell then
				local spellName = UnitChannelInfo("player")
				if spellName and not (issecretvalue and issecretvalue(spellName))
				and not (issecretvalue and issecretvalue(ItemRack.NowChannelingSpell))
				and event == "UNIT_SPELLCAST_SUCCEEDED" and spellName == ItemRack.NowChannelingSpell then
					--When channeling, a UNIT_SPELLCAST_SUCCEEDED event will fire immediately after starting.
					--If this comes in for our channeled spell, ignore this event and wait for the UNIT_SPELLCAST_CHANNEL_STOP to fire.
					return
				end
			end
			
			ItemRack.NowCasting = nil
			ItemRack.NowChannelingSpell = nil
			ItemRack.Debug("Equip", "Casting RELEASED: event=" .. tostring(event) .. " castID=" .. tostring(castID) .. " pendingCQ=" .. tostring(next(ItemRack.CombatQueue) ~= nil) .. " setsWaiting=" .. #ItemRack.SetsWaiting)

			-- For weapons, we want to try the swap immediately to hit the window between spamming.
			-- Standard armor swaps can still wait for the 0.1s timer if needed, 
			-- but ProcessCombatQueue handles both.
			ItemRack.ProcessCombatQueue()

			-- Re-evaluate event-based sets (buffs, stances, zone, spec) now that casting has stopped
			if ItemRack.RunAllEvents then
				ItemRack.RunAllEvents("OnCastingStop")
			end
			if ItemRack.RetryBlockedEventFrames then
				ItemRack.RetryBlockedEventFrames()
			end
			if ItemRack.ProcessPendingSetBinding then
				ItemRack.ProcessPendingSetBinding("casting stopped")
			end

			-- Start the delayed timer to handle race conditions where combat/casting status blips
			ItemRack.OnSpellSucceed()

			-- Process any sets that were waiting for casting to end
			if #(ItemRack.SetsWaiting)>0 and not ItemRack.AnythingLocked() then
				ItemRack.ProcessSetsWaiting()
			end
		end
	end
end

function ItemRack.OnItemLockChanged()
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.ReconcileEquipmentTransaction("ITEM_LOCK_CHANGED")
	end
	ItemRack.StartTimer("LocksChanged")
	ItemRack.LocksHaveChanged = 1
end

function ItemRack.OnSpellSucceed()
	ItemRack.StartTimer("DelayedCombatQueue")
end

function ItemRack.DelayedCombatQueue()
	if ItemRack.NowCasting then
		return
	end
	if ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		return
	end
	if not InCombatLockdown() then
		ItemRack.inCombat = nil
	end
	ItemRack.ProcessCombatQueue()
	-- PLAYER_REGEN_ENABLED can fire before InCombatLockdown() lifts. The first
	-- combat-exit pass then leaves event-frame restores pending; finish them here.
	if ItemRack.RetryBlockedEventFrames then
		ItemRack.RetryBlockedEventFrames()
	elseif ItemRack.TryReconcileEventFrames then
		ItemRack.TryReconcileEventFrames(true)
	end
	if ItemRack.ProcessBuffEvent then
		ItemRack.ProcessBuffEvent()
	end
	if ItemRack.ProcessBiomeEvent then
		ItemRack.ProcessBiomeEvent("DelayedCombatQueue")
	end
	if ItemRack.EvaluateDualStateEvents then
		ItemRack.EvaluateDualStateEvents()
	end
	if ItemRack.ProcessPendingSetBinding then
		ItemRack.ProcessPendingSetBinding("delayed combat queue")
	end
	-- Also process any sets waiting for a swap
	if #(ItemRack.SetsWaiting)>0 and not ItemRack.AnythingLocked() then
		ItemRack.ProcessSetsWaiting()
	end
end

function ItemRack.ReconcileInventoryState(reason, allowQueueInit)
	-- Inventory events are observations, not proof by themselves. Let the
	-- transaction service compare exact endpoint identities before any queue or
	-- UI consumer treats the requested move as complete.
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.ReconcileEquipmentTransaction(reason)
	end
	if not ItemRack.ActiveEquipmentTransaction and ItemRack.RetryBlockedEventFrames then
		ItemRack.RetryBlockedEventFrames()
	elseif not ItemRack.ActiveEquipmentTransaction and ItemRack.TryReconcileEventFrames then
		ItemRack.TryReconcileEventFrames(true)
	end
	local stateWasReady = ItemRack.QueueStateReady == true
	if allowQueueInit then
		ItemRack.QueueDiagnostic("inventory_changed", { stateReady = stateWasReady })
		local preReadyEventTime
		if not stateWasReady then
			preReadyEventTime = GetTime()
			ItemRack.PreReadyInventoryEventTime = preReadyEventTime
		end
		if not stateWasReady and ItemRack.QueueLifecycleKnown then
			if not ItemRack.TryInitializeQueueState(false, ItemRack.QueueInitWasReload, preReadyEventTime) then
				ItemRack.ScheduleQueueStateRetry()
			end
		end
	end

	local unresolvedSlot, stateChanged, readinessRestored
	if stateWasReady and not ItemRack.ActiveEquipmentTransaction then
		unresolvedSlot, stateChanged, readinessRestored = ItemRack.ReconcileEquippedSnapshot(true)
	end
	if unresolvedSlot then
		ItemRack.ScheduleEquippedStateRetry()
	end
	if readinessRestored then
		ItemRack.TryEquipPendingQueueSet()
		if ItemRack.RunAllEvents then
			ItemRack.RunAllEvents("Equipped item data resolved")
		end
	end
	-- Clear any CombatQueue entries that have been fulfilled by the swap
	if not ItemRack.ActiveEquipmentTransaction and ItemRack.CheckCombatQueue then
		ItemRack.CheckCombatQueue()
	end
	-- Secure set macros can update weapon slots after PostClick has projected
	-- the full pending set. Refresh that projection on the observed inventory
	-- event so completed weapons disappear while deferred armor remains shown.
	if ItemRack.PendingSetBindingRequest then
		ItemRack.UpdateCombatQueue()
	end
	return stateChanged and true or false
end

function ItemRack.OnUnitInventoryChanged(self,event,unit)
	if unit=="player" then
		ItemRack.ReconcileInventoryState("UNIT_INVENTORY_CHANGED", true)
		ItemRack.RequestInventoryRefresh("UNIT_INVENTORY_CHANGED")
	end
end

function ItemRack.OnPlayerEquipmentChanged(self,event,slot,hasCurrent)
	ItemRack.ReconcileInventoryState("PLAYER_EQUIPMENT_CHANGED", false)
	ItemRack.RequestInventoryRefresh("PLAYER_EQUIPMENT_CHANGED")
end



function ItemRack.RegisterPlayerUnitEvent(frame,event)
	if not frame or not event then return end
	if type(frame.RegisterUnitEvent) == "function" then
		local ok = pcall(frame.RegisterUnitEvent, frame, event, "player")
		if ok then return end
	end
	frame:RegisterEvent(event)
end

function ItemRack.OnUnitAura(self,event,unit)
	if unit=="player" and ItemRack.PeriodicQueueCheck then
		if (not ItemRackUser or ItemRackUser.EnableQueues=="ON")
		or (ItemRack.SpecialItems and ItemRack.SpecialItems.HasActiveTracking and ItemRack.SpecialItems.HasActiveTracking()) then
			ItemRack.PeriodicQueueCheck()
		end
	end
end

function ItemRack.OnLeavingCombatOrDeath()
	ItemRack.inCombat = InCombatLockdown()
	if not ItemRack.inCombat and ItemRack.RefreshQuickAccessMenuSnapshots then
		ItemRack.RefreshQuickAccessMenuSnapshots(nil,"combat_exit_refresh")
	end
	ItemRack.Debug("Combat", "OnLeavingCombatOrDeath: InCombatLockdown="..tostring(InCombatLockdown()))
	if ItemRack.NowCasting then
		return
	end
	
	-- Re-evaluate event-based sets (buffs, stances, zone, spec) now that combat has stopped
	-- This handles "On Movement" sets that might need to swap based on current speed
	if ItemRack.RunAllEvents then
		ItemRack.RunAllEvents("OnLeavingCombatOrDeath")
	end

	ItemRack.ProcessCombatQueue()
	if ItemRack.RetryBlockedEventFrames then
		ItemRack.RetryBlockedEventFrames()
	elseif ItemRack.TryReconcileEventFrames then
		ItemRack.TryReconcileEventFrames(true)
	end
	if ItemRack.ProcessPendingSetBinding then
		ItemRack.ProcessPendingSetBinding("combat ended")
	end
	
	-- Also start delayed timer to ensure any race conditions with InCombatLockdown() are caught
	ItemRack.StartTimer("DelayedCombatQueue")

	-- Process any sets waiting for combat/casting to end
	if #(ItemRack.SetsWaiting)>0 and not ItemRack.AnythingLocked() then
		ItemRack.ProcessSetsWaiting()
	end
end

function ItemRack.ProcessCombatQueue()
	if ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		ItemRack.Debug("CombatQueue", "ProcessCombatQueue deferred while automatic swaps are suspended")
		return
	end
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.Debug("CombatQueue", "ProcessCombatQueue deferred while an equipment transaction is settling")
		return
	end
	-- A cursor we did not create belongs to the player or another addon.  Never
	-- clear it as queue housekeeping; wait until its owner resolves it.
	if CursorHasItem() then
		ItemRack.Debug("CombatQueue", "ProcessCombatQueue deferred while the cursor is occupied")
		return
	end
	if not ItemRack.IsPlayerReallyDead() and next(ItemRack.CombatQueue) then
		local inCombat = InCombatLockdown()
		local unitCombat = UnitAffectingCombat("player")
		ItemRack.Debug("CombatQueue", "ProcessCombatQueue: InCombatLockdown="..tostring(inCombat).." UnitAffectingCombat="..tostring(unitCombat))
		local combat = ItemRackUser.Sets["~CombatQueue"].equip
		local queue = ItemRack.CombatQueue
		for i in pairs(combat) do
			combat[i] = nil
		end
		local hasNonAutoQueueSlot = false
		local batchOwner, mixedOwner = nil, false
		for i in pairs(queue) do
			-- This processor is ordinary Lua, not a secure weapon macro. Keep all
			-- slots queued until combat ends; permitted secure swaps happen elsewhere.
			local canSwap = not inCombat
			ItemRack.Debug("CombatQueue", "  ProcessCQ slot="..tostring(i).." canSwap="..tostring(canSwap))
			if canSwap then
				local isAuto = ItemRack.AutoQueueFlag and ItemRack.AutoQueueFlag[i]
				local discard = false
				if isAuto then
					local sourceOwner = ItemRack.AutoQueueOwner and ItemRack.AutoQueueOwner[i]
					local sourceList = ItemRack.AutoQueueList and ItemRack.AutoQueueList[i]
					local queueContext = ItemRack.GetQueueContext(i)
					local currentOwner = queueContext.owner
					local queueEnabled = queueContext.enabled
					local queueList = queueContext.list
					-- Only auto-queued entries are context-sensitive. If the queue owner changed
					-- (for example: mount/flying event dropped, manual set changed, or per-set
					-- queues were reconfigured), discard the stale request instead of applying a
					-- trinket chosen for an older set context after combat ends.
					if not queueEnabled or not queueList or #queueList == 0
					or sourceOwner ~= currentOwner or sourceList ~= queueList then
						discard = true
						ItemRack.Debug("CombatQueue", "  dropping stale auto-queue slot="..tostring(i).." source="..tostring(sourceOwner or "global").." current="..tostring(currentOwner or "global"))
					end
				end
				if discard then
					queue[i] = nil
				else
					combat[i] = queue[i]
					queue[i] = nil
					if not isAuto then
						hasNonAutoQueueSlot = true
						local owner = ItemRack.CombatQueueSetOwner and ItemRack.CombatQueueSetOwner[i]
						if not owner or (batchOwner and batchOwner~=owner) then mixedOwner=true end
						batchOwner = batchOwner or owner
					end
				end
				ItemRack.ClearCombatQueueMetadata(i)
			end
		end
		if next(combat) then
			ItemRack.CombatQueueRestoreGeneration = ItemRack.ManualSetGeneration or 0
			ItemRackUser.Sets["~CombatQueue"].oldset = hasNonAutoQueueSlot and not mixedOwner
				and batchOwner==ItemRack.CombatSet and batchOwner or nil
			if not next(queue) then
				ItemRack.CombatSet = nil
			end
			ItemRack.UpdateCombatQueue()
			local previousDeferredEquipment = ItemRack.IsDeferredEquipment
			ItemRack.IsDeferredEquipment = true
			ItemRack.EquipSet("~CombatQueue")
			ItemRack.IsDeferredEquipment = previousDeferredEquipment
		elseif not next(queue) then
			ItemRack.CombatSet = nil
		end
	end

	-- Always update overlay indicators, even if queue was empty or already processed
	-- by a different path (e.g. PopEvent → EquipSet), to clear stale overlays
	ItemRack.UpdateCombatQueue()

	local inLockdown = InCombatLockdown()
	if not inLockdown then
		if ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
			ItemRackOpt.ListScrollFrameUpdate()
			ItemRackOptSetsBindButton:Enable()
		end
		if ItemRack.ReflectHideOOC then
			ItemRack.ReflectHideOOC()
		end
		if next(ItemRack.RunAfterCombat) then
			for i=1,#(ItemRack.RunAfterCombat) do
				ItemRack[ItemRack.RunAfterCombat[i]]()
			end
			wipe(ItemRack.RunAfterCombat)
		end
	end

end

function ItemRack.OnEnteringCombat()
	-- Forever 1.60.1.70338 fires this event before lockdown becomes visible to
	-- Lua. Capture one final public-data view when that window is available;
	-- other builds retain the latest normal inventory-refresh snapshot.
	if ItemRack.RefreshQuickAccessMenuSnapshots and not InCombatLockdown() then
		ItemRack.RefreshQuickAccessMenuSnapshots(nil,"combat_entry_refresh")
	end
	ItemRack.inCombat = 1
	ItemRack.Debug("Combat", "OnEnteringCombat: InCombatLockdown="..tostring(InCombatLockdown()))
	-- Forever can raise PLAYER_REGEN_DISABLED before InCombatLockdown() is true.
	-- OutOfCombatOnly biome/dual-state sets must still drop on combat entry.
	if ItemRack.ProcessBiomeEvent then
		ItemRack.ProcessBiomeEvent("PLAYER_REGEN_DISABLED")
	end
	if ItemRack.EvaluateDualStateEvents then
		ItemRack.EvaluateDualStateEvents()
	end
	if ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
		ItemRackOpt.ListScrollFrameUpdate()
		ItemRackOptSetsBindButton:Disable()
	end
	if ItemRack.ReflectHideOOC then
		ItemRack.ReflectHideOOC()
	end
end

function ItemRack.OnEnteringPetBattle()
	ItemRack.inPetBattle = 1
	if ItemRack.ReflectHidePetBattle then
		ItemRack.ReflectHidePetBattle()
	end
end

function ItemRack.OnLeavingPetBattle()
	ItemRack.inPetBattle = nil
	if ItemRack.ReflectHidePetBattle then
		ItemRack.ReflectHidePetBattle()
	end
end

function ItemRack.OnBankClose()
	ItemRack.BankOpen = nil
	if ItemRackMenuFrame and type(ItemRackMenuFrame.IsVisible)=="function" and ItemRackMenuFrame:IsVisible() and ItemRack.RecordBreakoutEvent then
		ItemRack.RecordBreakoutEvent("hide", "hover", ItemRack.menuOpen, "bank_close")
	end
	ItemRackMenuFrame:Hide()
	if ItemRack.RefreshQuickAccessMenuSnapshots and not InCombatLockdown()
	and not (UnitAffectingCombat and UnitAffectingCombat("player")) then
		ItemRack.RefreshQuickAccessMenuSnapshots(nil,"bank_close_refresh")
	end
	if ItemRack.RefreshPinnedMenu then
		ItemRack.RefreshPinnedMenu()
	end
end

function ItemRack.OnBankOpen()
	ItemRack.BankOpen = 1
	-- SoD can expose bank item links before its engraving lookup has refreshed.
	-- Re-prime rune data on the next frame, then rebuild any flyout that was
	-- already open over the character sheet.
	if ItemRack.GetRuneInfoAtLocation then
		local function RefreshBankRunes()
			if not ItemRack.BankOpen then return end
			if ItemRack.PopulateRuneIconCache then
				ItemRack.PopulateRuneIconCache()
			end
			if ItemRack.RefreshRuneIconOverlays then
				ItemRack.RefreshRuneIconOverlays(true)
			end
		end
		if C_Timer and C_Timer.After then
			C_Timer.After(0,RefreshBankRunes)
		else
			RefreshBankRunes()
		end
	end
end

local function safeCheckSpellKnown(spellID)
	if type(spellID) ~= "number" then return false end
	if C_SpellBook and C_SpellBook.IsSpellInSpellBook then
		local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, spellID)
		if ok and known then return true end
	end
	if IsSpellKnown then
		local ok, known = pcall(IsSpellKnown, spellID)
		if ok and known then return true end
	end
	if IsPlayerSpell then
		local ok, known = pcall(IsPlayerSpell, spellID)
		if ok and known then return true end
	end
	return false
end

function ItemRack.CanPlayerDualWield()
	local _,class = UnitClass("player")
	if class == "ROGUE" or class == "DEATHKNIGHT" then
		return true
	end
	if CanDualWield and type(CanDualWield) == "function" then
		local ok, res = pcall(CanDualWield)
		if ok and res then return true end
	end
	-- Spell IDs: 674 (Warrior/Rogue/Hunter/DK Dual Wield), 30798 (Shaman Dual Wield talent), 408496 (SoD DW Rune)
	if safeCheckSpellKnown(674) or safeCheckSpellKnown(30798) or safeCheckSpellKnown(408496) then
		return true
	end
	local dwSpellName = nil
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, 674)
		if ok and type(info) == "table" and info.name then
			dwSpellName = info.name
		end
	end
	if not dwSpellName and GetSpellInfo then
		local ok, res = pcall(GetSpellInfo, 674)
		if ok then
			if type(res) == "string" then
				dwSpellName = res
			elseif type(res) == "table" and res.name then
				dwSpellName = res.name
			end
		end
	end
	if not dwSpellName then
		dwSpellName = "Dual Wield"
	end
	if class == "SHAMAN" and GetNumTalentTabs and GetNumTalents and GetTalentInfo then
		local ok, tabs = pcall(GetNumTalentTabs)
		if ok and type(tabs) == "number" then
			for tab = 1, tabs do
				local okTal, numTalents = pcall(GetNumTalents, tab)
				if okTal and type(numTalents) == "number" then
					for tal = 1, numTalents do
						local okInfo, name, _, _, _, currentRank = pcall(GetTalentInfo, tab, tal)
						if okInfo and name and currentRank and currentRank > 0 then
							if name == dwSpellName or string.find(name, dwSpellName, 1, true) or string.find(name, "Dual Wield", 1, true) then
								return true
							end
						end
					end
				end
			end
		end
	end
	local level = UnitLevel and UnitLevel("player") or 0
	if (class == "WARRIOR" or class == "HUNTER") and level >= 20 then
		return true
	end
	return false
end

function ItemRack.UpdateClassSpecificStuff()
	local _,class = UnitClass("player")

	if class=="WARRIOR" or class=="ROGUE" or class=="HUNTER" or class=="DEATHKNIGHT" then
		ItemRack.CanWearOneHandOffHand = 1
	elseif class=="SHAMAN" then
		ItemRack.CanWearOneHandOffHand = ItemRack.CanPlayerDualWield() and 1 or nil
	else
		ItemRack.CanWearOneHandOffHand = nil
	end

	if ItemRack.IsWrath() and class=="WARRIOR" then
		if select(5,GetTalentInfo(2,26))>0 then
			ItemRack.HasTitansGrip = 1
			ItemRack.SlotInfo[17].INVTYPE_2HWEAPON = 1
		else
			ItemRack.HasTitansGrip = nil
			ItemRack.SlotInfo[17].INVTYPE_2HWEAPON = nil
		end
	end
end

function ItemRack.OnActiveTalentGroupChanged()
	ItemRack.UpdateClassSpecificStuff()
	if ItemRack.SetSetBindings then
		ItemRack.SetSetBindings()
	end
	if ItemRack.PendingDualWieldRetry then
		for setname, expectedSpec in pairs(ItemRack.PendingDualWieldRetry) do
			if C_Timer and C_Timer.After then
				C_Timer.After(0.2, function()
					if ItemRack.RetryDualWieldWeapons then
						ItemRack.RetryDualWieldWeapons(setname, expectedSpec)
					end
				end)
			elseif ItemRack.RetryDualWieldWeapons then
				ItemRack.RetryDualWieldWeapons(setname, expectedSpec)
			end
		end
	end
end

function ItemRack.OnSetBagItem(tooltip, bag, slot)
	if not tooltip or tooltip == ItemRackTooltip or not bag or not slot then return end
	if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then return end
	ItemRack.ListSetsHavingItem(tooltip, ItemRack.GetID(bag, slot))
end

function ItemRack.OnSetInventoryItem(tooltip, unit, inv_slot)
	if not tooltip or tooltip == ItemRackTooltip then return end
	if unit and unit ~= "player" then return end
	if not inv_slot then return end
	if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then return end
	ItemRack.ListSetsHavingItem(tooltip, ItemRack.GetID(inv_slot))
end

function ItemRack.OnSetHyperlink(tooltip, link)
	if not tooltip or tooltip == ItemRackTooltip then return end
	if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then return end
	if type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
		ItemRack.ListSetsHavingItem(tooltip,ItemRack.GetIRString(link))
	end
end

function ItemRack.OnTooltipItemData(tooltip, data)
	if not tooltip or tooltip == ItemRackTooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
	if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then return end

	local tooltipName = tooltip.GetName and tooltip:GetName()
	if tooltipName and tooltip.NumLines then
		for i = 1, tooltip:NumLines() do
			local left = _G[tooltipName .. "TextLeft" .. i]
			local text = left and left.GetText and left:GetText()
			-- Forever may return secret text even for ordinary loot. Do not index
			-- it to check our marker; public item metadata remains usable below.
			if type(text) == "string" and not (issecretvalue and issecretvalue(text)) and text:find("^ItemRack Set:") then
				return
			end
		end
	end

	-- 1. Try TooltipUtil.GetDisplayedItem for full link
	if TooltipUtil and TooltipUtil.GetDisplayedItem then
		local _, link = TooltipUtil.GetDisplayedItem(tooltip)
		if link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	end

	-- 2. Try tooltip:GetItem()
	if type(tooltip.GetItem) == "function" then
		local ok, _, link = pcall(tooltip.GetItem, tooltip)
		if ok and link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	end

	-- 3. Try getter info if available
	local info = (tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo()) or tooltip.processingInfo or tooltip.info or data
	local getterName = info and info.getterName
	local getterArgs = info and info.getterArgs

	if (getterName == "GetBagItem" or getterName == "GetContainerItem") and getterArgs and getterArgs[1] and getterArgs[2] then
		ItemRack.OnSetBagItem(tooltip, getterArgs[1], getterArgs[2])
		return
	elseif getterName == "GetInventoryItem" and getterArgs and getterArgs[2] then
		ItemRack.OnSetInventoryItem(tooltip, getterArgs[1], getterArgs[2])
		return
	elseif getterName == "GetHyperlink" and getterArgs and getterArgs[1] then
		ItemRack.OnSetHyperlink(tooltip, getterArgs[1])
		return
	elseif getterName == "GetItemByGUID" and getterArgs and getterArgs[1] and C_Item and C_Item.GetItemLinkByGUID then
		local link = C_Item.GetItemLinkByGUID(getterArgs[1])
		if link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	elseif getterName == "GetGuildBankItem" and getterArgs and getterArgs[1] and getterArgs[2] and GetGuildBankItemLink then
		local link = GetGuildBankItemLink(getterArgs[1], getterArgs[2])
		if link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	elseif getterName == "GetMerchantItem" and getterArgs and getterArgs[1] and GetMerchantItemLink then
		local link = GetMerchantItemLink(getterArgs[1])
		if link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	end

	-- 4. Try tooltip data payload (hyperlink or GUID)
	if data then
		if data.hyperlink and type(data.hyperlink) == "string" and not (issecretvalue and issecretvalue(data.hyperlink)) then
			ItemRack.OnSetHyperlink(tooltip, data.hyperlink)
			return
		end
	if data.guid and C_Item and C_Item.GetItemLinkByGUID then
		local link = C_Item.GetItemLinkByGUID(data.guid)
		if link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
			ItemRack.OnSetHyperlink(tooltip, link)
			return
		end
	end
	end

	-- 5. Try tooltip owner / mouse focus (e.g. Baganator, standard bag buttons, or character slots)
	local owner = tooltip.GetOwner and tooltip:GetOwner()
	if owner then
		-- Baganator stores itemLink directly on button.BGR.itemLink
		if owner.BGR and owner.BGR.itemLink and type(owner.BGR.itemLink) == "string" then
			ItemRack.OnSetHyperlink(tooltip, owner.BGR.itemLink)
			return
		end
		-- Check container item button bag/slot
		local bagID = (owner.GetBagID and owner:GetBagID()) or (owner.GetParent and owner:GetParent() and owner:GetParent().GetID and owner:GetParent():GetID())
		local slotID = owner.GetID and owner:GetID()
		if type(bagID) == "number" and type(slotID) == "number" and bagID >= 0 and slotID > 0 then
			ItemRack.OnSetBagItem(tooltip, bagID, slotID)
			return
		end
		-- Check bank frame button
		if type(bagID) == "number" and bagID == -1 and owner.GetInventorySlot then
			local invSlot = owner:GetInventorySlot()
			if invSlot then
				ItemRack.OnSetInventoryItem(tooltip, "player", invSlot)
				return
			end
		end
		-- Check paper doll character slot
		if owner.GetInventorySlot or (owner.GetName and owner:GetName() and owner:GetName():find("^Character.*Slot$")) then
			local invSlot = (owner.GetInventorySlot and owner:GetInventorySlot()) or (owner.GetID and owner:GetID())
			if invSlot and invSlot > 0 then
				ItemRack.OnSetInventoryItem(tooltip, "player", invSlot)
				return
			end
		end
	end

	-- 6. Final fallback: numeric item ID if available
	local numericID = (data and data.id and data.id ~= 0 and data.id)
	if not numericID and TooltipUtil and TooltipUtil.GetDisplayedItem then
		local _, _, id = TooltipUtil.GetDisplayedItem(tooltip)
		if id and id ~= 0 then numericID = id end
	end
	if numericID then
		ItemRack.ListSetsHavingItem(tooltip, tostring(numericID))
	end
end

function ItemRack.RegisterSetTooltipHooks()
	if ItemRack.SetTooltipHooksRegistered then return end

	-- 1. Modern TooltipDataProcessor post-call (Retail / 10.0+ / modern Classic)
	if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
	and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,ItemRack.OnTooltipItemData)
	end

	-- 2. Classic frame script: OnTooltipSetItem (Classic Era, TBC, Wrath, Cata)
	-- Runs before tooltip sizing/display so lines are seamlessly formatted without taint.
	local function HookTooltipSetItem(tip)
		if not tip or not tip.HookScript then return end
		if tip.HasScript and not tip:HasScript("OnTooltipSetItem") then return end
		pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self)
			if not self or self == ItemRackTooltip or (self.IsForbidden and self:IsForbidden()) then return end
			if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then return end
			if type(self.GetItem) == "function" then
				local ok, _, link = pcall(self.GetItem, self)
				if ok and link and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
					ItemRack.OnSetHyperlink(self, link)
				end
			end
		end)
	end

	if GameTooltip then
		HookTooltipSetItem(GameTooltip)
		if GameTooltip.SetBagItem then hooksecurefunc(GameTooltip,"SetBagItem",ItemRack.OnSetBagItem) end
		if GameTooltip.SetInventoryItem then hooksecurefunc(GameTooltip,"SetInventoryItem",ItemRack.OnSetInventoryItem) end
		if GameTooltip.SetHyperlink then hooksecurefunc(GameTooltip,"SetHyperlink",ItemRack.OnSetHyperlink) end
	end

	if ItemRefTooltip then
		HookTooltipSetItem(ItemRefTooltip)
		if ItemRefTooltip.SetHyperlink then hooksecurefunc(ItemRefTooltip,"SetHyperlink",ItemRack.OnSetHyperlink) end
	end

	if ShoppingTooltip1 then HookTooltipSetItem(ShoppingTooltip1) end
	if ShoppingTooltip2 then HookTooltipSetItem(ShoppingTooltip2) end

	ItemRack.SetTooltipHooksRegistered = true
end

do
	local data = {}

	function ItemRack.ListSetsHavingItem(tooltip, id)
		if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.ShowSetInTooltip ~= "ON" then
			return
		end
		if not tooltip or tooltip == ItemRackTooltip or not id or id == 0 or id == "0" then return end
		if tooltip.IsForbidden and tooltip:IsForbidden() then return end

		local tooltipName = tooltip.GetName and tooltip:GetName()
		if tooltipName and tooltip.NumLines then
			for i = 1, tooltip:NumLines() do
				local left = _G[tooltipName .. "TextLeft" .. i]
				local text = left and left.GetText and left:GetText()
				if type(text) == "string" and not (issecretvalue and issecretvalue(text)) and text:find("^ItemRack Set:") then
					return
				end
			end
		end

		local matchesStoredFields = ItemRack.MatchesStoredItemFields
		for name, set in pairs(ItemRackUser.Sets) do
			if not name:match("^~") and set.equip then
				for _, item in pairs(set.equip) do
					if matchesStoredFields(item, id) then
						data[name] = true
					end
				end
			end
		end
		local added = false
		for name in pairs(data) do
			tooltip:AddDoubleLine("ItemRack Set: ", name, 0,.6,1, 0,.6,1)
			data[name] = nil
			added = true
		end
		if added and tooltip.Layout then
			tooltip:Layout()
		end
		-- Blizzard owns the tooltip's Show lifecycle. Calling Show from these
		-- insecure post-hooks can taint protected action-button update paths.
	end
end

function ItemRack.FormatStringToPattern(template, fallback, anchored)
	if type(template) ~= "string" or template == "" then
		return fallback
	end
	local out = {}
	local idx, len = 1, #template
	while idx <= len do
		local pct = string.find(template, "%", idx, true)
		local literalEnd = pct and (pct - 1) or len
		if literalEnd >= idx then
			local lit = string.sub(template, idx, literalEnd)
			out[#out + 1] = (string.gsub(lit, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
		end
		if not pct then
			break
		end
		if string.sub(template, pct + 1, pct + 1) == "%" then
			out[#out + 1] = "%%"
			idx = pct + 2
		else
			local _, matchEnd, conv = string.find(template, "^%%%d*%$?[%-%+#0 ]*%d*%.?%d*[lh]*([a-zA-Z])", pct)
			if matchEnd and conv then
				local lower = string.lower(conv)
				if lower == "d" or lower == "i" or lower == "u" then
					out[#out + 1] = "%d+"
				elseif lower == "f" or lower == "e" or lower == "g" then
					out[#out + 1] = "[%d.,]+"
				else
					out[#out + 1] = ".+"
				end
				idx = matchEnd + 1
			else
				out[#out + 1] = "%%"
				idx = pct + 1
			end
		end
	end
	local pattern = table.concat(out)
	if pattern == "" then
		return fallback
	end
	if anchored then
		return "^" .. pattern
	end
	return pattern
end

function ItemRack.InitTooltipPatterns()
	ItemRack.DURABILITY_PATTERN = ItemRack.FormatStringToPattern(DURABILITY_TEMPLATE, "^Durability %d+", false)
	ItemRack.MIN_LEVEL_PATTERN = ItemRack.FormatStringToPattern(ITEM_MIN_LEVEL, "^Requires Level %d+", true)
	ItemRack.CLASSES_PATTERN = ItemRack.FormatStringToPattern(ITEM_CLASSES_ALLOWED, "^Classes: .+", true)
	ItemRack.RACES_PATTERN = ItemRack.FormatStringToPattern(ITEM_RACES_ALLOWED, "^Races: .+", true)
	ItemRack.MIN_SKILL_PATTERN = ItemRack.FormatStringToPattern(ITEM_MIN_SKILL, "^Requires .+ %(%d+%)", true)
	ItemRack.REQUIRES_PATTERN = ItemRack.FormatStringToPattern(ITEM_REQ_SKILL, nil, true) or ItemRack.MIN_SKILL_PATTERN
	ItemRack.REQ_REP_PATTERN = ItemRack.FormatStringToPattern(ITEM_REQ_REPUTATION, "^Requires .+ %- .+", true)
	ItemRack.COOLDOWN_PATTERN = ItemRack.FormatStringToPattern(COOLDOWN_REMAINING, nil, false)

	-- pattern splitter by Maldivia http://forums.worldofwarcraft.com/thread.html?topicId=6441208576
	local function split(str, t)
		if type(str) ~= "string" or str == "" then return t end
		local start, stop, single, plural = str:find("\1244(.-):(.-);")
		if start then
			split(str:sub(1, start - 1) .. single .. str:sub(stop + 1), t)
			split(str:sub(1, start - 1) .. plural .. str:sub(stop + 1), t)
		else
			local pat = ItemRack.FormatStringToPattern(str, nil, false)
			if pat then tinsert(t, pat) end
		end
		return t
	end
	ItemRack.CHARGES_PATTERNS = {}
	split(ITEM_SPELL_CHARGES, ItemRack.CHARGES_PATTERNS)
	local nonePat = ItemRack.FormatStringToPattern(ITEM_SPELL_CHARGES_NONE, nil, false)
	if nonePat then tinsert(ItemRack.CHARGES_PATTERNS, nonePat) end
end

function ItemRack.InitCore()
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.Sets = ItemRackUser.Sets or {}
	ItemRackUser.Sets["~Unequip"] = { equip={} }
	ItemRackUser.Sets["~CombatQueue"] = { equip={} }

	-- Sterilize SavedVariables: Remove non-numeric keys from .equip and .old tables
	-- This prevents fatal WoW API crashes if string keys like "Queues" were injected by earlier versions
	for setname, set in pairs(ItemRackUser.Sets) do
		if set.equip then
			for k in pairs(set.equip) do
				if type(k) ~= "number" then
					set.equip[k] = nil
				end
			end
		end
		if set.old then
			for k in pairs(set.old) do
				if type(k) ~= "number" then
					set.old[k] = nil
				end
			end
		end
	end

	ItemRack.UpdateClassSpecificStuff()
	ItemRack.InitTooltipPatterns()

	ItemRack.CreateTimer("MenuMouseover",ItemRack.MenuMouseover,.25,1)
	ItemRack.CreateTimer("TooltipUpdate",ItemRack.TooltipUpdate,1,1)
	ItemRack.CreateTimer("CooldownUpdate",ItemRack.CooldownUpdate,1,1)
	ItemRack.CreateTimer("LocksChanged",ItemRack.LocksChanged,.2)
	ItemRack.CreateTimer("DelayedCombatQueue",ItemRack.DelayedCombatQueue,.1)

	InitializeLockList()

	if UseInventoryItem then hooksecurefunc("UseInventoryItem",ItemRack.newUseInventoryItem) end
	if UseAction then hooksecurefunc("UseAction",ItemRack.newUseAction) end
	if UseItemByName then
		hooksecurefunc("UseItemByName",ItemRack.newUseItemByName)
	elseif C_Item and C_Item.UseItemByName then
		hooksecurefunc(C_Item, "UseItemByName", ItemRack.newUseItemByName)
	end
	if PaperDollFrame_OnShow then hooksecurefunc("PaperDollFrame_OnShow",ItemRack.newPaperDollFrame_OnShow) end
	ItemRack.RegisterSetTooltipHooks()

	ItemRackFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	ItemRackFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
	ItemRackFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
	ItemRackFrame:RegisterEvent("PLAYER_LOGOUT")
	ItemRackFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
	ItemRackFrame:RegisterEvent("PLAYER_UNGHOST")
	ItemRackFrame:RegisterEvent("PLAYER_ALIVE")
	ItemRackFrame:RegisterEvent("BANKFRAME_CLOSED")
	ItemRackFrame:RegisterEvent("BANKFRAME_OPENED")
	ItemRackFrame:RegisterEvent("CHARACTER_POINTS_CHANGED")
	if ItemRack.IsWrath() or ItemRack.IsBCC() or ItemRack.IsCata() or ItemRack.IsForever() or (GetNumTalentGroups and GetNumTalentGroups() > 0) then
		ItemRackFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
		ItemRackFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
		if ItemRack.IsForever() then
			pcall(ItemRackFrame.RegisterEvent, ItemRackFrame, "ACTIVE_COMBAT_CONFIG_CHANGED")
		end
	end
	-- ItemRackFrame:RegisterEvent("PET_BATTLE_OPENING_START")
	-- ItemRackFrame:RegisterEvent("PET_BATTLE_CLOSE")
	--if not disable_delayed_swaps then
		-- in the event delayed swaps while casting don't work well,
		-- make disable_delayed_swaps=1 at top of this file to disable it
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_START")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_STOP")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_SUCCEEDED")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_INTERRUPTED")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_FAILED")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_CHANNEL_START")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_SPELLCAST_CHANNEL_STOP")
	ItemRack.RegisterPlayerUnitEvent(ItemRackFrame, "UNIT_AURA")
	ItemRackFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	ItemRackFrame:RegisterEvent("PLAYER_LEAVING_WORLD")
	ItemRackFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	ItemRackFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
	-- Anniversary clients expose summon lifecycle events, but keep registration
	-- defensive for older supported interface branches.
	pcall(ItemRackFrame.RegisterEvent, ItemRackFrame, "CONFIRM_SUMMON")
	pcall(ItemRackFrame.RegisterEvent, ItemRackFrame, "CANCEL_SUMMON")
	if ItemRack.IsEngravingActive() then
		ItemRackFrame:RegisterEvent("RUNE_UPDATED")
		ItemRackFrame:RegisterEvent("ENGRAVING_MODE_CHANGED")
		ItemRackFrame:RegisterEvent("CVAR_UPDATE")
	end
	ItemRackFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
	--end
	if C_Timer and C_Timer.NewTicker then
		if ItemRack.CooldownTicker then ItemRack.CooldownTicker:Cancel() end
		ItemRack.CooldownTicker = C_Timer.NewTicker(1, ItemRack.CooldownUpdate)
	else
		ItemRack.StartTimer("CooldownUpdate")
	end
	ItemRack.ReflectAlpha()

	SlashCmdList["ItemRack"] = ItemRack.SlashHandler
	SLASH_ItemRack1 = "/itemrack"

	EquipSet = ItemRack.EquipSet -- for convenience in macros/events, shorter names
	ToggleSet = ItemRack.ToggleSet
	UnequipSet = ItemRack.UnequipSet
	IsSetEquipped = ItemRack.IsSetEquipped

	-- new option defaults to pre-existing settings here
	ItemRackSettings.Cooldown90 = ItemRackSettings.Cooldown90 or "OFF" -- 2.14
	ItemRackSettings.EquipOnSetPick = ItemRackSettings.EquipOnSetPick or "OFF" -- 2.21
	ItemRackUser.SetMenuWrap = ItemRackUser.SetMenuWrap or "OFF" -- 2.21
	ItemRackUser.SetMenuWrapValue = ItemRackUser.SetMenuWrapValue or 3 -- 2.21
	ItemRackSettings.MinimapTooltip = ItemRackSettings.MinimapTooltip or "ON" -- 2.21
	ItemRackSettings.MinimapMenuDir = ItemRackSettings.MinimapMenuDir or "Auto"
	ItemRackSettings.CooldownFont = ItemRackSettings.CooldownFont or "FRIZQT__.TTF"
	ItemRackSettings.QueuePauseAllSets = ItemRackSettings.QueuePauseAllSets or "ON"
	ItemRackSettings.CharacterSheetMenus = ItemRackSettings.CharacterSheetMenus or "ON" -- 2.22
	ItemRackSettings.DisableAltClick = ItemRackSettings.DisableAltClick or "OFF" -- 2.23
	ItemRackSettings.HidePetBattle = ItemRackSettings.HidePetBattle or "ON" -- 2.87
	ItemRackSettings.HideArena = ItemRackSettings.HideArena or "OFF"
	if not ItemRackSettings.LeftSlotsGoRightDefaultSet then
		ItemRackSettings.LeftSlotsGoRight = "ON"
		ItemRackSettings.LeftSlotsGoRightDefaultSet = true
	end
	ItemRackSettings.LeftSlotsGoRight = ItemRackSettings.LeftSlotsGoRight or "ON" -- 4.28
	ItemRackSettings.RightSlotsGoLeft = ItemRackSettings.RightSlotsGoLeft or "OFF" -- 4.27.3
	ItemRackSettings.AlwaysCompareBreakoutItems = ItemRackSettings.AlwaysCompareBreakoutItems or "OFF"
	ItemRackSettings.TinyTooltipsQuickAccess = ItemRackSettings.TinyTooltipsQuickAccess or "OFF"
	ItemRackSettings.TinyTooltipsSubMenusOnly = ItemRackSettings.TinyTooltipsSubMenusOnly or "OFF"
	ItemRackSettings.DisableTooltipsInCombat = ItemRackSettings.DisableTooltipsInCombat or "OFF"
	if ItemRack.IsEngravingActive() then
		ItemRack.SyncRuneIconSetting()
		if ItemRack.PopulateRuneIconCache then
			ItemRack.PopulateRuneIconCache()
		end
	end
	ItemRackSettings.CharacterSheetMenusLeft = nil -- removed in 4.27.3, replaced with per-side toggles
	
	ItemRack.MigrateQueues()
	-- Binding targets must exist as soon as PLAYER_LOGIN initialization finishes.
	-- The former 15-second timer left saved set keys pointing at missing frames.
	ItemRack.SetSetBindings()
end

function ItemRack.MigrateQueues()
	if not ItemRack.QueueMigration or not ItemRack.QueueMigration.Migrate then
		ItemRack.QueueSchemaUnsupported = true
		ItemRack.Print("Queue migration module could not be loaded; queue data was left unchanged and automatic swaps are suspended.")
		return nil,"module_missing"
	end
	local migrationClock = GetServerTime or time or GetTime
	local succeeded,report = pcall(ItemRack.QueueMigration.Migrate,ItemRackUser,ItemRackItems,
		function(id) return ItemRack.GetIRString(id,true) end,migrationClock)
	if not succeeded then
		ItemRack.QueueSchemaUnsupported = true
		ItemRack.Print("Queue migration failed; queue data was left recoverable and automatic swaps are suspended. "..tostring(report))
		return nil,"migration_failed"
	end
	ItemRack.QueueSchemaUnsupported = report.skipped == "future_schema" and true or nil
	if ItemRack.QueueSchemaUnsupported then
		ItemRack.Print("This profile uses a newer queue schema. Queue data was left unchanged and automatic swaps are suspended to prevent corruption.")
	else
		ItemRack.QueuePolicy.InitializeMirroredStates(ItemRackUser)
	end
	ItemRack.Debug("Queue","Queue schema migration",report.fromVersion,"->",report.toVersion,
		report.queuesVisited,"queues",report.entriesChanged,"changed",
		report.entriesQuarantined,"quarantined")
	return report
end

function ItemRack.Print(msg)
	if msg then
		DEFAULT_CHAT_FRAME:AddMessage("|cFFCCCCCCItemRack: |cFFFFFFFF"..msg)
	end
end

function ItemRack.SetButton20Visual(currentSetName, hybridSetName)
	local button = ItemRackButton20
	if not button then return end

	local icon = ItemRackButton20ItemRackIcon or (button.GetName and _G[button:GetName().."ItemRackIcon"])
	if not icon then return end

	local splitIcon = ItemRackButton20SplitIcon
	local divider = ItemRackButton20Divider

	local customTexture = "Interface\\AddOns\\ItemRack\\ItemRackIcon"
	local hasActiveSet = currentSetName and currentSetName ~= _G.CUSTOM and ItemRackUser and ItemRackUser.Sets
		and ItemRackUser.Sets[currentSetName]
	local isCustomSplit = (hybridSetName == _G.CUSTOM) and hasActiveSet
	local isHybrid = isCustomSplit or (hasActiveSet and hybridSetName and hybridSetName ~= _G.CUSTOM
		and ItemRackUser.Sets[hybridSetName])

	if isHybrid then
		local set1Icon = ItemRackUser.Sets[currentSetName].icon or customTexture
		local set2Icon = isCustomSplit and customTexture or (ItemRackUser.Sets[hybridSetName].icon or customTexture)

		if not splitIcon and button.CreateTexture then
			splitIcon = button:CreateTexture("ItemRackButton20SplitIcon", "ARTWORK")
			ItemRackButton20SplitIcon = splitIcon
		end
		if not divider and button.CreateTexture then
			divider = button:CreateTexture("ItemRackButton20Divider", "OVERLAY")
			ItemRackButton20Divider = divider
		end

		if icon.ClearAllPoints then icon:ClearAllPoints() end
		if icon.SetPoint then
			icon:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
			icon:SetPoint("BOTTOMRIGHT", button, "BOTTOM", 0, 0)
		end
		if icon.SetTexCoord then icon:SetTexCoord(0, 0.5, 0, 1) end
		if icon.SetTexture then icon:SetTexture(set1Icon) end
		if icon.Show then icon:Show() end

		if splitIcon then
			if splitIcon.ClearAllPoints then splitIcon:ClearAllPoints() end
			if splitIcon.SetPoint then
				splitIcon:SetPoint("TOPLEFT", button, "TOP", 0, 0)
				splitIcon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
			end
			if splitIcon.SetTexCoord then splitIcon:SetTexCoord(0.5, 1, 0, 1) end
			if splitIcon.SetTexture then splitIcon:SetTexture(set2Icon) end
			if splitIcon.Show then splitIcon:Show() end
		end

		if divider then
			if divider.ClearAllPoints then divider:ClearAllPoints() end
			if divider.SetPoint then
				divider:SetPoint("TOP", button, "TOP", 0, 0)
				divider:SetPoint("BOTTOM", button, "BOTTOM", 0, 0)
			end
			if divider.SetWidth then divider:SetWidth(2) end
			if divider.SetTexture then divider:SetTexture("Interface\\Buttons\\WHITE8X8") end
			if divider.SetVertexColor then divider:SetVertexColor(1, 0.82, 0, 0.9) end
			if divider.SetDrawLayer then divider:SetDrawLayer("OVERLAY", 1) end
			if divider.Show then divider:Show() end
		end
	else
		local solidTexture = "Interface\\AddOns\\ItemRack\\ItemRackIcon"
		if currentSetName and currentSetName ~= _G.CUSTOM and ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[currentSetName] then
			solidTexture = ItemRackUser.Sets[currentSetName].icon or solidTexture
		end

		if icon.ClearAllPoints then icon:ClearAllPoints() end
		if icon.SetPoint then
			icon:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
			icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
		end
		if icon.SetTexCoord then icon:SetTexCoord(0, 1, 0, 1) end
		if icon.SetTexture then icon:SetTexture(solidTexture) end
		if icon.Show then icon:Show() end

		if splitIcon and splitIcon.Hide then
			splitIcon:Hide()
		end
		if divider and divider.Hide then
			divider:Hide()
		end
	end

	local nameText = _G["ItemRackButton20Name"]
	if nameText then
		nameText:ClearAllPoints()
		nameText:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
		nameText:SetWidth(button:GetWidth() or 36)
		nameText:SetJustifyH("CENTER")
		if nameText.SetDrawLayer then
			nameText:SetDrawLayer("OVERLAY", 7)
		end
	end
end

-- Captures the minimap icon's geometry as it stands before ItemRack first splits it.
-- Whatever LibDBIcon or another addon (e.g. EllesmereUI) set is kept and restored exactly.
function ItemRack.CaptureIconGeometry(icon)
	local geo = { points = {}, tc = { icon:GetTexCoord() } }
	for i = 1, icon:GetNumPoints() do
		geo.points[i] = { icon:GetPoint(i) }
	end
	geo.width, geo.height = icon:GetSize()
	return geo
end

-- Returns the left, top, width and height of the icon box inside the button.
-- Uses the captured TOPLEFT offset when present, otherwise centres the icon.
function ItemRack.GetIconBox(button, geo)
	for _, p in ipairs(geo.points) do
		if p[1] == "TOPLEFT" and p[2] == button then
			return p[4] or 0, p[5] or 0, geo.width, geo.height
		end
	end
	local bw, bh = button:GetWidth() or 0, button:GetHeight() or 0
	return (bw - geo.width) / 2, -(bh - geo.height) / 2, geo.width, geo.height
end

function ItemRack.SetMinimapButtonVisual(currentSetName, hybridSetName)
	local button = _G["LibDBIcon10_ItemRack"]
	if not button then return end

	local icon = button.icon
	if not icon then return end

	local customTexture = "Interface\\AddOns\\ItemRack\\ItemRackIcon"
	local hasActiveSet = currentSetName and currentSetName ~= _G.CUSTOM and ItemRackUser and ItemRackUser.Sets
		and ItemRackUser.Sets[currentSetName]
	local isCustomSplit = (hybridSetName == _G.CUSTOM) and hasActiveSet
	local isHybrid = isCustomSplit or (hasActiveSet and hybridSetName and hybridSetName ~= _G.CUSTOM
		and ItemRackUser.Sets[hybridSetName])

	if isHybrid then
		local set1Icon = ItemRackUser.Sets[currentSetName].icon or customTexture
		local set2Icon = isCustomSplit and customTexture or (ItemRackUser.Sets[hybridSetName].icon or customTexture)

		-- Record the icon's geometry once, before ItemRack changes it, so a solid icon can restore it.
		if not button._ItemRackNativeIcon then
			button._ItemRackNativeIcon = ItemRack.CaptureIconGeometry(icon)
		end
		local left, top, boxW, boxH = ItemRack.GetIconBox(button, button._ItemRackNativeIcon)
		local halfWidth = boxW / 2

		local splitIcon = button.SplitIcon
		local divider = button.Divider
		if not splitIcon then
			splitIcon = button:CreateTexture(nil, "ARTWORK")
			button.SplitIcon = splitIcon
		end
		if not divider then
			divider = button:CreateTexture(nil, "ARTWORK", nil, 7)
			button.Divider = divider
		end

		-- Left half: active queue set
		icon:ClearAllPoints()
		icon:SetPoint("TOPLEFT", button, "TOPLEFT", left, top)
		icon:SetSize(halfWidth, boxH)
		icon:SetTexCoord(0.05, 0.5, 0.05, 0.95)
		icon:SetTexture(set1Icon)
		icon:Show()

		-- Right half: detected gear set
		splitIcon:ClearAllPoints()
		splitIcon:SetPoint("TOPLEFT", button, "TOPLEFT", left + halfWidth, top)
		splitIcon:SetSize(halfWidth, boxH)
		splitIcon:SetTexCoord(0.5, 0.95, 0.05, 0.95)
		splitIcon:SetTexture(set2Icon)
		splitIcon:Show()

		-- Centre divider line spanning the icon box
		divider:ClearAllPoints()
		divider:SetPoint("TOP", button, "TOPLEFT", left + halfWidth, top)
		divider:SetPoint("BOTTOM", button, "TOPLEFT", left + halfWidth, top - boxH)
		divider:SetWidth(1)
		divider:SetTexture("Interface\\Buttons\\WHITE8X8")
		divider:SetVertexColor(1, 0.82, 0, 0.9)
		divider:Show()

		-- LibDBIcon resets texcoords on mouse events; keep the half-split coords while split.
		if not icon._ItemRackOrigUpdateCoord and icon.UpdateCoord then
			icon._ItemRackOrigUpdateCoord = icon.UpdateCoord
		end
		icon.UpdateCoord = function(self)
			self:SetTexCoord(0.05, 0.5, 0.05, 0.95)
		end
	else
		-- Leaving split: hide the extra pieces and put back the captured icon geometry.
		if button.SplitIcon then button.SplitIcon:Hide() end
		if button.Divider then button.Divider:Hide() end
		if icon._ItemRackOrigUpdateCoord then
			icon.UpdateCoord = icon._ItemRackOrigUpdateCoord
			icon._ItemRackOrigUpdateCoord = nil
		end

		local geo = button._ItemRackNativeIcon
		if geo then
			icon:ClearAllPoints()
			for _, p in ipairs(geo.points) do
				icon:SetPoint(p[1], p[2], p[3], p[4], p[5])
			end
			icon:SetSize(geo.width, geo.height)
			icon:SetTexCoord(unpack(geo.tc))
			button._ItemRackNativeIcon = nil
		end

		local solidTexture = "Interface\\AddOns\\ItemRack\\ItemRackIcon"
		if currentSetName and currentSetName ~= _G.CUSTOM and ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[currentSetName] then
			solidTexture = ItemRackUser.Sets[currentSetName].icon or solidTexture
		end
		icon:SetTexture(solidTexture)
		icon:Show()
	end
end

function ItemRack.RestoreMinimapButtonVisual()
	ItemRack.SetMinimapButtonVisual(nil, nil)
end

function ItemRack.UpdateCurrentSet()
	local function deferDetection(reason)
		if ItemRack.HybridDetectionStatus~=reason and ItemRack.QueueDiagnostic
		and (ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Queue)) then
			ItemRack.QueueDiagnostic("set_detection_pending",{reason=reason})
		end
		ItemRack.HybridDetectionStatus=reason
	end
	local pending
	if not ItemRackUser or type(ItemRackUser.Sets)~="table" then pending="profile_unavailable"
	elseif ItemRack.SetSwapping or ItemRack.ActiveEquipmentTransaction or ItemRack.PendingQueueEquipSet
	or (type(ItemRack.CombatQueue)=="table" and next(ItemRack.CombatQueue)
		and not (InCombatLockdown and InCombatLockdown())
		and not (ItemRack.IsPlayerReallyDead and ItemRack.IsPlayerReallyDead())) then pending="inventory_settling"
	elseif (ItemRackUser.EnableQueues=="ON" and ItemRack.QueueStateReady~=true)
	or next(ItemRack.UnresolvedEquippedSlots or {}) then pending="inventory_unresolved" end
	if pending then
		return deferDetection(pending) -- Unknown observations must not clear a stable match.
	end
	ItemRack.HybridDetectionStatus="ready"
	local texture = "Interface\\AddOns\\ItemRack\\ItemRackIcon"
	local previousSet = ItemRackUser and ItemRackUser.CurrentSet
	local previousHybrid = ItemRack.HybridSet
	local setname = previousSet or _G.CUSTOM
	if setname and setname ~= _G.CUSTOM then
		local equipped = ItemRack.IsSetEquipped(setname)
		if next(ItemRack.UnresolvedEquippedSlots or {}) then
			return deferDetection("inventory_unresolved")
		end
		
		if equipped then
			texture = ItemRack.GetTextureBySlot(20)
		else
			setname = _G.CUSTOM
		end
	end
	local perSetHybrid = ItemRackUser and ItemRackUser.EnablePerSetQueues == "ON" and ItemRackUser.EnableQueues == "ON"
	if setname == _G.CUSTOM and not ItemRack.SetSwapping and ItemRackUser and ItemRackUser.Sets then
		local bestSet, bestCount = nil, 0
		for name, set in pairs(ItemRackUser.Sets) do
			if not name:match("^~") and set.equip then
				local count = 0
				for slot in pairs(set.equip) do
					if type(slot) == "number" then
						count = count + 1
					end
				end
				local matches = count > bestCount and ItemRack.IsSetEquipped(name,nil,true)
				if next(ItemRack.UnresolvedEquippedSlots or {}) then
					return deferDetection("inventory_unresolved")
				end
				if matches then
					bestSet = name
					bestCount = count
				end
			end
		end
		if bestSet then
			if perSetHybrid and previousSet and previousSet ~= _G.CUSTOM and bestSet ~= previousSet then
				-- Hybrid state: player had an active per-set queue authority, while worn gear matches bestSet
				ItemRack.HybridSet = bestSet
				setname = previousSet
				texture = (ItemRackUser.Sets[previousSet] and ItemRackUser.Sets[previousSet].icon) or texture
			else
				-- Startup recovery, matched previous set, or global queues (no per-set hybrid split)
				ItemRack.HybridSet = nil
				setname = bestSet
				ItemRackUser.CurrentSet = bestSet
				texture = ItemRack.GetTextureBySlot(20)
			end
		else
			ItemRack.HybridSet = nil
		end
	else
		ItemRack.HybridSet = nil
	end

	if ItemRack.QueueDiagnostic and (ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Queue))
	and (previousHybrid~=ItemRack.HybridSet or previousSet~=ItemRackUser.CurrentSet) then
		ItemRack.QueueDiagnostic("set_detection_transition",{from=previousSet or "<none>",to=ItemRackUser.CurrentSet or "<none>",
			fromHybrid=previousHybrid or "<none>",toHybrid=ItemRack.HybridSet or "<none>",
			swapping=ItemRack.SetSwapping or "<none>",transaction=ItemRack.ActiveEquipmentTransaction and true or false,
			stateReady=ItemRack.QueueStateReady==true})
		local matched = ItemRack.HybridSet and ItemRackUser.Sets[ItemRack.HybridSet]
		if matched then
			for slot=0,19 do
				local expected = matched.equip and matched.equip[slot]
				if expected~=nil then
					local actual = ItemRack.GetID(slot)
					local context = ItemRack.GetQueueContext(slot,ItemRack.HybridSet)
					ItemRack.QueueDiagnostic("hybrid_match_slot",{set=ItemRack.HybridSet,slot=slot,expected=expected,actual=actual,
						explicitMatch=ItemRack.MatchesStoredItemID(expected,actual) and true or false,
						queueEnabled=context.enabled and true or false,queueOwner=context.owner or "global",
						queueIndex=ItemRack.FindQueueEntryIndex(context.list,actual) or 0})
				end
			end
		end
	end
	local activeOwner = previousSet or ItemRackUser.CurrentSet
	local isCustomSplit = perSetHybrid and not ItemRack.HybridSet and setname == _G.CUSTOM
		and activeOwner and activeOwner ~= _G.CUSTOM and ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[activeOwner]
	ItemRack.CustomHybridOwner = isCustomSplit and activeOwner or nil
	local visualOwner = ItemRack.HybridSet and activeOwner or (isCustomSplit and activeOwner or setname)
	local visualHybrid = ItemRack.HybridSet or (isCustomSplit and _G.CUSTOM or nil)
	if ItemRack.SetButton20Visual then
		ItemRack.SetButton20Visual(visualOwner, visualHybrid)
	elseif ItemRackButton20 and ItemRackButton20ItemRackIcon and ItemRackButton20ItemRackIcon.SetTexture then
		ItemRackButton20ItemRackIcon:SetTexture(texture)
	end

	if ItemRack.SetMinimapButtonVisual then
		ItemRack.SetMinimapButtonVisual(visualOwner, visualHybrid)
	elseif ItemRack.RestoreMinimapButtonVisual then
		ItemRack.RestoreMinimapButtonVisual()
	end

	if ItemRackButton20 and ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[20] then
		local nameText = _G["ItemRackButton20Name"]
		if nameText and nameText.SetText then
			nameText:SetText(setname)
			if nameText.Show then nameText:Show() end
		end
	end

	if ItemRack.Broker then
		ItemRack.Broker.icon = texture
		if ItemRack.HybridSet and activeOwner then
			ItemRack.Broker.text = activeOwner .. " (" .. ItemRack.HybridSet .. ")"
		else
			ItemRack.Broker.text = setname
		end
	end

	if ItemRack.RefreshCustomItemIcons then ItemRack.RefreshCustomItemIcons() end
end

--[[ Item info gathering ]]

function ItemRack.GetTextureBySlot(slot)
	if slot==20 then
		if ItemRackUser.CurrentSet and ItemRackUser.Sets[ItemRackUser.CurrentSet] then
			return ItemRackUser.Sets[ItemRackUser.CurrentSet].icon
		else
			return "Interface\\AddOns\\ItemRack\\ItemRackIcon"
		end
	else
		local texture = GetInventoryItemTexture("player",slot)
		if texture then
			return ItemRack.GetCustomItemIcon(slot,ItemRack.GetID(slot)) or texture
		else
			_,texture = GetInventorySlotInfo(ItemRack.SlotInfo[slot].name)
			return texture
		end
	end
end

-- Public script API. The ID is a texture FileDataID, not an item or spell ID.
function ItemRack.SetIcon(name, id)
	local set = ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[name]
	if type(name) ~= "string" or name:sub(1,1) == "~" or not set or not set.equip then
		return false, "Unknown ItemRack set."
	end
	if type(id) == "string" and id:match("^%d+$") then id = tonumber(id) end
	if type(id) ~= "number" or id <= 0 or id > 4294967295 or id % 1 ~= 0 then
		return false, "Expected a positive icon FileDataID."
	end
	if set.icon == id then return true end
	set.icon = id
	if ItemRackOpt and ItemRackOptSetsName and ItemRackOptSetsName:GetText() == name
	and not ItemRackOpt.HasUnsavedSetChanges() then
		ItemRackOpt.selectedIcon, ItemRackOpt.selectedIconIndex = id, nil
		ItemRackOptSetsCurrentSetIcon:SetTexture(id)
		ItemRackOpt.SetsIconScrollFrameUpdate()
	end
	ItemRack.UpdateCurrentSet()
	return true
end

function ItemRack.IsValidItemIcon(icon)
	return (type(icon) == "number" and icon > 0 and icon < math.huge)
		or (type(icon) == "string" and icon ~= "")
end

-- Presentation uses the same queue owner as swapping, even when auto queue is
-- disabled. Include entries after the stop marker: it stops swaps, not styling.
function ItemRack.GetCustomItemIcon(slot,id,setname)
	if not id or id == 0 or not slot or slot >= 20 then return nil end
	local list = ItemRack.GetQueueContext(slot,setname).list
	if not list then return nil end
	local physical, bare, explicit
	for _,entry in ipairs(list) do
		if entry.id ~= 0 then
			if not ItemRack.IsBareItemID(entry.id) and ItemRack.SameExactID(entry.id,id) then
				return ItemRack.IsValidItemIcon(entry.customIcon) and entry.customIcon or nil
			elseif not ItemRack.IsBareItemID(entry.id) and ItemRack.MatchesStoredItemFields(entry.id,id) then
				physical = physical or entry
			end
			if ItemRack.SameID(entry.id,id) then
				if ItemRack.IsBareItemID(entry.id) then bare = bare or entry
				else explicit = true end
			end
		end
	end
	local entry = physical or (not explicit and bare)
	return entry and ItemRack.IsValidItemIcon(entry.customIcon) and entry.customIcon or nil
end

-- itemlink/itemstring converter.
-- give it a regular itemLink/itemString and leave the second AND third parameters blank to receive an ItemRack-style ID: "62384:0:4041:4041:0:0:0:0:85:146"
-- give it an ItemRack-style ID and set the second parameter to true to receive the base itemID (ONLY for ItemRack-style IDs!): "62384"
-- give it a regular itemLink/itemString and set the second AND third parameters to true to receive the base itemID (ONLY for regular itemLinks/itemStrings!): "62384"
-- returns 0 on pattern matching failure (happens if no itemstring found/invalid itemstring format)
ItemRack.iSPatternRegularToIR = "item:(.-)\124h" --example: "62384:0:4041:4041:0:0:0:0:85:146:0:0", where 85 is the player's level when the itemLink/itemString was captured, in other words it's a regular itemString with the "item:" part removed
ItemRack.iSPatternBaseIDFromIR = "^(%-?%d+)" --this must *only* be used on ItemRack-style IDs, and will return the first field (the itemID), allowing us to do loose item matching
ItemRack.iSPatternBaseIDFromRegular = "item:(%-?%d+)" --this must *only* be used regular itemLinks/itemStrings, and will return the first field (the itemID), allowing us to do loose item matching
ItemRack.iSPatternEnhancementsFromIR = "^(%-?%d+):(%-?%d*):(%-?%d*):(%-?%d*):(%-?%d*)" --this must *only* be used on ItemRack-style IDs, and will return itemID, enchantID, gem1, gem2, gem3
ItemRack.iSPatternItemFieldsFromIR = "^(%-?%d+:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*)" --extracts the first 8 item-identifying fields (itemID:enchant:gem1:gem2:gem3:gem4:suffix:unique), ignoring level/spec/etc trailing fields
ItemRack.iSPatternRuneIDFromIR = ":runeid:(%d+)$"
function ItemRack.GetIRString(inputString,baseid,regular)
	local str = tostring(inputString or "")
	if baseid then
		if regular then
			return str:match("item:(%-?%d+)") or str:match("^(%-?%d+)") or 0
		else
			return str:match("^(%-?%d+)") or 0
		end
	end
	local ir = str:match("item:(.-)\124h")
	if ir then return ir end
	ir = str:match("item:([%d:%-]+)")
	if ir then return ir end
	ir = str:match("^([%d:%-]+:runeid:%d+)") or str:match("^([%d:%-]+)")
	if ir then return ir end
	return 0
end

-- itemrack itemstring updater.
-- takes a saved ItemRack-style ID and returns an updated version with the latest player level and spec injected, which helps us update outdated IDs saved when the player was lower level or different spec
function ItemRack.UpdateIRString(itemRackID)
	return (string.gsub(itemRackID or "", "^("..strrep("%d+:", 8)..")%d+:%d+", "%1"..UnitLevel("player")..":".."0")) --note: parenthesis to discard 2nd return value (number of substitutions, which will always be 1)
end

-- returns the provided ItemRack-style ID string with "item:" prepended, which turns it into a normal itemstring which we can then use for item lookups, itemlink generation and so on.
-- sure, it's a simple function right now, but if the itemrack ID format above ever needs changing it'll be very easy to update the IRString to ItemString code in this one place.
function ItemRack.IRStringToItemString(itemRackID)
	local safeID = string.match(itemRackID or "", ItemRack.iSPatternItemFieldsFromIR) or itemRackID
	return "item:"..(safeID or "")
end

-- returns an ItemRack-style ID (62384:0:4041:4041:0:0:0:0:85:146) if an item exists in that slot, or 0 for none
-- bag,nil = inventory slot; bag,slot = container slot
function ItemRack.GetID(bag,slot)
	local _, itemLink
	local runeSuffix = ""
	if slot then
		itemLink = GetContainerItemLink(bag,slot)
	else
		if bag == INVSLOT_AMMO then -- classic workaround for ammo slot API bugs
			local invID = GetInventoryItemID("player",bag)
			if invID then
				_, itemLink = GetItemInfo(invID)
			end
		else
			itemLink = GetInventoryItemLink("player",bag)
		end
	end
	if ItemRack.AppendRuneID then
		runeSuffix = ItemRack.AppendRuneID(bag,slot)
	end
	if runeSuffix ~= ""	then
		return ItemRack.GetIRString(itemLink)..runeSuffix
	else
		return ItemRack.GetIRString(itemLink)
	end
end

-- takes two ItemRack-style IDs (one or both of the parameters can be a baseID instead if needed) and returns true if those items share the same base itemID
function ItemRack.SameID(id1,id2)
	return ItemRack.GetIRString(id1,true) == ItemRack.GetIRString(id2,true)
end

function ItemRack.GetRuneID(id)
	local runeID = tostring(id or ""):match(ItemRack.iSPatternRuneIDFromIR)
	return runeID and tonumber(runeID) or nil
end

function ItemRack.HasRuneID(id)
	return ItemRack.GetRuneID(id) ~= nil
end

-- Packaged defaults and very old profiles may intentionally store only a base
-- item ID (for example "11122"). Only those entries are wildcards. A normal
-- saved item string carries enchant/gem/suffix identity and must stay exact.
function ItemRack.IsBareItemID(id)
	return tostring(id or ""):match("^%-?%d+$") ~= nil
end

-- Returns the SoD rune texture for a rune-aware ItemRack ID. AppendRuneID
-- populates the cache while live equipment, bags, and bank slots are scanned;
-- FindItem supplies a safe fallback for saved IDs that have not been seen yet.
function ItemRack.GetRuneIconByID(id)
	if ItemRack.RuneIconSettings.ShowRuneIcons ~= "ON" or not ItemRack.GetRuneInfoAtLocation then
		return nil
	end

	local runeID = ItemRack.GetRuneID(id)
	if not runeID or runeID == 0 then
		return nil
	end

	local texture = ItemRack.RuneIconCache[runeID]
	if texture then
		return texture
	end

	local inv,bag,slot = ItemRack.FindItem(id)
	local runeInfo
	if bag then
		runeInfo = ItemRack.GetRuneInfoAtLocation(bag,slot)
	elseif inv then
		runeInfo = ItemRack.GetRuneInfoAtLocation(inv)
	end
	if runeInfo and runeInfo.skillLineAbilityID == runeID and runeInfo.iconTexture then
		ItemRack.RuneIconCache[runeID] = runeInfo.iconTexture
		return runeInfo.iconTexture
	end
end

-- Adds a compact rune marker without replacing the underlying item texture.
-- Optional anchor/size/point values let compact UI surfaces avoid existing text.
function ItemRack.SetRuneIconOverlay(button,id,anchor,size,point)
	if not button then return end
	local runeTexture = ItemRack.GetRuneIconByID(id)
	local overlay = button.ItemRackRuneIcon
	if runeTexture then
		if not overlay then
			overlay = button:CreateTexture(nil,"OVERLAY",nil,7)
			overlay:SetTexCoord(.08,.92,.08,.92)
			button.ItemRackRuneIcon = overlay
		end
		-- Masque and ItemRack's bank-only border are applied after menu buttons
		-- are created. Restore the highest overlay sublevel whenever refreshed.
		if overlay.SetDrawLayer then
			overlay:SetDrawLayer("OVERLAY",7)
		end
		overlay:ClearAllPoints()
		overlay:SetSize(size or 16,size or 16)
		point = point or "TOPRIGHT"
		local offset = point == "BOTTOMLEFT" and 2 or -2
		overlay:SetPoint(point,anchor or button,point,offset,offset)
		overlay:SetTexture(runeTexture)
		overlay:Show()
	elseif overlay then
		overlay:Hide()
	end
end

-- Prime icons for learned runes so saved set/queue entries can still display
-- their rune when the physical item is in a closed bank or otherwise absent.
function ItemRack.PopulateRuneIconCache()
	if not ItemRack.IsEngravingActive()
	or not C_Engraving.GetRuneCategories
	or not C_Engraving.GetRunesForCategory then
		return
	end
	if C_Engraving.RefreshRunesList then
		pcall(C_Engraving.RefreshRunesList)
	end
	local ok,categories = pcall(C_Engraving.GetRuneCategories,false,true)
	if not ok or type(categories) ~= "table" then return end
	for _,category in ipairs(categories) do
		local runesOK,runes = pcall(C_Engraving.GetRunesForCategory,category,true)
		if runesOK and type(runes) == "table" then
			for _,runeInfo in ipairs(runes) do
				ItemRack.CacheRuneInfo(runeInfo)
			end
		end
	end
end

function ItemRack.RefreshRuneIconOverlays(rebuildLocations)
	if not ItemRack.GetRuneInfoAtLocation then return end
	if rebuildLocations and ItemRack.PopulateKnownItems then
		ItemRack.PopulateKnownItems()
	end
	if ItemRack.UpdateButtons then
		ItemRack.UpdateButtons()
	end
	if ItemRackMenuFrame and ItemRackMenuFrame:IsVisible() and ItemRack.menuOpen then
		ItemRack.BuildMenu()
	end
	if ItemRack.RefreshPinnedMenu then
		ItemRack.RefreshPinnedMenu()
	end
	if ItemRackOpt then
		if rebuildLocations and ItemRackOpt.Inv then
			for slot=0,19 do
				if ItemRackOpt.Inv[slot] and not ItemRackOpt.Inv[slot].selected then
					ItemRackOpt.Inv[slot].id = ItemRack.GetID(slot)
				end
			end
		end
		if ItemRackOpt.UpdateInv then
			ItemRackOpt.UpdateInv()
		end
		if ItemRackOpt.SortListScrollFrameUpdate then
			ItemRackOpt.SortListScrollFrameUpdate()
		end
	end
end

function ItemRack.OnRuneIconsCVarUpdate(self,event,cvarName)
	if string.lower(tostring(cvarName or "")) ~= string.lower(ItemRack.RuneIconsCVar) then
		return
	end
	ItemRack.SyncRuneIconSetting()
	ItemRack.RefreshRuneIconOverlays()
	if ItemRackOpt and ItemRackOpt.ListScrollFrameUpdate then
		ItemRackOpt.ListScrollFrameUpdate()
	end
end

function ItemRack.OnRuneUpdated(self,event,runeInfo)
	if event == "RUNE_UPDATED" then
		ItemRack.CacheRuneInfo(runeInfo)
		-- Blizzard identifies the affected equipment type/slot in the event
		-- payload even when the engraved item is in a bag. Keep that attribution
		-- local: a global allowance can misclassify a simultaneous physical swap
		-- of a different rune-bearing item.
		local equipmentSlot = runeInfo and tonumber(runeInfo.equipmentSlot)
		if not equipmentSlot or equipmentSlot < 0 or equipmentSlot > 19 or equipmentSlot % 1 ~= 0 then
			equipmentSlot = nil
		end
		local expectedRuneID = runeInfo and tonumber(runeInfo.skillLineAbilityID) or nil
		local refreshDeadline = GetTime() + 1
		-- RUNE_UPDATED is synchronous; defer one frame so the item's new rune
		-- identity is readable before refreshing the queue snapshot and icons.
		C_Timer.After(0,function()
			if ItemRack.RefreshEquippedRuneIdentity then
				ItemRack.RefreshEquippedRuneIdentity(equipmentSlot,expectedRuneID,refreshDeadline)
			end
			ItemRack.RefreshRuneIconOverlays(true)
			if ItemRack.PeriodicQueueCheck then
				ItemRack.PeriodicQueueCheck()
			end
		end)
	else
		ItemRack.RefreshRuneIconOverlays(true)
	end
end

-- Normalizes the first 8 item fields (itemID, enchant, 4 gems, suffix, unique) so
-- that empty fields (e.g. "3299:::::::") and zero fields (e.g. "3299:0:0:0:0:0:0:0")
-- match symmetrically across classic and modern item link string formats.
function ItemRack.NormalizeItemFields(str)
	if not str then return "" end
	local base, rest = tostring(str):match("^(%-?%d+):?(.*)")
	if not base then return tostring(str) end
	local parts = { base }
	for part in (rest .. ":"):gmatch("([^:]*):") do
		table.insert(parts, part == "" and "0" or part)
		if #parts == 8 then break end
	end
	while #parts < 8 do
		table.insert(parts, "0")
	end
	return table.concat(parts, ":")
end

-- takes two ItemRack-style IDs and returns true if they share the same item-identifying fields (itemID, enchant, gems, suffix, unique)
-- this is more precise than SameID (which only compares base itemID) but tolerant of item string format changes (Classic 10 fields vs TBC 14 fields)
function ItemRack.SameItemFields(id1,id2)
	if not id1 or not id2 or id1==0 or id2==0 then return false end
	if id1 == id2 then return true end
	local s1 = type(id1) == "string" and id1 or tostring(id1)
	local s2 = type(id2) == "string" and id2 or tostring(id2)
	if s1 == s2 then return true end
	local b1 = s1:match("^(%-?%d+)")
	local b2 = s2:match("^(%-?%d+)")
	if b1 and b2 and b1 ~= b2 then return false end
	local f1 = s1:match(ItemRack.iSPatternItemFieldsFromIR) or s1
	local f2 = s2:match(ItemRack.iSPatternItemFieldsFromIR) or s2
	if f1 == f2 then return true end
	return ItemRack.NormalizeItemFields(f1) == ItemRack.NormalizeItemFields(f2)
end

function ItemRack.SameExactID(id1,id2)
	if not ItemRack.SameItemFields(id1,id2) then return false end
	local rune1 = ItemRack.GetRuneID(id1)
	local rune2 = ItemRack.GetRuneID(id2)
	if rune1 ~= nil or rune2 ~= nil then
		return rune1 == rune2
	end
	return true
end

-- Tooltip and other identity-display paths must preserve enchant/gem/suffix
-- distinctions. A legacy entry without rune metadata may match the same item
-- fields with any current rune, but it must never become a base-ID wildcard.
function ItemRack.MatchesStoredItemFields(expectedID,currentID)
	if not ItemRack.SameItemFields(expectedID,currentID) then
		return false
	end
	if ItemRack.HasRuneID(expectedID) then
		return ItemRack.GetRuneID(expectedID) == ItemRack.GetRuneID(currentID)
	end
	return true
end

function ItemRack.IsRuneOnlyIdentityChange(previousID,currentID)
	if not previousID or previousID == 0 or previousID == false or not currentID or currentID == 0 then
		return false
	end
	local previousFields = tostring(previousID):match(ItemRack.iSPatternItemFieldsFromIR)
	local currentFields = tostring(currentID):match(ItemRack.iSPatternItemFieldsFromIR)
	return previousFields and previousFields == currentFields
	and ItemRack.GetRuneID(previousID) ~= ItemRack.GetRuneID(currentID)
end

-- Reconciliation may run before RUNE_UPDATED. Preserve enough information to
-- undo only the provisional rune-only transition that it recorded. Restoring
-- the previous record (instead of simply clearing the slot) retains a genuine
-- equip hold that existed before the item was re-engraved; pending retry
-- closures self-cancel because their record is no longer current.
function ItemRack.RememberRuneOnlyEquipTransition(slot,previousID,currentID,previousRecord)
	ItemRack.RecentRuneOnlyEquipTransitions = ItemRack.RecentRuneOnlyEquipTransitions or {}
	ItemRack.RecentRuneOnlyEquipTransitions[slot] = {
		currentID = currentID,
		expiresAt = GetTime() + 0.5,
		previousID = previousID,
		previousRecord = previousRecord,
		recordedRecord = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	}
end

function ItemRack.GetRecentRuneOnlyEquipTransition(slot,currentID)
	local recent = ItemRack.RecentRuneOnlyEquipTransitions
	and ItemRack.RecentRuneOnlyEquipTransitions[slot]
	if not recent then return nil end
	if GetTime() > recent.expiresAt
	and ItemRack.RecentRuneOnlyEquipTransitions then
		ItemRack.RecentRuneOnlyEquipTransitions[slot] = nil
		return nil
	end
	if currentID and not ItemRack.SameExactID(recent.currentID,currentID) then
		ItemRack.RecentRuneOnlyEquipTransitions[slot] = nil
		return nil
	end
	return recent
end

function ItemRack.RollbackRuneOnlyEquipTransition(slot,recent)
	if not recent or not ItemRack.RecentRuneOnlyEquipTransitions
	or ItemRack.RecentRuneOnlyEquipTransitions[slot] ~= recent then
		return false
	end
	ItemRack.RecentRuneOnlyEquipTransitions[slot] = nil
	local currentRecord = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	if currentRecord ~= recent.recordedRecord then
		return false
	end
	ItemRackUser.EquipTimers = ItemRackUser.EquipTimers or {}
	ItemRackUser.EquipTimers[slot] = recent.previousRecord
	ItemRack.EquipTimers = ItemRackUser.EquipTimers
	return true
end

function ItemRack.AdvanceRecentRuneOnlyEquipTransitionRecord(slot,previousRecord,newRecord,currentID)
	local recent = ItemRack.GetRecentRuneOnlyEquipTransition(slot,currentID)
	if recent and recent.recordedRecord == previousRecord then
		recent.recordedRecord = newRecord
	end
end

function ItemRack.AdoptEquippedRuneIdentity(slot,currentID)
	if ItemRack.EquippedSnapshot then
		ItemRack.EquippedSnapshot[slot] = currentID
	end
	local function UpdateRecord(record)
		if not record or not record.id then return end
		local recordFields = tostring(record.id):match(ItemRack.iSPatternItemFieldsFromIR)
		local currentFields = tostring(currentID):match(ItemRack.iSPatternItemFieldsFromIR)
		if recordFields and recordFields == currentFields then
			record.id = currentID
		end
	end
	local equipRecord = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	UpdateRecord(equipRecord)
	local savedRecord = ItemRackUser and ItemRackUser.EquipTimers and ItemRackUser.EquipTimers[slot]
	if savedRecord ~= equipRecord then
		UpdateRecord(savedRecord)
	end
	-- RecordEquipTime's pending retry closes over the old exact ID. Re-arm it
	-- after adopting the rune so the old closure self-cancels by pointer and a
	-- legitimate pre-existing equip hold continues under the new identity.
	local activeRecord = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	if activeRecord and activeRecord.pending and ItemRack.RecordEquipTime then
		ItemRack.RecordEquipTime(slot,currentID,activeRecord.transitionTime or activeRecord.time)
	end
end

-- Re-engraving an equipped item changes its exact identity without moving it.
-- Use the event's slot when available; a nil payload may authorize only one
-- unambiguous live/recent delta. Retrying briefly handles either ordering of
-- RUNE_UPDATED and UNIT_INVENTORY_CHANGED without weakening physical swaps.
function ItemRack.RefreshEquippedRuneIdentity(equipmentSlot,expectedRuneID,deadline)
	if ItemRack.QueueStateReady ~= true or type(ItemRack.EquippedSnapshot) ~= "table" then
		if equipmentSlot ~= nil and deadline and GetTime() < deadline then
			C_Timer.After(0.05,function()
				ItemRack.RefreshEquippedRuneIdentity(equipmentSlot,expectedRuneID,deadline)
			end)
		end
		return false
	end

	local candidates = {}
	local unresolved = false
	local firstSlot = equipmentSlot or 0
	local lastSlot = equipmentSlot or 19
	for slot=firstSlot,lastSlot do
		local state,currentID = ItemRack.GetEquippedSlotState(slot)
		local previousID = ItemRack.EquippedSnapshot[slot]
		if state == "resolved" then
			local recent = ItemRack.GetRecentRuneOnlyEquipTransition(slot,currentID)
			local liveDelta = ItemRack.IsRuneOnlyIdentityChange(previousID,currentID)
			local currentRuneID = ItemRack.GetRuneID(currentID)
			local runeMatches = expectedRuneID == nil
			or currentRuneID == expectedRuneID
			or (expectedRuneID == 0 and currentRuneID == nil)
			local fallbackIsRemoval = equipmentSlot ~= nil or expectedRuneID ~= nil
			or currentRuneID == 0 or currentRuneID == nil
			if (liveDelta or recent) and runeMatches and fallbackIsRemoval then
				table.insert(candidates,{ currentID=currentID, liveDelta=liveDelta, recent=recent, slot=slot })
			end
		elseif state == "unresolved" then
			unresolved = true
		end
	end

	-- A known slot yields at most one candidate. With a nil payload, exactly one
	-- candidate is required so a physical swap in another slot is never guessed.
	if #candidates == 1 then
		local candidate = candidates[1]
		local rollbackSucceeded = false
		if candidate.recent then
			rollbackSucceeded = ItemRack.RollbackRuneOnlyEquipTransition(candidate.slot,candidate.recent)
		end
		if candidate.recent and not candidate.liveDelta and not rollbackSucceeded then
			ItemRack.QueueDiagnostic("rune_identity_refresh_skipped", { reason = "transition_record_changed", slot = candidate.slot })
			return false
		end
		ItemRack.AdoptEquippedRuneIdentity(candidate.slot,candidate.currentID)
		ItemRack.QueueDiagnostic("rune_identity_changed", { current = candidate.currentID, slot = candidate.slot })
		if ItemRack.UpdateCombatQueue then
			ItemRack.UpdateCombatQueue()
		end
		if ItemRack.RefreshRuneIconOverlays then
			ItemRack.RefreshRuneIconOverlays(true)
		end
		return true
	end

	if unresolved and ItemRack.ScheduleEquippedStateRetry then
		ItemRack.ScheduleEquippedStateRetry()
	end
	-- A resolved target with no delta is a terminal bag/non-equipped engraving
	-- event. Retry only when the known target slot itself is unresolved; doing
	-- otherwise can misclassify a physical swap performed after engraving a bag
	-- copy of the same equipment type.
	if equipmentSlot ~= nil and unresolved and deadline and GetTime() < deadline then
		C_Timer.After(0.05,function()
			ItemRack.RefreshEquippedRuneIdentity(equipmentSlot,expectedRuneID,deadline)
		end)
	end
	return false
end

-- A fully saved entry must match its item-identifying fields. Legacy entries
-- without rune metadata tolerate the same physical copy gaining a rune, while
-- intentionally bare base IDs retain their historical wildcard behavior.
function ItemRack.MatchesStoredItemID(expectedID,currentID)
	if ItemRack.IsBareItemID(expectedID) then
		return ItemRack.SameID(expectedID,currentID)
	end
	return ItemRack.MatchesStoredItemFields(expectedID,currentID)
end

-- takes an ItemRack-style ID and returns the name, texture, equipslot and quality
function ItemRack.GetInfoByID(id)
	local name,texture,equip,quality
	if id and id~=0 then
		name,_,quality,_,_,_,_,_,equip,texture = GetItemInfo(ItemRack.IRStringToItemString(ItemRack.UpdateIRString(id))) --ensure the stored ID is brought up to date, then generate a regular ItemString from it and get the item info
	else
		name,texture,quality = "(empty)","Interface\\Icons\\INV_Misc_QuestionMark",0 --default response on invalid ID
	end
	return name,texture,equip,quality
end

-- takes an iItemRack-style ID and parses out enchant and gem ids
function ItemRack.GetEnhancements(itemRackID)
	local itemID, enchantID, gem1, gem2, gem3 = 0,0,0,0,0
	if itemRackID and itemRackID ~= "" then
		itemID, enchantID, gem1, gem2, gem3 = itemRackID:match(ItemRack.iSPatternEnhancementsFromIR)
	end
	return tonumber(itemID), tonumber(enchantID), tonumber(gem1), tonumber(gem2), tonumber(gem3)
end

-- takes an ItemRack-style ID and returns how many items you own with that particular baseID (will not differentiate between enchanted/unenchanted versions, etc)
function ItemRack.GetCountByID(id)
	return tonumber(GetItemCount(ItemRack.GetIRString(id,true)))
end

-- searches player's inventory&equipment and returns inv,bag,slot of a specific ItemRack-style ID (62384:0:4041:4041:0:0:0:0:85:146) or the first matching item with the same base id (62384) if specific id not found
-- nil,bag,slot = item found in a bag; inv,nil,nil = item found in one of the player's equipment slots; nil,nil,nil = item not found (at least not in equipment/inventory, but it might still exist in bank, we cannot check that though since the player has to be at the bank to read its contents)
-- what it does: it first looks for an EXACT match in the list of "known IDs", which is a cache of the last known location of every item the player has in their equipment and inventory
-- it then looks for an EXACT match in the player's equipment and inventory, and if that fails it looks for a BASEID match in the player's equipment and inventory
function ItemRack.FindItem(id,lock,exactOnly)

	local locklist, getid, sameid = ItemRack.LockList, ItemRack.GetID, ItemRack.SameID --GetID will be used to look up the ItemRack-style ID for each item we pass over while we loop through the player's equipment/inventory

	id = ItemRack.UpdateIRString(id) --we must update the incoming ItemRack-style ID to always match the player's current level no matter what, since all WoW ItemStrings contain the player's current level at the time of query, thus if we don't update the level in our OLD ID it won't match the CURRENT ID even if it is the EXACT same item. this simple update ensures that the exact item can be accurately located even if the player has dinged since last saving the set.
	local allowBaseFallback = not exactOnly and not ItemRack.HasRuneID(id)

	-- look for item in known items cache first (this cache is frequently rebuilt, such as when clicking the buttons to change a set, AS WELL as when the actual set change takes place, it's a bit overkill in fact, but at least it is up to date -- in fact the entire design is stupid. if the cache is ALWAYS rebuilt EVERY TIME a set change takes place, then the MANUAL search code further down will never take place unless the item is COMPLETELY MISSING. likewise, it means that we're constantly rebuilding a cache of ItemRack-style IDs, and then doing the EXACT same job AGAIN further down, in the "search for..." sections at the bottom of this function... bad design and lots of redundancy, heh. a better design would be to just search through our cache twice, first to look for an exact match, and then to look for a baseID match.)
	local knownID = ItemRack.KnownItems[id]
	if knownID then
		local bag,slot = math.floor(knownID/100),mod(knownID,100)
		if bag < 0 and not slot then
			bag = bag*-1
			if id==getid(bag) and (not lock or not locklist[-2][bag]) then
				if lock then locklist[-2][bag]=1 end
				return bag
			end
		elseif slot and slot > 0 then
			if id==getid(bag,slot) and (not lock or not locklist[bag][slot]) then
				if lock then locklist[bag][slot]=1 end
				return nil,bag,slot
			end
		end
	end

	-- search bags
	for i=4,0,-1 do
		for j=1,GetContainerNumSlots(i) do
			if ItemRack.MatchesStoredItemFields(id,getid(i,j)) and (not lock or not locklist[i][j]) then
				if lock then locklist[i][j]=1 end
				return nil,i,j
			end
		end
	end
	-- search worn equipment
	for i=0,19 do
		if ItemRack.MatchesStoredItemFields(id,getid(i)) and (not lock or not locklist[-2][i]) then
			if lock then locklist[-2][i]=1 end
			return i
		end
	end
	if allowBaseFallback then
		-- search bags for base id matches
		for i=4,0,-1 do
			for j=1,GetContainerNumSlots(i) do
				if sameid(id,getid(i,j)) and (not lock or not locklist[i][j]) then
					if lock then locklist[i][j]=1 end
					return nil,i,j
				end
			end
		end
		-- search worn equipment for base id matches
		for i=0,19 do
			if sameid(id,getid(i)) and (not lock or not locklist[-2][i]) then
				if lock then locklist[-2][i]=1 end
				return i
			end
		end
	end
	-- if bank is open, search bank
	if ItemRack.BankOpen then
		local b,s = ItemRack.FindInBank(id,lock,exactOnly)
		if b then return nil,b,s end
	end
end

-- Searches only carried bags for an ItemRack-style ID. Unlike FindItem, this
-- deliberately ignores equipped slots and the bank so queue selection cannot
-- stop on an item that is already worn in the opposite ring/trinket slot.
-- Full identities are preferred, with a base-ID fallback for compatibility.
function ItemRack.FindItemInBags(id)
	id = ItemRack.UpdateIRString(id)
	local allowBaseFallback = not ItemRack.HasRuneID(id)
	local fallbackBag,fallbackSlot
	for bag=4,0,-1 do
		for slot=1,GetContainerNumSlots(bag) do
			local bagID = ItemRack.GetID(bag,slot)
			if ItemRack.MatchesStoredItemFields(id,bagID) then
				return bag,slot
			elseif allowBaseFallback and not fallbackBag and ItemRack.SameID(id,bagID) then
				fallbackBag,fallbackSlot = bag,slot
			end
		end
	end
	return fallbackBag,fallbackSlot
end

-- searches player's bank and returns bag,slot of a specific ItemRack-style ID (62384:0:4041:4041:0:0:0:0:85:146) or the first matching item with the same base id (62384) if specific id not found
-- bag,slot = item found in a bank bag; nil, nil = item not found in bank
function ItemRack.FindInBank(id,lock,exactOnly)

	local locklist, getid, sameid = ItemRack.LockList, ItemRack.GetID, ItemRack.SameID --GetID will be used to look up the ItemRack-style ID for each item we pass over while we loop through the player's bank

	id = ItemRack.UpdateIRString(id) --just as with the FindItem() patch above, we must ensure that the incoming ID to this function is brought up to date before we start scanning
	local allowBaseFallback = not exactOnly and not ItemRack.HasRuneID(id)

	if ItemRack.BankOpen then -- only proceed if bank is open
		for _,i in pairs(ItemRack.BankSlots) do -- try to find an exact match at first
			if ItemRack.ValidBag(i) then
				for j=1,GetContainerNumSlots(i) do
					if ItemRack.MatchesStoredItemFields(id,getid(i,j)) and (not lock or not locklist[i][j]) then
						if lock then locklist[i][j]=1 end
						return i,j
					end
				end
			end
		end
		if allowBaseFallback then
			for _,i in pairs(ItemRack.BankSlots) do -- otherwise resort to a loose baseID match
				if ItemRack.ValidBag(i) then
					for j=1,GetContainerNumSlots(i) do
						if sameid(id,getid(i,j)) and (not lock or not locklist[i][j]) then
							if lock then locklist[i][j]=1 end
							return i,j
						end
					end
				end
			end
		end
	end
end

-- returns true if the bagid (0-4) is a normal "Container", as opposed to quivers and ammo pouches
function ItemRack.ValidBag(bagid)
	if bagid==0 or bagid==-1 then
		return 1
	end

	-- Direct container free slots check if available (returns freeSlots, bagFamily)
	if GetContainerNumFreeSlots then
		local ok, _, bagFamily = pcall(GetContainerNumFreeSlots, bagid)
		if ok and type(bagFamily) == "number" then
			return bagFamily == 0 and 1 or nil
		end
	end

	local invID = ContainerIDToInventoryID and ContainerIDToInventoryID(bagid)
	local link = invID and GetInventoryItemLink("player",invID)
	if not link then
		local numSlots = GetContainerNumSlots and GetContainerNumSlots(bagid)
		return (numSlots and numSlots > 0) and 1 or nil
	end

	local baseID = ItemRack.GetIRString(link,true,true) --get the baseID for the container
	local family = nil
	if baseID and baseID ~= 0 and baseID ~= "0" then
		if GetItemFamily then
			local ok, fam = pcall(GetItemFamily, tonumber(baseID) or baseID)
			if ok and type(fam) == "number" then
				family = fam
			end
		elseif C_Item and C_Item.GetItemFamily then
			local ok, fam = pcall(C_Item.GetItemFamily, tonumber(baseID) or baseID)
			if ok and type(fam) == "number" then
				family = fam
			end
		end
	end

	if family ~= nil then
		return family == 0 and 1 or nil
	end

	return 1
end

function ItemRack.ClearLockList() -- this function is called very frequently, such as every time you click a set popup button to change the current set, AS WELL as when the actual set change takes place, and will call PopulateKnownItems in order to re-build the cache of current item locations and their itemstrings
	for _,slots in pairs(ItemRack.LockList) do
		for slot in pairs(slots) do
			slots[slot] = nil
		end
	end
	if ItemRack.LocksHaveChanged then
		ItemRack.LocksHaveChanged = nil
		ItemRack.PopulateKnownItems()
	end
end

-- A slot is empty only when the client reports no item ID. GetContainerItemLink returns nil
-- for an occupied slot whose item data has not loaded yet, which made occupied bank slots look free.
function ItemRack.BagSlotIsEmpty(bag,slot)
	if GetContainerItemID and GetContainerItemID(bag,slot) then return false end
	return not GetContainerItemLink(bag,slot)
end

function ItemRack.FindSpace()
	for i=4,0,-1 do
		if ItemRack.ValidBag(i) then
			for j=1,GetContainerNumSlots(i) do
				if ItemRack.BagSlotIsEmpty(i,j) and not ItemRack.LockList[i][j] then
					ItemRack.LockList[i][j] = 1
					return i,j
				end
			end
		end
	end
end

function ItemRack.FindBankSpace()
	if not ItemRack.BankOpen then return end
	local function ScanBag(i)
		if ItemRack.ValidBag(i) then
			for j=1,GetContainerNumSlots(i) do
				if ItemRack.BagSlotIsEmpty(i,j) and not ItemRack.LockList[i][j] then
					ItemRack.LockList[i][j] = 1
					return i,j
				end
			end
		end
	end
	-- Bank bags are tried before the main bank container (-1). On Forever (1.60.1) the main
	-- container refused a Fishing Pole that bank bag 6 accepted.
	for _,i in ipairs(ItemRack.BankSlots) do
		if i ~= -1 then
			local b,j = ScanBag(i)
			if b then return b,j end
		end
	end
	for _,i in ipairs(ItemRack.BankSlots) do
		if i == -1 then
			local b,j = ScanBag(i)
			if b then return b,j end
		end
	end
end

function ItemRack.IsRed(which)
	local r,g,b = _G["ItemRackTooltipText"..which]:GetTextColor()
	if r>.9 and g<.2 and b<.2 then
		return 1
	end
end

function ItemRack.IsCombatEquipRestrictionText(text)
	if type(text) ~= "string" or (issecretvalue and issecretvalue(text))
	or (canaccessvalue and not canaccessvalue(text)) or text == "" then
		return false
	end
	if string.find(text, "Cannot change equip status while in combat", 1, true) then
		return true
	end
	local function norm(s)
		if type(s) ~= "string" or s == "" then return nil end
		return (s:gsub("[%.!%?%s]+$", ""))
	end
	local trimmed = norm(text)
	for _, globalName in ipairs({
		"ERR_NOT_IN_COMBAT",
		"SPELL_FAILED_AFFECTING_COMBAT",
		"ERR_CANT_EQUIP_IN_COMBAT",
		"ERR_CANNOT_EQUIP_IN_COMBAT",
		"ITEM_CANNOT_BE_EQUIPPED_IN_COMBAT",
	}) do
		local raw = _G[globalName]
		local candidate = norm(raw)
		if candidate and (text == raw or trimmed == candidate) then
			return true
		end
	end
	return false
end

function ItemRack.PlayerCanWear(invslot,bag,slot,diagnostic)
	local found = false
	local txt = false

	local i=1
	while _G["ItemRackTooltipTextLeft"..i] do
		-- ClearLines doesn't remove colors, manually remove them
		_G["ItemRackTooltipTextLeft"..i]:SetTextColor(0,0,0)
		_G["ItemRackTooltipTextRight"..i]:SetTextColor(0,0,0)
		i=i+1
	end
	ItemRackTooltip:SetBagItem(bag,slot)

	for i=2,ItemRackTooltip:NumLines() do
		local leftText = _G["ItemRackTooltipTextLeft"..i]:GetText()
		local rightText = _G["ItemRackTooltipTextRight"..i] and _G["ItemRackTooltipTextRight"..i]:GetText()
		if type(leftText) ~= "string" or (issecretvalue and issecretvalue(leftText))
		or (canaccessvalue and not canaccessvalue(leftText)) then
			leftText = ""
		end
		if type(rightText) ~= "string" or (issecretvalue and issecretvalue(rightText))
		or (canaccessvalue and not canaccessvalue(rightText)) then
			rightText = ""
		end
		txt = leftText
		if diagnostic then
			diagnostic.stage = "tooltip_filter"
			diagnostic.tooltipLine = i
			diagnostic.tooltipText = ItemRack.MenuDiagnosticValue(txt)
		end
		-- if either left or right text is red and isn't Durability x/x or temporary combat lock, check if this is a genuine wear restriction
		local function isWearRed(side, text)
			return ItemRack.IsRed(side)
				and not string.find(text,ItemRack.DURABILITY_PATTERN)
				and not (ItemRack.IsCombatEquipRestrictionText and ItemRack.IsCombatEquipRestrictionText(text))
		end
		local red = isWearRed("Left"..i, leftText) or isWearRed("Right"..i, rightText)
		if diagnostic then diagnostic.tooltipRed=ItemRack.MenuDiagnosticValue(red) end
		if red then
			local isRestriction = false
			if i <= 4 then
				-- Lines 2-4 are native Blizzard header lines: weapon/armor proficiency (e.g. Two-Handed Axe, Plate)
				isRestriction = true
			else
				-- Lines 5+ must match an actual requirement pattern (level, class, race, skill, rep)
				-- to avoid rejecting items when third-party addons (GearQuest, BiS, Pawn) append red stat-loss or downgrade lines.
				if (ItemRack.MIN_LEVEL_PATTERN and string.match(txt, ItemRack.MIN_LEVEL_PATTERN))
				or (ItemRack.CLASSES_PATTERN and string.match(txt, ItemRack.CLASSES_PATTERN))
				or (ItemRack.RACES_PATTERN and string.match(txt, ItemRack.RACES_PATTERN))
				or (ItemRack.MIN_SKILL_PATTERN and string.match(txt, ItemRack.MIN_SKILL_PATTERN))
				or (ItemRack.REQUIRES_PATTERN and string.match(txt, ItemRack.REQUIRES_PATTERN))
				or (ItemRack.REQ_REP_PATTERN and string.match(txt, ItemRack.REQ_REP_PATTERN))
				or string.find(txt, "^Requires ")
				or string.find(txt, "^Classes:")
				or string.find(txt, "^Races:") then
					isRestriction = true
				end
			end
			if isRestriction then
				if diagnostic then diagnostic.wearReason="red_tooltip" end
				return nil
			end
		end
	end

	local _,_,itemType = ItemRack.GetInfoByID(ItemRack.GetID(bag,slot))
	if (itemType=="INVTYPE_WEAPON" or itemType=="INVTYPE_WEAPONOFFHAND") and invslot==17 and not ItemRack.CanWearOneHandOffHand then
		if diagnostic then diagnostic.wearReason="offhand_capability" end
		-- if this is a One-Hand going to offhand, and player can't wear one-hand offhands, this item can't be worn
		return nil
	end

	-- the gammut was run, this item can be worn
	return 1
end

function ItemRack.IsSoulbound(bag,slot)
	if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
		local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
		if ok and type(info) == "table" and info.isBound == true then
			return 1
		end
	else
		local getInfo = GetContainerItemInfo or _G.GetContainerItemInfo
		if type(getInfo) == "function" then
			local ok, _, _, _, _, _, _, _, _, _, _, isBound = pcall(getInfo, bag, slot)
			if ok and isBound == true then
				return 1
			end
		end
	end
	ItemRackTooltip:SetBagItem(bag,slot)
	for i=2,5 do
		local line = _G["ItemRackTooltipTextLeft"..i]
		local text = line and line:GetText()
		if text==ITEM_SOULBOUND or text==ITEM_BIND_QUEST or text==ITEM_CONJURED then
			return 1
		end
	end
end

-- function happens .2 seconds after last ITEM_LOCK_CHANGE
function ItemRack.LocksChanged()
	local buttonUnlocked = ItemRack.UpdateButtonLocks()
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.ReconcileEquipmentTransaction("ITEM_LOCK_CHANGED")
		if ItemRack.ActiveEquipmentTransaction then
			return
		end
	end
	if ItemRack.RetryBlockedEventFrames then
		ItemRack.RetryBlockedEventFrames()
	elseif ItemRack.TryReconcileEventFrames then
		ItemRack.TryReconcileEventFrames(true)
	end
	if ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		if ItemRack.SetSwapping and not ItemRack.SetSwappingIsAutomatic then
			ItemRack.LockChangedDuringSetSwap()
			return
		end
		ItemRack.Debug("API", "LocksChanged observed during automatic-swap suspension; recovery deferred")
		return
	end
	if ItemRack.SetSwapping then
		ItemRack.LockChangedDuringSetSwap()
	elseif ItemRackMenuFrame:IsVisible() and ItemRack.BankOpen and not ItemRack.AnythingLocked() then
		ItemRackMenuFrame:Hide()
		ItemRack.BuildMenu()
		if ItemRack.RefreshPinnedMenu then
			ItemRack.RefreshPinnedMenu()
		end
		if buttonUnlocked and ItemRack.RequestInventoryRefresh then
			ItemRack.RequestInventoryRefresh("locks_changed")
		end
	else
		local stateChanged = not ItemRack.AnythingLocked() and ItemRack.ReconcileInventoryState
			and ItemRack.ReconcileInventoryState("ITEM_LOCK_CHANGED", false)
		if (buttonUnlocked or stateChanged) and ItemRack.RequestInventoryRefresh then
			ItemRack.RequestInventoryRefresh("locks_changed")
		end
		if next(ItemRack.CombatQueue) and not ItemRack.AnythingLocked() and not ItemRack.NowCasting and not InCombatLockdown() then
			ItemRack.ProcessCombatQueue()
		end
		if #(ItemRack.SetsWaiting)>0 and not ItemRack.AnythingLocked() then
			ItemRack.ProcessSetsWaiting()
		end
	end
end

function ItemRack.PopulateKnownItems()
	local known = ItemRack.KnownItems
	for i in pairs(known) do
		known[i] = nil
	end
	local id
	local getid = ItemRack.GetID
	for i=0,19 do
		id = getid(i) --grab ItemRack-style ID for every currently worn equipment piece
		if id~=0 then
			known[id] = i*-1 --we were able to generate a valid ID for this item, so store its location (slot)
		end
	end
	for i=0,4 do
		for j=1,GetContainerNumSlots(i) do
			id = getid(i,j) --grab ItemRack-style ID for every bag item
			if id~=0 then
				local baseID = ItemRack.GetIRString(id,true)
				local isEquip = false
				if IsEquippableItem then
					local ok, res = pcall(IsEquippableItem, tonumber(baseID) or baseID)
					if ok and res then isEquip = true end
				elseif C_Item and C_Item.IsEquippableItem then
					local ok, res = pcall(C_Item.IsEquippableItem, tonumber(baseID) or baseID)
					if ok and res then isEquip = true end
				end
				if isEquip then
					known[id] = i*100+j --we were able to generate a valid ID for this item, so store its location (as a bag container offset)
				end
			end
		end
	end
	if ItemRack.BankOpen then
		for _,i in pairs(ItemRack.BankSlots) do
			if ItemRack.ValidBag(i) then
				for j=1,GetContainerNumSlots(i) do
					id = getid(i,j)
					if id~=0 then
						local baseID = ItemRack.GetIRString(id,true)
						local isEquip = false
						if IsEquippableItem then
							local ok, res = pcall(IsEquippableItem, tonumber(baseID) or baseID)
							if ok and res then isEquip = true end
						elseif C_Item and C_Item.IsEquippableItem then
							local ok, res = pcall(C_Item.IsEquippableItem, tonumber(baseID) or baseID)
							if ok and res then isEquip = true end
						end
						if isEquip then
							known[id] = i*100+j
						end
					end
				end
			end
		end
	end
	ItemRack.KnownItems = known
end

--[[ Timers ]]

function ItemRack.InitTimers()
	ItemRack.TimerPool = {}
	ItemRack.Timers = {}
end

-- ItemRack.CreateTimer(name,func,delay,rep)

-- name = arbitrary name to identify this timer
-- func = function to run when the delay finishes
-- delay = time (in seconds) after the timer is started before func is run
-- rep = nil or 1, whether to repeat the delay once it's reached
--
-- The standard use is to create a timer, and then ItemRack.StartTimer
-- when you want to run the delayed function.
--
-- You can do /script ItemRack.TimerDebug() anytime to see all timer status

function ItemRack.CreateTimer(name,func,delay,rep)
	ItemRack.TimerPool[name] = { func=func,delay=delay,rep=rep,elapsed=delay }
end

function ItemRack.IsTimerActive(name)
	for i,j in ipairs(ItemRack.Timers) do
		if j==name then
			return i
		end
	end
	return nil
end

function ItemRack.StartTimer(name,delay)
	if not name or not ItemRack.TimerPool or not ItemRack.TimerPool[name] then
		return
	end
	ItemRack.TimerPool[name].elapsed = delay or ItemRack.TimerPool[name].delay
	if not ItemRack.IsTimerActive(name) then
		table.insert(ItemRack.Timers,name)
		ItemRackFrame:Show()
	end
end

function ItemRack.StopTimer(name)
	if not name or not ItemRack.Timers then
		return
	end
	local idx = ItemRack.IsTimerActive(name)
	if idx then
		table.remove(ItemRack.Timers,idx)
		if #(ItemRack.Timers)<1 then
			ItemRackFrame:Hide()
		end
	end
end

function ItemRack.OnUpdate(self,elapsed)
	local timerPool, name
	for i = #(ItemRack.Timers), 1, -1 do
		name = ItemRack.Timers[i]
		timerPool = name and ItemRack.TimerPool[name]
		if timerPool then
			timerPool.elapsed = timerPool.elapsed - elapsed
			if timerPool.elapsed < 0 then
				if timerPool.rep then
					timerPool.elapsed = timerPool.delay
				else
					ItemRack.StopTimer(name)
				end
				timerPool.func(elapsed)
			end
		end
	end
end

function ItemRack.TimerDebug()
	local on = "|cFF00FF00On"
	local off = "|cFFFF0000Off"
	DEFAULT_CHAT_FRAME:AddMessage("|cFF44AAFFItemRackFrame is "..(ItemRackFrame:IsVisible() and on or off))
	for i in pairs(ItemRack.TimerPool) do
		DEFAULT_CHAT_FRAME:AddMessage(i.." is "..(ItemRack.IsTimerActive(i) and on or off))
	end
end

--[[ Menu ]]

function ItemRack.GetMenuView(target)
	if target == "pinned" then
		return {
			key = "pinned",
			isPinned = true,
			frame = ItemRackPinnedMenuFrame,
			prefix = "ItemRackPinnedMenu",
			strata = "MEDIUM",
		}
	end
	return {
		key = "hover",
		isPinned = false,
		frame = ItemRackMenuFrame,
		prefix = "ItemRackMenu",
		strata = "HIGH",
	}
end

function ItemRack.ApplyMenuFrameBackdrop(frame,hideBorder)
	if not frame then return end
	if BackdropTemplateMixin and type(frame.SetBackdrop) ~= "function" then
		Mixin(frame, BackdropTemplateMixin)
	end
	if type(frame.SetBackdrop) == "function" then
		frame:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		if hideBorder then
			frame:SetBackdropBorderColor(0,0,0,0)
			frame:SetBackdropColor(0,0,0,0)
		else
			frame:SetBackdropBorderColor(.3,.3,.3,1)
			frame:SetBackdropColor(1,1,1,1)
		end
	end
end

function ItemRack.ResolveQuickAccessMenuTarget(slot)
	if type(slot) ~= "number" or slot < 0 or slot >= 20 then
		return slot
	end
	if (slot == 13 or slot == 14) and ItemRackSettings and ItemRackSettings.TrinketMenuMode == "ON"
	and ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[13] and ItemRackUser.Buttons[14] then
		return 13 + (ItemRackSettings.AnchorOther == "ON" and 1 or 0)
	end
	return slot
end

function ItemRack.IsPinnedMenuVisible()
	return ItemRackPinnedMenuFrame and type(ItemRackPinnedMenuFrame.IsVisible) == "function"
		and ItemRackPinnedMenuFrame:IsVisible() and ItemRack.pinnedMenuOpen ~= nil
end

function ItemRack.IsSlotMenuPinned(slot)
	if not ItemRack.IsPinnedMenuVisible() then return false end
	return ItemRack.ResolveQuickAccessMenuTarget(slot) == ItemRack.pinnedMenuOpen
end

function ItemRack.SyncPinnedMenu()
	if not ItemRackPinnedMenuFrame then return false end
	local keepOpen = ItemRackSettings and ItemRackSettings.KeepMenuOpen == "ON"
	local savedSlot = ItemRackUser and tonumber(ItemRackUser.PinnedMenuSlot)
	if not keepOpen or not savedSlot or savedSlot < 0 or savedSlot >= 20
	or not (ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[savedSlot]) then
		ItemRack.pinnedMenuOpen = nil
		ItemRack.pinnedMenuInclude = nil
		ItemRack.pinnedMenuMasqueGroup = nil
		ItemRack.pinnedMenuDockedTo = nil
		ItemRack.pinnedMenuMovable = nil
		if ItemRackUser then
			ItemRackUser.PinnedMenuSlot = nil
		end
		if type(ItemRackPinnedMenuFrame.Hide) == "function" then
			ItemRackPinnedMenuFrame:Hide()
		end
		return false
	end
	local resolved = ItemRack.ResolveQuickAccessMenuTarget(savedSlot)
	if not ItemRackUser.Buttons[resolved] then
		return false
	end
	ItemRackUser.PinnedMenuSlot = resolved
	local buttonFrame = _G["ItemRackButton"..resolved]
	if buttonFrame and type(buttonFrame.IsShown) == "function" and not buttonFrame:IsShown() then
		if type(ItemRackPinnedMenuFrame.Hide) == "function" then
			ItemRackPinnedMenuFrame:Hide()
		end
		return false
	end
	if ItemRack.DockMenuToButton and ItemRack.BuildMenu then
		ItemRack.DockMenuToButton(resolved, "pinned")
		ItemRack.BuildMenu(resolved, nil, 2, "pinned")
		return ItemRackPinnedMenuFrame:IsVisible() and true or false
	end
	return false
end

function ItemRack.RefreshPinnedMenu()
	if not ItemRackPinnedMenuFrame then return false end
	if not ItemRackSettings or ItemRackSettings.KeepMenuOpen ~= "ON" then
		return ItemRack.SyncPinnedMenu()
	end
	if ItemRackUser and ItemRackUser.PinnedMenuSlot ~= nil then
		return ItemRack.SyncPinnedMenu()
	end
	return false
end

function ItemRack.SetPinnedMenuSlot(slot)
	if slot == nil then
		if ItemRackUser then
			ItemRackUser.PinnedMenuSlot = nil
		end
		return ItemRack.SyncPinnedMenu()
	end
	local resolved = ItemRack.ResolveQuickAccessMenuTarget(slot)
	if type(resolved) ~= "number" or resolved < 0 or resolved >= 20
	or not (ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[resolved]) then
		return false
	end
	if ItemRackUser then
		ItemRackUser.PinnedMenuSlot = resolved
	end
	if ItemRackMenuFrame and type(ItemRackMenuFrame.IsVisible) == "function" and ItemRackMenuFrame:IsVisible()
	and ItemRack.ResolveQuickAccessMenuTarget(ItemRack.menuOpen) == resolved then
		if ItemRack.RecordBreakoutEvent then
			ItemRack.RecordBreakoutEvent("hide", "hover", ItemRack.menuOpen, "promoted_to_pinned")
		end
		if ItemRack.StopTimer then
			ItemRack.StopTimer("MenuMouseover")
		end
		ItemRackMenuFrame:Hide()
	end
	return ItemRack.SyncPinnedMenu()
end

function ItemRack.TogglePinnedMenu(slot)
	if not ItemRackSettings or ItemRackSettings.KeepMenuOpen ~= "ON" then
		return false
	end
	local resolved = ItemRack.ResolveQuickAccessMenuTarget(slot)
	if type(resolved) ~= "number" or resolved < 0 or resolved >= 20
	or not (ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[resolved]) then
		if ItemRack.RecordBreakoutEvent then
			ItemRack.RecordBreakoutEvent("pin_toggle", "pinned", slot, "invalid_or_missing_button")
		end
		return false
	end
	local currentlyPinned = ItemRackUser and tonumber(ItemRackUser.PinnedMenuSlot)
	if currentlyPinned == resolved and ItemRack.IsPinnedMenuVisible() then
		if ItemRack.RecordBreakoutEvent then
			ItemRack.RecordBreakoutEvent("pin_toggle", "pinned", resolved, "unpinned")
		end
		ItemRack.SetPinnedMenuSlot(nil)
		return false
	end
	if ItemRack.RecordBreakoutEvent then
		ItemRack.RecordBreakoutEvent("pin_toggle", "pinned", resolved, "pinned")
	end
	return ItemRack.SetPinnedMenuSlot(resolved)
end

function ItemRack.DockWindows(menuDock,relativeTo,mainDock,menuOrient,movable,target)
	local isPinned = (target == "pinned")
	local menuFrame = isPinned and ItemRackPinnedMenuFrame or ItemRackMenuFrame
	if not menuFrame then return end
	menuFrame:ClearAllPoints()
	local dockKey = mainDock..menuDock
	local dockInfo = ItemRack.DockInfo[dockKey]
	menuFrame:SetPoint(menuDock,relativeTo,mainDock,dockInfo.xoff,dockInfo.yoff)
	menuFrame:SetParent(relativeTo)
	if type(menuFrame.SetFrameStrata) == "function" then
		menuFrame:SetFrameStrata(isPinned and "MEDIUM" or "HIGH")
	end
	if type(menuFrame.SetFrameLevel) == "function" and relativeTo and type(relativeTo.GetFrameLevel) == "function" then
		local baseLevel = relativeTo:GetFrameLevel() or 1
		if isPinned then
			menuFrame:SetFrameLevel(math.max(2, baseLevel + 2))
		else
			menuFrame:SetFrameLevel(math.max(10, baseLevel + 20))
		end
	end
	local name = relativeTo and type(relativeTo.GetName) == "function" and relativeTo:GetName()
	if isPinned then
		ItemRack.pinnedCurrentDock = dockKey
		ItemRack.pinnedMainDock = mainDock
		ItemRack.pinnedMenuDock = menuDock
		ItemRack.pinnedMenuOrient = menuOrient
		ItemRack.pinnedMenuMovable = movable
		ItemRack.pinnedMenuDockedTo = name
	else
		ItemRack.currentDock = dockKey
		ItemRack.mainDock = mainDock
		ItemRack.menuDock = menuDock
		ItemRack.menuOrient = menuOrient
		ItemRack.menuMovable = movable
		ItemRack.unnamedMenuDock = not name and relativeTo or nil
		if name then
			ItemRack.menuDockedTo = name
			ItemRack.MenuMouseoverFrames[name] = 1 -- add frame to mouseover candidates
		else
			ItemRack.menuDockedTo = "Minimap"
		end
	end
	ItemRack.ReflectLock(not (movable and true or false))
	ItemRack.ReflectMenuScale()
end

function ItemRack.AlreadyInMenu(id)
	for i=1,#(ItemRack.Menu) do
		if ItemRack.Menu[i]==id then
			return 1
		end
	end
end

-- Bounded, always-on menu evidence. Only public scalars enter this recorder;
-- recording does not rescan inventory or alter discovery/equip decisions.
function ItemRack.MenuDiagnosticValue(value,maxLength)
	if issecretvalue then
		local ok,secret = pcall(issecretvalue,value)
		if not ok then return "<unavailable>" end
		if secret then return "<secret>" end
	end
	if canaccessvalue then
		local ok,accessible = pcall(canaccessvalue,value)
		if not ok or not accessible then return "<inaccessible>" end
	end
	local kind = type(value)
	if kind=="string" then return string.sub(value,1,maxLength or 180) end
	if kind=="number" or kind=="boolean" then return value end
	if kind=="nil" then return "<nil>" end
	return "<"..kind..">"
end

function ItemRack.MenuDiagnosticCall(callback,...)
	if type(callback)~="function" then return "<missing>" end
	local ok,value = pcall(callback,...)
	if not ok then return "<error>" end
	return ItemRack.MenuDiagnosticValue(value)
end

function ItemRack.MenuDiagnosticCounts(items)
	local counts = { rows=0,items=0,empty=0,configuration=0,inaccessible=0 }
	for _,item in ipairs(items or {}) do
		local value = ItemRack.MenuDiagnosticValue(item)
		counts.rows = counts.rows+1
		if value==0 then counts.empty=counts.empty+1
		elseif value=="MENU" then counts.configuration=counts.configuration+1
		elseif value=="<secret>" or value=="<inaccessible>" or value=="<unavailable>" then
			counts.inaccessible=counts.inaccessible+1
		else counts.items=counts.items+1 end
	end
	return counts
end

function ItemRack.GetTopMouseFocusNames(limit)
	local names = {}
	local foci = {}
	if type(GetMouseFoci) == "function" then
		local ok, res = pcall(GetMouseFoci)
		if ok and type(res) == "table" then foci = res end
	elseif type(GetMouseFocus) == "function" then
		local ok, res = pcall(GetMouseFocus)
		if ok and res then foci = { res } end
	end
	for i = 1, math.min(#foci, limit or 4) do
		local f = foci[i]
		if f then
			local status = ItemRack.MenuDiagnosticValue(f)
			if status == "<secret>" or status == "<inaccessible>" or status == "<unavailable>" then
				names[#names + 1] = status
			elseif f.IsForbidden and select(1, pcall(f.IsForbidden, f)) == true and f:IsForbidden() then
				names[#names + 1] = "<forbidden>"
			else
				names[#names + 1] = ItemRack.MenuDiagnosticCall(f.GetName, f)
			end
		end
	end
	return names
end

function ItemRack.CollectMenuFrameDiagnostics(frame,slot,items,dockedTo,buttonPrefix)
	if not frame then return { exists=false } end
	local parent = frame.GetParent and select(2, pcall(frame.GetParent, frame))
	local left = ItemRack.MenuDiagnosticCall(frame.GetLeft, frame)
	local right = ItemRack.MenuDiagnosticCall(frame.GetRight, frame)
	local top = ItemRack.MenuDiagnosticCall(frame.GetTop, frame)
	local bottom = ItemRack.MenuDiagnosticCall(frame.GetBottom, frame)
	local scale = ItemRack.MenuDiagnosticCall(frame.GetEffectiveScale, frame)
	local uiScale = ItemRack.MenuDiagnosticCall(UIParent and UIParent.GetEffectiveScale)
	local screenW = ItemRack.MenuDiagnosticCall(GetScreenWidth)
	local screenH = ItemRack.MenuDiagnosticCall(GetScreenHeight)
	local offscreen
	if type(left) == "number" and type(right) == "number" and type(top) == "number" and type(bottom) == "number"
	and type(screenW) == "number" and type(screenH) == "number" then
		local ratio = (type(scale) == "number" and type(uiScale) == "number" and uiScale > 0) and (scale / uiScale) or 1
		offscreen = (right * ratio <= 0) or (left * ratio >= screenW) or (top * ratio <= 0) or (bottom * ratio >= screenH)
	end
	local firstButton = buttonPrefix and _G[buttonPrefix.."1"]
	return {
		exists=true,
		slot=slot,
		dockedTo=ItemRack.MenuDiagnosticValue(dockedTo),
		menu=ItemRack.MenuDiagnosticCounts(items),
		shown=ItemRack.MenuDiagnosticCall(frame.IsShown, frame),
		visible=ItemRack.MenuDiagnosticCall(frame.IsVisible, frame),
		protected=ItemRack.MenuDiagnosticCall(frame.IsProtected, frame),
		strata=ItemRack.MenuDiagnosticCall(frame.GetFrameStrata, frame),
		level=ItemRack.MenuDiagnosticCall(frame.GetFrameLevel, frame),
		scale=ItemRack.MenuDiagnosticCall(frame.GetScale, frame),
		effectiveScale=scale,
		alpha=ItemRack.MenuDiagnosticCall(frame.GetAlpha, frame),
		effectiveAlpha=ItemRack.MenuDiagnosticCall(frame.GetEffectiveAlpha, frame),
		mouseEnabled=ItemRack.MenuDiagnosticCall(frame.IsMouseEnabled, frame),
		width=ItemRack.MenuDiagnosticCall(frame.GetWidth, frame),
		height=ItemRack.MenuDiagnosticCall(frame.GetHeight, frame),
		left=left, right=right, top=top, bottom=bottom,
		offscreen=offscreen,
		parent=parent and ItemRack.MenuDiagnosticCall(parent.GetName, parent) or "<nil>",
		parentVisible=parent and ItemRack.MenuDiagnosticCall(parent.IsVisible, parent) or "<nil>",
		parentProtected=parent and ItemRack.MenuDiagnosticCall(parent.IsProtected, parent) or "<nil>",
		button1Shown=firstButton and ItemRack.MenuDiagnosticCall(firstButton.IsShown, firstButton) or "<nil>",
		button1Visible=firstButton and ItemRack.MenuDiagnosticCall(firstButton.IsVisible, firstButton) or "<nil>",
	}
end

function ItemRack.RecordBreakoutEvent(stage,viewKey,slot,reason,details)
	pcall(function()
		local state = ItemRack.MenuDiagnostics or { sequence=0,recent={},latest={} }
		ItemRack.MenuDiagnostics = state
		state.gateSequence = (state.gateSequence or 0) + 1
		state.gateEvents = state.gateEvents or {}
		local targetView = viewKey == "pinned" and "pinned" or "hover"
		local frame = targetView == "pinned" and ItemRackPinnedMenuFrame or ItemRackMenuFrame
		local items = targetView == "pinned" and ItemRack.PinnedMenu or ItemRack.Menu
		local record = {
			sequence=state.gateSequence,
			time=ItemRack.MenuDiagnosticCall(GetTime),
			stage=ItemRack.MenuDiagnosticValue(stage),
			view=targetView,
			slot=ItemRack.MenuDiagnosticValue(slot),
			reason=ItemRack.MenuDiagnosticValue(reason),
			detail=details ~= nil and ItemRack.MenuDiagnosticValue(details) or nil,
			lockdown=ItemRack.MenuDiagnosticCall(InCombatLockdown),
			unitCombat=ItemRack.MenuDiagnosticCall(UnitAffectingCombat,"player"),
			dockingActive=ItemRack.IsTimerActive and (ItemRack.IsTimerActive("ButtonsDocking") and true or false) or false,
			keepMenuOpen=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.KeepMenuOpen),
			menuOnShift=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnShift),
			menuOnRight=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnRight),
			hideOOC=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HideOOC),
			hideArena=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HideArena),
			hidePetBattle=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HidePetBattle),
			shift=ItemRack.MenuDiagnosticCall(IsShiftKeyDown),
			alt=ItemRack.MenuDiagnosticCall(IsAltKeyDown),
			menuCount=items and #(items) or 0,
			frameShown=frame and ItemRack.MenuDiagnosticCall(frame.IsShown, frame) or false,
			frameVisible=frame and ItemRack.MenuDiagnosticCall(frame.IsVisible, frame) or false,
			mouseFocus=((ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Breakouts))
				and ItemRack.GetTopMouseFocusNames and ItemRack.GetTopMouseFocusNames(3)) or {},
		}
		state.gateEvents[#state.gateEvents+1] = record
		if #state.gateEvents>32 then table.remove(state.gateEvents,1) end
		if ItemRack.Debug then
			ItemRack.Debug("Breakouts", tostring(stage), tostring(targetView),
				"slot="..tostring(slot), "reason="..tostring(reason),
				details ~= nil and ("detail="..tostring(details)) or "")
		end
	end)
end

function ItemRack.ProbeQuickAccessBreakouts(printToChat)
	local probe = {
		time=ItemRack.MenuDiagnosticCall(GetTime),
		lockdown=ItemRack.MenuDiagnosticCall(InCombatLockdown),
		unitCombat=ItemRack.MenuDiagnosticCall(UnitAffectingCombat,"player"),
		dockingActive=ItemRack.IsTimerActive and (ItemRack.IsTimerActive("ButtonsDocking") and true or false) or false,
		mouseoverTimer=ItemRack.IsTimerActive and (ItemRack.IsTimerActive("MenuMouseover") and true or false) or false,
		settings={
			keepMenuOpen=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.KeepMenuOpen),
			menuOnShift=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnShift),
			menuOnRight=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnRight),
			hideOOC=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HideOOC),
			hidePetBattle=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HidePetBattle),
			hideArena=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.HideArena),
			trinketMenuMode=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.TrinketMenuMode),
			anchorOther=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.AnchorOther),
			characterSheetMenus=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.CharacterSheetMenus),
			locked=ItemRack.MenuDiagnosticValue(ItemRackUser and ItemRackUser.Locked),
			pinnedSlot=ItemRack.MenuDiagnosticValue(ItemRackUser and ItemRackUser.PinnedMenuSlot),
		},
		hoverMenu=ItemRack.CollectMenuFrameDiagnostics(ItemRackMenuFrame, ItemRack.menuOpen, ItemRack.Menu, ItemRack.menuDockedTo, "ItemRackMenu"),
		pinnedMenu=ItemRack.CollectMenuFrameDiagnostics(ItemRackPinnedMenuFrame, ItemRack.pinnedMenuOpen, ItemRack.PinnedMenu, ItemRack.pinnedMenuDockedTo, "ItemRackPinnedMenu"),
		mouseFocus=ItemRack.GetTopMouseFocusNames(4),
		buttons={},
	}
	local blockers = {}
	if probe.dockingActive then blockers[#blockers+1] = "ButtonsDocking timer active" end
	if ItemRackSettings and ItemRackSettings.MenuOnShift == "ON" then blockers[#blockers+1] = "MenuOnShift=ON (requires Shift)" end
	if ItemRackSettings and ItemRackSettings.MenuOnRight == "ON" then blockers[#blockers+1] = "MenuOnRight=ON (hover disabled; right-click opens)" end

	for i=0,20 do
		if ItemRackUser and ItemRackUser.Buttons and ItemRackUser.Buttons[i] then
			local b = _G["ItemRackButton"..i]
			local bagsSnap = ItemRack.MenuSnapshots and ItemRack.MenuSnapshots[ItemRack.GetMenuSnapshotKey(i,nil)]
			local incSnap = ItemRack.MenuSnapshots and ItemRack.MenuSnapshots[ItemRack.GetMenuSnapshotKey(i,true)]
			local info = {
				slot=i,
				exists=b ~= nil,
				shown=b and ItemRack.MenuDiagnosticCall(b.IsShown, b) or false,
				visible=b and ItemRack.MenuDiagnosticCall(b.IsVisible, b) or false,
				mouseEnabled=b and ItemRack.MenuDiagnosticCall(b.IsMouseEnabled, b) or false,
				effectiveAlpha=b and ItemRack.MenuDiagnosticCall(b.GetEffectiveAlpha, b) or 0,
				scale=b and ItemRack.MenuDiagnosticCall(b.GetScale, b) or 1,
				strata=b and ItemRack.MenuDiagnosticCall(b.GetFrameStrata, b) or "<nil>",
				level=b and ItemRack.MenuDiagnosticCall(b.GetFrameLevel, b) or 0,
				bagsSnapshot=bagsSnap and ItemRack.MenuDiagnosticCounts(bagsSnap).items or 0,
				includedSnapshot=incSnap and ItemRack.MenuDiagnosticCounts(incSnap).items or 0,
			}
			probe.buttons[tostring(i)] = info
			if b and info.shown == true and info.visible == false then
				blockers[#blockers+1] = "ItemRackButton"..i.." shown=true but visible=false (parent hidden)"
			elseif b and type(info.effectiveAlpha) == "number" and info.effectiveAlpha <= 0 then
				blockers[#blockers+1] = "ItemRackButton"..i.." effectiveAlpha=0"
			end
		end
	end
	if probe.hoverMenu.exists and probe.hoverMenu.shown == true and probe.hoverMenu.visible == false then
		blockers[#blockers+1] = "ItemRackMenuFrame shown=true but visible=false (parent="..tostring(probe.hoverMenu.parent)..")"
	end
	if probe.hoverMenu.offscreen == true then
		blockers[#blockers+1] = "ItemRackMenuFrame offscreen"
	end
	if probe.pinnedMenu.exists and probe.pinnedMenu.shown == true and probe.pinnedMenu.visible == false then
		blockers[#blockers+1] = "ItemRackPinnedMenuFrame shown=true but visible=false (parent="..tostring(probe.pinnedMenu.parent)..")"
	end
	probe.blockers = blockers
	local state = ItemRack.MenuDiagnostics or { sequence=0,recent={},latest={} }
	ItemRack.MenuDiagnostics = state
	state.lastBreakoutProbe = probe
	if ItemRack.RecordButtonInput then
		ItemRack.RecordButtonInput("breakout_probe")
	end
	if printToChat and ItemRack.Print then
		ItemRack.Print("Breakout Probe: KeepMenuOpen="..tostring(probe.settings.keepMenuOpen)
			.." PinnedSlot="..tostring(probe.settings.pinnedSlot)
			.." MenuOnShift="..tostring(probe.settings.menuOnShift)
			.." MenuOnRight="..tostring(probe.settings.menuOnRight))
		ItemRack.Print("HoverMenu: shown="..tostring(probe.hoverMenu.shown).." vis="..tostring(probe.hoverMenu.visible)
			.." slot="..tostring(probe.hoverMenu.slot).." items="..tostring(probe.hoverMenu.menu and probe.hoverMenu.menu.items or 0)
			.." | PinnedMenu: shown="..tostring(probe.pinnedMenu.shown).." vis="..tostring(probe.pinnedMenu.visible)
			.." slot="..tostring(probe.pinnedMenu.slot))
		ItemRack.Print("MouseFocus="..(#probe.mouseFocus > 0 and table.concat(probe.mouseFocus,", ") or "<none>")
			.." | ActiveBlockers="..(#blockers > 0 and table.concat(blockers, "; ") or "none"))
		local recentGates = state.gateEvents or {}
		if #recentGates > 0 then
			local last = recentGates[#recentGates]
			ItemRack.Print("Last breakout gate: ["..tostring(last.stage).."] "..tostring(last.view)
				.." slot="..tostring(last.slot).." reason="..tostring(last.reason)
				..(last.detail and (" ("..tostring(last.detail)..")") or ""))
		end
	end
	return probe
end

function ItemRack.BeginMenuDiagnostic(slot,menuInclude,source)
	local state = ItemRack.MenuDiagnostics or { sequence=0,recent={},latest={} }
	ItemRack.MenuDiagnostics = state
	state.sequence = state.sequence+1
	local record = {
		sequence=state.sequence, time=ItemRack.MenuDiagnosticCall(GetTime),
		slot=slot, included=menuInclude and true or false, source=source,
		lockdown=ItemRack.MenuDiagnosticCall(InCombatLockdown),
		unitCombat=ItemRack.MenuDiagnosticCall(UnitAffectingCombat,"player"),
		internalCombat=ItemRack.MenuDiagnosticValue(ItemRack.inCombat),
		owner=ItemRack.MenuDiagnosticValue(ItemRack.menuDockedTo),
		allowHidden=ItemRack.MenuDiagnosticValue(ItemRackSettings.AllowHidden),
		hideTradables=ItemRack.MenuDiagnosticValue(ItemRackSettings.HideTradables),
		hideEquipped=ItemRack.MenuDiagnosticValue(ItemRackSettings.HideEquipped),
		customMenuIcons=ItemRack.MenuDiagnosticValue(ItemRackUser.CustomMenuIcons),
		stage="begin", completed=false, visited=0,missingIDs=0,missingMetadata=0,
		emptyBagSlots=0,unresolvedLinks=0,idProviderUnavailable=0,nonEquipment=0,
		slotMismatch=0,wearRejected=0,soulboundRejected=0,hiddenRejected=0,
		duplicates=0,accepted=0,bagSlots={},samples={},
	}
	local phase = record.lockdown==true and "combat" or
		((record.unitCombat==true or record.internalCombat==1 or record.internalCombat==true) and "transition" or "ooc")
	record.phase = phase
	state.latest[tostring(slot)..":"..(menuInclude and "included" or "bags")..":"..phase] = record
	state.recent[#state.recent+1] = record
	if #state.recent>24 then table.remove(state.recent,1) end
	return record
end

function ItemRack.MenuDiagnosticReject(record,reason,itemID,detail)
	if not record then return end
	record[reason] = (record[reason] or 0)+1
	if #record.samples>=6 then return end
	local value = ItemRack.MenuDiagnosticValue(itemID)
	local base = type(value)=="string" and string.match(value,"^%-?%d+") or value
	record.samples[#record.samples+1] = {
		reason=reason,bag=record.bag,position=record.position,item=base,
		detail=ItemRack.MenuDiagnosticValue(detail),
		tooltipLine=reason=="wearRejected" and record.tooltipLine or nil,
		tooltipText=reason=="wearRejected" and record.tooltipText or nil,
		tooltipRed=reason=="wearRejected" and record.tooltipRed or nil,
	}
end

function ItemRack.FinishMenuDiagnostic(record)
	if not record then return end
	record.result = ItemRack.MenuDiagnosticCounts(ItemRack.Menu)
	record.completed = true
	record.stage = "complete"
end

-- Keep only public mouse-routing evidence, never frame references or scripts.
-- Optional diagnostics must not interrupt the hover/click they are observing.
function ItemRack.RecordButtonInput(source,button,mouseButton)
	local ok = pcall(function()
		local state = ItemRack.ButtonInputDiagnostics or { sequence=0,recent={},clicks={} }
		ItemRack.ButtonInputDiagnostics = state
		state.sequence = state.sequence+1
		local record = { sequence=state.sequence,source=source,
			time=ItemRack.MenuDiagnosticCall(GetTime),mouseButton=mouseButton,
			alt=ItemRack.MenuDiagnosticCall(IsAltKeyDown),shift=ItemRack.MenuDiagnosticCall(IsShiftKeyDown),
			control=ItemRack.MenuDiagnosticCall(IsControlKeyDown),focus={},completed=false }
		state.recent[#state.recent+1] = record
		if #state.recent>16 then table.remove(state.recent,1) end
		if button then
			record.button = ItemRack.MenuDiagnosticCall(button.GetName,button)
			record.slot = ItemRack.MenuDiagnosticCall(button.GetID,button)
			if source=="preclick" then state.clicks[tostring(record.slot)] = record.sequence end
			if type(record.slot)=="number" and record.slot<20 and ItemRack.GetQueueContext then
				local context = ItemRack.GetQueueContext(record.slot)
				record.queueEnabled = ItemRack.MenuDiagnosticValue(context.enabled)
				record.queueOwner = ItemRack.MenuDiagnosticValue(context.owner)
				record.mirroredFrom = ItemRack.MenuDiagnosticValue(context.mirroredFrom)
			end
		end
		if GetCursorPosition then
			local cursorOK,x,y = pcall(GetCursorPosition)
			if cursorOK then record.x=ItemRack.MenuDiagnosticValue(x); record.y=ItemRack.MenuDiagnosticValue(y) end
		end
		local foci = {}
		if GetMouseFoci then foci=GetMouseFoci() or {}
		elseif GetMouseFocus then foci={GetMouseFocus()} end
		for i=1,math.min(#foci,8) do
			local frame = foci[i]
			local frameOK,description = pcall(function()
				local value = ItemRack.MenuDiagnosticValue(frame)
				if value=="<secret>" or value=="<inaccessible>" or value=="<unavailable>" then return {status=value} end
				if frame.IsForbidden and frame:IsForbidden() then return {forbidden=true} end
				local info = {name=ItemRack.MenuDiagnosticCall(frame.GetName,frame),
					shown=ItemRack.MenuDiagnosticCall(frame.IsShown,frame),
					mouseEnabled=ItemRack.MenuDiagnosticCall(frame.IsMouseEnabled,frame),
					alpha=ItemRack.MenuDiagnosticCall(frame.GetAlpha,frame),
					effectiveAlpha=ItemRack.MenuDiagnosticCall(frame.GetEffectiveAlpha,frame),parents={}}
				for depth=1,4 do
					if not frame.GetParent then break end
					frame = frame:GetParent()
					if not frame or (frame.IsForbidden and frame:IsForbidden()) then break end
					info.parents[#info.parents+1] = ItemRack.MenuDiagnosticCall(frame.GetName,frame)
				end
				return info
			end)
			record.focus[#record.focus+1] = frameOK and description or {status="<unavailable>"}
		end
		record.completed = true
	end)
	return ok
end

function ItemRack.GetMenuDiagnosticReport(fullDump)
	local state = ItemRack.MenuDiagnostics or { recent={},latest={} }
	local frame = ItemRackMenuFrame
	local parent = frame and frame.GetParent and frame:GetParent()
	local snapshots = {}
	for key,items in pairs(ItemRack.MenuSnapshots or {}) do
		snapshots[key] = ItemRack.MenuDiagnosticCounts(items)
	end
	local addons = {}
	local count = ItemRack.MenuDiagnosticCall(GetNumAddOns)
	if type(count)=="number" then
		for i=1,count do
			if ItemRack.MenuDiagnosticCall(IsAddOnLoaded,i)==true then
				local name = ItemRack.MenuDiagnosticCall(GetAddOnInfo,i)
				if type(name)=="string" and not string.match(name,"^Blizzard_") then
					addons[#addons+1] = name
					if #addons>=100 then break end
				end
			end
		end
	end
	local hoverInfo = ItemRack.CollectMenuFrameDiagnostics and ItemRack.CollectMenuFrameDiagnostics(frame, ItemRack.menuOpen, ItemRack.Menu, ItemRack.menuDockedTo, "ItemRackMenu")
	local pinnedInfo = ItemRack.CollectMenuFrameDiagnostics and ItemRack.CollectMenuFrameDiagnostics(ItemRackPinnedMenuFrame, ItemRack.pinnedMenuOpen, ItemRack.PinnedMenu, ItemRack.pinnedMenuDockedTo, "ItemRackPinnedMenu")
	local gateEvents = {}
	local storedGates = state.gateEvents or {}
	local firstGate = fullDump and 1 or math.max(1, #storedGates - 15)
	for i=firstGate,#storedGates do
		gateEvents[#gateEvents+1] = storedGates[i]
	end
	return {
		schema=1,clientVersion=wowver,clientBuild=wowbuild,interface=wowtoc,
		locale=ItemRack.MenuDiagnosticCall(GetLocale),
		durabilityPattern=ItemRack.MenuDiagnosticValue(ItemRack.DURABILITY_PATTERN),
		requiresPattern=ItemRack.MenuDiagnosticValue(ItemRack.REQUIRES_PATTERN),
		project=ItemRack.MenuDiagnosticValue(WOW_PROJECT_ID),
		lockdown=ItemRack.MenuDiagnosticCall(InCombatLockdown),
		unitCombat=ItemRack.MenuDiagnosticCall(UnitAffectingCombat,"player"),
		menuSlot=ItemRack.menuOpen,menu=ItemRack.MenuDiagnosticCounts(ItemRack.Menu),
		shown=frame and ItemRack.MenuDiagnosticCall(frame.IsShown,frame),
		protected=frame and ItemRack.MenuDiagnosticCall(frame.IsProtected,frame),
		parent=parent and ItemRack.MenuDiagnosticCall(parent.GetName,parent),
		parentProtected=parent and ItemRack.MenuDiagnosticCall(parent.IsProtected,parent),
		hoverMenu=hoverInfo,
		pinnedMenu=pinnedInfo,
		pinnedSlot=ItemRack.MenuDiagnosticValue(ItemRackUser and ItemRackUser.PinnedMenuSlot),
		keepMenuOpen=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.KeepMenuOpen),
		menuOnShift=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnShift),
		menuOnRight=ItemRack.MenuDiagnosticValue(ItemRackSettings and ItemRackSettings.MenuOnRight),
		dockingActive=ItemRack.IsTimerActive and (ItemRack.IsTimerActive("ButtonsDocking") and true or false) or false,
		customMenuIcons=ItemRackUser.CustomMenuIcons,customCharacterIcons=ItemRackUser.CustomCharacterIcons,
		providers={
			itemInfoNamespaced=C_Item and GetItemInfo==C_Item.GetItemInfo or false,
			itemInfoGlobalChanged=type(_G.GetItemInfo)=="function" and GetItemInfo~=_G.GetItemInfo or false,
			containerNamespaced=C_Container and GetContainerNumSlots==C_Container.GetContainerNumSlots or false,
			nativeCandidates=type(GetInventoryItemsForSlot)=="function",
		},
		snapshots=snapshots,snapshotRefresh=ItemRack.SnapshotRefreshStats,
		latest=state.latest,recent=state.recent,
		gateEvents=gateEvents,lastBreakoutProbe=state.lastBreakoutProbe,
		loadedAddons=addons,
		tooltipAnchorTrace=ItemRack.GetTooltipAnchorTraceReport and ItemRack.GetTooltipAnchorTraceReport(fullDump),
	}
end

function ItemRack.AddToMenu(itemID)
	if ItemRackSettings.AllowHidden=="OFF" or (IsAltKeyDown() or not ItemRack.IsHidden(itemID)) then
		table.insert(ItemRack.Menu,itemID)
	end
end

function ItemRack.GetMenuSnapshotKey(id,menuInclude)
	return tostring(id)..":"..(menuInclude and "included" or "bags")
end

function ItemRack.StoreMenuSnapshot(id,menuInclude,diagnostic)
	if type(id)~="number" or id<0 or id>=20 then return false end
	ItemRack.MenuSnapshots = ItemRack.MenuSnapshots or {}
	local key = ItemRack.GetMenuSnapshotKey(id,menuInclude)
	local previous = ItemRack.MenuSnapshots[key]
	local function countSnapshotItems(items)
		local total = 0
		for i=1,#(items or {}) do
			local item = items[i]
			if item~=0 and item~="MENU" then total = total+1 end
		end
		return total
	end
	if diagnostic then
		diagnostic.snapshotPrevious = ItemRack.MenuDiagnosticCounts(previous)
	end
	local snapshot = {}
	for i=1,#(ItemRack.Menu) do
		local item = ItemRack.Menu[i]
		if item~="MENU" then
			snapshot[#snapshot+1] = item
		end
	end
	local inCombatOrTransition = InCombatLockdown()
		or (UnitAffectingCombat and UnitAffectingCombat("player"))
		or ItemRack.inCombat
	if countSnapshotItems(previous) > 0 and countSnapshotItems(snapshot) == 0
	and inCombatOrTransition then
		if diagnostic then
			diagnostic.snapshotPreserved = true
			diagnostic.snapshotWritten = ItemRack.MenuDiagnosticCounts(previous)
		end
		return false
	end
	ItemRack.MenuSnapshots[key] = snapshot
	if diagnostic then diagnostic.snapshotWritten=ItemRack.MenuDiagnosticCounts(snapshot) end
	return true
end

function ItemRack.RestoreMenuSnapshot(id,menuInclude)
	local snapshots = ItemRack.MenuSnapshots
	local snapshot = snapshots and snapshots[ItemRack.GetMenuSnapshotKey(id,menuInclude)]
	if type(snapshot)~="table" then return false end
	for i=1,#snapshot do
		ItemRack.Menu[#ItemRack.Menu+1] = snapshot[i]
	end
	return true
end

function ItemRack.ShouldHideEquippedMenuItem(slotID,itemID,wornID)
	if not (ItemRackSettings and ItemRackSettings.HideEquipped=="ON") then
		return false
	end
	if not itemID or itemID==0 then
		return false
	end
	if wornID==nil then
		wornID = ItemRack.GetID(slotID)
	end
	if not wornID or wornID==0 then
		return false
	end
	return ItemRack.SameID(wornID,itemID) and true or false
end

function ItemRack.ConsiderMenuCandidate(id,bag,position,diagnostic)
	if diagnostic then
		diagnostic.visited=diagnostic.visited+1
		diagnostic.bag,diagnostic.position=bag,position
		diagnostic.stage="item_link"
	end
	local itemID = ItemRack.GetID(bag,position)
	if diagnostic then
		diagnostic.stage="item_metadata"
		diagnostic.tooltipLine,diagnostic.tooltipText,diagnostic.tooltipRed=nil,nil,nil
		if ItemRack.MenuDiagnosticValue(itemID)==0 then
			diagnostic.missingIDs=diagnostic.missingIDs+1
			-- Distinguish a genuinely empty bag slot from an occupied slot whose
			-- link could not be resolved. This extra read is evidence only.
			local numericID = ItemRack.MenuDiagnosticCall(GetContainerItemID,bag,position)
			if type(numericID)=="number" and numericID>0 then
				ItemRack.MenuDiagnosticReject(diagnostic,"unresolvedLinks",numericID)
			elseif numericID=="<nil>" or numericID==0 then
				diagnostic.emptyBagSlots=diagnostic.emptyBagSlots+1
			else diagnostic.idProviderUnavailable=diagnostic.idProviderUnavailable+1 end
		end
	end
	local itemName,itemTexture,equipSlot = ItemRack.GetInfoByID(itemID)
	if diagnostic then
		diagnostic.equipType=ItemRack.MenuDiagnosticValue(equipSlot)
		diagnostic.stage="slot_match"
		if ItemRack.MenuDiagnosticValue(itemID)~=0 and diagnostic.equipType=="<nil>" then
			ItemRack.MenuDiagnosticReject(diagnostic,"missingMetadata",itemID)
		elseif diagnostic.equipType=="" then
			diagnostic.nonEquipment=diagnostic.nonEquipment+1
		end
	end
	if not ItemRack.SlotInfo[id][equipSlot] then
		if diagnostic then diagnostic.slotMismatch=diagnostic.slotMismatch+1 end
		return
	end
	if diagnostic then diagnostic.stage="wearability"; diagnostic.wearReason=nil end
	if not ItemRack.PlayerCanWear(id,bag,position,diagnostic) then
		ItemRack.MenuDiagnosticReject(diagnostic,"wearRejected",itemID,diagnostic and diagnostic.wearReason)
		return
	end
	if diagnostic then diagnostic.stage="soulbound_filter" end
	if ItemRackSettings.HideTradables~="OFF" and not ItemRack.IsSoulbound(bag,position) then
		ItemRack.MenuDiagnosticReject(diagnostic,"soulboundRejected",itemID)
		return
	end
	if diagnostic then diagnostic.stage="equipped_filter" end
	if ItemRack.ShouldHideEquippedMenuItem and ItemRack.ShouldHideEquippedMenuItem(id,itemID) then
		ItemRack.MenuDiagnosticReject(diagnostic,"equippedRejected",itemID)
		return
	end
	if id==0 and ItemRack.AlreadyInMenu(itemID) then
		if diagnostic then diagnostic.duplicates=diagnostic.duplicates+1 end
		return
	end
	local before = #(ItemRack.Menu)
	if diagnostic then diagnostic.stage="hidden_filter" end
	ItemRack.AddToMenu(itemID)
	if diagnostic then
		if #(ItemRack.Menu)>before then diagnostic.accepted=diagnostic.accepted+1
		else ItemRack.MenuDiagnosticReject(diagnostic,"hiddenRejected",itemID) end
	end
end

function ItemRack.DiscoverEquipmentMenuItems(id,menuInclude,diagnostic)
	local itemID,itemName,equipSlot,itemTexture
	if menuInclude then
		itemID = ItemRack.GetID(id)
		if itemID~=0 then
			ItemRack.AddToMenu(itemID)
		end
		if ItemRack.SlotInfo[id].other then
			itemID = ItemRack.GetID(ItemRack.SlotInfo[id].other)
			if itemID~=0 then
				ItemRack.AddToMenu(itemID)
			end
		end
	end
	for i=0,4 do
		if diagnostic then diagnostic.stage="bag_slots"; diagnostic.bag=i end
		local slots = GetContainerNumSlots(i)
		if diagnostic then diagnostic.bagSlots[i]=ItemRack.MenuDiagnosticValue(slots) end
		for j=1,slots do
			ItemRack.ConsiderMenuCandidate(id,i,j,diagnostic)
		end
	end
	if ItemRack.BankOpen then
		for _,i in pairs(ItemRack.BankSlots) do
			if diagnostic then diagnostic.stage="bag_slots"; diagnostic.bag=i end
			local slots = GetContainerNumSlots(i)
			if diagnostic then diagnostic.bagSlots[i]=ItemRack.MenuDiagnosticValue(slots) end
			for j=1,slots do
				ItemRack.ConsiderMenuCandidate(id,i,j,diagnostic)
			end
		end
	elseif ItemRack.GetID(id)~=0 and ItemRackSettings.AllowEmpty=="ON" then
		table.insert(ItemRack.Menu,0)
	end
end

ItemRack.SnapshotSkipReasons = {
	combat_entry_refresh = true,
	combat_exit_refresh = true,
	inventory_refresh = true,
}
ItemRack.SnapshotMaxAge = 600
ItemRack.SnapshotRefreshStats = {
	refreshed = 0,
	skipped = 0,
	lastReason = nil,
	lastSkippedReason = nil,
	lastDurationMs = 0,
}

function ItemRack.MenuSnapshotInputs()
	local getNumSlots = GetContainerNumSlots or (C_Container and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
	local hideTradables = ItemRackSettings and ItemRackSettings.HideTradables or nil
	local allowHidden = ItemRackSettings and ItemRackSettings.AllowHidden or nil
	local checkBound = hideTradables ~= nil and hideTradables ~= "OFF"
	local cInfo = checkBound and C_Container and type(C_Container.GetContainerItemInfo) == "function"
		and C_Container.GetContainerItemInfo or nil
	local legacyInfo = checkBound and not cInfo and (GetContainerItemInfo or _G.GetContainerItemInfo) or nil

	local hidden = {}
	local hiddenCount = 0
	for k, v in pairs((ItemRackUser and ItemRackUser.Hidden) or {}) do
		if v then
			hidden[k] = v
			hiddenCount = hiddenCount + 1
		end
	end

	local worn = {}
	for slot = 0, 19 do
		worn[slot] = ItemRack.GetID(slot)
	end

	local bagSlots = {}
	local bags = {}
	local bagBound = checkBound and {} or nil
	for b = 0, 4 do
		local count = (type(getNumSlots) == "function" and getNumSlots(b)) or 0
		bagSlots[b] = count
		local row = {}
		bags[b] = row
		local boundRow = bagBound and {} or nil
		if bagBound then bagBound[b] = boundRow end
		for j = 1, count do
			local id = ItemRack.GetID(b, j)
			row[j] = id
			if boundRow and id ~= 0 then
				if cInfo then
					local ok, info = pcall(cInfo, b, j)
					boundRow[j] = (ok and type(info) == "table" and info.isBound == true) and true or false
				elseif type(legacyInfo) == "function" then
					local ok, _, _, _, _, _, _, _, _, _, _, isBound = pcall(legacyInfo, b, j)
					boundRow[j] = (ok and isBound == true) and true or false
				else
					boundRow[j] = false
				end
			end
		end
	end

	local now = GetTime and select(2, pcall(GetTime))
	return {
		capturedAt = type(now) == "number" and now or nil,
		bankOpen = ItemRack.BankOpen and true or false,
		allowEmpty = ItemRackSettings and ItemRackSettings.AllowEmpty or nil,
		allowHidden = allowHidden,
		hideTradables = hideTradables,
		hideEquipped = ItemRackSettings and ItemRackSettings.HideEquipped or nil,
		altDown = (allowHidden == "ON" and IsAltKeyDown and select(2, pcall(IsAltKeyDown))) and true or false,
		canWearOffHand = ItemRack.CanWearOneHandOffHand and true or false,
		level = (UnitLevel and select(2, pcall(UnitLevel, "player"))) or 0,
		skillLines = (GetNumSkillLines and select(2, pcall(GetNumSkillLines))) or 0,
		hidden = hidden,
		hiddenCount = hiddenCount,
		worn = worn,
		bagSlots = bagSlots,
		bags = bags,
		bagBound = bagBound,
	}
end

function ItemRack.SameMenuSnapshotInputs(prev, curr)
	if type(prev) ~= "table" or type(curr) ~= "table" then return false end
	if prev.bankOpen ~= curr.bankOpen
	or prev.allowEmpty ~= curr.allowEmpty
	or prev.allowHidden ~= curr.allowHidden
	or prev.hideTradables ~= curr.hideTradables
	or prev.hideEquipped ~= curr.hideEquipped
	or prev.altDown ~= curr.altDown
	or prev.canWearOffHand ~= curr.canWearOffHand
	or prev.level ~= curr.level
	or prev.skillLines ~= curr.skillLines
	or prev.hiddenCount ~= curr.hiddenCount then
		return false
	end
	for k, v in pairs(curr.hidden) do
		if prev.hidden[k] ~= v then return false end
	end
	for slot = 0, 19 do
		if prev.worn[slot] ~= curr.worn[slot] then return false end
	end
	local checkBound = curr.bagBound ~= nil
	if (prev.bagBound ~= nil) ~= checkBound then return false end
	for b = 0, 4 do
		local count = curr.bagSlots[b] or 0
		if (prev.bagSlots[b] or 0) ~= count then return false end
		local prevRow = prev.bags[b]
		local currRow = curr.bags[b]
		if not prevRow or not currRow then return false end
		for j = 1, count do
			if prevRow[j] ~= currRow[j] then return false end
		end
		if checkBound then
			local prevBound = prev.bagBound[b]
			local currBound = curr.bagBound[b]
			if not prevBound or not currBound then return false end
			for j = 1, count do
				if prevBound[j] ~= currBound[j] then return false end
			end
		end
	end
	return true
end

function ItemRack.RefreshMenuSnapshotsBatch(slotsToRefresh, reason, precomputedInputs)
	local orderedSlots = {}
	for id in pairs(slotsToRefresh) do
		orderedSlots[#orderedSlots + 1] = id
	end
	if #orderedSlots == 0 then return true end
	table.sort(orderedSlots)

	local getNumSlots = GetContainerNumSlots or (C_Container and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
	local getItemID = GetContainerItemID or (C_Container and C_Container.GetContainerItemID) or _G.GetContainerItemID
	local allowHiddenOff = (ItemRackSettings.AllowHidden == "OFF")
	local altDown = (not allowHiddenOff and IsAltKeyDown and IsAltKeyDown()) and true or false
	local hideTradablesActive = (ItemRackSettings.HideTradables ~= "OFF")
	local hideEquippedActive = (ItemRackSettings.HideEquipped == "ON")

	local function isAllowedByHidden(itemID)
		return allowHiddenOff or altDown or not ItemRack.IsHidden(itemID)
	end

	local wornBySlot = {}
	local function getWorn(slot)
		local cached = wornBySlot[slot]
		if cached == nil then
			if precomputedInputs and precomputedInputs.worn and precomputedInputs.worn[slot] ~= nil then
				cached = precomputedInputs.worn[slot]
			else
				cached = ItemRack.GetID(slot)
			end
			wornBySlot[slot] = cached
		end
		return cached
	end

	local menusBags, menusInc = {}, {}
	local diagsBags, diagsInc = {}, {}
	for _, id in ipairs(orderedSlots) do
		diagsBags[id] = ItemRack.BeginMenuDiagnostic and ItemRack.BeginMenuDiagnostic(id, false, reason or "snapshot_refresh")
		diagsInc[id] = ItemRack.BeginMenuDiagnostic and ItemRack.BeginMenuDiagnostic(id, true, reason or "snapshot_refresh")
		menusBags[id] = {}
		local inc = {}
		menusInc[id] = inc
		local wornID = getWorn(id)
		if wornID ~= 0 and isAllowedByHidden(wornID) then
			inc[#inc + 1] = wornID
		end
		local slotInfo = ItemRack.SlotInfo[id]
		if slotInfo and slotInfo.other then
			local otherID = getWorn(slotInfo.other)
			if otherID ~= 0 and isAllowedByHidden(otherID) then
				inc[#inc + 1] = otherID
			end
		end
	end

	local function applyBaseCandidateDiag(d, bag, pos, diagItemVal, unresolvedNum, isEmptySlot, providerUnavailable, diagEquipVal, itemID, isMissingMeta, isNonEquip)
		if not d then return end
		d.visited = d.visited + 1
		d.bag, d.position = bag, pos
		d.tooltipLine, d.tooltipText, d.tooltipRed = nil, nil, nil
		if diagItemVal == 0 then
			d.missingIDs = d.missingIDs + 1
			if unresolvedNum then
				ItemRack.MenuDiagnosticReject(d, "unresolvedLinks", unresolvedNum)
			elseif isEmptySlot then
				d.emptyBagSlots = d.emptyBagSlots + 1
			elseif providerUnavailable then
				d.idProviderUnavailable = d.idProviderUnavailable + 1
			end
		end
		d.equipType = diagEquipVal
		d.stage = "slot_match"
		if isMissingMeta then
			ItemRack.MenuDiagnosticReject(d, "missingMetadata", itemID)
		elseif isNonEquip then
			d.nonEquipment = d.nonEquipment + 1
		end
	end

	local function applyMatchedCandidate(id, menu, d, itemID, slotCanWear, wearProbe, slotWearReason, isSoulbound, hiddenOK)
		if d then
			d.stage = "wearability"
			d.tooltipLine = wearProbe.tooltipLine
			d.tooltipText = wearProbe.tooltipText
			d.tooltipRed = wearProbe.tooltipRed
			d.wearReason = slotWearReason
		end
		if not slotCanWear then
			ItemRack.MenuDiagnosticReject(d, "wearRejected", itemID, slotWearReason)
			return
		end
		if d then d.stage = "soulbound_filter" end
		if hideTradablesActive and not isSoulbound then
			ItemRack.MenuDiagnosticReject(d, "soulboundRejected", itemID)
			return
		end
		if d then d.stage = "equipped_filter" end
		if hideEquippedActive and ItemRack.ShouldHideEquippedMenuItem and ItemRack.ShouldHideEquippedMenuItem(id, itemID, getWorn(id)) then
			ItemRack.MenuDiagnosticReject(d, "equippedRejected", itemID)
			return
		end
		if id == 0 then
			for k = 1, #menu do
				if menu[k] == itemID then
					if d then d.duplicates = d.duplicates + 1 end
					return
				end
			end
		end
		if d then d.stage = "hidden_filter" end
		if hiddenOK then
			menu[#menu + 1] = itemID
			if d then d.accepted = d.accepted + 1 end
		else
			ItemRack.MenuDiagnosticReject(d, "hiddenRejected", itemID)
		end
	end

	local matchedSlots = {}
	local function scanContainer(bag, usePrecomputed)
		for _, id in ipairs(orderedSlots) do
			local db, di = diagsBags[id], diagsInc[id]
			if db then db.stage = "bag_slots"; db.bag = bag end
			if di then di.stage = "bag_slots"; di.bag = bag end
		end
		local slots
		if usePrecomputed and precomputedInputs and precomputedInputs.bagSlots and precomputedInputs.bagSlots[bag] ~= nil then
			slots = precomputedInputs.bagSlots[bag]
		else
			slots = getNumSlots(bag)
		end
		local diagSlotsVal = ItemRack.MenuDiagnosticValue(slots)
		for _, id in ipairs(orderedSlots) do
			local db, di = diagsBags[id], diagsInc[id]
			if db then db.bagSlots[bag] = diagSlotsVal end
			if di then di.bagSlots[bag] = diagSlotsVal end
		end
		local preBagRow = usePrecomputed and precomputedInputs and precomputedInputs.bags and precomputedInputs.bags[bag] or nil
		for pos = 1, (slots or 0) do
			for _, id in ipairs(orderedSlots) do
				local db, di = diagsBags[id], diagsInc[id]
				if db then db.bag, db.position = bag, pos; db.stage = "item_link" end
				if di then di.bag, di.position = bag, pos; di.stage = "item_link" end
			end
			local itemID
			if preBagRow and preBagRow[pos] ~= nil then
				itemID = preBagRow[pos]
			else
				itemID = ItemRack.GetID(bag, pos)
			end
			local diagItemVal = ItemRack.MenuDiagnosticValue(itemID)
			local unresolvedNum, isEmptySlot, providerUnavailable = nil, false, false
			if diagItemVal == 0 then
				local numericID = ItemRack.MenuDiagnosticCall(getItemID, bag, pos)
				if type(numericID) == "number" and numericID > 0 then
					unresolvedNum = numericID
				elseif numericID == "<nil>" or numericID == 0 then
					isEmptySlot = true
				else
					providerUnavailable = true
				end
			end
			for _, id in ipairs(orderedSlots) do
				local db, di = diagsBags[id], diagsInc[id]
				if db then db.stage = "item_metadata" end
				if di then di.stage = "item_metadata" end
			end
			local _, _, equipSlot = ItemRack.GetInfoByID(itemID)
			local diagEquipVal = ItemRack.MenuDiagnosticValue(equipSlot)
			local isMissingMeta = (diagItemVal ~= 0 and diagEquipVal == "<nil>")
			local isNonEquip = (diagEquipVal == "")

			local matchCount = 0
			for _, id in ipairs(orderedSlots) do
				local db, di = diagsBags[id], diagsInc[id]
				applyBaseCandidateDiag(db, bag, pos, diagItemVal, unresolvedNum, isEmptySlot, providerUnavailable, diagEquipVal, itemID, isMissingMeta, isNonEquip)
				applyBaseCandidateDiag(di, bag, pos, diagItemVal, unresolvedNum, isEmptySlot, providerUnavailable, diagEquipVal, itemID, isMissingMeta, isNonEquip)
				local slotInfo = ItemRack.SlotInfo[id]
				if slotInfo and slotInfo[equipSlot] then
					matchCount = matchCount + 1
					matchedSlots[matchCount] = id
				else
					if db then db.slotMismatch = db.slotMismatch + 1 end
					if di then di.slotMismatch = di.slotMismatch + 1 end
				end
			end

			if matchCount > 0 then
				local probeSlot = matchedSlots[1]
				if matchCount > 1 then
					for m = 1, matchCount do
						if matchedSlots[m] ~= 17 then
							probeSlot = matchedSlots[m]
							break
						end
					end
				end
				local wearProbe = { stage = "wearability" }
				local baseCanWear = ItemRack.PlayerCanWear(probeSlot, bag, pos, wearProbe)
				local isSoulbound = nil
				if baseCanWear and hideTradablesActive then
					isSoulbound = ItemRack.IsSoulbound(bag, pos)
				end
				local hiddenOK = baseCanWear and isAllowedByHidden(itemID) or false
				for m = 1, matchCount do
					local id = matchedSlots[m]
					local slotCanWear = baseCanWear
					local slotWearReason = wearProbe.wearReason
					if slotCanWear and id == 17 and probeSlot ~= 17
					and (equipSlot == "INVTYPE_WEAPON" or equipSlot == "INVTYPE_WEAPONOFFHAND")
					and not ItemRack.CanWearOneHandOffHand then
						slotCanWear = nil
						slotWearReason = "offhand_capability"
					end
					applyMatchedCandidate(id, menusBags[id], diagsBags[id], itemID, slotCanWear, wearProbe, slotWearReason, isSoulbound, hiddenOK)
					applyMatchedCandidate(id, menusInc[id], diagsInc[id], itemID, slotCanWear, wearProbe, slotWearReason, isSoulbound, hiddenOK)
				end
			end
		end
	end

	for b = 0, 4 do
		scanContainer(b, true)
	end
	if ItemRack.BankOpen then
		for _, b in pairs(ItemRack.BankSlots or {}) do
			scanContainer(b, false)
		end
	elseif ItemRackSettings.AllowEmpty == "ON" then
		for _, id in ipairs(orderedSlots) do
			if getWorn(id) ~= 0 then
				table.insert(menusBags[id], 0)
				table.insert(menusInc[id], 0)
			end
		end
	end

	local allStored = true
	for _, id in ipairs(orderedSlots) do
		ItemRack.Menu = menusBags[id]
		if not ItemRack.StoreMenuSnapshot(id, false, diagsBags[id]) then
			allStored = false
		end
		if diagsBags[id] and ItemRack.FinishMenuDiagnostic then
			ItemRack.FinishMenuDiagnostic(diagsBags[id])
		end
		ItemRack.Menu = menusInc[id]
		if not ItemRack.StoreMenuSnapshot(id, true, diagsInc[id]) then
			allStored = false
		end
		if diagsInc[id] and ItemRack.FinishMenuDiagnostic then
			ItemRack.FinishMenuDiagnostic(diagsInc[id])
		end
	end
	return allStored
end

function ItemRack.RefreshQuickAccessMenuSnapshots(onlySlot,reason)
	if not ItemRack.IsForever() or InCombatLockdown() then return false end
	local started = debugprofilestop and debugprofilestop()
	local stats = ItemRack.SnapshotRefreshStats
	if not stats then
		stats = { refreshed = 0, skipped = 0, lastReason = nil, lastSkippedReason = nil, lastDurationMs = 0 }
		ItemRack.SnapshotRefreshStats = stats
	end
	local activeMenu = ItemRack.Menu
	local slotsToRefresh = {}
	if onlySlot then
		slotsToRefresh[onlySlot] = true
		ItemRack.SnapshotInputsState = nil
	else
		for id in pairs(ItemRackUser.Buttons or {}) do
			if id<20 then
				slotsToRefresh[id] = true
			end
		end
		-- Always ensure weapon and trinket slots have fresh snapshots for combat breakouts,
		-- even when the player has no buttons placed on the quick-access bar.
		for _, slot in ipairs({13, 14, 16, 17, 18}) do
			slotsToRefresh[slot] = true
		end
	end

	local inputsOk, currentInputs = false, nil
	if not onlySlot and ItemRack.MenuSnapshotInputs and ItemRack.SameMenuSnapshotInputs then
		inputsOk, currentInputs = pcall(ItemRack.MenuSnapshotInputs)
		if inputsOk and currentInputs and not ItemRack.BankOpen and ItemRack.SnapshotInputsState and reason then
			local skipReasons = ItemRack.SnapshotSkipReasons
			local reasonEligible = skipReasons and skipReasons[reason]
				or reason == "combat_entry_refresh"
				or reason == "combat_exit_refresh"
				or reason == "inventory_refresh"
			local maxAge = ItemRack.SnapshotMaxAge or 600
			local ageFresh = true
			if currentInputs.capturedAt and ItemRack.SnapshotInputsState.capturedAt then
				ageFresh = (currentInputs.capturedAt - ItemRack.SnapshotInputsState.capturedAt) < maxAge
			end
			if reasonEligible and ageFresh then
				local snapshots = ItemRack.MenuSnapshots
				local allHaveSnapshots = snapshots ~= nil
				if allHaveSnapshots then
					for id in pairs(slotsToRefresh) do
						if type(snapshots[ItemRack.GetMenuSnapshotKey(id, false)]) ~= "table"
						or type(snapshots[ItemRack.GetMenuSnapshotKey(id, true)]) ~= "table" then
							allHaveSnapshots = false
							break
						end
					end
				end
				if allHaveSnapshots and ItemRack.SameMenuSnapshotInputs(ItemRack.SnapshotInputsState, currentInputs) then
					stats.skipped = (stats.skipped or 0) + 1
					stats.lastSkippedReason = reason
					stats.lastDurationMs = started and math.max((debugprofilestop() - started), 0) or 0
					return true
				end
			end
		end
	end

	local allStored = true
	local ok, err = pcall(function()
		if ItemRack.RefreshMenuSnapshotsBatch then
			allStored = ItemRack.RefreshMenuSnapshotsBatch(slotsToRefresh, reason, inputsOk and currentInputs or nil)
		else
			for id in pairs(slotsToRefresh) do
				for _, includeWorn in ipairs({false, true}) do
					local diagnostic = ItemRack.BeginMenuDiagnostic and ItemRack.BeginMenuDiagnostic(id,includeWorn,reason or "snapshot_refresh")
					ItemRack.Menu = {}
					ItemRack.DiscoverEquipmentMenuItems(id,includeWorn,diagnostic)
					if not ItemRack.StoreMenuSnapshot(id,includeWorn,diagnostic) then
						allStored = false
					end
					if diagnostic then ItemRack.FinishMenuDiagnostic(diagnostic) end
				end
			end
		end
	end)
	ItemRack.Menu = activeMenu
	if not ok then error(err, 0) end
	stats.refreshed = (stats.refreshed or 0) + 1
	stats.lastReason = reason or "snapshot_refresh"
	stats.lastDurationMs = started and math.max((debugprofilestop() - started), 0) or 0
	if not onlySlot and not ItemRack.BankOpen and inputsOk and currentInputs and allStored ~= false then
		ItemRack.SnapshotInputsState = currentInputs
	elseif not allStored then
		ItemRack.SnapshotInputsState = nil
	end
	return true
end

-- builds a popout menu for slots or set button
-- id = 0-19 for inventory slots, or 20 for set, or nil for last defined slot/set menu (ItemRack.menuOpen)
-- before calling ItemRack.BuildMenu, you should call ItemRack.DockWindows
-- if menuInclude, then also include the worn item(s) in the menu
function ItemRack.BuildMenu(id,menuInclude,masqueGroup,viewKey)
	local isPinned = (viewKey == "pinned")
	local menuFrame = isPinned and ItemRackPinnedMenuFrame or ItemRackMenuFrame
	if not menuFrame then return end
	local prefix = isPinned and "ItemRackPinnedMenu" or "ItemRackMenu"
	if isPinned then
		if id then
			ItemRack.pinnedMenuOpen = id
			ItemRack.pinnedMenuInclude = menuInclude
			ItemRack.pinnedMenuMasqueGroup = masqueGroup
		else
			id = ItemRack.pinnedMenuOpen
			menuInclude = ItemRack.pinnedMenuInclude
			masqueGroup = ItemRack.pinnedMenuMasqueGroup
		end
	else
		if id then
			ItemRack.menuOpen = id
			ItemRack.menuInclude = menuInclude
			ItemRack.menuMasqueGroup = masqueGroup
		else
			id = ItemRack.menuOpen
			menuInclude = ItemRack.menuInclude
			masqueGroup = ItemRack.menuMasqueGroup
		end
	end
	if not id then return end

	local inCombat = InCombatLockdown()
	local diagnostic = ItemRack.BeginMenuDiagnostic and ItemRack.BeginMenuDiagnostic(id,menuInclude,isPinned and "build_pinned" or "build")
	ItemRack.Debug("UI", "BuildMenu called. id:", id, "InCombat:", inCombat, "view:", isPinned and "pinned" or "hover")

	local menuMovable = isPinned and ItemRack.pinnedMenuMovable or ItemRack.menuMovable
	local menuDockedTo = isPinned and ItemRack.pinnedMenuDockedTo or ItemRack.menuDockedTo
	local menuOrient = isPinned and ItemRack.pinnedMenuOrient or ItemRack.menuOrient
	local menuDock = isPinned and ItemRack.pinnedMenuDock or ItemRack.menuDock
	local currentDock = isPinned and ItemRack.pinnedCurrentDock or ItemRack.currentDock
	local dockInfo = ItemRack.DockInfo[currentDock] or ItemRack.DockInfo[ItemRack.currentDock]

	local showButtonMenu = (not isPinned) and (ItemRackButtonMenu and menuMovable) and (IsAltKeyDown() or ItemRackUser.Locked=="OFF")

	local savedHoverMenu = ItemRack.Menu
	local targetItems = isPinned and (ItemRack.PinnedMenu or {}) or ItemRack.Menu
	if isPinned then
		ItemRack.PinnedMenu = targetItems
		ItemRack.Menu = targetItems
	end

	local ok, err = pcall(function()
		for i in pairs(targetItems) do
			targetItems[i] = nil
		end

		local restoredCombatSnapshot = id<20 and inCombat and ItemRack.IsForever()
		and ItemRack.RestoreMenuSnapshot(id,menuInclude)
		if restoredCombatSnapshot then
			if diagnostic then diagnostic.restoredSnapshot=true end
			ItemRack.Debug("UI", "BuildMenu restored Forever combat snapshot. id:", id, "items:", #(targetItems))
		elseif id<20 then
			if diagnostic then diagnostic.restoredSnapshot=false end
			ItemRack.DiscoverEquipmentMenuItems(id,menuInclude,diagnostic)
			if not inCombat then
				ItemRack.StoreMenuSnapshot(id,menuInclude,diagnostic)
			end
		else
			for i in pairs(ItemRackUser.Sets) do
				if not string.match(i,"^~") then --do not list internal sets, prefixed with ~
					ItemRack.AddToMenu(i)
				end
			end
			table.sort(targetItems)
		end
		if showButtonMenu then
			table.insert(targetItems,"MENU")
		end
		if diagnostic then
			diagnostic.result=ItemRack.MenuDiagnosticCounts(targetItems)
			diagnostic.stage="render"
		end

		if #(targetItems)<1 then
			menuFrame:Hide()
			if ItemRack.RecordBreakoutEvent then
				local detail = diagnostic and string.format("visited=%d wear=%d hidden=%d sb=%d",
					diagnostic.visited or 0, diagnostic.wearRejected or 0, diagnostic.hiddenRejected or 0, diagnostic.soulboundRejected or 0) or nil
				ItemRack.RecordBreakoutEvent("render", isPinned and "pinned" or "hover", id, "empty_items_hidden", detail)
			end
		else
			-- display outward from docking point
			local col,row,xpos,ypos = 0,0,dockInfo.xstart,dockInfo.ystart
			local menuCount = #(targetItems)
			local max_cols, button, icon
			local isCharSheet = (masqueGroup == 3) or (menuDockedTo and string.find(menuDockedTo, "^Character"))
			local isPrimaryX = (menuOrient == "VERTICAL" or menuOrient == "HORIZONTAL_ROW")
			if isCharSheet then
				if ItemRackUser.CharMenuWrap=="ON" then
					max_cols = math.floor(tonumber(ItemRackUser.CharMenuWrapValue) or 3)
				else
					-- Dynamic wrap based on count to keep popups compact but manageable
					if menuCount > 24 then
						max_cols = 6
					elseif menuCount > 12 then
						max_cols = 4
					elseif menuCount > 8 then
						max_cols = 3
					elseif menuCount > 4 then
						max_cols = 2
					else
						max_cols = 1
					end
				end
			else
				if ItemRackUser.SetMenuWrap=="ON" then
					max_cols = math.floor(tonumber(ItemRackUser.SetMenuWrapValue) or 3)
				elseif menuOrient == "HORIZONTAL_ROW" or menuOrient == "VERTICAL_COL" then
					-- When an explicit Breakout Side + Direction flow is active and wrapping is OFF,
					-- grow along the chosen primary direction before wrapping outward.
					if menuCount > 24 then
						max_cols = math.ceil(menuCount / 6)
					elseif menuCount > 12 then
						max_cols = math.ceil(menuCount / 4)
					elseif menuCount > 8 then
						max_cols = math.ceil(menuCount / 3)
					elseif menuCount > 4 then
						max_cols = math.ceil(menuCount / 2)
					else
						max_cols = menuCount
					end
				else
					-- Dynamic wrap based on count to keep popups compact but manageable
					if menuCount > 24 then
						max_cols = 6
					elseif menuCount > 12 then
						max_cols = 4
					elseif menuCount > 8 then
						max_cols = 3
					elseif menuCount > 4 then
						max_cols = 2
					else
						max_cols = 1
					end
				end
			end

			-- Set menus retain their existing spacing; item breakouts have their own control.
			local stride = 36 + (id < 20 and math.max(0,math.min(24,tonumber(ItemRackUser.BreakoutSpacing) or 4)) or 4)
			local menuScale = menuFrame:GetEffectiveScale()
			local screenHeight = GetScreenHeight() * UIParent:GetEffectiveScale() / menuScale
			local availableRows = math.max(1,math.floor((screenHeight - 80) / stride))
			max_cols = math.max(1,max_cols)
			if not isPrimaryX then
				-- Primary Y growth: max_cols is the HEIGHT in buttons
				if (max_cols * stride + stride) > screenHeight then
					max_cols = availableRows
				end
			else
				-- Primary X growth: height grows with wrapped rows (menuCount / max_cols)
				local rows = math.ceil(menuCount / max_cols)
				if (rows * stride + stride) > screenHeight then
					max_cols = math.ceil(menuCount / availableRows)
				end
			end

			for i=1,#(targetItems) do
				if diagnostic then diagnostic.renderRow=i end
				button = ItemRack.CreateMenuButton(i,targetItems[i],viewKey) or (not isPinned and ItemRackButtonMenu or nil)
				if button then
					button:SetPoint("TOPLEFT",menuFrame,menuDock,xpos,ypos)
					button:SetFrameLevel(menuFrame:GetFrameLevel()+1)

					if ItemRack.MasqueGroups then
						for _, group in pairs(ItemRack.MasqueGroups) do
							group:RemoveButton(button)
						end

						if ItemRack.MasqueGroups[masqueGroup] then
							local name = button:GetName()
							ItemRack.MasqueGroups[masqueGroup]:AddButton(button,{
								Icon = _G[name.."Icon"],
								Cooldown = _G[name.."Cooldown"],
								Count = _G[name.."Count"],
								HotKey = _G[name.."HotKey"],
							})
						end
					end
					button:Show()
				end

				if isPrimaryX then
					xpos = xpos + dockInfo.xdir*stride
					col = col + 1
					if col>=max_cols then
						xpos = dockInfo.xstart
						col = 0
						ypos = ypos + dockInfo.ydir*stride
						row = row + 1
					end
				else
					ypos = ypos + dockInfo.ydir*stride
					col = col + 1
					if col>=max_cols then
						ypos = dockInfo.ystart
						col = 0
						xpos = xpos + dockInfo.xdir*stride
						row = row + 1
					end
				end
				icon = _G[prefix..i.."Icon"]
				if icon then
					icon:SetDesaturated(false)
					if IsAltKeyDown() and ItemRackSettings.AllowHidden=="ON" and ItemRack.IsHidden(targetItems[i]) then
						icon:SetDesaturated(true)
					end
				end
			end
			if showButtonMenu then
				table.remove(targetItems)
			elseif not isPinned and ItemRackButtonMenu then
				ItemRackButtonMenu:Hide()
			end
			local i = #(targetItems)+1
			while _G[prefix..i] do
				_G[prefix..i]:Hide()
				i=i+1
			end

			if col==0 then
				row = row-1
			end

			local usedCols = (row == 0 and col > 0) and col or max_cols
			if isPrimaryX then
				menuFrame:SetWidth(12+(usedCols*stride))
				menuFrame:SetHeight(12+((row+1)*stride))
			else
				menuFrame:SetWidth(12+((row+1)*stride))
				menuFrame:SetHeight(12+(usedCols*stride))
			end

			if not isPinned then
				ItemRack.StartTimer("MenuMouseover")
			end
			menuFrame:Show()
			if diagnostic then diagnostic.stage="cooldowns" end
			ItemRack.UpdateMenuCooldowns(viewKey)
			if diagnostic then diagnostic.stage="row_overlays" end
			local count
			local border
			for i=1,#(targetItems) do
				border = _G[prefix..i.."Border"]
				if border then
					border:Hide()
					if id==20 then
						_G[prefix..i.."Name"]:SetText(targetItems[i])
						local missing = ItemRack.MissingItems(targetItems[i])
						if missing==0 then
							border:SetVertexColor(1,.1,.1)
							border:Show()
						elseif missing==1 then
							border:SetVertexColor(.3,.5,1)
							border:Show()
						end
					else
						if _G[prefix..i.."Name"] then
							_G[prefix..i.."Name"]:SetText("")
						end
						if targetItems[i]~=0 and ItemRack.GetCountByID(targetItems[i])==0 then
							border:SetVertexColor(.3,.5,1)
							border:Show()
						end
					end
				end
				count = ItemRack.GetCountByID(targetItems[i])
				if _G[prefix..i.."Count"] then
					if id==0 then
						_G[prefix..i.."Count"]:SetText(count>0 and count or "")
					else
						_G[prefix..i.."Count"]:SetText(count>1 and count or "")
					end
				end
				-- Apply this after Masque and the bank-only border. Bottom-left keeps
				-- the rune fully visible instead of clipping it beneath the border.
				local runeItemID = id<20 and targetItems[i]~=0 and targetItems[i] or nil
				ItemRack.SetRuneIconOverlay(_G[prefix..i],runeItemID,_G[prefix..i.."Icon"],16,"BOTTOMLEFT")
			end
			if ItemRack.RecordBreakoutEvent then
				local issue = "rendered"
				if (ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Breakouts))
				and ItemRack.CollectMenuFrameDiagnostics then
					local diag = ItemRack.CollectMenuFrameDiagnostics(menuFrame, id, targetItems, menuDockedTo, prefix)
					if diag then
						if diag.visible == false then issue = "rendered_parent_hidden"
						elseif type(diag.effectiveAlpha) == "number" and diag.effectiveAlpha <= 0 then issue = "rendered_zero_alpha"
						elseif diag.offscreen == true then issue = "rendered_offscreen" end
					end
				else
					local vis = menuFrame.IsVisible and select(2, pcall(menuFrame.IsVisible, menuFrame))
					local alpha = menuFrame.GetEffectiveAlpha and select(2, pcall(menuFrame.GetEffectiveAlpha, menuFrame))
					if vis == false then issue = "rendered_parent_hidden"
					elseif type(alpha) == "number" and alpha <= 0 then issue = "rendered_zero_alpha" end
				end
				ItemRack.RecordBreakoutEvent("render", isPinned and "pinned" or "hover", id, issue,
					"rows="..tostring(#(targetItems)))
			end
		end
	end)
	if isPinned then
		ItemRack.Menu = savedHoverMenu
	end
	if not ok then error(err, 0) end
	if diagnostic then ItemRack.FinishMenuDiagnostic(diagnostic) end
end

-- Renderer projection for menu item cooldowns (keyed by baseID). The shared
-- identity-keyed CooldownState remains authoritative even while this menu is closed.
ItemRack.MenuCooldownCache = ItemRack.MenuCooldownCache or {}

function ItemRack.UpdateMenuCooldowns(viewKey)
	local isPinned = (viewKey == "pinned")
	local menuItems = isPinned and ItemRack.PinnedMenu or ItemRack.Menu
	local menuOpen = isPinned and ItemRack.pinnedMenuOpen or ItemRack.menuOpen
	local prefix = isPinned and "ItemRackPinnedMenu" or "ItemRackMenu"
	if menuItems then
		for i=1,#(menuItems) do
			local exactID = menuItems[i]
			local baseID = tonumber(ItemRack.GetIRString(exactID,true))
			if baseID and baseID>0 and menuOpen and menuOpen<20 then
				local cdFrame = _G[prefix..i.."Cooldown"]
				if cdFrame then
					local start, duration, enable = GetItemCooldown(baseID)
					-- Items gated by another item's cooldown (see ItemRack.CooldownProxies)
					-- have no cooldown of their own. Show the gating item's instead.
					if ItemRack.ApplyProxyCooldown then
						start, duration, enable = ItemRack.ApplyProxyCooldown(baseID, start, duration, enable)
					end
					local observed = ItemRack.ObserveItemCooldown(exactID,baseID,
						start,duration,enable,"menu")

					-- Suppress Blizzard's built-in countdown numbers
					if cdFrame.SetHideCountdownNumbers and not _G["OmniCC"] then
						cdFrame:SetHideCountdownNumbers(true)
					end

					if observed.active then
						ItemRack.MenuCooldownCache[baseID] = {
							start=observed.start, duration=observed.duration, exactID=exactID,
						}
						CooldownFrame_Set(cdFrame,observed.start,observed.duration,1)
					else
						ItemRack.MenuCooldownCache[baseID] = nil
						-- Preserve only a genuine short global-cooldown presentation. Arena
						-- barrier and disabled samples must never draw a synthetic item cooldown.
						if observed.status ~= "arena_stale_sample"
						and observed.status ~= "arena_reset"
						and enable == 1 and start and start > 0
						and duration and duration > 0 and duration <= 1.5 then
							CooldownFrame_Set(cdFrame,start,duration,enable)
						else
							CooldownFrame_Clear(cdFrame)
						end
					end
				end
			elseif _G[prefix..i.."Cooldown"] then
				_G[prefix..i.."Cooldown"]:Hide()
			end
		end
	end
	ItemRack.WriteMenuCooldowns(viewKey)
	if not viewKey and ItemRackPinnedMenuFrame and type(ItemRackPinnedMenuFrame.IsVisible)=="function" and ItemRackPinnedMenuFrame:IsVisible() then
		ItemRack.UpdateMenuCooldowns("pinned")
	end
end

function ItemRack.WriteMenuCooldowns(viewKey)
	local isPinned = (viewKey == "pinned")
	local menuFrame = isPinned and ItemRackPinnedMenuFrame or ItemRackMenuFrame
	local menuItems = isPinned and ItemRack.PinnedMenu or ItemRack.Menu
	local prefix = isPinned and "ItemRackPinnedMenu" or "ItemRackMenu"
	if ItemRackSettings.CooldownCount=="ON" and menuFrame and type(menuFrame.IsVisible)=="function" and menuFrame:IsVisible() and menuItems then
		for i=1,#(menuItems) do
			local timeText = _G[prefix..i.."Time"]
			if timeText then
				local exactID = menuItems[i]
				local baseID = tonumber(ItemRack.GetIRString(exactID,true))
				local observed = baseID and ItemRack.GetObservedItemCooldown(exactID,baseID)
				if observed then
					ItemRack.WriteCooldown(timeText,
						observed.start,observed.duration)
				else
					timeText:SetText("")
				end
			end
		end
	end
	if not viewKey and ItemRackPinnedMenuFrame and type(ItemRackPinnedMenuFrame.IsVisible)=="function" and ItemRackPinnedMenuFrame:IsVisible() then
		ItemRack.WriteMenuCooldowns("pinned")
	end
end

function ItemRack.MenuMouseover()
	local frame = (GetMouseFocus and GetMouseFocus()) or (GetMouseFoci and GetMouseFoci()[1])
	local frameName = nil
	local frameVisible = nil
	local IRmouseOverFrame = nil
	
	if frame and type(frame.GetName) == "function" then
		local ok, name = pcall(frame.GetName, frame)
		if ok then frameName = name end
	end
	if frame and type(frame.IsVisible) == "function" then
		local ok, isVis = pcall(frame.IsVisible, frame)
		if ok then frameVisible = isVis end
	end

	local function SafeMouseIsOver(f, top, bottom, left, right)
		if not f then return false end
		if f.IsMouseOver then
			if top and bottom and left and right then
				local ok, res = pcall(f.IsMouseOver, f, top, bottom, left, right)
				if ok and res then return true end
			end
			local ok, res = pcall(f.IsMouseOver, f)
			return ok and res and true or false
		elseif MouseIsOver then
			local ok, res = pcall(MouseIsOver, f)
			return ok and res and true or false
		end
		return false
	end
	
	if frameName then
		if frameName ~= "PaperDollFrame" or ItemRackSettings.CharacterSheetMenus == "ON" then
			IRmouseOverFrame = ItemRack.MenuMouseoverFrames[frameName]
		end
	end
	if SafeMouseIsOver(ItemRackMenuFrame, 16, -16, -16, 16) or IsShiftKeyDown() or (frame and frameName and frameVisible and IRmouseOverFrame) then
		return -- keep menu open if mouse over menu, shift is down or mouse is immediately over a mouseover frame
	end
	local dock = ItemRack.unnamedMenuDock
	if dock and dock ~= ItemRackMenuFrame and type(dock.IsVisible) == "function" and dock:IsVisible()
	and SafeMouseIsOver(dock, 8, -8, -8, 8) then
		return
	end
	for i in pairs(ItemRack.MenuMouseoverFrames) do
		if i ~= "PaperDollFrame" or ItemRackSettings.CharacterSheetMenus == "ON" then
			frame = _G[i]
			if frame and frame:IsVisible() and SafeMouseIsOver(frame, 8, -8, -8, 8) then
				return -- keep menu open if some frame beneath mouse is a mouseover frame
			end
		end
	end
	if ItemRackMenuFrame and type(ItemRackMenuFrame.IsVisible)=="function" and ItemRackMenuFrame:IsVisible() and ItemRack.RecordBreakoutEvent then
		ItemRack.RecordBreakoutEvent("hide", "hover", ItemRack.menuOpen, "mouseover_miss", frameName or "<none>")
	end
	ItemRack.StopTimer("MenuMouseover")
	ItemRackMenuFrame:Hide()
end

function ItemRack.MenuOnHide(target)
	if target == "pinned" then
		ItemRack.pinnedMenuDockedTo = nil
	else
		ItemRack.menuDockedTo = nil
	end
end

-- Native pings read the hovered row's current model, not the equipped trinket
-- or a cached item ID. Hover and pinned flyouts reuse buttons independently.
function ItemRack.GetTrinketPingItemID(self)
	if self.MenuViewKey then
		local pinned = self.MenuViewKey == "pinned"
		local slot, items
		if pinned then
			slot, items = ItemRack.pinnedMenuOpen, ItemRack.PinnedMenu
		else
			slot, items = ItemRack.menuOpen, ItemRack.Menu
		end
		if slot~=13 and slot~=14 then return nil end
		local item = items and items[self:GetID()]
		if not item or ItemRackUser.Sets[item] then return nil end
		local itemID = tonumber(ItemRack.GetIRString(item,1))
		return itemID and itemID>0 and itemID or nil
	end
	return GetInventoryItemID("player",self:GetID())
end

function ItemRack.TrinketPingGetTargetInfo(self)
	return { itemID = ItemRack.GetTrinketPingItemID(self) }
end

function ItemRack.TrinketPingGetIsPingable(self)
	return ItemRack.GetTrinketPingItemID(self) ~= nil
end

function ItemRack.TrinketPingGetAllowRadialWheel(self)
	return false
end

function ItemRack.ConfigureTrinketPing(self,enabled)
	-- C_PingSecure is SecureOnly and cannot be used as an addon capability check.
	if not (C_Ping and C_Ping.SendMacroPing) then return end
	if enabled then
		self.GetIsPingable = ItemRack.TrinketPingGetIsPingable
		self.GetAllowRadialWheel = ItemRack.TrinketPingGetAllowRadialWheel
		self.GetTargetInfo = ItemRack.TrinketPingGetTargetInfo
		self:SetAttribute("ping-receiver",true)
	elseif self.GetTargetInfo == ItemRack.TrinketPingGetTargetInfo then
		self:SetAttribute("ping-receiver",false)
	end
end

function ItemRack.CreateMenuButton(idx,itemID,viewKey)
	if itemID=="MENU" then return end
	local isPinned = (viewKey == "pinned")
	local prefix = isPinned and "ItemRackPinnedMenu" or "ItemRackMenu"
	local parentFrame = isPinned and ItemRackPinnedMenuFrame or ItemRackMenuFrame
	local menuOpen = isPinned and ItemRack.pinnedMenuOpen or ItemRack.menuOpen
	local menuInclude = isPinned and ItemRack.pinnedMenuInclude or ItemRack.menuInclude
	local buttonName = prefix..idx
	local button = _G[buttonName]
	if not button then
		button = CreateFrame("CheckButton",buttonName,parentFrame,"ItemRackMenuItemTemplate")
		button:SetID(idx)
		button:SetFrameStrata(isPinned and "MEDIUM" or "HIGH")
		button.MenuViewKey = isPinned and "pinned" or "hover"
		button:RegisterForClicks("LeftButtonUp","RightButtonUp")
		button:SetScript("OnClick",ItemRack.MenuOnClick)
		button:SetScript("OnEnter",ItemRack.MenuTooltip)
		button:SetScript("OnLeave",ItemRack.ClearTooltip)
		button.UpdateTooltip = ItemRack.MenuTooltip
		button.icon = _G[buttonName.."Icon"]
		CreateFrame("Frame",nil,button,"ItemRackTimeTemplate")

		ItemRack.SetFont(buttonName)
	end
	button.MenuViewKey = isPinned and "pinned" or "hover"
	ItemRack.ConfigureTrinketPing(button,menuOpen==13 or menuOpen==14)
	if itemID~=0 then
		if ItemRackUser.Sets[itemID] then
			_G[buttonName.."Icon"]:SetTexture(ItemRackUser.Sets[itemID].icon)
		else
			local _,texture = ItemRack.GetInfoByID(itemID)
			if ItemRackUser.CustomMenuIcons == "ON" and not menuInclude then
				texture = ItemRack.GetCustomItemIcon(menuOpen,itemID) or texture
			end
			_G[buttonName.."Icon"]:SetTexture(texture)
		end
	else
		_G[buttonName.."Icon"]:SetTexture(select(2,GetInventorySlotInfo(ItemRack.SlotInfo[menuOpen].name)))
	end
	if button and not button.UpdateTooltip then
		button.UpdateTooltip = ItemRack.MenuTooltip
	end
	return button
end

-- Returns the chat edit box only when chat input is actively open/focused for typing.
function ItemRack.GetActiveChatEditBox()
	local active = (ChatFrameUtil and type(ChatFrameUtil.GetActiveWindow) == "function" and ChatFrameUtil.GetActiveWindow())
		or (type(ChatEdit_GetActiveWindow) == "function" and ChatEdit_GetActiveWindow())
	if active and type(active.Insert) == "function"
	and (not active.IsVisible or active:IsVisible())
	and (not active.HasFocus or active:HasFocus()) then
		return active
	end
	if type(GetCurrentKeyBoardFocus) == "function" then
		local focus = GetCurrentKeyBoardFocus()
		if focus and type(focus.Insert) == "function" and (not focus.IsVisible or focus:IsVisible()) then
			local name = focus.GetName and focus:GetName() or ""
			if focus == _G.ChatFrame1EditBox
			or string.match(name, "^ChatFrame%d+EditBox$")
			or string.find(name, "Chattynator", 1, true)
			or string.find(name, "Chat", 1, true) then
				return focus
			end
		end
	end
	local defaultBox = _G.ChatFrame1EditBox
	if defaultBox and type(defaultBox.Insert) == "function"
	and (not defaultBox.IsVisible or defaultBox:IsVisible())
	and defaultBox.HasFocus and defaultBox:HasFocus() then
		return defaultBox
	end
	return nil
end

-- takes an ItemRack-style ID, finds the best match in the player's inventory, and puts its ItemLink to the chat editbox.
-- if the item is missing, it uses the ItemRack-style ID as-is to generate a clickable ItemLink from the stored data
function ItemRack.ChatLinkID(itemID, editBox)
	local target = editBox or ItemRack.GetActiveChatEditBox() or ChatFrame1EditBox
	if not target or type(target.Insert) ~= "function" then return end
	local inv,bag,slot = ItemRack.FindItem(itemID)
	if bag then
		target:Insert(GetContainerItemLink(bag,slot))
	elseif inv then
		target:Insert(GetInventoryItemLink("player",inv))
	else
		local _,itemLink = GetItemInfo(ItemRack.IRStringToItemString(ItemRack.UpdateIRString(itemID))) --ensure the stored ID is brought up to date, then generate a regular ItemString from it and get the item info
		if itemLink then
			target:Insert(itemLink)
		end
	end
end

function ItemRack.MenuOnClick(self,button)
	self:SetChecked(false)
	local buttonName = self.GetName and self:GetName() or ""
	local isPinned = (self.MenuViewKey == "pinned") or (string.match(buttonName, "^ItemRackPinnedMenu%d+$") ~= nil)
	local menuFrame = isPinned and ItemRackPinnedMenuFrame or ItemRackMenuFrame
	local menuItems = isPinned and ItemRack.PinnedMenu or ItemRack.Menu
	local menuOpen = isPinned and ItemRack.pinnedMenuOpen or ItemRack.menuOpen
	local menuInclude = isPinned and ItemRack.pinnedMenuInclude or ItemRack.menuInclude
	local viewKey = isPinned and "pinned" or nil
	local item = menuItems and menuItems[self:GetID()]
	ItemRack.Debug("UI", "MenuOnClick:", self:GetName(), "button:", button, "item:", item, "InCombat:", InCombatLockdown(), "menuOpen:", menuOpen, "view:", isPinned and "pinned" or "hover")
	ItemRack.ClearLockList()
	local activeChatEditBox = IsShiftKeyDown() and ItemRack.GetActiveChatEditBox and ItemRack.GetActiveChatEditBox()
	if IsAltKeyDown() and ItemRackSettings.AllowHidden == "ON" and item ~= "MENU" then
		ItemRack.ToggleHidden(item)
		ItemRack.BuildMenu(nil, nil, nil, viewKey)
		if not isPinned and ItemRack.RefreshPinnedMenu then
			ItemRack.RefreshPinnedMenu()
		end
		return
	elseif activeChatEditBox then
		ItemRack.ChatLinkID(item, activeChatEditBox)
		return
	elseif menuInclude then
		if ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
			ItemRackOpt.Inv[menuOpen].id = item
			ItemRackOpt.Inv[menuOpen].selected = 1
			ItemRackOpt.SetModified = true
			ItemRackOpt.UpdateInv()
			if not isPinned and menuFrame then
				menuFrame:Hide()
			end
		end
	elseif menuOpen<20 then
		if ItemRack.BankOpen then
			if IsShiftKeyDown() then
				local invSlot = menuOpen
				local bankBag,bankSlot = ItemRack.FindInBank(item)
				if bankBag then
					if not SpellIsTargeting() and not GetCursorInfo() then
						PickupContainerItem(bankBag,bankSlot)
						PickupInventoryItem(invSlot)
						PickupContainerItem(bankBag,bankSlot)
					end
				else
					local _,bag,slot = ItemRack.FindItem(item)
					local spaceBag,spaceSlot = ItemRack.FindBankSpace()
					if bag and spaceBag and not SpellIsTargeting() and not GetCursorInfo() then
						PickupContainerItem(bag,slot)
						PickupInventoryItem(invSlot)
						PickupContainerItem(spaceBag,spaceSlot)
					else
						ItemRack.EquipItemByID(item,invSlot)
					end
				end
				if not isPinned and menuFrame then
					menuFrame:Hide()
				end
			else
				if ItemRack.GetCountByID(item)==0 then
					local bankBag,bankSlot = ItemRack.FindInBank(item)
					if bankBag then
						local freeBag,freeSlot = ItemRack.FindSpace()
						if freeBag and not SpellIsTargeting() and not GetCursorInfo() then
							PickupContainerItem(bankBag,bankSlot)
							PickupContainerItem(freeBag,freeSlot)
						else
							ItemRack.Print("Not enough room in bags to pull this item from bank.")
						end
					end
				else
					local bankBag,bankSlot = ItemRack.FindBankSpace()
					if bankBag then
						local _,bag,slot = ItemRack.FindItem(item)
						if bag and not SpellIsTargeting() and not GetCursorInfo() then
							PickupContainerItem(bag,slot)
							PickupContainerItem(bankBag,bankSlot)
						end
					else
						ItemRack.Print("Not enough room in bank to put this item.")
					end
				end
			end
		else
			if ItemRackSettings.EquipOnSetPick=="ON" and ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
				ItemRackOpt.Inv[menuOpen].id = item
				ItemRackOpt.Inv[menuOpen].selected = 1
				ItemRackOpt.SetModified = true
				ItemRackOpt.UpdateInv()
			end
			local targetSlot = menuOpen
			local requestHold = false
			if targetSlot>=13 and targetSlot<=14 and ItemRackSettings.TrinketMenuMode=="ON" and ItemRackUser.Buttons[13] and ItemRackUser.Buttons[14] then
				targetSlot = (button=="RightButton") and 14 or 13
				requestHold = (IsControlKeyDown and IsControlKeyDown()) and true or false
			else
				requestHold = (button=="RightButton")
			end
			local origin = requestHold and "manual_hold" or "manual_swap"
			ItemRack.EquipItemByID(item,targetSlot,false,nil,nil,origin)
			if not isPinned then
				if ItemRack.RecordBreakoutEvent then
					ItemRack.RecordBreakoutEvent("hide", "hover", menuOpen, "click_hide")
				end
				if menuFrame then
					menuFrame:Hide()
				end
			else
				ItemRack.UpdateMenuCooldowns("pinned")
			end
		end
	elseif menuOpen==20 then
		if ItemRack.BankOpen and IsShiftKeyDown() then
			ItemRack.EquipSet(item)
		else
			ItemRack.SmartEquipSet(item)
		end
		if not isPinned and (not ItemRack.BankOpen or IsShiftKeyDown()) then
			if ItemRack.RecordBreakoutEvent then
				ItemRack.RecordBreakoutEvent("hide", "hover", menuOpen, "click_hide")
			end
			ItemRack.StopTimer("MenuMouseover")
			ItemRackMenuFrame:Hide()
		end
	end
end

function ItemRack.GetSwapSoundLibrary()
	local library = LibStub and LibStub("LibSoundIndex-1.0", true)
	if library and library.CanMuteItemSounds and library:CanMuteItemSounds() then
		return library
	end
end

function ItemRack.MuteSwapSounds(source, destination)
	local library = ItemRack.GetSwapSoundLibrary()
	if library then
		return library:MuteItemSwapSounds(source, destination)
	end
end

function ItemRack.EquipItemByID(id,slot,isAutoQueue,sourceBag,sourceSlot,origin)
	if id == nil or slot == nil then return "failed", "invalid_request" end
	origin = origin or (isAutoQueue and "autoqueue" or "manual_popup")
	local isManual = origin == "manual_popup" or origin == "manual_queue" or origin == "manual_swap" or origin == "manual_hold"

	if isAutoQueue then
		if ItemRack.ClearManualQueueChoice then
			ItemRack.ClearManualQueueChoice(slot)
		end
	elseif origin == "manual_hold" then
		if ItemRack.SetManualQueueChoice then
			ItemRack.SetManualQueueChoice(slot, id)
		end
		ItemRack.ManualQueueHold = ItemRack.ManualQueueHold or {}
		ItemRack.ManualQueueHold[slot] = true
		if ItemRack.ManualToggledSet then
			ItemRack.ManualToggledSet = nil
		end
	elseif isManual then
		if ItemRack.SetManualQueueChoice then
			ItemRack.SetManualQueueChoice(slot, id)
		end
		if ItemRack.ManualQueueHold then
			ItemRack.ManualQueueHold[slot] = nil
		end
		if ItemRack.ManualToggledSet then
			ItemRack.ManualToggledSet = nil
		end
	end

	-- A satisfied request is still meaningful: it supersedes an older queued
	-- request for this slot.  Leaving that stale request in CombatQueue makes it
	-- unexpectedly equip later when combat or casting ends.
	local currentID = ItemRack.GetID(slot)
	local alreadyEquipped = (id == 0 and currentID == 0)
		or (id ~= 0 and ItemRack.MatchesStoredItemID(id,currentID))
	if alreadyEquipped then
		if ItemRack.CombatQueue[slot] ~= nil then
			ItemRack.RemoveFromCombatQueue(slot)
		end
		return "complete"
	end

	if ItemRack.NowCasting or InCombatLockdown() or ItemRack.IsPlayerReallyDead() then
		ItemRack.AddToCombatQueue(slot,id,isAutoQueue)
		return "queued"
	end

	if ItemRack.SetSwapping or ItemRack.HasActiveEquipmentTransaction()
	or ItemRack.AnythingLocked() or GetCursorInfo() or SpellIsTargeting() then
		ItemRack.Debug("CombatQueue", "EquipItemByID: transaction busy, deferring slot="..tostring(slot).." to queue")
		ItemRack.AddToCombatQueue(slot, id, isAutoQueue)
		return "queued"
	end

	local steps = {}
	if id ~= 0 then
		local b,s
		if sourceBag and sourceSlot
		and ItemRack.MatchesStoredItemID(id,ItemRack.GetID(sourceBag,sourceSlot)) then
			b,s = sourceBag,sourceSlot
		elseif isAutoQueue and ItemRack.FindItemInBags then
			b,s = ItemRack.FindItemInBags(id)
		else
			_,b,s = ItemRack.FindItem(id)
		end
		if not b then
			if isManual then ItemRack.Print("Could not find the requested item.") end
			return "failed", "item_missing"
		end
		local _,_,isLocked = GetContainerItemInfo(b,s)
		if isLocked or IsInventoryItemLocked(slot) then
			ItemRack.AddToCombatQueue(slot, id, isAutoQueue)
			return "queued"
		end

		local _,_,equipSlot = ItemRack.GetInfoByID(id)
		local canDualWieldTwoHand = ItemRack.HasTitansGrip
			and not ItemRack.NoTitansGrip[select(7,GetItemInfo(GetContainerItemLink(b,s))) or ""]
		local mustParkOffhand = equipSlot == "INVTYPE_2HWEAPON"
			and not canDualWieldTwoHand and GetInventoryItemLink("player",17)
		if mustParkOffhand then
			local bfree,sfree = ItemRack.FindSpace()
			if not bfree then
				ItemRack.Print("Not enough room to perform swap.")
				return "failed", "no_space"
			end
			if IsInventoryItemLocked(17) then
				ItemRack.Debug("CombatQueue", "EquipItemByID: offhand locked during 2H swap, deferring slot="..tostring(slot))
				ItemRack.AddToCombatQueue(slot, id, isAutoQueue)
				return "queued"
			end
			table.insert(steps, ItemRack.NewEquipmentMove(17,nil,bfree,sfree))
		end
		local equipMove = ItemRack.NewEquipmentMove(b,s,slot,nil)
		equipMove.expectedSource = ItemRack.GetID(b,s)
		table.insert(steps, equipMove)
	else
		local b,s = ItemRack.FindSpace()
		if not b then
			ItemRack.Print("Not enough room to perform swap.")
			return "failed", "no_space"
		end
		table.insert(steps, ItemRack.NewEquipmentMove(slot,nil,b,s))
	end

	local function OnComplete()
		if isManual and ItemRack.ReleaseEventSlotsForManualChange then
			ItemRack.ReleaseEventSlotsForManualChange({ [slot]=true })
		end
		if ItemRack.CombatQueue[slot] ~= nil then
			local queuedID = ItemRack.CombatQueue[slot]
			if (id == 0 and queuedID == 0)
			or (id ~= 0 and ItemRack.MatchesStoredItemID(queuedID,id)) then
				ItemRack.RemoveFromCombatQueue(slot)
			end
		end
		if ItemRack.UpdateCurrentSet then
			C_Timer.After(0,ItemRack.UpdateCurrentSet)
		end
	end
	local function OnFailure(request)
		ItemRack.Debug("CombatQueue", "EquipItemByID transaction failed:", request.reason or request.status)
		if isManual then
			ItemRack.Print("Item swap failed ("..tostring(request.reason or request.status).."). Your previous gear was restored when possible.")
		end
	end

	local result, request, reason = ItemRack.StartEquipmentTransaction({
		kind = #steps > 1 and "two_hand" or "slot",
		origin = origin,
		owner = { kind = origin, slot = slot, target = id },
		steps = steps,
		disableSound = ItemRackSettings.DisableSwapSound == "ON",
		onComplete = OnComplete,
		onFailure = OnFailure,
	})
	if result == "blocked" then
		ItemRack.AddToCombatQueue(slot,id,isAutoQueue)
		return "queued", reason
	end
	return result, reason, request
end

function ItemRack.PollMovement()
	-- If player is not moving, they have landed and lost momentum. Re-evaluate Buffs and stop timer.
	if not ItemRack.IsPlayerMoving() then
		ItemRack.ProcessBuffEvent()
		ItemRack.StopTimer("MovementPollingTimer")
	end
end

--[[ Hooks to capture item use outside the mod ]]

function ItemRack.ScheduleReflectItemUseRetry(slot, exactID, baseID)
	-- Secure hooks may supply a numeric slot as text; runtime tables use numbers.
	if issecretvalue and issecretvalue(slot) then return  end
	slot = (type(slot)=="number" or type(slot)=="string") and tonumber(slot) or nil
	if not slot or slot<0 or slot>19 or slot~=math.floor(slot) then return  end
	baseID = tonumber(baseID)
	if not baseID and exactID then
		baseID = tonumber(ItemRack.GetIRString(exactID, true))
	end
	if not slot or (not exactID and not baseID) then
		return
	end

	ItemRack.PendingReflectItemUse = ItemRack.PendingReflectItemUse or {}
	local existing = ItemRack.PendingReflectItemUse[slot]
	if existing then
		local sameExactID = exactID and existing.exactID
		and ItemRack.SameExactID(existing.exactID, exactID)
		local sameBaseID = not exactID and baseID and existing.baseID == baseID
		if sameExactID or sameBaseID then
			return
		end
	end

	ItemRack.ReflectItemUseRetrySequence = (ItemRack.ReflectItemUseRetrySequence or 0) + 1
	local created = GetTime()
	local token = {
		exactID = exactID,
		baseID = baseID,
		created = created,
		settleDeadline = created + 0.5,
		deadline = created + 0.75,
		generation = ItemRack.QueueStateGeneration,
		sequence = ItemRack.ReflectItemUseRetrySequence
	}
	if slot == 13 or slot == 14 then
		local otherSlot = slot == 13 and 14 or 13
		local otherStart, otherDuration = GetInventoryItemCooldown("player", otherSlot)
		local otherState, otherExactID = ItemRack.GetEquippedSlotState(otherSlot)
		token.otherSlot = otherSlot
		token.otherStart = tonumber(otherStart)
		token.otherDuration = tonumber(otherDuration)
		token.otherState = otherState
		token.otherExactID = otherState == "resolved" and otherExactID or nil
	end
	ItemRack.PendingReflectItemUse[slot] = token

	local function clearToken()
		if ItemRack.PendingReflectItemUse[slot] == token then
			ItemRack.PendingReflectItemUse[slot] = nil
		end
	end

	local retry
	retry = function()
		if ItemRack.PendingReflectItemUse[slot] ~= token
		or token.generation ~= ItemRack.QueueStateGeneration then
			return
		end

		local now = GetTime()
		local isTrinket = slot == 13 or slot == 14
		if isTrinket then
			-- Preserve hook order while the paired cooldowns settle. This makes
			-- /use 13 + /use 14 deterministic even when Blizzard publishes the
			-- shared follower cooldown one frame after the primary hook.
			local otherSlot = slot == 13 and 14 or 13
			local earlier = ItemRack.PendingReflectItemUse[otherSlot]
			if earlier and earlier.sequence < token.sequence then
				if now < earlier.deadline then
					C_Timer.After(0.05, retry)
					return
				elseif ItemRack.PendingReflectItemUse[otherSlot] == earlier then
					ItemRack.PendingReflectItemUse[otherSlot] = nil
				end
			end
		end

		local state, currentExactID = ItemRack.GetEquippedSlotState(slot)
		if state == "resolved" then
			local currentBaseID = tonumber(ItemRack.GetIRString(currentExactID, true))
			local matchesExpected = token.exactID
			and ItemRack.SameExactID(currentExactID, token.exactID)
			or (not token.exactID and token.baseID and currentBaseID == token.baseID)
			if not matchesExpected then
				clearToken()
				return
			end

			if ItemRack.QueueStateReady == true and ItemRack.IsEquippedSlotStateReady(slot) then
				local start, duration = GetInventoryItemCooldown("player", slot)
				start = tonumber(start)
				duration = tonumber(duration)
				if start and duration and start > 0 and duration > 1.5 then
					local cooldownStartOffset = start - token.created
					if cooldownStartOffset >= -0.1 and cooldownStartOffset <= 0.5 then
						if isTrinket then
							local otherSlot = slot == 13 and 14 or 13
							local later = ItemRack.PendingReflectItemUse[otherSlot]
							if later and later.sequence > token.sequence and now < token.settleDeadline then
								local followerStart, followerDuration = GetInventoryItemCooldown("player", otherSlot)
								followerStart = tonumber(followerStart)
								followerDuration = tonumber(followerDuration)
								if not followerStart or not followerDuration
								or followerStart == 0 or followerDuration <= 1.5 then
									C_Timer.After(0.05, retry)
									return
								end
							end
						end
						ItemRack.ReflectItemUse(slot, token)
						clearToken()
						return
					elseif cooldownStartOffset < -0.1 or cooldownStartOffset > 0.5 then
						clearToken()
						return
					end
				elseif isTrinket and now >= token.settleDeadline then
					-- A first macro line that produced no cooldown must not hold
					-- a genuine activation from the second trinket until its
					-- cooldown is too old to verify.
					clearToken()
					return
				end
			end
		elseif state == "empty" then
			clearToken()
			return
		elseif token.baseID and GetInventoryItemID then
			local inventoryBaseID = tonumber(GetInventoryItemID("player", slot))
			if inventoryBaseID and inventoryBaseID ~= token.baseID then
				clearToken()
				return
			end
		end

		if now < token.deadline then
			C_Timer.After(0.05, retry)
		else
			clearToken()
		end
	end

	C_Timer.After(0.05, retry)
end

function ItemRack.ReflectItemUse(id, isRetry)
	-- Secure hooks may supply a numeric slot as text; runtime tables use numbers.
	if issecretvalue and issecretvalue(id) then return  end
	id = (type(id)=="number" or type(id)=="string") and tonumber(id) or nil
	if not id or id<0 or id>19 or id~=math.floor(id) then return  end
	if not isRetry and ItemRack.SpecialItems then ItemRack.SpecialItems.BeginUse(id) end
	local retryToken = type(isRetry) == "table" and isRetry or nil
	local slotState, exactID = ItemRack.GetEquippedSlotState(id)
	if slotState ~= "resolved" then
		ItemRack.QueueDiagnostic("use_ignored_unresolved_slot", { retry = isRetry and true or false, slot = id, state = slotState })
		if not isRetry and slotState == "unresolved" then
			local inventoryBaseID = GetInventoryItemID
			and tonumber(GetInventoryItemID("player", id))
			if inventoryBaseID and inventoryBaseID > 0 then
				ItemRack.ScheduleReflectItemUseRetry(id, nil, inventoryBaseID)
			end
		end
		return
	end
	local exactBaseID = tonumber(ItemRack.GetIRString(exactID, true))
	if ItemRack.QueueStateReady ~= true or not ItemRack.IsEquippedSlotStateReady(id) then
		ItemRack.QueueDiagnostic("use_deferred_queue_state", { ready = ItemRack.QueueStateReady == true, retry = isRetry and true or false, slot = id })
		if not isRetry then
			ItemRack.ScheduleReflectItemUseRetry(id, exactID, exactBaseID)
		end
		return
	end

	-- Defer trinket hooks by one settled sample. Paired macro hooks are queued
	-- in call order, so the genuine primary establishes the shared-cooldown
	-- token before the rejected follower is evaluated.
	if not isRetry and (id == 13 or id == 14) then
		ItemRack.QueueDiagnostic("use_deferred_trinket_sample", { slot = id })
		ItemRack.ScheduleReflectItemUseRetry(id, exactID, exactBaseID)
		return
	end

	local record = ItemRack.EquipTimers and ItemRack.EquipTimers[id]
	if record and (type(record) ~= "table" or not record.id or type(record.time) ~= "number"
	or not ItemRack.SameExactID(record.id, exactID)) then
		ItemRack.ClearEquipTimer(id)
		record = nil
	end

	local start, duration = GetInventoryItemCooldown("player", id)
	start = tonumber(start)
	duration = tonumber(duration)
	if not start or not duration or start == 0 or duration <= 1.5 then
		ItemRack.QueueDiagnostic("use_waiting_for_cooldown", { duration = duration, retry = isRetry and true or false, slot = id, start = start })
		if not isRetry then
			ItemRack.ScheduleReflectItemUseRetry(id, exactID, exactBaseID)
		end
		return
	end

	local now = GetTime()

	-- Cooldown timing guard: If cooldown started more than 0.5s ago, it was not triggered by this click
	local cooldownAge = now - start
	if retryToken then
		local cooldownStartOffset = start - retryToken.created
		if cooldownStartOffset < -0.1 or cooldownStartOffset > 0.5
		or now > retryToken.deadline then
			ItemRack.QueueDiagnostic("use_ignored_cooldown_age", { offset = string.format("%.3f", cooldownStartOffset), retry = true, slot = id })
			return
		end
	elseif cooldownAge < -0.1 or cooldownAge > 0.5 then
		ItemRack.QueueDiagnostic("use_ignored_cooldown_age", { age = string.format("%.3f", cooldownAge), retry = false, slot = id })
		return
	end

	-- A transition whose equip cooldown had not published yet remains
	-- provisional. If this hook now exposes a fresh 29-31s cooldown aligned
	-- with that transition, it is the equip penalty, not a successful use.
	if record and record.pending and not record.used then
		local transitionTime = tonumber(record.transitionTime) or record.time
		local transitionOffset = transitionTime and math.abs(start - transitionTime)
		local useObservationTime = retryToken and retryToken.created or now
		local useOffset = type(useObservationTime) == "number"
		and math.abs(start - useObservationTime)
		local startedAtObservedUse = useOffset and useOffset <= 0.1
		and transitionOffset and transitionOffset > useOffset + 0.05
		if transitionTime and duration >= 29 and duration <= 31
		and transitionOffset <= 1 and not startedAtObservedUse then
			ItemRack.QueueDiagnostic("use_ignored_equip_penalty", { duration = duration, mode = "pending", slot = id })
			record.time = start
			record.hasPenalty = true
			record.pending = nil
			return
		end
	end

	-- If an active equip penalty exists on this slot, verify click wasn't rejected by equip penalty
	if record and record.hasPenalty and not record.used then
		if (start <= record.time + 0.5) or ((now - record.time) < 30 and (now - start) > 0.5) then
			ItemRack.QueueDiagnostic("use_ignored_equip_penalty", { duration = duration, mode = "active", slot = id })
			return -- Rejected click during active equip penalty -> ignore!
		end
	end

	-- A deferred-use item can expose another guardian's short category lockout.
	-- That blocks readiness but cannot prove this item's own activation.
	local specialRule = ItemRack.SpecialItems and ItemRack.SpecialItems.GetRule
		and ItemRack.SpecialItems.GetRule(exactID,id)
	if specialRule and specialRule.cooldown and specialRule.cooldown.start=="deferred"
	and duration<(specialRule.cooldown.minimumOwnSeconds or 120) then
		ItemRack.QueueDiagnostic("use_ignored_special_shared_cooldown", {slot=id,baseID=exactBaseID,duration=duration})
		return
	end

	-- A single game action can reach more than one secure hook. Do not process
	-- the same exact cooldown signature twice.
	ItemRack.LastProcessedItemUse = ItemRack.LastProcessedItemUse or {}
	local processed = ItemRack.LastProcessedItemUse[id]
	if processed and ItemRack.SameExactID(processed.id, exactID)
	and math.abs(start - processed.start) < 0.1
	and math.abs(duration - processed.duration) < 0.1
	and (now - processed.time) >= 0 and (now - processed.time) <= 0.5 then
		ItemRack.QueueDiagnostic("use_ignored_duplicate", { slot = id })
		return
	end

	local isTrinket = id == 13 or id == 14
	local otherSlot = isTrinket and (id == 13 and 14 or 13)

	-- Shared cooldown guard for dual trinkets (slots 13 & 14). The previous
	-- primary captures the follower's post-primary cooldown signature. If this
	-- post-hook sees that signature unchanged, the current /use was rejected.
	if isTrinket then
		local act = ItemRack.LastActivation

		if act and type(act.time) == "number" then
			local elapsed = now - act.time
			local primaryState, currentPrimaryExactID = ItemRack.GetEquippedSlotState(otherSlot)
			if elapsed < 0 or elapsed > 0.5 then
				ItemRack.LastActivation = nil
			elseif act.primarySlot == otherSlot and act.followerSlot == id
			and type(act.primaryStart) == "number" and type(act.primaryDuration) == "number"
			and type(act.followerStart) == "number" and type(act.followerDuration) == "number"
			and act.followerDuration >= 19 and act.followerDuration <= 31
			and primaryState == "resolved"
			and ItemRack.SameExactID(act.primaryExactID, currentPrimaryExactID)
			and ItemRack.SameExactID(act.followerExactID, exactID)
			and math.abs(start - act.followerStart) < (act.signatureTolerance or 0.001)
			and math.abs(duration - act.followerDuration) < 0.001 then
				local primaryStart, primaryDuration = GetInventoryItemCooldown("player", otherSlot)
				primaryStart = tonumber(primaryStart)
				primaryDuration = tonumber(primaryDuration)
				if primaryStart and primaryDuration
				and math.abs(primaryStart - act.primaryStart) < 0.001
				and math.abs(primaryDuration - act.primaryDuration) < 0.001 then
					ItemRack.LastActivation = nil
					ItemRack.LastProcessedItemUse[id] = {
						id = exactID,
						start = start,
						duration = duration,
						time = now
					}
					ItemRack.QueueDiagnostic("use_ignored_shared_trinket_cooldown", { primarySlot = otherSlot, slot = id })
					return -- Confirmed shared GCD follower: ignore without marking used or burnt.
				end
			elseif act.followerSlot == id then
				-- The follower state changed, so this was an independent genuine use.
				ItemRack.LastActivation = nil
			end
		end
	end

	ItemRack.LastProcessedItemUse[id] = {
		id = exactID,
		start = start,
		duration = duration,
		time = now
	}

	if isTrinket then
		local followerStart, followerDuration, followerState, followerExactID
		local followerStartTolerance = 0.001
		if retryToken and retryToken.otherSlot == otherSlot then
			followerStart = retryToken.otherStart
			followerDuration = retryToken.otherDuration
			followerState = retryToken.otherState
			followerExactID = retryToken.otherExactID

			local hookSnapshotHasSharedCooldown = followerStart and followerDuration
			and followerStart > 0
			and followerDuration >= 19 and followerDuration <= 31
			and math.abs(followerStart - start) < followerStartTolerance
			and followerState == "resolved"
			if not hookSnapshotHasSharedCooldown then
				followerStart = nil
				followerDuration = nil
				followerState = nil
				followerExactID = nil
				-- Some clients publish the paired shared cooldown one frame
				-- after the primary hook. Accept that settled sample only when
				-- its start is effectively identical to the verified primary
				-- start; a merely nearby independent activation is not enough.
				local settledStart, settledDuration = GetInventoryItemCooldown("player", otherSlot)
				local settledState, settledExactID = ItemRack.GetEquippedSlotState(otherSlot)
				settledStart = tonumber(settledStart)
				settledDuration = tonumber(settledDuration)
				if settledStart and settledDuration and settledStart > 0
				and settledDuration >= 19 and settledDuration <= 31
				and math.abs(settledStart - start) < 0.001
				and settledState == "resolved" then
					followerStart = settledStart
					followerDuration = settledDuration
					followerState = settledState
					followerExactID = settledExactID
					followerStartTolerance = 0.001
				end
			end
		else
			followerStart, followerDuration = GetInventoryItemCooldown("player", otherSlot)
			followerStart = tonumber(followerStart)
			followerDuration = tonumber(followerDuration)
			followerState, followerExactID = ItemRack.GetEquippedSlotState(otherSlot)
		end
		if followerStart and followerDuration and followerStart > 0
		and followerDuration >= 19 and followerDuration <= 31
		and math.abs(followerStart - start) < followerStartTolerance
		and followerState == "resolved" then
			local token = {
				time = now,
				primarySlot = id,
				primaryExactID = exactID,
				primaryStart = start,
				primaryDuration = duration,
				followerSlot = otherSlot,
				followerExactID = followerExactID,
				followerStart = followerStart,
				followerDuration = followerDuration,
				signatureTolerance = followerStartTolerance
			}
			ItemRack.LastActivation = token
			ItemRack.QueueDiagnostic("trinket_primary_with_shared_follower", { followerSlot = otherSlot, slot = id })
			C_Timer.After(0.5, function()
				if ItemRack.LastActivation == token then
					ItemRack.LastActivation = nil
				end
			end)
		else
			ItemRack.LastActivation = nil
			ItemRack.QueueDiagnostic("trinket_primary_without_shared_follower", { slot = id })
		end
	end

	-- Publish only after every use/equip-penalty/shared-cooldown guard accepted
	-- the action. This survives the item leaving its slot and feeds closed menus,
	-- queue readiness, and notifications from the same identity-keyed authority.
	ItemRack.ObserveItemCooldown(exactID,exactBaseID,start,duration,1,"verified-use")

	if ItemRackUser.Buttons[id] then
		local btn = _G["ItemRackButton"..id]
		if btn and btn.OriginalSetChecked then btn:OriginalSetChecked(true) end
		ItemRack.ReflectClicked[id] = 1
		ItemRack.StartTimer("ReflectClickedUpdate")
	end

	local baseID = exactBaseID
	if baseID and baseID ~= 0 then
		ItemRackUser.ItemsUsed = ItemRackUser.ItemsUsed or {}
		ItemRackUser.ItemsUsed[baseID] = 1
		ItemRack.ItemsUsedCooldownGeneration = ItemRack.ItemsUsedCooldownGeneration or {}
		ItemRack.ItemsUsedCooldownGeneration[baseID] = ItemRack.EnsureCooldownState().generation
		if ItemRack.MarkEquippedItemUsed then
			ItemRack.MarkEquippedItemUsed(id)
		end
		-- Successful use ends temporary manual protection. Swap In describes
		-- cooldown eligibility, not whether this manual choice is still unused.
		-- Keep explicit persistent holds and choices belonging to another item/context.
		if ItemRack.IsManualQueueChoice and ItemRack.ClearManualQueueChoice
		and not (ItemRack.ManualQueueHold and ItemRack.ManualQueueHold[id])
		and ItemRack.IsManualQueueChoice(id,exactID,baseID) then
			ItemRack.ClearManualQueueChoice(id)
		end
		-- Burn on use for genuine active use cooldowns (> 1.5s duration)
		if duration > 1.5 and ItemRack.MarkEquippedQueueItemBurnt and ItemRack.GetQueuesEnabled()[id] then
			ItemRack.MarkEquippedQueueItemBurnt(id, exactID, baseID, ItemRack.GetQueues()[id])
		end
		ItemRack.QueueDiagnostic("use_accepted", { baseID = baseID, duration = duration, retry = isRetry and true or false, slot = id })
	end
end

function ItemRack.newPaperDollFrame_OnShow()
	ItemRack.UpdateCombatQueue()
	if not ItemRack.sidebarHooked then
		ItemRack.sidebarHooked = true
		if PaperDollFrame and PaperDollFrame.EquipmentManagerPane then
			PaperDollFrame.EquipmentManagerPane:HookScript("OnShow", function()
				if ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo then
					ItemRackMenuFrame:Hide()
					ItemRack.menuDockedTo = nil
				end
			end)
		end
		if EquipmentFlyoutFrame then
			EquipmentFlyoutFrame:HookScript("OnShow", function()
				if ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo then
					ItemRackMenuFrame:Hide()
					ItemRack.menuDockedTo = nil
				end
			end)
		end
		if GearManagerDialog then
			GearManagerDialog:HookScript("OnShow", function()
				if ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo then
					ItemRackMenuFrame:Hide()
					ItemRack.menuDockedTo = nil
				end
			end)
		end
		if PaperDollFrame_SetSidebar then
			hooksecurefunc("PaperDollFrame_SetSidebar", function(self, index)
				if ItemRack.IsEquipmentManagerOpen() and ItemRackMenuFrame:IsVisible() then
					ItemRackMenuFrame:Hide()
					ItemRack.menuDockedTo = nil
				end
			end)
		end
	end
end

function ItemRack.newUseInventoryItem(slot)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.TraceHook("UseInventoryItem",slot) end
	ItemRack.ReflectItemUse(slot)
end

function ItemRack.newUseAction(slot,cursor,self)
	if IsEquippedAction(slot) then
		local actionType,actionId = GetActionInfo(slot)
		if actionType=="item" then
			for i=0,19 do
				if tonumber(ItemRack.GetIRString(GetInventoryItemLink("player",i),true,true))==actionId then --compare baseID of given item (converted to number) to actionId
					if ItemRack.SpecialItems then ItemRack.SpecialItems.TraceHook("UseAction",i) end
					ItemRack.ReflectItemUse(i)
					break
				end
			end
		end
	end
end

function ItemRack.newUseItemByName(name)
	if type(name) ~= "string" or name == "" then return end
	if IsEquippedItem and not IsEquippedItem(name) then return end
	for i=0,19 do
		if name==GetItemInfo(GetInventoryItemLink("player",i) or 0) then
			if ItemRack.SpecialItems then ItemRack.SpecialItems.TraceHook("UseItemByName",i) end
			ItemRack.ReflectItemUse(i)
			break
		end
	end
end

--[[ Combat queue ]]

function ItemRack.IsPlayerReallyDead()
	local dead = UnitIsDeadOrGhost("player")
	if UnitIsFeignDeath("player") then
		dead = false
	end
	return dead
end

function ItemRack.CancelDeferredSetRequests()
	ItemRack.ManualSetGeneration = (ItemRack.ManualSetGeneration or 0)+1
	for slot in pairs(ItemRack.CombatQueueSetOwner or {}) do
		if ItemRack.CombatQueue then ItemRack.CombatQueue[slot]=nil end
		ItemRack.ClearCombatQueueMetadata(slot)
	end
	ItemRack.CombatSet = nil
end

function ItemRack.ClearCombatQueueMetadata(slot)
	if ItemRack.CombatQueueSetOwner then ItemRack.CombatQueueSetOwner[slot]=nil end
	if ItemRack.AutoQueueFlag then
		ItemRack.AutoQueueFlag[slot] = nil
	end
	if ItemRack.AutoQueueOwner then
		ItemRack.AutoQueueOwner[slot] = nil
	end
	if ItemRack.AutoQueueList then
		ItemRack.AutoQueueList[slot] = nil
	end
end

function ItemRack.AddToCombatQueue(slot,id,isAutoQueue,setOwner)
	-- Skip if the saved item is already equipped. Legacy entries can use the
	-- historical base-ID fallback; full entries require their saved item fields.
	if id and id ~= 0 then
		local equippedState, equippedID = ItemRack.GetEquippedSlotState(slot)
		if equippedState == "resolved" and ItemRack.MatchesStoredItemID(id, equippedID) then
			-- The new intent is already satisfied, so it supersedes any older queued
			-- item for this slot instead of letting that stale item equip later.
			if ItemRack.CombatQueue[slot] ~= nil then
				ItemRack.CombatQueue[slot] = nil
				ItemRack.ClearCombatQueueMetadata(slot)
				ItemRack.UpdateCombatQueue()
			end
			return
		end
	end
	local queueOwner,queueList = nil,nil
	if isAutoQueue and ItemRack.GetActiveQueueOwner then
		local context = ItemRack.GetQueueContext(slot)
		queueOwner = context.owner
		queueList = context.list
	end
	ItemRack.AutoQueueFlag = ItemRack.AutoQueueFlag or {}
	ItemRack.AutoQueueOwner = ItemRack.AutoQueueOwner or {}
	ItemRack.AutoQueueList = ItemRack.AutoQueueList or {}
	ItemRack.CombatQueueSetOwner = ItemRack.CombatQueueSetOwner or {}
	if ItemRack.CombatQueue[slot] ~= id or ItemRack.AutoQueueFlag[slot] ~= isAutoQueue
	or ItemRack.AutoQueueOwner[slot] ~= queueOwner or ItemRack.AutoQueueList[slot] ~= queueList
	or ItemRack.CombatQueueSetOwner[slot] ~= setOwner then
		ItemRack.CombatQueue[slot] = id
		ItemRack.CombatQueueSetOwner[slot] = setOwner
		ItemRack.AutoQueueFlag[slot] = isAutoQueue
		ItemRack.AutoQueueOwner[slot] = queueOwner
		ItemRack.AutoQueueList[slot] = queueList
		-- Debug: trace who is adding to CombatQueue
		if ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.CombatQueue) then
			local itemName = id and id ~= 0 and (ItemRack.GetInfoByID(id) or tostring(id)) or "empty"
			ItemRack.Debug("CombatQueue", "AddToCombatQueue slot="..tostring(slot).." item="..tostring(itemName).." auto="..tostring(isAutoQueue).." owner="..tostring(queueOwner or "global"))
			local stack = debugstack and debugstack(2,4,0)
			if stack then
				ItemRack.Debug("CombatQueue", "stack: "..stack)
			end
		end
		ItemRack.UpdateCombatQueue()
	end
end

function ItemRack.RemoveFromCombatQueue(slot)
	if ItemRack.CombatQueue[slot] ~= nil then
		ItemRack.CombatQueue[slot] = nil
		ItemRack.ClearCombatQueueMetadata(slot)
		ItemRack.UpdateCombatQueue()
	end
end

function ItemRack.GetPendingSetBindingDisplayID(slot)
	local request = ItemRack.PendingSetBindingRequest
	if type(request) ~= "table" or request.kind ~= "secure_set_binding"
	or request.intent ~= "equip" or not ItemRackUser.Sets then
		return nil
	end
	local set = ItemRackUser.Sets[request.setname]
	local id = set and type(set.equip) == "table" and set.equip[slot] or nil
	if not id or id == 0 then return nil end
	local equippedState,equippedID = ItemRack.GetEquippedSlotState(slot)
	if equippedState == "resolved" and ItemRack.MatchesStoredItemID(id,equippedID) then
		return nil
	end
	return id
end

function ItemRack.UpdateCombatQueue()
	if ItemRackUser.EnableQueues ~= "ON" and ItemRack.PendingQueueEquipSet then
		ItemRack.TryEquipPendingQueueSet()
	end
	-- Clean up stale entries: if the queued item is already equipped, remove it
	for slot, queuedID in pairs(ItemRack.CombatQueue) do
		if queuedID and queuedID ~= 0 then
			local equippedState, equippedID = ItemRack.GetEquippedSlotState(slot)
			if equippedState == "resolved" and ItemRack.MatchesStoredItemID(queuedID, equippedID) then
				ItemRack.CombatQueue[slot] = nil
				ItemRack.ClearCombatQueueMetadata(slot)
			end
		end
	end
	local queue,id
	for i in pairs(ItemRackUser.Buttons) do
		queue = _G["ItemRackButton"..i.."Queue"]
		id = ItemRack.CombatQueue[i] or ItemRack.GetPendingSetBindingDisplayID(i)
		if ItemRack.SetQueuePausedIcon then ItemRack.SetQueuePausedIcon(i) end
		if id then
			queue:SetTexture(select(2,ItemRack.GetInfoByID(id)))
			queue:SetAlpha(1)
			queue:Show()
		elseif ItemRack.GetQueuesEnabled()[i] then
			queue:SetTexture("Interface\\AddOns\\ItemRack\\ItemRackGear")
			queue:SetAlpha(ItemRackUser.EnableQueues=="ON" and 1 or .5)
			queue:Show()
		elseif i~=20 then
			queue:Hide()
		end
	end

	for i=1,19 do
		queue = _G["Character"..ItemRack.SlotInfo[i].name.."Queue"]
		id = ItemRack.CombatQueue[i] or ItemRack.GetPendingSetBindingDisplayID(i)
		if id then
			queue:SetTexture(select(2,ItemRack.GetInfoByID(id)))
			queue:Show()
		else
			queue:Hide()
		end
	end

end

--[[ Tooltip ]]

-- request a tooltip of an inventory slot
function ItemRack.InventoryTooltip(self)
	if ItemRackSettings.ShowTooltips ~= "ON" then return end
	if ItemRackSettings.DisableTooltipsInCombat == "ON" and ItemRack.inCombat then return end
	local id = self:GetID()
	if id==20 then
		ItemRack.SetTooltip(self,ItemRackUser.CurrentSet)
	else
		ItemRack.TooltipOwner = self
		ItemRack.TooltipType = "INVENTORY"
		ItemRack.TooltipSlot = id
		local pendingID = ItemRack.CombatQueue[id] or ItemRack.GetPendingSetBindingDisplayID(id)
		ItemRack.TooltipBag = pendingID and ItemRack.GetInfoByID(pendingID)
		ItemRack.StartTimer("TooltipUpdate",0)
	end
end

-- request a tooltip of a menu item (called when hovering over a button in the popout menu of SET NAMES that comes up when clicking the minimap button or bar addon plugin, this is NOT the "Sets" dropdown INSIDE ItemRack's GUI)
function ItemRack.OnModifierStateChanged(self, event, ...)
	if ItemRackSettings.MenuOnShift == "ON" then
		if IsShiftKeyDown() then
			-- Shift pressed: if hovering over an ItemRack button or paperdoll slot, open breakout immediately
			if not (ItemRackMenuFrame and ItemRackMenuFrame:IsVisible()) then
				local focus = (GetMouseFocus and GetMouseFocus()) or (GetMouseFoci and GetMouseFoci()[1])
				if focus and focus.GetName and focus:GetName() then
					local fname = focus:GetName()
					local slotID = focus.GetID and focus:GetID()
					if slotID and string.match(fname, "^ItemRackButton%d+$") then
						ItemRack.OnEnterButton(focus)
					elseif string.match(fname, "^Character.*Slot$") and PaperDollItemSlotButton_OnEnter then
						PaperDollItemSlotButton_OnEnter(focus)
					elseif (ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Breakouts)) and ItemRack.RecordBreakoutEvent then
						ItemRack.RecordBreakoutEvent("modifier_gate", "hover", nil, "shift_focus_not_button", fname)
					end
				elseif (ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Breakouts)) and ItemRack.RecordBreakoutEvent then
					ItemRack.RecordBreakoutEvent("modifier_gate", "hover", nil, "shift_no_named_focus")
				end
			end
		else
			-- Shift released: if menu is open and mouse is not directly over the menu, dismiss it
			if ItemRackMenuFrame and ItemRackMenuFrame:IsVisible() then
				local isOverMenu = false
				if ItemRackMenuFrame.IsMouseOver then
					local ok, res = pcall(ItemRackMenuFrame.IsMouseOver, ItemRackMenuFrame)
					isOverMenu = ok and res and true or false
				elseif MouseIsOver then
					local ok, res = pcall(MouseIsOver, ItemRackMenuFrame)
					isOverMenu = ok and res and true or false
				end
				if not isOverMenu then
					if ItemRack.RecordBreakoutEvent then
						ItemRack.RecordBreakoutEvent("hide", "hover", ItemRack.menuOpen, "shift_released")
					end
					ItemRack.StopTimer("MenuMouseover")
					ItemRackMenuFrame:Hide()
				end
			end
		end
	end

	local hoverVisible = ItemRackMenuFrame and type(ItemRackMenuFrame.IsVisible)=="function" and ItemRackMenuFrame:IsVisible()
	local pinnedVisible = ItemRackPinnedMenuFrame and type(ItemRackPinnedMenuFrame.IsVisible)=="function" and ItemRackPinnedMenuFrame:IsVisible()
	if (hoverVisible or pinnedVisible) and ItemRack.TooltipOwner then
		local owner = ItemRack.TooltipOwner
		if owner.UpdateTooltip and type(owner.IsVisible) == "function" and owner:IsVisible() then
			local isOver = false
			if type(MouseIsOver) == "function" then
				isOver = MouseIsOver(owner)
			elseif type(GetMouseFocus) == "function" then
				isOver = (GetMouseFocus() == owner)
			end
			if isOver then
				owner:UpdateTooltip()
			end
		end
	end
end

function ItemRack.MenuTooltip(self)
	if ItemRackSettings.ShowTooltips ~= "ON" then return end
	if ItemRackSettings.DisableTooltipsInCombat == "ON" and ItemRack.inCombat then return end
	local id = self:GetID()
	local ownerName = (self.GetName and type(self.GetName) == "function") and self:GetName() or ""
	local isPinned = (self.MenuViewKey == "pinned") or (string.match(ownerName, "^ItemRackPinnedMenu%d+$") ~= nil)
	local menuItems = isPinned and ItemRack.PinnedMenu or ItemRack.Menu
	local menuOpen = isPinned and ItemRack.pinnedMenuOpen or ItemRack.menuOpen
	local item = menuItems and menuItems[id]
	if menuOpen==20 then
		ItemRack.SetTooltip(self,item)
	else
		ItemRack.TooltipOwner = self
		ItemRack.TooltipType = "BAG"
		local invMaybe
		invMaybe,ItemRack.TooltipBag,ItemRack.TooltipSlot = ItemRack.FindItem(item)
		if ItemRack.TooltipBag and ItemRack.TooltipSlot then
			ItemRack.TooltipUpdate()
		else -- if invMaybe then
			ItemRack.IDTooltip(self,item)
		end
	end

	if type(IsModifiedClick) == "function" and IsModifiedClick("DRESSUP") then
		if type(ShowInspectCursor) == "function" then
			ShowInspectCursor()
		elseif type(CursorUpdate) == "function" then
			CursorUpdate(self)
		end
	else
		if type(ResetCursor) == "function" then
			ResetCursor()
		end
	end
end

-- check whether comparison tooltips should be displayed for a breakout item
function ItemRack.ShouldCompareBreakoutItems(owner)
	local ownerName = (owner and type(owner.GetName) == "function") and owner:GetName() or ""
	local isPinned = (owner and owner.MenuViewKey == "pinned") or (string.match(ownerName, "^ItemRackPinnedMenu%d+$") ~= nil)
	local menuItems = isPinned and ItemRack.PinnedMenu or ItemRack.Menu
	local menuOpen = isPinned and ItemRack.pinnedMenuOpen or ItemRack.menuOpen
	local menuInclude = isPinned and ItemRack.pinnedMenuInclude or ItemRack.menuInclude
	if menuInclude or (menuOpen and menuOpen >= 20) then return false end
	if not (string.match(ownerName, "^ItemRackMenu%d+$") or string.match(ownerName, "^ItemRackPinnedMenu%d+$")) then return false end
	if type(owner.GetID) == "function" and type(menuItems) == "table" then
		local menuID = menuItems[owner:GetID()]
		if not menuID or menuID == 0 or menuID == "0" or menuID == "MENU" then
			return false
		end
	end
	if type(GameTooltip.IsEquippedItem) == "function" and GameTooltip:IsEquippedItem() then
		return false
	end
	if ItemRackSettings.MenuOnShift == "ON" and IsShiftKeyDown() then
		return false
	end

	local always = (ItemRackSettings.AlwaysCompareBreakoutItems == "ON")
		or (type(GetCVarBool) == "function" and GetCVarBool("alwaysCompareItems"))
		or (type(GetCVar) == "function" and GetCVar("alwaysCompareItems") == "1")
		or (type(C_CVar) == "table" and type(C_CVar.GetCVarBool) == "function" and C_CVar.GetCVarBool("alwaysCompareItems"))
	if always then
		return true
	end

	local shiftDown = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown())
		or (type(IsModifiedClick) == "function" and IsModifiedClick("COMPAREITEMS"))
	if shiftDown then
		return true
	end

	return false
end

-- Observe native comparison requests during our item render. A visible comparison
-- alone may belong to the previous item, so it must not suppress a fresh request.
function ItemRack.GetNativeComparisonRevision()
	local manager = TooltipComparisonManager
	if type(manager)~="table" or type(manager.CompareItem)~="function" or type(hooksecurefunc)~="function" then return end
	local state = ItemRack.nativeComparisonObserver
	if not state or state.manager~=manager then
		state = {manager=manager,revision=0,reused=0}
		local ok = pcall(hooksecurefunc,manager,"CompareItem",function(self,item,tooltip)
			if issecretvalue and (issecretvalue(tooltip) or issecretvalue(item)) then return end
			if self==manager and tooltip==GameTooltip and item then state.revision=state.revision+1 end
		end)
		if not ok then state.failed=true end
		ItemRack.nativeComparisonObserver = state
	end
	if state.failed then return end
	return state.revision
end

-- request a tooltip comparison of a straight item id against currently equipped gear
function ItemRack.ShowBreakoutComparison(owner,nativeRevision)
	if not ItemRack.ShouldCompareBreakoutItems(owner) then
		if ShoppingTooltip1 and ShoppingTooltip1.Hide then ShoppingTooltip1:Hide() end
		if ShoppingTooltip2 and ShoppingTooltip2.Hide then ShoppingTooltip2:Hide() end
		if ShoppingTooltip3 and ShoppingTooltip3.Hide then ShoppingTooltip3:Hide() end
		return
	end
	if ShoppingTooltip1 and ShoppingTooltip1.EnableMouse then ShoppingTooltip1:EnableMouse(false) end
	if ShoppingTooltip2 and ShoppingTooltip2.EnableMouse then ShoppingTooltip2:EnableMouse(false) end
	if ShoppingTooltip3 and ShoppingTooltip3.EnableMouse then ShoppingTooltip3:EnableMouse(false) end
	local observer = ItemRack.nativeComparisonObserver
	if nativeRevision and observer and observer.manager==TooltipComparisonManager and observer.revision>nativeRevision then
		for _,tip in ipairs({ShoppingTooltip1,ShoppingTooltip2}) do
			local ok,shown,tipOwner = pcall(function()
				if tip.IsForbidden and tip:IsForbidden() then return end
				if type(tip.IsShown)=="function" and type(tip.GetOwner)=="function" then return tip:IsShown(),tip:GetOwner() end
			end)
			if ok and not (issecretvalue and (issecretvalue(shown) or issecretvalue(tipOwner)))
				and shown and tipOwner==GameTooltip then
				observer.reused=observer.reused+1
				return
			end
		end
	end
	if type(GameTooltip_ShowCompareItem) == "function" then
		GameTooltip_ShowCompareItem(GameTooltip)
	end
end

function ItemRack.IDTooltip(self,itemID,exactOnly) --itemID is an ItemRack-style ID
	if ItemRackSettings.ShowTooltips ~= "ON" then return end
	if not itemID or itemID == 0 or itemID == "0" then
		ItemRack.AnchorTooltip(self)
		GameTooltip:SetText(EMPTY or "Empty Slot")
		GameTooltip:Show()
		return
	end
	exactOnly = exactOnly and not ItemRack.IsBareItemID(itemID)
	-- Clear any stale character-sheet tooltip anchor so it doesn't interfere
	ItemRack.pendingTooltipAnchor = nil
	ItemRack.pendingTooltipOwner = nil
	ItemRack.AnchorTooltip(self)
	local nativeRevision = ItemRack.GetNativeComparisonRevision()
	local inv,bag,slot = ItemRack.FindItem(itemID,nil,exactOnly) -- queue rows require the saved variant; other callers retain compatible fallback
	if inv then -- item found in player's worn equipment
		GameTooltip:SetInventoryItem("player",inv)
	elseif bag then -- item found in player's bags
		GameTooltip:SetBagItem(bag,slot)
	else --cannot find the item in player's inventory or worn equipment!
		bag,slot = ItemRack.FindInBank(itemID,nil,exactOnly) --try to find the item in the player's bank IF they currently have the bank frame open
		if bag then -- item found in player's bank
			if bag == BANK_CONTAINER or bag == -1 then
				GameTooltip:SetInventoryItem("player",BankButtonIDToInvSlotID(slot))
			else
				GameTooltip:SetBagItem(bag,slot)
			end
		else -- item is completely missing (no such strict OR baseID found anywhere): it's not in inventory, bank or worn items
			itemID = ItemRack.IRStringToItemString(ItemRack.UpdateIRString(itemID)) -- ensure the stored ID is brought up to date, then generate a regular ItemString from it which can be used to display the required tooltip
			GameTooltip:SetHyperlink(itemID)
		end
	end
	local shrunk = ItemRack.ShrinkTooltip(self)
	GameTooltip:Show()
	if not shrunk then
		ItemRack.ShowBreakoutComparison(self,nativeRevision)
	else
		if ShoppingTooltip1 and ShoppingTooltip1.Hide then ShoppingTooltip1:Hide() end
		if ShoppingTooltip2 and ShoppingTooltip2.Hide then ShoppingTooltip2:Hide() end
		if ShoppingTooltip3 and ShoppingTooltip3.Hide then ShoppingTooltip3:Hide() end
	end
	
	-- Suppress WoW's default compare tooltips if MenuOnShift is active
	-- Otherwise holding shift to open the menu covers the screen in 3 tooltips
	if ItemRackSettings.MenuOnShift=="ON" and IsShiftKeyDown() then
		if ShoppingTooltip1 then ShoppingTooltip1:Hide() end
		if ShoppingTooltip2 then ShoppingTooltip2:Hide() end
	end
end

function ItemRack.ClearTooltip(self)
	GameTooltip:Hide()
	if ShoppingTooltip1 and ShoppingTooltip1.Hide then ShoppingTooltip1:Hide() end
	if ShoppingTooltip2 and ShoppingTooltip2.Hide then ShoppingTooltip2:Hide() end
	if ShoppingTooltip3 and ShoppingTooltip3.Hide then ShoppingTooltip3:Hide() end
	ItemRack.StopTimer("TooltipUpdate")
	ItemRack.TooltipType = nil
	ItemRack.TooltipOwner = nil
	ItemRack.defaultTooltipAnchorOwner = nil
	if type(ResetCursor) == "function" then
		ResetCursor()
	end
end

function ItemRack.GetMenuFrameTooltipSide(menuFrame)
	local targetFrame = menuFrame or ItemRackMenuFrame
	local uiScale = (UIParent and type(UIParent.GetEffectiveScale) == "function" and UIParent:GetEffectiveScale()) or 1
	local frameScale = (targetFrame and type(targetFrame.GetEffectiveScale) == "function" and targetFrame:GetEffectiveScale()) or uiScale
	local scaleRatio = frameScale / uiScale
	local right = ((targetFrame and type(targetFrame.GetRight) == "function" and targetFrame:GetRight()) or 0) * scaleRatio
	local left = ((targetFrame and type(targetFrame.GetLeft) == "function" and targetFrame:GetLeft()) or 0) * scaleRatio
	local screenWidth = (UIParent and type(UIParent.GetWidth) == "function" and UIParent:GetWidth())
		or (type(GetScreenWidth) == "function" and GetScreenWidth())
		or 1920
	local spaceRight = screenWidth - right
	local spaceLeft = left
	if spaceRight >= spaceLeft then
		return "ANCHOR_RIGHT"
	else
		return "ANCHOR_LEFT"
	end
end

-- Read-only, opt-in evidence for comparison movement. Do not reposition a
-- tooltip from these hooks: capture the actual writer and rendered geometry.
function ItemRack.RecordTooltipAnchor(label, tip, event, point, relative, anchor, x, y)
	local trace = ItemRack.TooltipAnchorTrace
	if not trace or trace.status ~= "capturing" or trace.recording then return end
	local now = GetTime()
	if now >= trace.untilTime then trace.status="expired"; return end
	if tip ~= _G[label] or not GameTooltip or not ItemRack.TooltipOwner then return end
	if (tip.IsForbidden and tip:IsForbidden()) or (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then return end
	if type(GameTooltip.GetOwner) ~= "function" then return end
	local ok, owner = pcall(GameTooltip.GetOwner, GameTooltip)
	if not ok or (issecretvalue and issecretvalue(owner)) or owner ~= ItemRack.TooltipOwner then return end
	trace.recording = true
	if event ~= "SetPoint" and type(tip.GetPoint) == "function" then
		local readOK
		readOK, point, relative, anchor, x, y = pcall(tip.GetPoint, tip, 1)
		if not readOK then point="<error>"; relative=nil; anchor=nil; x=nil; y=nil end
	end
	point,anchor,x,y = ItemRack.MenuDiagnosticValue(point),ItemRack.MenuDiagnosticValue(anchor),ItemRack.MenuDiagnosticValue(x),ItemRack.MenuDiagnosticValue(y)
	local relativeName = ItemRack.MenuDiagnosticValue(relative)
	if relativeName == "<table>" or relativeName == "<userdata>" then
		local nameOK, name = pcall(function() return relative.GetName and relative:GetName() end)
		if nameOK and name then relativeName=ItemRack.MenuDiagnosticValue(name) end
	end
	if type(anchor) == "number" then x,y,anchor=anchor,x,point end
	local entry = {frame=label,event=event,time=now,point=point,relative=relativeName,anchor=anchor,x=x,y=y,
		top=ItemRack.MenuDiagnosticCall(tip.GetTop,tip),bottom=ItemRack.MenuDiagnosticCall(tip.GetBottom,tip),
		height=ItemRack.MenuDiagnosticCall(tip.GetHeight,tip),scale=ItemRack.MenuDiagnosticCall(tip.GetEffectiveScale,tip)}
	trace.recording = nil
	local signature = tostring(point)..":"..tostring(relativeName)..":"..tostring(anchor)..":"..tostring(x)..":"..tostring(y)
		..":"..tostring(entry.top)..":"..tostring(entry.bottom)..":"..tostring(entry.height)..":"..tostring(entry.scale)
	local key = label..":"..event
	if ItemRack.TooltipAnchorLast[key] == signature then return end
	ItemRack.TooltipAnchorLast[key] = signature
	if #trace.entries >= 128 then trace.status="limit"; return end
	if event ~= "OnUpdate" and type(debugstack) == "function" then
		local stackOK, stack = pcall(debugstack, 3, 8, 0)
		if stackOK and not (issecretvalue and issecretvalue(stack)) and type(stack) == "string" then
			entry.caller = string.sub(stack,1,640)
		end
	end
	trace.entries[#trace.entries+1] = entry
	if #trace.entries == 128 then trace.status="limit" end
end

function ItemRack.StartTooltipAnchorTrace()
	ItemRack.TooltipAnchorTrace = {status="capturing",started=GetTime(),untilTime=GetTime()+10,entries={}}
	ItemRack.TooltipAnchorLast = {}
	ItemRack.TooltipAnchorHooks = ItemRack.TooltipAnchorHooks or {}
	for label,tip in pairs({GameTooltip=GameTooltip,ShoppingTooltip1=ShoppingTooltip1,ShoppingTooltip2=ShoppingTooltip2}) do
		if not (tip.IsForbidden and tip:IsForbidden()) then
			local frameName = label
			local hooks = ItemRack.TooltipAnchorHooks[tip] or {}
			ItemRack.TooltipAnchorHooks[tip] = hooks
			if not hooks.point and type(hooksecurefunc)=="function" and type(tip.SetPoint)=="function" then
				hooks.point=pcall(hooksecurefunc,tip,"SetPoint",function(self,...) ItemRack.RecordTooltipAnchor(frameName,self,"SetPoint",...) end)
			end
			if type(tip.HookScript)=="function" then
				if not hooks.update then hooks.update=pcall(tip.HookScript,tip,"OnUpdate",function(self) ItemRack.RecordTooltipAnchor(frameName,self,"OnUpdate") end) end
				if not hooks.size then hooks.size=pcall(tip.HookScript,tip,"OnSizeChanged",function(self) ItemRack.RecordTooltipAnchor(frameName,self,"OnSizeChanged") end) end
			end
		end
	end
end

function ItemRack.GetTooltipAnchorTraceReport(fullDump)
	local trace = ItemRack.TooltipAnchorTrace
	if not trace then return {status="off",retained=0,entries={}} end
	local status = trace.status
	if status=="capturing" and GetTime()>=trace.untilTime then status="expired" end
	local first = fullDump and 1 or math.max(1,#trace.entries-15)
	local entries = {}
	for i=first,#trace.entries do entries[#entries+1]=trace.entries[i] end
	return {status=status,started=trace.started,untilTime=trace.untilTime,retained=#trace.entries,
		omitted=first-1,capacity=128,entries=entries}
end

-- Keep a targeted capture copyable without exporting bags, sets or other logs.
-- Repeated caller stacks are printed once and referenced by their row's ID.
function ItemRack.FormatTooltipAnchorTraceReport()
	local report = ItemRack.GetTooltipAnchorTraceReport(true)
	local observer = ItemRack.nativeComparisonObserver or {}
	local function value(v,maxLength)
		return (tostring(ItemRack.MenuDiagnosticValue(v,maxLength)):gsub("%c"," "))
	end
	local lines = {"=== ITEMRACK TOOLTIP ANCHOR TRACE ===",
		"ItemRack="..value(ItemRack.Version).." build="..value(ItemRack.BuildID),
		"comparisonPolicy=native-per-render-v1 observed="..value(observer.revision or 0).." duplicatesSkipped="..value(observer.reused or 0),
		"status="..value(report.status).." retained="..value(report.retained).." capacity="..value(report.capacity)
			.." started="..value(report.started).." until="..value(report.untilTime),
		"GT=GameTooltip; ST1=ShoppingTooltip1; ST2=ShoppingTooltip2; caller=stack ID (0 means no stack)",
		"# | time | frame | event | point | relative | anchor | x | y | top | bottom | height | scale | caller"}
	local aliases = {GameTooltip="GT",ShoppingTooltip1="ST1",ShoppingTooltip2="ST2"}
	local callers, callerIDs = {}, {}
	for i,entry in ipairs(report.entries) do
		local caller = entry.caller
		local id = 0
		if caller then
			caller = value(caller,640)
			id = callerIDs[caller]
			if not id then
				callers[#callers+1] = caller
				id = #callers
				callerIDs[caller] = id
			end
		end
		local row = {tostring(i)}
		for _,key in ipairs({"time","frame","event","point","relative","anchor","x","y","top","bottom","height","scale"}) do
			local v = value(entry[key])
			row[#row+1] = (key=="frame" or key=="relative") and (aliases[v] or v) or v
		end
		row[#row+1] = tostring(id)
		lines[#lines+1] = table.concat(row," | ")
	end
	lines[#lines+1] = "=== CALLER STACKS (each unique stack printed once) ==="
	for i,caller in ipairs(callers) do lines[#lines+1] = tostring(i).." | "..caller end
	return table.concat(lines,"\n")
end

function ItemRack.AnchorTooltip(owner, isRefresh)
	-- Character sheet anchoring: only applies when the menu is docked to a character
	-- sheet slot AND the owner is part of that menu context (a menu popup item or the
	-- character slot itself). This prevents options-panel or quick-access tooltips from
	-- incorrectly snapping to character sheet anchor positions.
	local ownerName = (owner and type(owner.GetName) == "function") and owner:GetName() or ""
	local isCharacterMenuContext = ItemRackMenuFrame and ItemRackMenuFrame:IsVisible()
		and string.match(ItemRack.menuDockedTo or "", "^Character")
		and (string.match(ownerName, "^ItemRackMenu%d") or string.match(ownerName, "^Character"))
	if isCharacterMenuContext or ItemRackSettings.TooltipFollow=="ON" then
		ItemRack.defaultTooltipAnchorOwner = nil
	end

	if isCharacterMenuContext then
		local name = ItemRack.menuDockedTo
		local isPopoutButton = string.match(ownerName, "^ItemRackMenu%d")
		local slot
		for i=0,19 do
			if name=="Character"..ItemRack.SlotInfo[i].name then
				slot = i
			end
		end
		
		if slot then
			if isPopoutButton then
				-- Anchor directly to ItemRackMenuFrame using native SetOwner so the
				-- tooltip sits outside all breakout columns without needing ANCHOR_NONE.
				GameTooltip:SetOwner(ItemRackMenuFrame, ItemRack.GetMenuFrameTooltipSide())
			else
				-- Tooltips for the character sheet slot itself (when hovering the slot while menu is open):
				if slot == 0 or (slot >= 16 and slot <= 18) then
					GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
				elseif slot==1 or slot==2 or slot==3 or slot==15 or slot==5 or slot==4 or slot==19 or slot==9 then
					if ItemRackSettings.LeftSlotsGoRight == "ON" then
						GameTooltip:SetOwner(ItemRackMenuFrame, ItemRack.GetMenuFrameTooltipSide())
					else
						GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
					end
				else
					if ItemRackSettings.RightSlotsGoLeft == "ON" then
						GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
					else
						GameTooltip:SetOwner(ItemRackMenuFrame, ItemRack.GetMenuFrameTooltipSide())
					end
				end
			end
		else
			-- Default toolbar buttons: anchor away from nearest screen edge
			if owner:GetCenter() < GetScreenWidth()/2 then
				GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
			else
				GameTooltip:SetOwner(owner,"ANCHOR_LEFT")
			end
		end
	elseif ItemRackSettings.TooltipFollow=="ON" then
		if ItemRackPinnedMenuFrame and type(ItemRackPinnedMenuFrame.IsVisible)=="function" and ItemRackPinnedMenuFrame:IsVisible() and string.match(ownerName, "^ItemRackPinnedMenu%d") then
			GameTooltip:SetOwner(ItemRackPinnedMenuFrame, ItemRack.GetMenuFrameTooltipSide(ItemRackPinnedMenuFrame))
		elseif ItemRackMenuFrame and type(ItemRackMenuFrame.IsVisible)=="function" and ItemRackMenuFrame:IsVisible() and string.match(ownerName, "^ItemRackMenu%d") then
			GameTooltip:SetOwner(ItemRackMenuFrame, ItemRack.GetMenuFrameTooltipSide())
		elseif owner.GetLeft and owner:GetLeft() and owner:GetLeft()<400 then
			GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
		else
			GameTooltip:SetOwner(owner,"ANCHOR_LEFT")
		end
	else
		-- Content/cooldown refreshes must not repeatedly clear SetOwner or undo a
		-- tooltip addon's default-anchor hook (e.g. TipTac's Mouse Anchor). Keep
		-- refreshing the item, but acquire placement again after a hide, owner
		-- change or explicit ItemRack anchor. Fresh tooltips still initialize it.
		if isRefresh and owner and ItemRack.defaultTooltipAnchorOwner == owner
			and type(GameTooltip.GetOwner) == "function" and GameTooltip:GetOwner() == owner
			and type(GameTooltip.IsShown) == "function" and GameTooltip:IsShown() then
			return
		end
		GameTooltip_SetDefaultAnchor(GameTooltip,owner)
		ItemRack.defaultTooltipAnchorOwner = owner
	end
end

-- display the tooltip created in the functions above, once a second if item has a cooldown
function ItemRack.TooltipUpdate()
	if ItemRack.TooltipType then
		local cooldown
		ItemRack.AnchorTooltip(ItemRack.TooltipOwner, true)
		local nativeRevision = ItemRack.GetNativeComparisonRevision()
		if ItemRack.TooltipType=="BAG" then
			if ItemRack.TooltipBag == BANK_CONTAINER or ItemRack.TooltipBag == -1 then
				GameTooltip:SetInventoryItem("player",BankButtonIDToInvSlotID(ItemRack.TooltipSlot))
				cooldown = 0
			else
				GameTooltip:SetBagItem(ItemRack.TooltipBag,ItemRack.TooltipSlot)
				cooldown = GetContainerItemCooldown(ItemRack.TooltipBag,ItemRack.TooltipSlot) or 0
			end
		else
			GameTooltip:SetInventoryItem("player",ItemRack.TooltipSlot)
			cooldown = GetInventoryItemCooldown("player",ItemRack.TooltipSlot) or 0
		end
		local shrunk = ItemRack.ShrinkTooltip(ItemRack.TooltipOwner) -- if TinyTooltips on, shrink it
		if ItemRack.TooltipType=="INVENTORY" and ItemRack.TooltipBag then
			GameTooltip:AddLine("Queued: "..ItemRack.TooltipBag)
		end
		GameTooltip:Show()
		if not shrunk then
			ItemRack.ShowBreakoutComparison(ItemRack.TooltipOwner,nativeRevision)
		else
			if ShoppingTooltip1 and ShoppingTooltip1.Hide then ShoppingTooltip1:Hide() end
			if ShoppingTooltip2 and ShoppingTooltip2.Hide then ShoppingTooltip2:Hide() end
			if ShoppingTooltip3 and ShoppingTooltip3.Hide then ShoppingTooltip3:Hide() end
		end
		
		-- Suppress WoW's default compare tooltips if MenuOnShift is active
		if ItemRackSettings.MenuOnShift=="ON" and IsShiftKeyDown() then
			if ShoppingTooltip1 then ShoppingTooltip1:Hide() end
			if ShoppingTooltip2 then ShoppingTooltip2:Hide() end
		end
		
		if cooldown==0 then
			-- stop updates if this item has no cooldown
			ItemRack.StopTimer("TooltipUpdate")
			-- Preserve ItemRack.TooltipType so modifier refreshes (Shift/Ctrl) keep active context
		else
			ItemRack.StartTimer("TooltipUpdate",1)
		end
	end

end

-- normal tooltip for options
function ItemRack.OnTooltip(self,line1,line2)
	if ItemRackSettings.ShowTooltips=="ON" then
		ItemRack.AnchorTooltip(self)
		if line1 then
			GameTooltip:AddLine(line1)
			GameTooltip:AddLine(line2,.8,.8,.8,1)
			GameTooltip:Show()
			return
		else
			local name = self:GetName() or ""
			for i=1,#(ItemRack.TooltipInfo) do
				if ItemRack.TooltipInfo[i][1]==name and ItemRack.TooltipInfo[i][2] then
					GameTooltip:AddLine(ItemRack.TooltipInfo[i][2])
					GameTooltip:AddLine(ItemRack.TooltipInfo[i][3],.8,.8,.8,1)
					GameTooltip:Show()
					return
				end
			end
		end
	end
end

function ItemRack.ShrinkTooltip(owner)
	-- Determine whether this tooltip should be shrunk based on context
	local shouldShrink = false

	if ItemRackSettings.TinyTooltips == "ON" then
		-- Global tiny tooltips: shrink everything
		shouldShrink = true
	else
	-- Check quick-access-only settings
		if ItemRackSettings.TinyTooltipsQuickAccess == "ON" and owner and type(owner.GetName) == "function" then
			local ownerName = owner:GetName() or ""
			-- Only apply tiny tooltips when the menu is docked to a quick access button
			-- (not character sheet popouts, not options panel menus)
			local isQuickAccessContext = ItemRack.menuDockedTo and string.match(ItemRack.menuDockedTo, "^ItemRackButton%d")
			local isMenuPopupItem = string.match(ownerName, "^ItemRackMenu%d")
			local isMainSlotButton = string.match(ownerName, "^ItemRackButton%d")

			if isQuickAccessContext or isMainSlotButton then
				-- Quick access context (docked button or its popup menu)
				if ItemRackSettings.TinyTooltipsSubMenusOnly == "ON" then
					-- Only shrink popup sub-menu items, not the main slot button
					shouldShrink = isMenuPopupItem and true or false
				else
					-- Shrink both main slot buttons and popup items (but not slot 20)
					local ownerID = (type(owner.GetID) == "function") and owner:GetID()
					if isMenuPopupItem then
						shouldShrink = true
					elseif isMainSlotButton and ownerID and ownerID < 20 then
						shouldShrink = true
					end
				end
			end
		end
	end

	if shouldShrink then
		local r,g,b = GameTooltipTextLeft1:GetTextColor()
		local name = GameTooltipTextLeft1:GetText()
		local line,charge,durability,cooldown
		for i=2,GameTooltip:NumLines() do
			line = _G["GameTooltipTextLeft"..i]
			if line:IsVisible() then
				line = line:GetText() or ""
				if string.match(line,ItemRack.DURABILITY_PATTERN) then
					durability = line
				end
				local cdPattern = ItemRack.COOLDOWN_PATTERN or (COOLDOWN_REMAINING and ItemRack.FormatStringToPattern and ItemRack.FormatStringToPattern(COOLDOWN_REMAINING, nil, false))
				if cdPattern and string.match(line,cdPattern) then
					cooldown = line
				end
				for j in pairs(ItemRack.CHARGES_PATTERNS) do
					if string.find(line,ItemRack.CHARGES_PATTERNS[j]) then
						charge = line
					end
				end
			end
		end
		-- Use SetText to clear existing content without re-anchoring
		-- (calling AnchorTooltip here would cause circular anchor errors)
		GameTooltip:SetText(name or "", r, g, b)
		GameTooltip:AddLine(charge,1,1,1)
		GameTooltip:AddLine(durability,1,1,1)
		GameTooltip:AddLine(cooldown,1,1,1)
		if ShoppingTooltip1 and ShoppingTooltip1.Hide then ShoppingTooltip1:Hide() end
		if ShoppingTooltip2 and ShoppingTooltip2.Hide then ShoppingTooltip2:Hide() end
		if ShoppingTooltip3 and ShoppingTooltip3.Hide then ShoppingTooltip3:Hide() end
		return true
	end
	return false
end

function ItemRack.SetTooltip(self,setname)
	if ItemRackSettings.ShowTooltips ~= "ON" then return end
	if ItemRack.HybridSet and ItemRackUser and ItemRackUser.CurrentSet and self and self.GetID and self:GetID()==20 then
		ItemRack.AnchorTooltip(self)
		GameTooltip:AddLine("ItemRack: Hybrid Set", 1, 0.82, 0)
		GameTooltip:AddLine("Active Queue: |cFFFFFFFF" .. tostring(ItemRackUser.CurrentSet) .. "|r", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Equipped Gear: |cFF00FF00" .. tostring(ItemRack.HybridSet) .. "|r", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Left-Click: Fully switch to " .. tostring(ItemRack.HybridSet), 1, 1, 1)
		GameTooltip:Show()
		return
	end
	local set = setname and ItemRackUser.Sets[setname] and ItemRackUser.Sets[setname].equip
	if set then
		local itemName,itemColor
		ItemRack.AnchorTooltip(self)
		if ItemRack.CustomHybridOwner and self and self.GetID and self:GetID()==20 then
			GameTooltip:AddLine("ItemRack: Custom Gear", 1, 0.82, 0)
			GameTooltip:AddLine("Active Queue: |cFFFFFFFF" .. tostring(ItemRack.CustomHybridOwner) .. "|r", 0.8, 0.8, 0.8)
			GameTooltip:AddLine("Equipped Gear: |cFFFF8C00" .. tostring(_G.CUSTOM) .. "|r", 0.8, 0.8, 0.8)
			GameTooltip:AddLine("Left-Click: Re-equip " .. tostring(ItemRack.CustomHybridOwner), 1, 1, 1)
		else
			GameTooltip:AddLine(setname)
		end
		if ItemRackSettings.TinyTooltips~="ON" then
			for i=0,19 do
				if set[i] then
					itemName = ItemRack.GetInfoByID(set[i])
					if itemName then
						if itemName~="(empty)" and ItemRack.GetCountByID(set[i])==0 then
							if not ItemRack.FindInBank(set[i]) then
								itemColor = "FFFF1111"
							else
								itemColor = "FF4C80FF"
							end
						elseif itemName~="(empty)" and ItemRackSettings.TooltipColorUnEquipped=="ON" and not ItemRack.MatchesStoredItemFields(set[i], ItemRack.GetID(i)) then
							itemColor = "FFFF8C00"
						else
							itemColor = "FFAAAAAA"
						end
						GameTooltip:AddLine("|cFFFFFFFF"..ItemRack.SlotInfo[i].real..": |c"..itemColor..itemName)
					end
				end
			end
		end
		GameTooltip:Show()
	end
end

--[[ Notify ]]

function ItemRack.Notify(msg)
--	PlaySound("GnomeExploration")
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
	if SCT_Display then -- send via SCT if it exists
		SCT_Display(msg,{r=.2,g=.7,b=.9})
	elseif SHOW_COMBAT_TEXT=="1" and type(CombatText_AddMessage)=="function" then
		CombatText_AddMessage(msg, CombatText_StandardScroll, .2, .7, .9) -- or default UI's SCT
	else
		-- send vis UIErrorsFrame if neither SCT exists
		UIErrorsFrame:AddMessage(msg,.2,.7,.9,1,UIERRORS_HOLD_TIME)
	end
	if ItemRackSettings.NotifyChatAlso=="ON" then
		DEFAULT_CHAT_FRAME:AddMessage("|cff33b2e5"..msg)
	end
end

function ItemRack.CooldownUpdate()
	local start,duration,enable,name,remain
	if type(ItemRack.EnsureCooldownState) ~= "function"
	or type(ItemRack.ObserveItemCooldown) ~= "function" then
		if not ItemRack.CooldownAuthorityUnavailableReported then
			ItemRack.CooldownAuthorityUnavailableReported = true
			ItemRack.Print("Cooldown tracking could not start because its state module did not load. Other ItemRack features will continue working; reinstall the complete addon package if this persists.")
		end
		return
	end
	ItemRack.CooldownAuthorityUnavailableReported = nil
	local cooldownState = ItemRack.EnsureCooldownState()
	ItemRack.ItemsUsedCooldownGeneration = ItemRack.ItemsUsedCooldownGeneration or {}
	for i in pairs(ItemRackUser.ItemsUsed) do
		local trackedGeneration = ItemRack.ItemsUsedCooldownGeneration[i]
		if cooldownState.generation > 0 and trackedGeneration ~= cooldownState.generation then
			-- This use predates a reset boundary. A post-boundary genuine use records
			-- the current generation in ReflectItemUse and remains eligible.
			ItemRackUser.ItemsUsed[i] = nil
			ItemRack.ItemsUsedCooldownGeneration[i] = nil
		else
			start,duration,enable = GetItemCooldown(i)
			local observed = ItemRack.ObserveItemCooldown(i,i,start,duration,enable,"notification")
			local status = observed.status
			if status == "arena_reset" or status == "arena_stale_sample" then
			-- Arena entry resets item cooldowns. Retire notification tracking
			-- silently; a delayed stale API sample must not announce readiness.
				ItemRackUser.ItemsUsed[i] = nil
				ItemRack.ItemsUsedCooldownGeneration[i] = nil
			elseif ItemRackUser.ItemsUsed[i]<3 then
			ItemRackUser.ItemsUsed[i] = ItemRackUser.ItemsUsed[i] + 1 -- count for 3 seconds before seeing if this is a real cooldown
			elseif observed.active then
			start = observed.start
			duration = observed.duration
			remain = duration - (GetTime()-start)
			if start>0 then
				if ItemRackUser.ItemsUsed[i]<5 then
					if remain>29 then
						ItemRackUser.ItemsUsed[i] = 30 -- first actual cooldown greater than 30 seconds, tag it for 30+0 notify
					elseif remain>5 then
						ItemRackUser.ItemsUsed[i] = 5 -- first actual cooldown less than 30 but greater than 5, tag for 0 notify
					end
				end
			end
			if ItemRackUser.ItemsUsed[i]==30 and start>0 and remain<30 then
				if ItemRackSettings.NotifyThirty=="ON" then
					name = GetItemInfo(i)
					if name then
						ItemRack.Notify(name.." ready soon!")
					end
				end
				ItemRackUser.ItemsUsed[i]=5 -- tag for just 0 notify now
			end
			elseif observed.known then
			if ItemRackUser.ItemsUsed[i]==5 then
				if ItemRackSettings.Notify=="ON" then
					name = GetItemInfo(i)
					if name then
						ItemRack.Notify(name.." ready!")
					end
				end
			end
			ItemRackUser.ItemsUsed[i] = nil
			ItemRack.ItemsUsedCooldownGeneration[i] = nil
			end
		end
	end

	-- update cooldown numbers
	if ItemRackSettings.CooldownCount=="ON" then
		ItemRack.WriteButtonCooldowns()
		ItemRack.WriteMenuCooldowns()
	end

	if ItemRack.PeriodicQueueCheck then
		ItemRack.PeriodicQueueCheck()
	end
end

--[[ Character sheet menus ]]

function ItemRack.IsEquipmentManagerOpen()
	if PaperDollFrame and PaperDollFrame.EquipmentManagerPane and PaperDollFrame.EquipmentManagerPane:IsShown() then
		return true
	end
	if _G.PaperDollEquipmentManagerPane and _G.PaperDollEquipmentManagerPane:IsShown() then
		return true
	end
	if GearManagerDialog and GearManagerDialog:IsShown() then
		return true
	end
	if EquipmentFlyoutFrame and EquipmentFlyoutFrame:IsShown() then
		return true
	end
	if _G.EquipmentFlyoutFrame and _G.EquipmentFlyoutFrame:IsShown() then
		return true
	end
	if PaperDollFrame and PaperDollFrame.currentSideBar and PaperDollFrame.EquipmentManagerPane and PaperDollFrame.currentSideBar == PaperDollFrame.EquipmentManagerPane then
		return true
	end
	return false
end

function ItemRack.PaperDollItemSlotButton_UpdateTooltip(self)
	if CursorUpdate then
		CursorUpdate(self)
	end
end

ItemRack.oldPaperDollItemSlotButton_OnEnter = PaperDollItemSlotButton_OnEnter
-- XML slot scripts can forward to the global OnEnter name at call time.
-- Dispatch their native call once without re-running ItemRack's menu logic.
function ItemRack.CallCharacterSlotOnEnter(self)
	local native = ItemRack.oldPaperDollItemSlotButton_OnEnter
	if self._ItemRackCallingSlotOnEnter then
		if not self._ItemRackNativeSlotOnEnterCalled then
			self._ItemRackNativeSlotOnEnterCalled = true
			if native and native ~= PaperDollItemSlotButton_OnEnter then return native(self) end
		end
		return
	end
	local handler = self._ItemRackOriginalOnEnter or native
	if handler == PaperDollItemSlotButton_OnEnter then handler = native end
	if type(handler) ~= "function" then return end
	self._ItemRackCallingSlotOnEnter = true
	self._ItemRackNativeSlotOnEnterCalled = handler == native
	local ok,err = pcall(handler,self)
	self._ItemRackCallingSlotOnEnter = nil
	self._ItemRackNativeSlotOnEnterCalled = nil
	if not ok then error(err,0) end
end

function PaperDollItemSlotButton_OnEnter(self)
	if not self then return end
	if self._ItemRackCallingSlotOnEnter then return ItemRack.CallCharacterSlotOnEnter(self) end
	if self and (self.UpdateTooltip == ItemRack.oldPaperDollItemSlotButton_OnEnter or self.UpdateTooltip == PaperDollItemSlotButton_OnEnter) then
		self.UpdateTooltip = ItemRack.PaperDollItemSlotButton_UpdateTooltip
	end
	if ItemRackSettings.CharacterSheetMenus ~= "ON" or ItemRack.IsEquipmentManagerOpen() then
		ItemRack.pendingTooltipAnchor = nil
		ItemRack.pendingTooltipOwner = nil
		ItemRack.pendingTooltipVerticalOwner = nil
		if ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo then
			ItemRackMenuFrame:Hide()
			ItemRack.menuDockedTo = nil
		end
		ItemRack.CallCharacterSlotOnEnter(self)
		return
	end

	local name = self:GetName()
	local isMenuOpening = ItemRack.menuDockedTo~=name and (ItemRackSettings.MenuOnShift=="OFF" or IsShiftKeyDown()) and ItemRackSettings.CharacterSheetMenus=="ON"
	
	-- We must build the menu BEFORE rendering the tooltip, so ItemRackMenuFrame exists with current dimensions
	if isMenuOpening then
		ItemRack.DockMenuToCharacterSheet(self)
	end

	local isMenuOpen = ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo == name
	
	local slot
	for i=0,19 do
		if name=="Character"..ItemRack.SlotInfo[i].name then
			slot = i
			break
		end
	end
	
	-- Call the captured handler (or fallback to original) FIRST, completely untouched.
	-- We MUST NOT modify GameTooltip.SetOwner or any other secure table — doing so
	-- taints the GameTooltip table, which propagates to Blizzard action bar OnEnter
	-- handlers and causes ADDON_ACTION_BLOCKED errors on protected calls like SetShown().
	-- A previous flyout row must not offset this newly hovered character slot.
	ItemRack.pendingTooltipVerticalOwner = nil
	ItemRack.CallCharacterSlotOnEnter(self)
	
	-- Bind UpdateTooltip to our safe updater that refreshes cursor state without wiping the tooltip
	-- or resetting the anchor back to the slot button every 0.2s (preventing tooltip flicker loops).
	if self then
		self.UpdateTooltip = ItemRack.PaperDollItemSlotButton_UpdateTooltip
	end

	-- AFTER the secure handler and its post-hooks have finished, reposition the
	-- tooltip outside the breakout menu when the menu opens to the right of the slot.
	if isMenuOpen and slot then
		local menuOnRight
		if slot == 0 or (slot >= 16 and slot <= 18) then
			menuOnRight = false
		elseif slot==1 or slot==2 or slot==3 or slot==15 or slot==5 or slot==4 or slot==19 or slot==9 then
			menuOnRight = (ItemRackSettings.LeftSlotsGoRight == "ON")
		else
			menuOnRight = (ItemRackSettings.RightSlotsGoLeft ~= "ON")
		end
		
		if menuOnRight then
			local side = ItemRack.GetMenuFrameTooltipSide and ItemRack.GetMenuFrameTooltipSide() or "ANCHOR_RIGHT"
			if side == "ANCHOR_RIGHT" then
				ItemRack.pendingTooltipOwner = ItemRackMenuFrame
				ItemRack.pendingTooltipAnchor = "ANCHOR_RIGHT"
			else
				ItemRack.pendingTooltipOwner = self
				ItemRack.pendingTooltipAnchor = "ANCHOR_LEFT"
			end
			ItemRack.ApplyTooltipAnchor()
		else
			ItemRack.pendingTooltipAnchor = nil
			ItemRack.pendingTooltipOwner = nil
		end
	else
		ItemRack.pendingTooltipAnchor = nil
		ItemRack.pendingTooltipOwner = nil
	end
end

-- Some clients bind the character-slot OnEnter script or UpdateTooltip field to
-- the function object that existed when Blizzard created the frame. Furthermore,
-- addons loaded earlier in alphabetical sequence (e.g. GearQuest) may have hooked
-- the button's OnEnter script before ItemRack loaded.
-- Replace the slot script with ItemRack's wrapper while capturing and chaining
-- any existing handler (native or third-party) so all hooks execute safely.
function ItemRack.RegisterCharacterSlotOnEnterHandlers()
	local registered = 0
	for i=0,19 do
		local slotInfo = ItemRack.SlotInfo[i]
		local button = slotInfo and _G["Character"..slotInfo.name]
		if button then
			local updated = false
			if button.GetScript and button.SetScript
			and not button._ItemRackSlotOnEnterRegistered
			and button:GetScript("OnEnter") ~= PaperDollItemSlotButton_OnEnter then
				button._ItemRackOriginalOnEnter = button:GetScript("OnEnter")
				button:SetScript("OnEnter", PaperDollItemSlotButton_OnEnter)
				button._ItemRackSlotOnEnterRegistered = true
				updated = true
			end
			if button.UpdateTooltip == ItemRack.oldPaperDollItemSlotButton_OnEnter
			or button.UpdateTooltip == PaperDollItemSlotButton_OnEnter then
				button.UpdateTooltip = ItemRack.PaperDollItemSlotButton_UpdateTooltip
				updated = true
			end
			if updated then
				registered = registered + 1
			end
		end
	end
	return registered
end

-- Apply the stored character-slot tooltip anchor after PaperDollItemSlotButton_OnEnter
-- and asynchronous tooltip refreshes, without setting ANCHOR_NONE (which would cause
-- GameTooltip_ShowCompareItem to wipe all points when comparison tooltips slide).
function ItemRack.ApplyTooltipAnchor()
	local anchor = ItemRack.pendingTooltipAnchor
	local owner = ItemRack.pendingTooltipOwner
	if not anchor or not owner then return end

	-- Only re-apply if we're still in a character-sheet tooltip context.
	-- If menuDockedTo has changed (e.g. moved to options panel), the pending
	-- anchor is stale and should be discarded.
	if not (ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo and string.match(ItemRack.menuDockedTo, "^Character")) then
		ItemRack.pendingTooltipAnchor = nil
		ItemRack.pendingTooltipOwner = nil
		ItemRack.pendingTooltipVerticalOwner = nil
		return
	end
	
	local tooltipOwner = GameTooltip:GetOwner()
	if not tooltipOwner or not tooltipOwner.GetName then return end
	local ownerName = tooltipOwner:GetName() or ""
	
	-- Only the docked character slot belongs to this manual offset context.
	-- Flyout buttons use native SetOwner(ItemRackMenuFrame, ...); options,
	-- quick-access buttons and other character slots must remain untouched.
	if ownerName ~= ItemRack.menuDockedTo then
		ItemRack.pendingTooltipAnchor = nil
		ItemRack.pendingTooltipOwner = nil
		ItemRack.pendingTooltipVerticalOwner = nil
		return
	end
	
	GameTooltip:ClearAllPoints()
	if anchor == "ANCHOR_RIGHT" then
		GameTooltip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 0, 0)
	elseif anchor == "ANCHOR_LEFT" then
		GameTooltip:SetPoint("TOPRIGHT", owner, "TOPLEFT", 0, 0)
	elseif anchor == "ANCHOR_BOTTOMLEFT" then
		GameTooltip:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, 0)
	end
end

-- Reapply the scoped positioning after item-data display/refresh. Native layout
-- remains disabled while these manual points own the active tooltip position.
hooksecurefunc(GameTooltip, "Show", function(self)
	if ItemRack.pendingTooltipAnchor and ItemRack.pendingTooltipOwner and ItemRackMenuFrame:IsVisible() then
		ItemRack.ApplyTooltipAnchor()
	end
end)

-- Clear the pending anchor immediately when the tooltip natively vanishes,
-- preventing our custom override from randomly hijacking completely unrelated tooltips.
GameTooltip:HookScript("OnHide", function()
	ItemRack.pendingTooltipAnchor = nil
	ItemRack.pendingTooltipOwner = nil
	ItemRack.pendingTooltipVerticalOwner = nil
end)

if ItemRackMenuFrame then
	ItemRackMenuFrame.UpdateTooltip = function(self)
		if ItemRack.TooltipOwner and ItemRack.TooltipOwner.UpdateTooltip then
			ItemRack.TooltipOwner:UpdateTooltip()
		end
	end
end

function ItemRack.DockMenuToCharacterSheet(self)
	local name = self:GetName()
	local slot
	for i=0,19 do
		if name=="Character"..ItemRack.SlotInfo[i].name then
			slot = i
		end
	end
	if slot then
		if slot==0 or (slot>=16 and slot<=18) then
			-- Bottom/weapon slots: always dock vertically
			ItemRack.DockWindows("TOPLEFT",self,"BOTTOMLEFT","VERTICAL")
		else
			if slot==14 and ItemRackSettings.TrinketMenuMode=="ON" then
				self = CharacterTrinket0Slot
			end
			-- Left side slots: 1 (Head), 2 (Neck), 3 (Shoulder), 15 (Back), 5 (Chest), 4 (Shirt), 19 (Tabard), 9 (Wrist)
			if slot==1 or slot==2 or slot==3 or slot==15 or slot==5 or slot==4 or slot==19 or slot==9 then
				-- Left-side slots: default LEFT, but can be flipped to RIGHT
				if ItemRackSettings.LeftSlotsGoRight=="ON" then
					ItemRack.DockWindows("TOPLEFT",self,"TOPRIGHT","HORIZONTAL")
				else
					ItemRack.DockWindows("TOPRIGHT",self,"TOPLEFT","HORIZONTAL")
				end
			else
				-- Right-side slots: default RIGHT, but can be flipped to LEFT
				if ItemRackSettings.RightSlotsGoLeft=="ON" then
					ItemRack.DockWindows("TOPRIGHT",self,"TOPLEFT","HORIZONTAL")
				else
					ItemRack.DockWindows("TOPLEFT",self,"TOPRIGHT","HORIZONTAL")
				end
			end
		end
		ItemRack.BuildMenu(slot, nil, 3)
	end
end

--[[ Minimap button ]]

function ItemRack.InitBroker()
	local name = ItemRackUser.CurrentSet
	local active = name and ItemRackUser.Sets[name]
	ItemRack.Broker = LDB:NewDataObject("ItemRack", {
		type = "data source",
		label = "ItemRack",
		text = active and name or (_G.CUSTOM or "Custom"),
		icon = active and active.icon or [[Interface\AddOns\ItemRack\ItemRackIcon]],
		OnClick = ItemRack.MinimapOnClick,
		OnTooltipShow = ItemRack.MinimapOnEnter,
	})
	ItemRackSettings.minimap = ItemRackSettings.minimap or { hide = false }
	LDBIcon:Register("ItemRack", ItemRack.Broker, ItemRackSettings.minimap)
	ItemRack.ShowMinimap()
	ItemRack.ReflectLock()
end

function ItemRack.ShowMinimap()
	if ItemRackSettings.ShowMinimap == "ON" then
		LDBIcon:Show("ItemRack")
	else
		LDBIcon:Hide("ItemRack")
	end
end

function ItemRack.MinimapOnClick(self,button)
	if IsShiftKeyDown() then
		if ItemRackUser.CurrentSet and ItemRackUser.Sets[ItemRackUser.CurrentSet] then
			ItemRack.UnequipSet(ItemRackUser.CurrentSet)
		end
	elseif IsAltKeyDown() and (button=="RightButton" or ItemRackSettings.AllowHidden=="OFF") then
		ItemRack.ToggleEvents(self)
	elseif button=="LeftButton" then
		if ItemRackMenuFrame:IsVisible() then
			ItemRackMenuFrame:Hide()
		else
			local xpos,ypos = GetCursorPosition()
			local dir = ItemRackSettings.MinimapMenuDir
			if dir=="Left" then
				ItemRack.DockWindows("TOPRIGHT",self,"TOPLEFT","HORIZONTAL")
			elseif dir=="Right" then
				ItemRack.DockWindows("TOPLEFT",self,"TOPRIGHT","HORIZONTAL")
			elseif dir=="Down" or (dir~="Up" and ypos>400) then
				ItemRack.DockWindows("TOPRIGHT",self,"BOTTOMRIGHT","VERTICAL")
			else
				ItemRack.DockWindows("BOTTOMRIGHT",self,"TOPRIGHT","VERTICAL")
			end
			ItemRack.BuildMenu(20, nil, 4)
		end
	elseif (button=="RightButton") then -- Explicitly handle Right Click for options if no modifier
		ItemRack.ToggleOptions(self)
	end
end

function ItemRack.MinimapOnEnter(tooltip)
	if ItemRackSettings.ShowTooltips ~= "ON" or ItemRackSettings.MinimapTooltip ~= "ON" then return end
	
	-- Re-anchor tooltip to avoid covering the menu/frame
	-- We use GetMouseFocus() to find the minimap button frames since LDB doesn't pass the frame
	local owner = GetMouseFocus and GetMouseFocus() or (GetMouseFoci and GetMouseFoci()[1])
	if owner and owner:GetName() and string.find(owner:GetName(), "ItemRack") then 
		tooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
	end

	tooltip:AddLine("ItemRack")
	if ItemRack.HybridSet and ItemRackUser and ItemRackUser.CurrentSet then
		tooltip:AddLine("Hybrid: |cFFFFFFFF" .. tostring(ItemRackUser.CurrentSet) .. "|r / |cFF00FF00" .. tostring(ItemRack.HybridSet) .. "|r", 1, 0.82, 0)
		tooltip:AddLine("Active Queue: " .. tostring(ItemRackUser.CurrentSet), 0.8, 0.8, 0.8)
		tooltip:AddLine("Equipped Gear: " .. tostring(ItemRack.HybridSet), 0.8, 0.8, 0.8)
	elseif ItemRack.CustomHybridOwner then
		tooltip:AddLine("Custom Gear (Active Queue: |cFFFFFFFF" .. tostring(ItemRack.CustomHybridOwner) .. "|r)", 1, 0.82, 0)
	end
	tooltip:AddLine("Left click: Select a set",.8,.8,.8,1)
	tooltip:AddLine("Right click: Open options",.8,.8,.8,1)
	tooltip:AddLine("Alt left click: Show hidden sets",.8,.8,.8,1)
	tooltip:AddLine("Alt right click: Toggle events",.8,.8,.8,1)
	tooltip:AddLine("Shift click: Unequip this set",.8,.8,.8,1)
end

--[[ Non-LoD options support ]]

function ItemRack.ToggleOptions(self,tab)
	local timing = ItemRack.OptionsOpenTiming or {}
	ItemRack.OptionsOpenTiming = timing
	if not ItemRackOptFrame then
		-- Diagnostic only: first-open cost of the load-on-demand options addon.
		local loadStart = debugprofilestop and debugprofilestop()
		EnableAddOn("ItemRackOptions") -- it's LoD, and required. Enable if disabled
		LoadAddOn("ItemRackOptions")
		if loadStart and debugprofilestop then timing.loadMs = debugprofilestop() - loadStart end
	end
	if ItemRackOptFrame:IsVisible() then
		ItemRackOptFrame:Hide()
	else
		local showStart = debugprofilestop and debugprofilestop()
		ItemRackOptFrame:Show()
		if showStart and debugprofilestop then
			timing.lastShowMs = debugprofilestop() - showStart
			timing.opens = (timing.opens or 0) + 1
		end
		if tab then
			ItemRackOpt.TabOnClick(self,tab)
		end
	end
end

function ItemRack.ReflectLock(override)
	local function updateFrameLock(frame, forceHideBorder)
		if not frame then return end
		if ItemRack.ApplyMenuFrameBackdrop then
			ItemRack.ApplyMenuFrameBackdrop(frame, forceHideBorder)
		else
			if BackdropTemplateMixin then
				Mixin(frame, BackdropTemplateMixin)
			end
			frame:SetBackdrop(
				{
					bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
					edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
					tile = true, tileSize = 16, edgeSize = 16,
					insets = { left = 4, right = 4, top = 4, bottom = 4 }
				}
			);
			if forceHideBorder then
				frame:SetBackdropBorderColor(0,0,0,0)
				frame:SetBackdropColor(0,0,0,0)
			else
				frame:SetBackdropBorderColor(.3,.3,.3,1)
				frame:SetBackdropColor(1,1,1,1)
			end
		end
		if forceHideBorder then
			frame:EnableMouse(0)
		else
			frame:EnableMouse(1)
		end
	end
	local hideHoverBorder = ItemRackUser.Locked=="ON" or override
	local hidePinnedBorder = ItemRackUser.Locked=="ON" or not ItemRack.pinnedMenuMovable
	updateFrameLock(ItemRackMenuFrame, hideHoverBorder)
	updateFrameLock(ItemRackPinnedMenuFrame, hidePinnedBorder)
	local shouldLockMinimap = ItemRackUser.Locked=="ON" or (ItemRackSettings and ItemRackSettings.LockMinimap=="ON") or override
	if LDBIcon and LDBIcon.Lock and LDBIcon.Unlock then
		if shouldLockMinimap then
			LDBIcon:Lock("ItemRack")
		else
			LDBIcon:Unlock("ItemRack")
		end
	end
	if ItemRackOptFrame and ItemRackOpt and ItemRackOpt.ListScrollFrameUpdate then
		ItemRackOpt.ListScrollFrameUpdate()
	end
end

function ItemRack.ReflectAlpha()
	if ItemRackButton0 then
		for i=0,20 do
			_G["ItemRackButton"..i]:SetAlpha(ItemRackUser.Alpha)
		end
	end
	ItemRackMenuFrame:SetAlpha(ItemRackUser.Alpha)
	if ItemRackPinnedMenuFrame then
		ItemRackPinnedMenuFrame:SetAlpha(ItemRackUser.Alpha)
	end
end

function ItemRack.ReflectMenuScale(scale)
	scale = scale or ItemRackUser.MenuScale
	ItemRackMenuFrame:SetScale(scale)
	if ItemRackPinnedMenuFrame then
		ItemRackPinnedMenuFrame:SetScale(scale)
	end
end

-- Western client fonts offered for large cooldown numbers (file names under Fonts\).
ItemRack.CooldownFonts = { "FRIZQT__.TTF", "ARIALN.TTF", "MORPHEUS.TTF", "SKURRI.TTF" }
ItemRack.CooldownFontLabels = {
	["FRIZQT__.TTF"] = "Friz Quadrata", ["ARIALN.TTF"] = "Arial Narrow",
	["MORPHEUS.TTF"] = "Morpheus", ["SKURRI.TTF"] = "Skurri",
}

function ItemRack.GetCooldownFontPath()
	local key = ItemRackSettings and ItemRackSettings.CooldownFont
	for _,name in ipairs(ItemRack.CooldownFonts) do
		if name == key then return "Fonts\\" .. name end
	end
	return "Fonts\\FRIZQT__.TTF"
end

function ItemRack.SetFont(button)
	local item = _G[button.."Time"]
	if not item then
		return
	end
	if ItemRackSettings.LargeNumbers=="ON" then
		item:SetFont(ItemRack.GetCooldownFontPath(),16,"THICKOUTLINE")
		item:SetTextColor(1,1,1,1)
		item:ClearAllPoints()
		item:SetPoint("CENTER",button,"CENTER")
	else
		item:SetFont("Fonts\\ARIALN.TTF",14,"OUTLINE")
		item:SetTextColor(1,1,1,1)
		item:ClearAllPoints()
		item:SetPoint("BOTTOM",button,"BOTTOM")
	end
end

function ItemRack.ReflectCooldownFont()
	local item
	for i=0,20 do
		ItemRack.SetFont("ItemRackButton"..i)
	end
	local i=1
	while _G["ItemRackMenu"..i] do
		ItemRack.SetFont("ItemRackMenu"..i)
		i=i+1
	end
end

--[[ Hidden menu items ]]

function ItemRack.AddHidden(id)
	if id then
		for i=1,#(ItemRackUser.Hidden) do
			if ItemRackUser.Hidden[i]==id then
				return
			end
		end
		table.insert(ItemRackUser.Hidden,id)
	end
end

function ItemRack.RemoveHidden(id)
	for i=1,#(ItemRackUser.Hidden) do
		if ItemRackUser.Hidden[i]==id then
			table.remove(ItemRackUser.Hidden,i)
			break
		end
	end
end

function ItemRack.IsHidden(id)
	for i=1,#(ItemRackUser.Hidden) do
		if ItemRackUser.Hidden[i]==id then
			return true
		end
	end
	return nil
end

function ItemRack.ToggleHidden(id)
	if ItemRack.IsHidden(id) then
		ItemRack.RemoveHidden(id)
	else
		ItemRack.AddHidden(id)
	end
end

--[[ Key bindings ]]
function ItemRack.GetSetBindingButtonPrefix()
	return "ItemRack"..UnitName("player")..GetRealmName()
end

function ItemRack.GetSetBindingButtonName(setname)
	return ItemRack.GetSetBindingButtonPrefix()..setname
end

function ItemRack.SaveCurrentBindings()
	local bindingSet = GetCurrentBindingSet()
	-- 1 = account, 2 = character. The client can report 0 before bindings have
	-- loaded (PLAYER_LOGIN on WoW Forever); SaveBindings rejects that.
	if bindingSet == 1 or bindingSet == 2 then
		ItemRack.BindingSavePending = nil
		return SaveBindings(bindingSet)
	end
	ItemRack.BindingSavePending = true
end

function ItemRack.ClearBindingAction(action,persist)
	if InCombatLockdown() or not action then
		return false,false
	end
	local changed = false
	local key = GetBindingKey(action)
	while key do
		if not SetBinding(key,nil) then
			return false,changed
		end
		changed = true
		key = GetBindingKey(action)
	end
	if changed and persist then
		ItemRack.SaveCurrentBindings()
	end
	return true,changed
end

ItemRack.SetBindingRequestSequence = ItemRack.SetBindingRequestSequence or 0
ItemRack.SetBindingButtons = ItemRack.SetBindingButtons or {}

function ItemRack.BeginSetBinding(setname)
	local set = ItemRackUser.Sets and ItemRackUser.Sets[setname]
	if not set or not set.equip then return nil end
	ItemRack.SetBindingRequestSequence = ItemRack.SetBindingRequestSequence + 1
	local wasEquipped = ItemRack.IsSetEquipped and ItemRack.IsSetEquipped(setname) and true or false
	if wasEquipped and ItemRackUser.CurrentSet and ItemRackUser.CurrentSet ~= setname
	and ItemRackUser.Sets[ItemRackUser.CurrentSet]
	and ItemRack.IsSetEquipped and ItemRack.IsSetEquipped(ItemRackUser.CurrentSet) then
		local buried = false
		for sName, sData in pairs(ItemRackUser.Sets) do
			if not string.match(sName, "^~") and sData.oldset == setname and sName ~= setname then
				buried = true
				break
			end
		end
		if not buried then
			wasEquipped = false
		end
	end
	local intent = "equip"
	if ItemRackSettings.EquipToggle == "ON" then
		intent = wasEquipped and "unequip" or "equip"
		local prior = ItemRack.PendingSetBindingRequest
		if prior and prior.setname == setname and prior.observedEquipped == wasEquipped
		and (prior.intent == "equip" or prior.intent == "unequip") then
			-- No physical mutation occurs in combat. Toggle repeated presses against
			-- the newest logical request so two presses still cancel each other.
			intent = prior.intent == "equip" and "unequip" or "equip"
		end
	end
	local request = {
		kind = "secure_set_binding",
		id = ItemRack.SetBindingRequestSequence,
		setname = setname,
		createdAt = GetTime and GetTime() or 0,
		inCombat = InCombatLockdown() and true or nil,
		queueGeneration = ItemRack.QueueStateGeneration,
		observedEquipped = wasEquipped,
		intent = intent,
	}
	ItemRack.Debug("API","Captured set binding request",request.id,setname,
		request.intent,request.inCombat and "combat" or "out_of_combat")
	return request
end

function ItemRack.ProcessPendingSetBinding(reason)
	local request = ItemRack.PendingSetBindingRequest
	if not request then return false,"empty" end
	if InCombatLockdown() or ItemRack.NowCasting
	or (ItemRack.IsPlayerReallyDead and ItemRack.IsPlayerReallyDead()) then
		return false,"protected"
	end
	if ItemRack.IsAutomaticSwapBlocked then
		local blocked,blockReason,remaining = ItemRack.IsAutomaticSwapBlocked()
		if blocked then
			if remaining and ItemRack.ScheduleAutomaticSwapResume then
				ItemRack.ScheduleAutomaticSwapResume("set binding",remaining)
			end
			return false,blockReason or "transition"
		end
	end
	if type(request) ~= "table" or request.kind ~= "secure_set_binding"
	or (request.intent ~= "equip" and request.intent ~= "unequip")
	or not ItemRackUser.Sets or not ItemRackUser.Sets[request.setname] then
		ItemRack.PendingSetBindingRequest = nil
		if ItemRack.UpdateCombatQueue then ItemRack.UpdateCombatQueue() end
		ItemRack.Debug("API","Dropped invalid pending set binding",reason or "retry")
		return false,"invalid"
	end

	-- Transfer ownership before invoking EquipSet/UnequipSet. If either path is
	-- busy it records its own manual waiting request; this transient intent must
	-- never be replayed a second time.
	ItemRack.PendingSetBindingRequest = nil
	if ItemRack.UpdateCombatQueue then ItemRack.UpdateCombatQueue() end
	local pendingQueue = ItemRack.PendingQueueEquipSet
	if pendingQueue and pendingQueue.isAutomatic and ItemRack.CancelPendingQueueEquipSet then
		ItemRack.CancelPendingQueueEquipSet(pendingQueue,"set_binding_manual_precedence")
	end
	ItemRack.Debug("API","Executing pending set binding",request.id,
		request.setname,request.intent,reason or "immediate")
	if request.intent == "unequip" then
		ItemRack.UnequipSet(request.setname)
	else
		ItemRack.EquipSet(request.setname)
	end
	return true,request.intent
end

function ItemRack.RunSetBinding(setname,request)
	ItemRack.Debug("API", "RunSetBinding triggered for set: " .. tostring(setname) .. " InCombat: " .. tostring(InCombatLockdown()))
	if type(request) ~= "table" or request.kind ~= "secure_set_binding"
	or request.setname ~= setname
	or (request.intent ~= "equip" and request.intent ~= "unequip") then
		request = ItemRack.BeginSetBinding(setname)
		if not request then return false,"invalid_set" end
		ItemRack.Debug("API","Set binding missing its pre-click request; recaptured no-op intent",setname)
	end
	local superseded = ItemRack.PendingSetBindingRequest
	ItemRack.PendingSetBindingRequest = request
	if superseded and superseded.id ~= request.id then
		ItemRack.Debug("API","Set binding request superseded",superseded.id,request.id)
	end
	local executed,executeReason = ItemRack.ProcessPendingSetBinding("set binding click")
	if ItemRack.UpdateCombatQueue then ItemRack.UpdateCombatQueue() end
	return executed and "executed" or "deferred",executeReason
end

function ItemRack.GetWeaponBindingMacro(setname)
	local set = ItemRackUser.Sets and ItemRackUser.Sets[setname]
	if not set or type(set.equip) ~= "table" then return "" end
	local allowFullSet = ItemRackSettings and ItemRackSettings.CombatSetWeapons == "ON"
	local currentSpec = GetActiveTalentGroup and GetActiveTalentGroup()
	local numGroups = GetNumTalentGroups and GetNumTalentGroups() or 0
	local willSwitchSpec = set.AssociatedSpec and numGroups > 1 and currentSpec and currentSpec ~= set.AssociatedSpec
	if willSwitchSpec and not allowFullSet then return "" end
	local lines = {"/stopmacro [nocombat]"}
	for slot,id in pairs(set.equip) do
		-- Empty-slot and rune-specific requests need the normal planner. Secure
		-- item strings cannot identify engraving or safely express an unequip.
		if slot ~= 16 and slot ~= 17 and slot ~= 18 then
			if not allowFullSet then return "" end
		else
			local text = tostring(id)
			local base = tonumber(text:match("^(%d+)"))
			if not text:match("^%d[%d:%-]*$") or not base or base <= 0 then return "" end
		end
	end
	local targets = {}
	for slot=16,18 do
		local id = set.equip[slot]
		if id then
			targets[slot] = id
			table.insert(lines,"/equipslot "..slot.." "..ItemRack.IRStringToItemString(tostring(id)))
		end
	end
	return #lines > 1 and table.concat(lines,"\n") or "", targets
end

function ItemRack.ConfigureSetBindingButton(button,setname)
	if not button or not setname or InCombatLockdown() then return false end
	local buttonName = button.GetName and button:GetName() or ItemRack.GetSetBindingButtonName(setname)
	ItemRack.SetBindingButtons[buttonName] = button
	button:SetAttribute("type","macro")
	local weaponMacro, weaponTargets = ItemRack.GetWeaponBindingMacro(setname)
	button:SetAttribute("macrotext",weaponMacro)
	button:SetAttribute("useOnKeyDown",false)
	local pendingRequest
	button:SetScript("PreClick",function()
		pendingRequest = ItemRack.BeginSetBinding(setname)
		if weaponMacro ~= "" and pendingRequest and pendingRequest.inCombat then
			-- Combat weapon actions always equip; an insecure toggle cannot
			-- change the protected macro selected before combat.
			pendingRequest.intent = "equip"
			if ItemRackSettings.DisableSwapSound == "ON" then
				for slot, target in pairs(weaponTargets) do
					pcall(function()
						local current = ItemRack.GetID(slot)
						if not ItemRack.SameExactID(target, current) then
							ItemRack.MuteSwapSounds(target, current)
						end
					end)
				end
			end
		end
	end)
	button:SetScript("PostClick",function()
		local request = pendingRequest
		pendingRequest = nil
		if weaponMacro ~= "" and request and request.inCombat then
			-- Inventory observation owns completion of the secure action.
			-- Retain the set request only for remaining armor or a rejected,
			-- locked, or wrong-copy weapon; never schedule a combat toggle.
			ItemRack.PendingSetBindingRequest = nil
			if ItemRack.IsSetEquipped(setname) then
				if ItemRack.UpdateCombatQueue then ItemRack.UpdateCombatQueue() end
				return
			end
		end
		ItemRack.RunSetBinding(setname,request)
	end)
	return true
end

function ItemRack.NeutralizeSetBindingButton(button)
	if not button or InCombatLockdown() then return false end
	button:SetAttribute("type","macro")
	button:SetAttribute("macrotext","")
	button:SetAttribute("useOnKeyDown",false)
	button:SetScript("PreClick",nil)
	button:SetScript("PostClick",nil)
	return true
end

function ItemRack.QueueSetBindingsAfterCombat()
	ItemRack.RunAfterCombat = ItemRack.RunAfterCombat or {}
	for _,functionName in ipairs(ItemRack.RunAfterCombat) do
		if functionName == "SetSetBindings" then return false end
	end
	table.insert(ItemRack.RunAfterCombat,"SetSetBindings")
	return true
end

function ItemRack.SetSetBindings()
	if InCombatLockdown() then
		ItemRack.QueueSetBindingsAfterCombat()
		return
	end
	if ItemRack.SetBindingsReconciling then return end
	ItemRack.SetBindingsReconciling = true
	local bindingsChanged = false
	local activeButtons = {}
	for setname,set in pairs(ItemRackUser.Sets) do
		local buttonName = ItemRack.GetSetBindingButtonName(setname)
		local action = "CLICK "..buttonName..":LeftButton"
		local boundKey = GetBindingKey(action)
		local savedKey = set.key
		if boundKey or (savedKey and savedKey~="") then
			local button = ItemRack.SetBindingButtons[buttonName] or _G[buttonName]
				or CreateFrame("Button",buttonName,nil,"SecureActionButtonTemplate")
			ItemRack.ConfigureSetBindingButton(button,setname)
			local bindingActive = false

			if boundKey then
				-- The active Blizzard binding table is authoritative.
				set.key = boundKey
				bindingActive = true
			elseif savedKey and savedKey~="" then
				local existingAction = GetBindingAction(savedKey)
				if existingAction=="" or existingAction==action then
					if SetBindingClick(savedKey,buttonName) then
						bindingsChanged = true
						bindingActive = true
					else
						set.key = nil
					end
				else
					-- Never let a stale saved set key silently replace a current game binding.
					ItemRack.Debug("API", "SetSetBindings left "..setname.." unbound because "..savedKey.." belongs to "..existingAction)
					set.key = nil
				end
			end
			if bindingActive then activeButtons[buttonName] = true end
		end
	end

	-- Frames cannot be destroyed. Clear both the saved action and scripts on any
	-- button whose set was deleted, unbound, or failed conflict reconciliation.
	for buttonName,button in pairs(ItemRack.SetBindingButtons) do
		if not activeButtons[buttonName] then
			local _,changed = ItemRack.ClearBindingAction("CLICK "..buttonName..":LeftButton",false)
			bindingsChanged = changed or bindingsChanged
			ItemRack.NeutralizeSetBindingButton(button)
		end
	end
	-- Older releases could leave a normal SetBindingClick action behind after
	-- deleting its set. Those frames do not survive a reload, so the registry
	-- alone cannot find them. Enumerate first, then clear only this character's
	-- ItemRack set-action namespace without mutating the list during traversal.
	if type(GetNumBindings) == "function" and type(GetBinding) == "function" then
		local staleActions = {}
		local buttonPrefix = ItemRack.GetSetBindingButtonPrefix()
		for index=1,(GetNumBindings() or 0) do
			local action = GetBinding(index)
			local buttonName = type(action) == "string"
				and string.match(action,"^CLICK (.+):LeftButton$") or nil
			if buttonName and string.sub(buttonName,1,#buttonPrefix) == buttonPrefix
			and not activeButtons[buttonName] then
				table.insert(staleActions,action)
			end
		end
		for _,action in ipairs(staleActions) do
			local _,changed = ItemRack.ClearBindingAction(action,false)
			bindingsChanged = changed or bindingsChanged
		end
	end

	ItemRack.BindingsInitialized = true
	ItemRack.SetBindingsReconciling = nil

	-- Batch-save binding changes once at the end rather than per-key
	if bindingsChanged then
		ItemRack.SaveCurrentBindings()
	end
end

function ItemRack.OnBindingsChanged()
	if ItemRack.KeyBindingsChanged then ItemRack.KeyBindingsChanged() end
	if not ItemRack.SetBindingsReconciling then ItemRack.SetSetBindings() end
	if ItemRack.BindingSavePending then ItemRack.SaveCurrentBindings() end
end

--[[ Slash Handler ]]

-- Full exports are snapshots split for the copy window, not one enormous
-- EditBox. Concatenating pages restores the original text byte for byte.
function ItemRack.SplitDiagnosticPages(text)
	local pages = {}
	local first = 1
	while first<=#text do
		local last = math.min(first+23999,#text)
		-- Do not split a UTF-8 codepoint when a single line exceeds the budget.
		for continuation=1,3 do
			if last<=first or last==#text then break end
			local nextByte = string.byte(text,last+1)
			if nextByte<128 or nextByte>191 then break end
			last=last-1
		end
		local position,lastNewline = first,nil
		for line=1,400 do
			local newline=string.find(text,"\n",position,true)
			if not newline or newline>last then break end
			lastNewline=newline
			position=newline+1
			if line==400 then last=newline end
		end
		if last<#text and lastNewline then last=lastNewline end
		pages[#pages+1]=string.sub(text,first,last)
		first=last+1
	end
	if #pages==0 then pages[1]="" end
	return pages
end

function ItemRack.ShowDiagnosticPage(page)
	local frame=ItemRackLogFrame
	if not frame or not frame.DumpPages then return end
	page=math.max(1,math.min(tonumber(page) or 1,#frame.DumpPages))
	frame.DumpPage=page
	ItemRackLogEditBox:SetText(frame.DumpPages[page])
	ItemRackLogEditBox:HighlightText()
	ItemRackLogScrollFrame:SetVerticalScroll(0)
	if page>1 then frame.PreviousPage:Enable() else frame.PreviousPage:Disable() end
	if page<#frame.DumpPages then frame.NextPage:Enable() else frame.NextPage:Disable() end
	frame.PageLabel:SetText("Full dump - page "..page.." / "..#frame.DumpPages..". Copy each page in order.")
	if not InCombatLockdown() then ItemRackLogEditBox:SetFocus() end
end

function ItemRack.SlashHandler(arg1)
	local integration = arg1 and (arg1:match("^integration%s+(.*)$") or (arg1 == "integration" and ""))
	if integration then
		ItemRack.IntegrationCommand(integration)
		return
	end
	local command, setname
	if arg1 then
		command, setname = arg1:match("^%s*(%S+)%s*(.-)%s*$")
	end
	if command and command:lower() == "smartequip" then
		if setname == "" then
			ItemRack.Print("Usage: /itemrack smartequip set name")
		elseif not ItemRackUser.Sets[setname] then
			ItemRack.Print("Set '"..setname.."' not found.")
		else
			ItemRack.SmartEquipSet(setname)
		end
		return
	end

	if arg1 and (arg1=="special" or arg1:match("^special%s")) and ItemRack.SpecialItems then
		ItemRack.SpecialItems.Command(arg1)
		return
	end

	if arg1 and string.match(arg1,"equip") then
		local set = string.match(arg1,"equip (.+)")
		if not set then
			ItemRack.Print("Usage: /itemrack equip set name")
			ItemRack.Print("ie: /itemrack equip pvp gear")
		else
			ItemRack.EquipSet(set)
		end
		return
	elseif arg1 and string.match(arg1,"toggle") then
		local sets = string.match(arg1,"toggle (.+)")
		if not sets then
			ItemRack.Print("Usage: /itemrack toggle set name[, second set name]")
			ItemRack.Print("ie: /itemrack toggle pvp gear, tanking set")
		else
			local set1,set2 = string.match(sets,"(.+), ?(.+)")
			if not set1 then
				ItemRack.ToggleSet(sets)
			else
				if ItemRackUser.CurrentSet == set1 and ItemRack.IsSetEquipped(set1) then
					ItemRack.EquipSet(set2)
				elseif ItemRackUser.CurrentSet == set2 and ItemRack.IsSetEquipped(set2) then
					ItemRack.EquipSet(set1)
				elseif ItemRack.IsSetEquipped(set1) then
					ItemRack.EquipSet(set2)
				else
					ItemRack.EquipSet(set1)
				end
			end
		end
		return
	end

	arg1 = string.lower(arg1)

	if arg1=="reset" then
		ItemRack.ResetButtons()
	elseif arg1=="reset everything" then
		ItemRack.ResetEverything()
	elseif arg1=="lock" then
		ItemRackUser.Locked="ON"
		ItemRack.ReflectLock()
	elseif arg1=="unlock" then
		ItemRackUser.Locked="OFF"
		ItemRack.ReflectLock()
	elseif arg1 and string.match(arg1, "^debug") then
		local subcmd = string.match(arg1, "^debug%s+(.+)")
		if subcmd == "chat" then
			ItemRack.DebugChat = not ItemRack.DebugChat
			if ItemRack.DebugChat and not ItemRack.DebugAll then
				ItemRack.DebugAll = true
				ItemRack.DebugTags.Events = true
				ItemRack.DebugTags.Equip = true
				ItemRack.DebugTags.Queue = true
				ItemRack.DebugTags.CombatQueue = true
				ItemRack.DebugTags.API = true
				ItemRack.DebugTags.UI = true
				ItemRack.DebugTags.Combat = true
				ItemRack.DebugTags.Breakouts = true
			end
			if ItemRack.DebugChat and ItemRack.SpecialItems and not ItemRack.SpecialItems.IsTraceActive() then
				ItemRack.DebugTags.SpecialItems=true
				ItemRack.SpecialItems.StartTrace(true)
			end
			ItemRack.QueueDiagnostic("tracking_enabled", { source = "debug_chat" })
			ItemRack.Print("Diagnostic debug printing to chat is now "..(ItemRack.DebugChat and "ON" or "OFF"))
		elseif subcmd == "clear" then
			ItemRack.LogBuffer = {}
			ItemRack.ClearQueueDiagnostics()
			ItemRack.MenuDiagnostics = nil
			ItemRack.ButtonInputDiagnostics = nil
			ItemRack.TooltipAnchorTrace = nil
			ItemRack.TooltipAnchorLast = nil
			if ItemRack.SpecialItems then ItemRack.SpecialItems.ClearDiagnostics() end
			ItemRack.Print("Diagnostic log, AutoQueue and breakout recorders cleared.")
		elseif subcmd == "status" then
			ItemRack.PrintDebugStatus()
		elseif subcmd == "breakouts" or subcmd == "breakout" then
			ItemRack.DebugTags.Breakouts = not ItemRack.DebugTags.Breakouts
			if ItemRack.ProbeQuickAccessBreakouts then
				ItemRack.ProbeQuickAccessBreakouts(true)
			end
			ItemRack.Print("Diagnostic tag [|cff00ff00Breakouts|r] is now " .. (ItemRack.DebugTags.Breakouts and "|cff00ff00ENABLED|r" or "|cffff0000DISABLED|r") .. ". Hover or Shift-Click the affected button, then run /itemrack dump before reloading.")
		elseif subcmd == "mouse" then
			ItemRack.RecordButtonInput("mouse_probe")
			ItemRack.Print("Mouse focus captured. Keep the pointer over the affected button, try Alt-click, then run /itemrack dump before reloading.")
		elseif subcmd == "tooltips" then
			ItemRack.StartTooltipAnchorTrace()
			ItemRack.Print("Capturing tooltip anchor writes and geometry for 10 seconds (up to 128 changes). Hover the affected item, then /itemrack dump tooltips.")
		elseif subcmd == "tooltips stop" then
			if ItemRack.TooltipAnchorTrace then ItemRack.TooltipAnchorTrace.status="stopped" end
			ItemRack.Print("Tooltip anchor capture stopped. Use /itemrack dump tooltips to copy the evidence.")
		elseif subcmd == "audit" then
			ItemRack.AuditSavedVariables(true)
		elseif subcmd == "help" then
			ItemRack.Print("ItemRack Debug Subcommands:")
			ItemRack.Print("  /itemrack debug : Toggles all debugging (Silent Mode), including 120-second special-item capture")
			ItemRack.Print("  /itemrack debug chat : Toggles printing logs directly to chat")
			ItemRack.Print("  /itemrack debug clear : Clears the diagnostic log and AutoQueue trace buffers")
			ItemRack.Print("  /itemrack debug status : Shows current status of all debug tags")
			ItemRack.Print("  /itemrack debug breakouts : Probes quick-access breakout gates, visibility, scale, focus & snapshots")
			ItemRack.Print("  /itemrack debug mouse : Captures mouse focus without changing any frame's mouse handling")
			ItemRack.Print("  /itemrack debug tooltips : Captures 10 seconds of read-only tooltip anchor/size evidence; tooltips stop ends it early")
			ItemRack.Print("  /itemrack debug specialitems : Captures special-item events for 120 seconds (silent by default)")
			ItemRack.Print("  /itemrack special status : Shows saved special-item use/recovery; special reset <itemID> clears one receipt")
			ItemRack.Print("  /itemrack debug audit : Scans and repairs SavedVariables issues")
			ItemRack.Print("  /itemrack debug <tag> : Toggles specific tag (Available: events, equip, queue, combatqueue, api, ui, combat, breakouts, specialitems)")
			ItemRack.Print("  /itemrack dump : Opens a support dump; the AutoQueue recorder is populated only while Queue debug is enabled")
			ItemRack.Print("  Breakout discovery records are collected automatically, even with debug disabled.")
		elseif subcmd then
			-- Toggle specific tag (case insensitive match against known tags)
			local foundTag
			local inputTag = string.lower(subcmd)
			for tag in pairs(ItemRack.DebugTags) do
				if string.lower(tag) == inputTag then
					foundTag = tag
					break
				end
			end
			if not foundTag then
				ItemRack.Print("Invalid debug tag: '" .. tostring(subcmd) .. "'")
				ItemRack.PrintDebugStatus()
			else
				ItemRack.DebugTags[foundTag] = not ItemRack.DebugTags[foundTag]
				if foundTag == "SpecialItems" and ItemRack.SpecialItems then
					ItemRack.DebugTags[foundTag]=not ItemRack.SpecialItems.IsTraceActive()
					ItemRack.SpecialItems.StartTrace(ItemRack.DebugTags[foundTag])
				end
				if foundTag == "Queue" and ItemRack.DebugTags[foundTag] then
					ItemRack.QueueDiagnostic("tracking_enabled", { source = "debug_queue" })
				elseif foundTag == "Queue" then
					ItemRack.ClearQueueDiagnostics()
				end
				ItemRack.Print("Diagnostic tag [|cff00ff00" .. foundTag .. "|r] is now " .. (ItemRack.DebugTags[foundTag] and "|cff00ff00ENABLED|r" or "|cffff0000DISABLED|r"))
			end
		else
			ItemRack.DebugAll = not ItemRack.DebugAll
			if ItemRack.DebugAll then
				ItemRack.DebugTags.Events = true
				ItemRack.DebugTags.Equip = true
				ItemRack.DebugTags.Queue = true
				ItemRack.DebugTags.CombatQueue = true
				ItemRack.DebugTags.API = true
				ItemRack.DebugTags.UI = true
				ItemRack.DebugTags.Combat = true
				ItemRack.DebugTags.Breakouts = true
				ItemRack.DebugTags.SpecialItems = true
				if ItemRack.SpecialItems then ItemRack.SpecialItems.StartTrace(true) end
				ItemRack.QueueDiagnostic("tracking_enabled", { source = "debug_all" })
				ItemRack.Print("Diagnostic debugging ENABLED for all layers (Silent Mode). Use '/itemrack debug chat' to see traces in chat.")
			else
				ItemRack.DebugTags.Events = false
				ItemRack.DebugTags.Equip = false
				ItemRack.DebugTags.Queue = false
				ItemRack.DebugTags.CombatQueue = false
				ItemRack.DebugTags.API = false
				ItemRack.DebugTags.UI = false
				ItemRack.DebugTags.Combat = false
				ItemRack.DebugTags.Breakouts = false
				ItemRack.DebugTags.SpecialItems = false
				if ItemRack.SpecialItems then ItemRack.SpecialItems.StartTrace(false) end
				ItemRack.ClearQueueDiagnostics()
				ItemRack.Print("Diagnostic debugging DISABLED.")
			end
		end
	elseif arg1=="dump" or arg1=="dump full" or arg1=="dump tooltips" then
		local fullDump = arg1=="dump full"
		local tooltipDump = arg1=="dump tooltips"
		if not ItemRack.LogBuffer then ItemRack.LogBuffer = {} end
		if not ItemRackLogFrame then
			local f = CreateFrame("Frame", "ItemRackLogFrame", UIParent, "BackdropTemplate")
			f:SetSize(750, 500)
			f:SetPoint("CENTER")
			f:SetFrameStrata("DIALOG")
			f:EnableMouse(true)
			f:SetMovable(true)
			f:RegisterForDrag("LeftButton")
			f:SetScript("OnDragStart", f.StartMoving)
			f:SetScript("OnDragStop", f.StopMovingOrSizing)
			f:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=16, insets={left=4,right=4,top=4,bottom=4}})
			f:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
			
			local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
			closeBtn:SetPoint("TOPRIGHT", -5, -5)
			
			local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			title:SetPoint("TOP", 0, -10)
			title:SetText("ItemRack Diagnostic Log & SavedVariables Dump (CTRL+C to Copy)")
			
			local sf = CreateFrame("ScrollFrame", "ItemRackLogScrollFrame", f, "UIPanelScrollFrameTemplate")
			sf:SetPoint("TOPLEFT", 15, -35)
			sf:SetPoint("BOTTOMRIGHT", -35, 15)
			
			local eb = CreateFrame("EditBox", "ItemRackLogEditBox", sf)
			eb:SetMultiLine(true)
			eb:SetFontObject("ChatFontNormal")
			eb:SetWidth(680)
			eb:SetAutoFocus(true)
			eb:SetMaxLetters(0)
			eb:SetScript("OnEscapePressed", function(self) ItemRackLogFrame:Hide() end)
			eb:SetScript("OnTextChanged", function(self)
				local text = self:GetText() or ""
				local newlines = 0
				local pos = 0
				while true do
					pos = string.find(text, "\n", pos + 1, true)
					if not pos then break end
					newlines = newlines + 1
				end
				local scrollFrame = self:GetParent()
				local parentHeight = scrollFrame:GetHeight()
				if not parentHeight or parentHeight == 0 then
					parentHeight = 450
				end
				self:SetHeight(math.max((newlines + 5) * 16, parentHeight))
				scrollFrame:UpdateScrollChildRect()
			end)
			sf:SetScrollChild(eb)

			local previous=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
			previous:SetSize(80,22)
			previous:SetPoint("BOTTOMLEFT",15,12)
			previous:SetText("Previous")
			previous:SetScript("OnClick",function() ItemRack.ShowDiagnosticPage(f.DumpPage-1) end)
			local nextPage=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
			nextPage:SetSize(80,22)
			nextPage:SetPoint("BOTTOMRIGHT",-35,12)
			nextPage:SetText("Next")
			nextPage:SetScript("OnClick",function() ItemRack.ShowDiagnosticPage(f.DumpPage+1) end)
			local pageLabel=f:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
			pageLabel:SetPoint("BOTTOM",0,16)
			f.PreviousPage,f.NextPage,f.PageLabel=previous,nextPage,pageLabel
			previous:Hide(); nextPage:Hide(); pageLabel:Hide()
			f:SetScript("OnHide",function()
				f.DumpPages=nil
				f.DumpPage=nil
				ItemRackLogEditBox:SetText("")
			end)
			
			-- Helper function to serialize WoW tables to string
			function f.Serialize(val, indent)
				indent = indent or ""
				if type(val) == "string" then
					return string.format("%q", val)
				elseif type(val) == "number" or type(val) == "boolean" then
					return tostring(val)
				elseif type(val) == "table" then
					local parts = {"{\n"}
					local nextIndent = indent .. "  "
					for k, v in pairs(val) do
						local keyStr
						if type(k) == "number" then
							keyStr = "[" .. k .. "]"
						elseif type(k) == "string" then
							keyStr = "[\"" .. k .. "\"]"
						else
							keyStr = "[" .. tostring(k) .. "]"
						end
						parts[#parts+1] = nextIndent .. keyStr .. " = " .. f.Serialize(v, nextIndent) .. ",\n"
					end
					parts[#parts+1] = indent .. "}"
					return table.concat(parts)
				else
					return '"' .. tostring(val) .. '"'
				end
			end
		end
		
		local success, result = pcall(function()
			if tooltipDump then return ItemRack.FormatTooltipAnchorTraceReport() end
			local logCount = #ItemRack.LogBuffer
			local tempLog = {}
			local startIdx = fullDump and 1 or math.max(1, logCount - 499)
			for i = startIdx, logCount do
				table.insert(tempLog, ItemRack.LogBuffer[i])
			end
			local logHeading=fullDump and ("All "..logCount.." retained lines") or "Last 500 lines"
			local dumpText = "=== ITEMRACK LOG BUFFER ("..logHeading..") ===\n" .. table.concat(tempLog, "\n")
			local queueTrace = ItemRack.QueueDiagnosticBuffer or {}
			local traceStart = fullDump and 1 or math.max(1, #queueTrace - 249)
			local tempQueueTrace = {}
			for i = traceStart, #queueTrace do
				table.insert(tempQueueTrace, queueTrace[i])
			end
			local queueHeading=fullDump and ("All "..#queueTrace.." retained entries") or "Last 250 entries"
			dumpText = dumpText .. "\n\n=== AUTOQUEUE FLIGHT RECORDER ("..queueHeading..") ===\n" .. table.concat(tempQueueTrace, "\n")
			-- Failure in optional evidence collection must not suppress the support dump.
			local menuOK,menuReport = pcall(ItemRack.GetMenuDiagnosticReport,fullDump)
			dumpText = dumpText .. "\n\n=== BREAKOUT DISCOVERY DIAGNOSTICS ===\n"
			if menuOK then
				dumpText = dumpText .. ItemRackLogFrame.Serialize(menuReport)
			else
				dumpText = dumpText .. "Breakout report unavailable; other diagnostic sections are retained."
			end
			
			dumpText = dumpText .. "\n\n=== BUTTON INPUT DIAGNOSTICS ===\n" .. ItemRackLogFrame.Serialize(ItemRack.ButtonInputDiagnostics or {})
			-- Always included, without a debug tag: the raw client error behind the
			-- last failed equipment transaction, the last Alt+click slot toggles,
			-- and the options window's first-open cost.
			dumpText = dumpText .. "\n\n=== LAST TRANSACTION FAILURE ===\n" .. ItemRackLogFrame.Serialize(ItemRack.LastTransactionFailure or {})
			dumpText = dumpText .. "\n\n=== CHARACTER SLOT ALT-CLICK TOGGLES (last 10) ===\n" .. ItemRackLogFrame.Serialize(ItemRack.SlotToggleLog or {})
			dumpText = dumpText .. "\n\n=== OPTIONS OPEN TIMING ===\n" .. ItemRackLogFrame.Serialize(ItemRack.OptionsOpenTiming or {})
			dumpText = dumpText .. "\n\n=== ENABLED ADDONS ===\n"
			local getNumAddOns = (C_AddOns and C_AddOns.GetNumAddOns) or _G.GetNumAddOns
			local getAddOnInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or _G.GetAddOnInfo
			local isAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
			local getAddOnMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
			if type(getNumAddOns) == "function" and type(getAddOnInfo) == "function" then
				local addonLines = {}
				local numAddOns = getNumAddOns() or 0
				for i = 1, numAddOns do
					local name, title, _, loadable = getAddOnInfo(i)
					local loaded = type(isAddOnLoaded) == "function" and isAddOnLoaded(i) or false
					if loaded or loadable then
						local ver = (type(getAddOnMetadata) == "function" and name and getAddOnMetadata(name, "Version")) or ""
						local stateStr = loaded and "LOADED" or "ENABLED"
						table.insert(addonLines, string.format("%s (%s) [%s]", tostring(name or title or i), tostring(ver ~= "" and ver or "n/a"), stateStr))
					end
				end
				dumpText = dumpText .. table.concat(addonLines, "\n")
			else
				dumpText = dumpText .. "Addon enumeration API unavailable."
			end
			dumpText = dumpText .. "\n\n=== RUNTIME STATE DUMP ===\n"
			dumpText = dumpText .. "ItemRack.Version = " .. tostring(ItemRack.Version) .. "\n"
			dumpText = dumpText .. "ItemRack.BuildID = " .. tostring(ItemRack.BuildID) .. "\n"
			dumpText = dumpText .. "InCombatLockdown() = " .. tostring(InCombatLockdown()) .. "\n"
			dumpText = dumpText .. "ItemRack.menuOpen = " .. tostring(ItemRack.menuOpen) .. "\n"
			dumpText = dumpText .. "ItemRackMenuFrame:IsVisible() = " .. tostring(ItemRackMenuFrame and ItemRackMenuFrame:IsVisible()) .. "\n"
			dumpText = dumpText .. "ItemRack.CombatQueue = " .. ItemRackLogFrame.Serialize(ItemRack.CombatQueue) .. "\n"
			dumpText = dumpText .. "ItemRack.SetSwapping = " .. tostring(ItemRack.SetSwapping) .. "\n"
			dumpText = dumpText .. "ItemRack.SetSwappingIsAutomatic = " .. tostring(ItemRack.SetSwappingIsAutomatic) .. "\n"
			dumpText = dumpText .. "ItemRack.WorldTransitioning = " .. tostring(ItemRack.WorldTransitioning) .. "\n"
			dumpText = dumpText .. "ItemRack.SummonPending = " .. tostring(ItemRack.SummonPending) .. "\n"
			dumpText = dumpText .. "ItemRack.AutomaticSwapResumeAt = " .. tostring(ItemRack.AutomaticSwapResumeAt) .. "\n"
			dumpText = dumpText .. "ItemRack.PendingSpecSet = " .. ItemRackLogFrame.Serialize(ItemRack.PendingSpecSet) .. "\n"
			dumpText = dumpText .. "ItemRack.LockedReason = " .. tostring(ItemRack.GetLockedReason and ItemRack.GetLockedReason() or "Unavailable") .. "\n"
			dumpText = dumpText .. "ItemRack.SetsWaitingStartedAt = " .. tostring(ItemRack.SetsWaitingStartedAt) .. "\n"
			dumpText = dumpText .. "ItemRack.DebugAll = " .. tostring(ItemRack.DebugAll) .. "\n"
			dumpText = dumpText .. "ItemRack.DebugChat = " .. tostring(ItemRack.DebugChat) .. "\n"
			dumpText = dumpText .. "ItemRack.DebugTags = " .. ItemRackLogFrame.Serialize(ItemRack.DebugTags) .. "\n"
			dumpText = dumpText .. "ItemRackUser.Locked = " .. tostring(ItemRackUser.Locked) .. "\n"
			dumpText = dumpText .. "ItemRackUser.Buttons = " .. ItemRackLogFrame.Serialize(ItemRackUser.Buttons) .. "\n"
			dumpText = dumpText .. "ItemRackUser.CurrentSet = " .. tostring(ItemRackUser.CurrentSet) .. "\n"
			dumpText = dumpText .. "ItemRack.HybridSet = " .. tostring(ItemRack.HybridSet) .. "\n"
			dumpText = dumpText .. "ItemRackUser.EventStack = " .. ItemRackLogFrame.Serialize(ItemRackUser.EventStack) .. "\n"
			dumpText = dumpText .. "ItemRackUser.Queues = " .. ItemRackLogFrame.Serialize(ItemRackUser.Queues) .. "\n"
			dumpText = dumpText .. "ItemRackUser.QueuesEnabled = " .. ItemRackLogFrame.Serialize(ItemRackUser.QueuesEnabled) .. "\n"
			dumpText = dumpText .. "\n=== AUTOQUEUE RUNTIME STATE ===\n"
			if ItemRack.SpecialItems then
				dumpText = dumpText .. "ItemRack.SpecialItems = " .. ItemRackLogFrame.Serialize(ItemRack.SpecialItems.GetDiagnostics(fullDump)) .. "\n"
			end
			dumpText = dumpText .. "ItemRack.QueueStateReady = " .. tostring(ItemRack.QueueStateReady) .. "\n"
			dumpText = dumpText .. "ItemRack.QueueLifecycleKnown = " .. tostring(ItemRack.QueueLifecycleKnown) .. "\n"
			dumpText = dumpText .. "ItemRack.QueueStateGeneration = " .. tostring(ItemRack.QueueStateGeneration) .. "\n"
			dumpText = dumpText .. "ItemRack.QueueStateRetryPending = " .. tostring(ItemRack.QueueStateRetryPending) .. "\n"
			dumpText = dumpText .. "ItemRack.EquippedStateRetryPending = " .. tostring(ItemRack.EquippedStateRetryPending) .. "\n"
			dumpText = dumpText .. "ItemRack.QueueInitWasReload = " .. tostring(ItemRack.QueueInitWasReload) .. "\n"
			dumpText = dumpText .. "ItemRack.QueueStateInitStarted = " .. tostring(ItemRack.QueueStateInitStarted) .. "\n"
			dumpText = dumpText .. "ItemRack.PendingQueueStateEventReason = " .. tostring(ItemRack.PendingQueueStateEventReason) .. "\n"
			dumpText = dumpText .. "ItemRack.EquippedSnapshot = " .. ItemRackLogFrame.Serialize(ItemRack.EquippedSnapshot) .. "\n"
			dumpText = dumpText .. "ItemRack.UnresolvedEquippedSlots = " .. ItemRackLogFrame.Serialize(ItemRack.UnresolvedEquippedSlots) .. "\n"
			dumpText = dumpText .. "ItemRack.PendingEquipTransitionTimes = " .. ItemRackLogFrame.Serialize(ItemRack.PendingEquipTransitionTimes) .. "\n"
			dumpText = dumpText .. "ItemRack.PreReadyInventoryEventTime = " .. tostring(ItemRack.PreReadyInventoryEventTime) .. "\n"
			dumpText = dumpText .. "ItemRack.PreReadyEquippedObservations = " .. ItemRackLogFrame.Serialize(ItemRack.PreReadyEquippedObservations) .. "\n"
			dumpText = dumpText .. "ItemRack.PendingQueueEquipSet = " .. ItemRackLogFrame.Serialize(ItemRack.PendingQueueEquipSet) .. "\n"
			dumpText = dumpText .. "ItemRack.EquipTimers = " .. ItemRackLogFrame.Serialize(ItemRack.EquipTimers) .. "\n"
			dumpText = dumpText .. "ItemRack.ManualQueueChoice = " .. ItemRackLogFrame.Serialize(ItemRack.ManualQueueChoice) .. "\n"
			dumpText = dumpText .. "ItemRack.ManualQueueChoiceOwner = " .. ItemRackLogFrame.Serialize(ItemRack.ManualQueueChoiceOwner) .. "\n"
			dumpText = dumpText .. "ItemRack.ManualQueueHold = " .. ItemRackLogFrame.Serialize(ItemRack.ManualQueueHold) .. "\n"
			dumpText = dumpText .. "ItemRack.BurntQueueItems = " .. ItemRackLogFrame.Serialize(ItemRack.BurntQueueItems) .. "\n"
			dumpText = dumpText .. "ItemRack.LastActivation = " .. ItemRackLogFrame.Serialize(ItemRack.LastActivation) .. "\n"
			dumpText = dumpText .. "ItemRack.LastProcessedItemUse = " .. ItemRackLogFrame.Serialize(ItemRack.LastProcessedItemUse) .. "\n"
			dumpText = dumpText .. "ItemRack.PendingReflectItemUse = " .. ItemRackLogFrame.Serialize(ItemRack.PendingReflectItemUse) .. "\n"
			dumpText = dumpText .. "ItemRackUser.Sets['~Unequip'] = " .. ItemRackLogFrame.Serialize(ItemRackUser.Sets["~Unequip"]) .. "\n"
			if ItemRackUser.CurrentSet and ItemRackUser.Sets[ItemRackUser.CurrentSet] then
				dumpText = dumpText .. "ItemRackUser.Sets['" .. ItemRackUser.CurrentSet .. "'] = " .. ItemRackLogFrame.Serialize(ItemRackUser.Sets[ItemRackUser.CurrentSet]) .. "\n"
			end

			dumpText = dumpText .. "\n=== LAST AUDIT ===\n"
			dumpText = dumpText .. "ItemRackUser.LastAudit = " .. ItemRackLogFrame.Serialize(ItemRackUser.LastAudit) .. "\n"

			dumpText = dumpText .. "\n=== LAST REPAIR ===\n"
			dumpText = dumpText .. "ItemRackUser.LastRepair = " .. ItemRackLogFrame.Serialize(ItemRackUser.LastRepair) .. "\n"

			dumpText = dumpText .. "\n=== SETTINGS ===\n"
			local optInfoSettings = {
				-- User Settings (ItemRackUser)
				{ name = "ItemRackUser.Locked", val = ItemRackUser.Locked },
				{ name = "ItemRackUser.EnableEvents", val = ItemRackUser.EnableEvents },
				{ name = "ItemRackUser.EnableQueues", val = ItemRackUser.EnableQueues },
				{ name = "ItemRackUser.EnablePerSetQueues", val = ItemRackUser.EnablePerSetQueues },
				{ name = "ItemRack.HybridSet", val = ItemRack.HybridSet },
				{ name = "ItemRackUser.EnableQueueContextCheck", val = ItemRackUser.EnableQueueContextCheck },
				{ name = "ItemRackUser.ButtonSpacing", val = ItemRackUser.ButtonSpacing },
				{ name = "ItemRackUser.Alpha", val = ItemRackUser.Alpha },
				{ name = "ItemRackUser.MainScale", val = ItemRackUser.MainScale },
				{ name = "ItemRackUser.Equip20Scale", val = ItemRackUser.Equip20Scale },
				{ name = "ItemRackUser.MenuScale", val = ItemRackUser.MenuScale },
				{ name = "ItemRackUser.QuickAccessMenuDir", val = ItemRackUser.QuickAccessMenuDir },
				{ name = "ItemRackUser.OptScale", val = ItemRackUser.OptScale },
				{ name = "ItemRackUser.SetMenuWrap", val = ItemRackUser.SetMenuWrap },
				{ name = "ItemRackUser.SetMenuWrapValue", val = ItemRackUser.SetMenuWrapValue },
				
				-- Global Settings (ItemRackSettings)
				{ name = "ItemRackSettings.MenuOnShift", val = ItemRackSettings.MenuOnShift },
				{ name = "ItemRackSettings.MenuOnRight", val = ItemRackSettings.MenuOnRight },
				{ name = "ItemRackSettings.RightClickUse", val = ItemRackSettings.RightClickUse },
				{ name = "ItemRackSettings.HideOOC", val = ItemRackSettings.HideOOC },
				{ name = "ItemRackSettings.HidePetBattle", val = ItemRackSettings.HidePetBattle },
				{ name = "ItemRackSettings.HideArena", val = ItemRackSettings.HideArena },
				{ name = "ItemRackSettings.AllowEmpty", val = ItemRackSettings.AllowEmpty },
				{ name = "ItemRackSettings.AllowHidden", val = ItemRackSettings.AllowHidden },
				{ name = "ItemRackSettings.HideTradables", val = ItemRackSettings.HideTradables },
				{ name = "ItemRackSettings.HideEquipped", val = ItemRackSettings.HideEquipped },
				{ name = "ItemRackSettings.DisableAltClick", val = ItemRackSettings.DisableAltClick },
				
				-- Cooldown Settings
				{ name = "ItemRackSettings.Notify", val = ItemRackSettings.Notify },
				{ name = "ItemRackSettings.NotifyThirty", val = ItemRackSettings.NotifyThirty },
				{ name = "ItemRackSettings.NotifyChatAlso", val = ItemRackSettings.NotifyChatAlso },
				{ name = "ItemRackSettings.CooldownCount", val = ItemRackSettings.CooldownCount },
				{ name = "ItemRackSettings.LargeNumbers", val = ItemRackSettings.LargeNumbers },
				{ name = "ItemRackSettings.Cooldown90", val = ItemRackSettings.Cooldown90 },
				
				-- Tooltip Settings
				{ name = "ItemRackSettings.ShowTooltips", val = ItemRackSettings.ShowTooltips },
				{ name = "ItemRackSettings.AlwaysCompareBreakoutItems", val = ItemRackSettings.AlwaysCompareBreakoutItems },
				{ name = "ItemRackSettings.ShowSetInTooltip", val = ItemRackSettings.ShowSetInTooltip },
				{ name = "ItemRackSettings.TooltipColorUnEquipped", val = ItemRackSettings.TooltipColorUnEquipped },
				{ name = "ItemRackSettings.TinyTooltips", val = ItemRackSettings.TinyTooltips },
				{ name = "ItemRackSettings.TinyTooltipsQuickAccess", val = ItemRackSettings.TinyTooltipsQuickAccess },
				{ name = "ItemRackSettings.TinyTooltipsSubMenusOnly", val = ItemRackSettings.TinyTooltipsSubMenusOnly },
				{ name = "ItemRackSettings.DisableTooltipsInCombat", val = ItemRackSettings.DisableTooltipsInCombat },
				{ name = "ItemRackSettings.TooltipFollow", val = ItemRackSettings.TooltipFollow },
				
				-- Interface & Misc
				{ name = "ItemRackSettings.ShowMinimap", val = ItemRackSettings.ShowMinimap },
				{ name = "ItemRackSettings.MinimapTooltip", val = ItemRackSettings.MinimapTooltip },
				{ name = "ItemRackSettings.MinimapMenuDir", val = ItemRackSettings.MinimapMenuDir },
				{ name = "ItemRackSettings.TrinketMenuMode", val = ItemRackSettings.TrinketMenuMode },
				{ name = "ItemRackSettings.AnchorOther", val = ItemRackSettings.AnchorOther },
				{ name = "ItemRackSettings.EquipToggle", val = ItemRackSettings.EquipToggle },
				{ name = "ItemRackSettings.ShowHotKeys", val = ItemRackSettings.ShowHotKeys },
				{ name = "ItemRackSettings.EquipOnSetPick", val = ItemRackSettings.EquipOnSetPick },
				{ name = "ItemRackSettings.CharacterSheetMenus", val = ItemRackSettings.CharacterSheetMenus },
				{ name = "ItemRackSettings.LeftSlotsGoRight", val = ItemRackSettings.LeftSlotsGoRight },
				{ name = "ItemRackSettings.RightSlotsGoLeft", val = ItemRackSettings.RightSlotsGoLeft },
			}
			
			local printedKeys = {}
			for _, item in ipairs(optInfoSettings) do
				local cleanKey = item.name:match("^ItemRackSettings%.(.+)$")
				if cleanKey then
					printedKeys[cleanKey] = true
				end
				dumpText = dumpText .. item.name .. " = " .. tostring(item.val) .. "\n"
			end
			
			dumpText = dumpText .. "-- Other Settings:\n"
			local otherKeys = {}
			for k in pairs(ItemRackSettings) do
				if not printedKeys[k] then
					table.insert(otherKeys, k)
				end
			end
			table.sort(otherKeys)
			for _, k in ipairs(otherKeys) do
				dumpText = dumpText .. "ItemRackSettings." .. k .. " = " .. tostring(ItemRackSettings[k]) .. "\n"
			end

			dumpText = dumpText .. "\n=== EVENTS STATE ===\n"
			if ItemRackUser.Events then
				dumpText = dumpText .. "ItemRackUser.Events.Enabled = " .. ItemRackLogFrame.Serialize(ItemRackUser.Events.Enabled) .. "\n"
				dumpText = dumpText .. "ItemRackUser.Events.Set = " .. ItemRackLogFrame.Serialize(ItemRackUser.Events.Set) .. "\n"
			end
			if ItemRackEvents then
				dumpText = dumpText .. "ItemRackEvents = " .. ItemRackLogFrame.Serialize(ItemRackEvents) .. "\n"
			end
			local setNames = {}
			for name in pairs(ItemRackUser.Sets) do
				table.insert(setNames, name)
			end
			table.sort(setNames)
			dumpText = dumpText .. "ConfiguredSets = " .. ItemRackLogFrame.Serialize(setNames) .. "\n"

			dumpText = dumpText .. "\n=== CASTING STATE ===\n"
			dumpText = dumpText .. "ItemRack.NowCasting = " .. tostring(ItemRack.NowCasting) .. "\n"
			dumpText = dumpText .. "ItemRack.NowChannelingSpell = " .. tostring(ItemRack.NowChannelingSpell) .. "\n"
			dumpText = dumpText .. "ItemRack.SetsWaiting = " .. ItemRackLogFrame.Serialize(ItemRack.SetsWaiting) .. "\n"
			return dumpText
		end)
		
		local dumpText = success and result or ("ERROR GENERATING DIAGNOSTIC DUMP:\n" .. tostring(result))
		dumpText = string.gsub(dumpText, "\t", "_TAB_PLACEHOLDER_")
		dumpText = string.gsub(dumpText, "\n", "_NL_PLACEHOLDER_")
		dumpText = string.gsub(dumpText, "\r", "")
		dumpText = string.gsub(dumpText, "%c", " ")
		dumpText = string.gsub(dumpText, "_TAB_PLACEHOLDER_", "\t")
		dumpText = string.gsub(dumpText, "_NL_PLACEHOLDER_", "\n")
		ItemRackLogFrame.DumpPages=(fullDump or tooltipDump) and ItemRack.SplitDiagnosticPages(dumpText) or {dumpText}
		if fullDump or (tooltipDump and #ItemRackLogFrame.DumpPages>1) then
			ItemRackLogFrame.PreviousPage:Show(); ItemRackLogFrame.NextPage:Show(); ItemRackLogFrame.PageLabel:Show()
			ItemRackLogScrollFrame:SetPoint("BOTTOMRIGHT",-35,48)
		else
			ItemRackLogFrame.PreviousPage:Hide(); ItemRackLogFrame.NextPage:Hide(); ItemRackLogFrame.PageLabel:Hide()
			ItemRackLogScrollFrame:SetPoint("BOTTOMRIGHT",-35,15)
		end
		ItemRackLogFrame:Show()
		ItemRack.ShowDiagnosticPage(1)
	elseif arg1=="opt" or arg1=="options" or arg1=="config" then
		ItemRack.ToggleOptions()
	elseif arg1 and string.match(arg1, "^hold%s*") then
		local slotStr, itemStr = string.match(arg1, "^hold%s+(%d+)%s*(.*)$")
		if slotStr and ItemRack.HoldSlot then
			ItemRack.HoldSlot(tonumber(slotStr), itemStr ~= "" and itemStr or nil)
		else
			ItemRack.Print("Usage: /itemrack hold <slot 0-19> [itemID]")
		end
	elseif arg1 and string.match(arg1, "^pause%s*") then
		local slotStr = string.match(arg1, "^pause%s+(%d+)$")
		if slotStr and ItemRack.PauseQueue then
			ItemRack.PauseQueue(tonumber(slotStr))
		else
			ItemRack.Print("Usage: /itemrack pause <slot 0-19>")
		end
	elseif arg1 and string.match(arg1, "^resume%s*") then
		local slotStr = string.match(arg1, "^resume%s+(%d+)$")
		if slotStr and ItemRack.ResumeQueue then
			ItemRack.ResumeQueue(tonumber(slotStr))
		else
			ItemRack.Print("Usage: /itemrack resume <slot 0-19>")
		end
	elseif arg1 and string.match(arg1, "^unhold%s*") then
		local slotStr = string.match(arg1, "^unhold%s+(%d+)$")
		if slotStr and ItemRack.ClearHoldSlot then
			ItemRack.ClearHoldSlot(tonumber(slotStr))
		else
			ItemRack.Print("Usage: /itemrack unhold <slot 0-19>")
		end
	else
		ItemRack.Print("/itemrack dump [full|tooltips] : copy recent/all diagnostics, or only the tooltip capture.")
		ItemRack.Print("/itemrack opt : summons options window.")
		ItemRack.Print("/itemrack equip set name : equip set 'set name'.")
		ItemRack.Print("/itemrack smartequip set name : use the normal set menu action, including bank transfers.")
		ItemRack.Print("/itemrack toggle set name[, second set] : toggles set 'set name'.")
		ItemRack.Print("/itemrack hold <slot 0-19> [itemID] : sets manual queue hold for a slot.")
		ItemRack.Print("/itemrack unhold <slot 0-19> : clears manual queue hold for a slot.")
		ItemRack.Print("/itemrack pause <slot 0-19> : pauses AutoQueue for a slot; set swaps keep its hold (this session).")
		ItemRack.Print("/itemrack resume <slot 0-19> : resumes a paused slot.")
		ItemRack.Print("/itemrack reset : resets buttons and their settings.")
		ItemRack.Print("/itemrack reset everything : wipes ItemRack to default.")
		ItemRack.Print("/itemrack lock/unlock : locks/unlocks the buttons.")
	end

end

--[[ Bank Support ]]

-- Shared by normal set menu clicks and the smartequip slash command.
function ItemRack.SmartEquipSet(setname)
	if ItemRack.BankOpen then
		if ItemRack.MissingItems(setname) == 1 then
			ItemRack.GetBankedSet(setname)
		else
			ItemRack.PutBankedSet(setname)
		end
	elseif ItemRackSettings.EquipToggle == "ON" then
		ItemRack.ToggleSet(setname)
	else
		ItemRack.EquipSet(setname)
	end
end

-- returns 1 if the set has a banked item, 0 if there is an item missing entirely, nil if item is on person
function ItemRack.MissingItems(setname)
	local missing
	if not setname or not ItemRackUser.Sets[setname] then return end
	for _,i in pairs(ItemRackUser.Sets[setname].equip) do
		if i~=0 and ItemRack.GetCountByID(i)==0 then
			missing = 0
			if ItemRack.FindInBank(i) then
				return 1
			end
		end
	end
	return missing
end

-- pulls setname from bank to bags
function ItemRack.GetBankedSet(setname)
	if ItemRack.MissingItems(setname)~=1 or SpellIsTargeting() or GetCursorInfo() then return end
	local bag,slot,freeBag,freeSlot
	ItemRack.ClearLockList()
	for _,i in pairs(ItemRackUser.Sets[setname].equip) do
		bag,slot = ItemRack.FindInBank(i)
		if bag then
			freeBag,freeSlot = ItemRack.FindSpace()
			if freeBag then
				PickupContainerItem(bag,slot)
				PickupContainerItem(freeBag,freeSlot)
			else
				ItemRack.Print("Not enough room in bags to pull all items from '"..setname.."'.")
				return
			end
		end
	end
end

-- pushes setname from bags/worn to bank
function ItemRack.PutBankedSet(setname)
	if SpellIsTargeting() or GetCursorInfo() then return end
	local inv,bag,slot,freeBag,freeSlot
	ItemRack.ClearLockList()
	for _,i in pairs(ItemRackUser.Sets[setname].equip) do
		if i~=0 then
			freeBag,freeSlot = ItemRack.FindBankSpace()
			ItemRack.Debug("Equip","PutBankedSet set",setname,"item",i,"target",freeBag,freeSlot,"bankOpen",ItemRack.BankOpen)
			if freeBag then
				inv,bag,slot = ItemRack.FindItem(i)
				ItemRack.Debug("Equip","PutBankedSet found inv",inv,"bag",bag,"slot",slot)
				if inv then
					PickupInventoryItem(inv)
				elseif bag then
					PickupContainerItem(bag,slot)
				end
				ItemRack.Debug("Equip","PutBankedSet cursor after pickup",GetCursorInfo())
				if CursorHasItem() then
					PickupContainerItem(freeBag,freeSlot)
					ItemRack.Debug("Equip","PutBankedSet after drop cursor",GetCursorInfo(),"target link",GetContainerItemLink(freeBag,freeSlot))
				end
			else
				ItemRack.Debug("Equip","PutBankedSet no bank space for item",i)
				ItemRack.Print("Not enough room in bank to store all items from '"..setname.."'.")
				return
			end
		end
	end
end

function ItemRack.ResetEverything()
	StaticPopupDialogs["ItemRackCONFIRMRESET"] = {
		text = "This will restore ItemRack to its default state, wiping all sets, buttons, events and settings.\nThe UI will be reloaded. Continue?",
		button1 = "Yes", button2 = "No", timeout = 0, hideOnEscape = 1, showAlert = 1,
		OnAccept = function() ItemRackUser=nil ItemRackSettings=nil ItemRackEvents=nil ReloadUI() end
	}
	StaticPopup_Show("ItemRackCONFIRMRESET")
end

-- if cpu profiling on, this will add a page to TinyPad with each ItemRack.func()'s time
function ItemRack.ProfileFuncs()
	if TinyPadPages then
		UpdateAddOnCPUUsage()
		local total = 0
		local t = {}
		local whole,decimal
		for i in pairs(ItemRack) do
			if type(ItemRack[i])=="function" then
				whole = GetFunctionCPUUsage(ItemRack[i])
				decimal = whole - math.floor(whole)
				whole = math.floor(whole)
				table.insert(t,string.format("%04d.%02d %s",whole,decimal,i))
			end
		end
		table.sort(t)
		local info = "ItemRack profile "..date().." "..UnitName("player").."\n"
		for i=1,#(t) do
			info = info..t[i].."\n"
		end
		table.insert(TinyPadPages,info)
	end
end

-- Resolve owner, list, and enabled state in one operation. QueuePolicy is
-- loaded immediately after the core file and is deliberately API-free so this
-- decision can be executed in the production-Lua harness.
function ItemRack.GetQueueContext(slot,setname)
	if ItemRack.QueueSchemaUnsupported then
		return { owner=false, list=nil, enabled=false, reason="unsupported_schema" }
	end
	return ItemRack.QueuePolicy.Resolve(ItemRackUser,ItemRack.GetEventSet,slot,setname)
end

local function QueueFieldProxy(field,setname)
	if ItemRack.QueueSchemaUnsupported then
		ItemRack.UnsupportedQueueViews = ItemRack.UnsupportedQueueViews or {
			Queues={}, QueuesEnabled={}
		}
		return ItemRack.UnsupportedQueueViews[field]
	end
	ItemRackUser[field] = ItemRackUser[field] or {}
	local targetSetName = setname or ItemRackUser.CurrentSet
	local targetSet = ItemRackUser.EnablePerSetQueues == "ON" and targetSetName
		and ItemRackUser.Sets[targetSetName]
	if not targetSet then return ItemRackUser[field] end
	if setname == nil then
		local cache = ItemRack.QueueProxyCache
		if not cache then
			cache = setmetatable({}, { __mode = "k" })
			ItemRack.QueueProxyCache = cache
		end
		local proxies = cache[targetSet]
		if not proxies then
			proxies = {
				Queues = setmetatable({}, {
					__index = function(_,slot)
						return ItemRack.GetQueueContext(slot,nil).list
					end,
					__newindex = function(_,slot,value)
						targetSet.Queues = targetSet.Queues or {}
						targetSet.Queues[slot] = value
					end,
				}),
				QueuesEnabled = setmetatable({}, {
					__index = function(_,slot)
						return ItemRack.GetQueueContext(slot,nil).enabled
					end,
					__newindex = function(_,slot,value)
						targetSet.QueuesEnabled = targetSet.QueuesEnabled or {}
						targetSet.QueuesEnabled[slot] = value
					end,
				}),
			}
			cache[targetSet] = proxies
		end
		return proxies[field]
	end
	return setmetatable({}, {
		__index = function(_,slot)
			local context = ItemRack.GetQueueContext(slot,setname)
			return context[field == "Queues" and "list" or "enabled"]
		end,
		__newindex = function(_,slot,value)
			targetSet[field] = targetSet[field] or {}
			targetSet[field][slot] = value
		end,
	})
end

-- Returns the set currently providing queue context for a slot.
-- `false` means the slot is currently using the global queue tables.
function ItemRack.GetActiveQueueOwner(slot, setname)
	return ItemRack.GetQueueContext(slot,setname).owner
end

-- returns Queues for the current set if EnablePerSetQueues is enabled, otherwise the global Queues
-- Does NOT lazily create empty tables — that's SetupQueue's job
--
-- When called WITHOUT an explicit setname (active context), returns a per-slot
-- inheritance proxy: current set → event stack sets → global.  This prevents
-- event sets that only define a few slots from clearing the queue state of
-- every other slot.
--
-- When called WITH an explicit setname (editing, saving, checking a specific
-- set), returns that set's raw queue data directly — no inheritance.
function ItemRack.GetQueues(setname)
	return QueueFieldProxy("Queues",setname)
end

-- returns QueuesEnabled for the current set if EnablePerSetQueues is enabled, otherwise the global QueuesEnabled
-- Does NOT lazily create empty tables — that's SetupQueue/SaveSet's job
--
-- Same per-slot inheritance logic as GetQueues (see above).
function ItemRack.GetQueuesEnabled(setname)
	return QueueFieldProxy("QueuesEnabled",setname)
end

ItemRack.DefaultSettings = {}
for k, v in pairs(ItemRackSettings) do
	ItemRack.DefaultSettings[k] = v
end

local function Plain(value, kind)
	return (not issecretvalue or not issecretvalue(value)) and type(value) == kind
end

local function Read(api, method, ...)
	if api and type(api[method]) == "function" then
		local ok, first, second, third, fourth = pcall(api[method], ...)
		if ok then return first, second, third, fourth end
	end
end

local function ValidName(name)
	return Plain(name, "string") and name ~= "" and not name:match("^[~]")
		and not name:find("[%c|]") and name ~= _G.CUSTOM
end

local function NameTaken(name)
	for existing in pairs(ItemRackUser.Sets) do
		if existing:lower() == name:lower() then return true end
	end
	return false
end

local function NativeSnapshot(id)
	local api = C_EquipmentSet
	local name, icon = Read(api, "GetEquipmentSetInfo", id)
	local ids = Read(api, "GetItemIDs", id)
	local locations = Read(api, "GetItemLocations", id)
	if not ValidName(name) or not Plain(ids, "table") or not Plain(locations, "table") then
		return nil, "Equipment Manager set data is unavailable."
	end

	local equip, count, skipped, unavailable = {}, 0, 0, nil
	for slot = 0, 19 do
		local location, item = locations[slot], ids[slot]
		if Plain(location, "number") and location ~= 1 then
			if location == 0 then
				equip[slot] = 0
			elseif Plain(item, "number") and item > 0 then
				equip[slot] = tostring(item)
			else
				skipped = skipped + 1
				unavailable = unavailable or slot
			end
			if equip[slot] ~= nil then count = count + 1 end
		end
	end
	if count == 0 then return nil, "No supported equipment slots to import." end
	return { name = name, icon = Plain(icon, "number") and icon or 134400,
		equip = equip, count = count, skipped = skipped, unavailable = unavailable }
end

local function SlotValue(value)
	if value == nil then return "ignored" end
	return value == 0 and "empty" or tostring(value)
end

-- Only relax empty/ignored for initial pairing. Keep both slot policies intact
-- and compare future native edits against the exact native snapshot.
local function LinkConflict(name, gear, native)
	if native.unavailable then
		return name .. ": Blizzard item unavailable in slot " .. native.unavailable .. ". Retry after gear loads."
	end
	local shared = false
	for slot=1,19 do
		local a, b = gear[slot], native.equip[slot]
		if (a or 0) ~= (b or 0) then
			return ("%s: different gear in slot %d (ItemRack %s, Blizzard %s)."):format(
				name, slot, SlotValue(a), SlotValue(b))
		end
		if a ~= nil and a == b then shared = true end
	end
	if not shared then return name .. ": no matching equipment slots." end
end

local SameGear, BaseGear
local function Import(id, preview, link)
	local snapshot, reason = NativeSnapshot(id)
	if not snapshot then return reason end
	if not preview and InCombatLockdown() then return "Import is available out of combat." end
	if link then
		if snapshot.unavailable then return "Blizzard item unavailable in slot " .. snapshot.unavailable .. ". Retry after gear loads." end
		if not ItemRack.CanLinkEquipmentManager() or snapshot.equip[0] ~= nil then
			return "This native set has unresolved or unsupported slots. Try Import to ItemRack."
		end
		for _, set in pairs(ItemRackUser.Sets) do
			if set.EquipmentManagerLink and set.EquipmentManagerLink.id == id then
				return "That Equipment Manager set is already linked."
			end
		end
		local existing = ItemRackUser.Sets[snapshot.name]
		local gear = existing and existing.equip and BaseGear(existing)
		if gear and not existing.EquipmentManagerLink then
			local conflict = LinkConflict(snapshot.name, gear, snapshot)
			if conflict then return conflict end
			existing.EquipmentManagerLink = { id=id, gear=snapshot.equip, sourceGear=gear, icon=snapshot.icon }
			existing.SkipEquipmentManagerAutoLink = nil
			return "Linked existing ItemRack set " .. snapshot.name .. ".", true
		end
	end
	if NameTaken(snapshot.name) then return "ItemRack already has a set named " .. snapshot.name .. "." end
	local summary = ("%s (%d slots, %d unavailable slots skipped; item IDs only)")
		:format(snapshot.name, snapshot.count, snapshot.skipped)
	if preview then return "Import preview: " .. summary end
	local set = { icon = snapshot.icon, equip = snapshot.equip, old = {} }
	if link then
		local gear = {}
		for slot, item in pairs(snapshot.equip) do gear[slot] = item end
		set.EquipmentManagerLink = { id = id, gear = gear, icon = snapshot.icon }
	end
	ItemRackUser.Sets[snapshot.name] = set
	return (link and "Imported and linked: " or "Imported into ItemRack: ") .. summary, true
end

local mirrorWrite
function SameGear(a, b)
	for slot = 1, 19 do
		if a[slot] ~= b[slot] then return false end
	end
	return true
end

function BaseGear(set)
	local gear = {}
	for slot, item in pairs(set.equip) do
		if type(slot) == "number" and slot ~= 0 then
			if slot < 1 or slot > 19 or slot % 1 ~= 0 then return end
			local base = item == 0 and 0 or tonumber(tostring(item):match("^%d+"))
			if not base then return end
			gear[slot] = base == 0 and 0 or tostring(base)
		end
	end
	return next(gear) and gear or nil
end

local function Busy()
	return InCombatLockdown() or UnitAffectingCombat("player") or ItemRack.SetSwapping
		or ItemRack.HasActiveEquipmentTransaction() or ItemRack.AnythingLocked()
end

local function Export(name, linkNew, link, allowExisting)
	local api = C_EquipmentSet
	for _, method in ipairs({ "GetEquipmentSetIDs", "GetEquipmentSetInfo",
		link and "SaveEquipmentSet" or "CreateEquipmentSet",
		"ClearIgnoredSlotsForSave", "IgnoreSlotForSave", "IsSlotIgnoredForSave" }) do
		if not api or type(api[method]) ~= "function" then return "Equipment Manager export is unavailable." end
	end
	if linkNew and type(api.GetEquipmentSetID) ~= "function" then return "Equipment Manager linking is unavailable." end
	if Busy() then
		return "Wait for combat and equipment swaps to finish, then retry export."
	end
	local canUse = Read(api, "CanUseEquipmentSets")
	if api.CanUseEquipmentSets and (not Plain(canUse, "boolean") or not canUse) then
		return "Equipment Manager is unavailable for this character."
	end
	local set = ValidName(name) and ItemRackUser.Sets[name]
	if not set or not set.equip then return "Choose a saved ItemRack set." end
	local expected
	if link or linkNew then
		expected = BaseGear(set)
		if not expected then return "Choose a set with supported equipment slots." end
	end
	if link then
		local native = NativeSnapshot(link.id)
		if not native or native.name ~= name or native.skipped > 0
			or native.icon ~= link.icon or not SameGear(native.equip, link.gear) then
			return "The linked Equipment Manager set has changed. Review it before saving."
		end
		if SameGear(expected, link.sourceGear or link.gear) and (set.icon or 134400) == link.icon then return end
	else
		local ids = Read(api, "GetEquipmentSetIDs")
		if not Plain(ids, "table") then return "Equipment Manager set list is unavailable." end
		for _, id in ipairs(ids) do
			local nativeName = Read(api, "GetEquipmentSetInfo", id)
			if not Plain(nativeName, "string") then return "Equipment Manager set list is incomplete." end
			if nativeName:lower() == name:lower() then
				if linkNew and allowExisting and nativeName == name then
					for _, other in pairs(ItemRackUser.Sets) do
						if other.EquipmentManagerLink and other.EquipmentManagerLink.id == id then
							return "That Equipment Manager set is already linked."
						end
					end
					local native, reason = NativeSnapshot(id)
					if not native then return reason end
					local conflict = LinkConflict(name, expected, native)
					if conflict then return conflict end
					set.EquipmentManagerLink = { id=id, gear=native.equip, sourceGear=expected, icon=native.icon }
					set.SkipEquipmentManagerAutoLink = nil
					return "Linked the existing Equipment Manager set " .. name .. ".", true
				end
				return "Equipment Manager already has a set named " .. nativeName .. "."
			end
		end
		if MAX_EQUIPMENT_SETS_PER_PLAYER and #ids >= MAX_EQUIPMENT_SETS_PER_PLAYER then
			return "Equipment Manager is full."
		end
	end

	local count = 0
	for slot, expected in pairs(set.equip) do
		if type(slot) == "number" and slot ~= 0 then
			if slot < 1 or slot > 19 or slot % 1 ~= 0 then return "This set includes an unsupported slot." end
			local worn, base = ItemRack.GetID(slot), GetInventoryItemID("player", slot)
			if not Plain(worn, "string") and not Plain(worn, "number") then
				return "Equipment is still loading. Try again shortly."
			end
			if (worn == 0 and (issecretvalue and issecretvalue(base) or base ~= nil and base ~= 0))
				or not ItemRack.MatchesStoredItemID(expected, worn) then
				return "Equip the saved items in their exact slots before exporting (slot " .. slot .. ").", false, "needs_equipment"
			end
			count = count + 1
		end
	end
	if count == 0 then return "Choose an ItemRack set with equipment slots." end

	-- Blizzard shares the ignored-slot selection with its Equipment Manager editor.
	local ignored = {}
	for slot = 1, 19 do
		local value = Read(api, "IsSlotIgnoredForSave", slot)
		if not Plain(value, "boolean") then return "Equipment Manager slot selection is unavailable." end
		ignored[slot] = value
	end
	mirrorWrite = true
	local ok, result = pcall(function()
		api.ClearIgnoredSlotsForSave()
		for slot = 1, 19 do
			if set.equip[slot] == nil then api.IgnoreSlotForSave(slot) end
		end
		local icon = tostring(set.icon or 134400)
		if link then return api.SaveEquipmentSet(link.id, icon) end
		return api.CreateEquipmentSet(name, icon)
	end)
	local restored = pcall(function()
		api.ClearIgnoredSlotsForSave()
		for slot = 1, 19 do
			if ignored[slot] then api.IgnoreSlotForSave(slot) end
		end
	end)
	mirrorWrite = nil
	if not restored then ItemRack.Print("Equipment Manager could not restore its ignored-slot selection.") end
	if not ok or (Plain(result, "boolean") and not result) then return "Equipment Manager refused the export." end
	if link or linkNew then
		local id = link and link.id or Read(api, "GetEquipmentSetID", name)
		local native = Plain(id, "number") and NativeSnapshot(id)
		if not native or native.name ~= name then
			return "Could not verify the Equipment Manager copy for " .. name .. "."
		end
		local conflict = LinkConflict(name, expected, native)
		if conflict then return conflict end
		set.EquipmentManagerLink = { id = id, gear = native.equip, sourceGear=expected, icon = native.icon }
		return "Equipment Manager mirror saved for " .. name .. ".", true
	end
	return "Export requested for " .. name .. ". Check the Equipment Manager or run /itemrack integration list.", true
end

local function LinkedSet(name)
	local set = ItemRackUser.Sets[name]
	return set, set and set.EquipmentManagerLink
end

function ItemRack.CanLinkEquipmentManager()
	return ItemRack.IsForever() and C_EquipmentSet
		and type(C_EquipmentSet.GetEquipmentSetID) == "function"
		and type(C_EquipmentSet.CreateEquipmentSet) == "function"
		and type(C_EquipmentSet.SaveEquipmentSet) == "function"
end

local pendingTransfer

function ItemRack.TransferEquipmentManagerSet(name, mirror, notify)
	if pendingTransfer then return "An equipment transfer is already waiting for a swap." end
	local set, link = LinkedSet(name)
	if mirror and link then return "This ItemRack set is already linked." end
	local message, saved, reason = Export(name, mirror, nil, true)
	if reason ~= "needs_equipment" then
		if mirror and saved then set.SkipEquipmentManagerAutoLink = nil end
		return message, saved
	end
	local request = { name=name, set=set, gear=BaseGear(set), mirror=mirror, notify=notify }
	if not request.gear then return message end
	pendingTransfer = request
	C_Timer.After(10, function()
		if pendingTransfer ~= request then return end
		pendingTransfer = nil
		notify("The swap did not finish. No Equipment Manager set was saved.")
	end)
	ItemRack.EquipSet(name)
	if pendingTransfer == request then return "Equipping " .. name .. " before saving…", false, true end
end

function ItemRack.SyncEquippedSetToEquipmentManager(name, report)
	if pendingTransfer and pendingTransfer.name == name then
		local request = pendingTransfer
		pendingTransfer = nil
		local set = ItemRackUser.Sets[name]
		local gear = set == request.set and BaseGear(set)
		if not gear or not SameGear(gear, request.gear) or (request.mirror and set.EquipmentManagerLink) then
			request.notify("The selected set changed before the transfer completed.")
			return
		end
		local message, saved = Export(name, request.mirror, nil, true)
		if request.mirror and saved then set.SkipEquipmentManagerAutoLink = nil end
		request.notify(message, saved)
		return
	end
	if not ItemRack.CanLinkEquipmentManager() or not ValidName(name) then return end
	local set, link = LinkedSet(name)
	if not set then return end
	local create = ItemRackUser.AutoLinkEquipmentSets == "ON" and not set.SkipEquipmentManagerAutoLink
	if not link and not create then return end
	local message, saved = Export(name, not link, link)
	if message and (report or saved) then ItemRack.Print(message) end
end

local function MirrorSavedSet(_, name, fromEquipmentManager)
	if not fromEquipmentManager then ItemRack.SyncEquippedSetToEquipmentManager(name, true) end
end

local pending
local function PromptNativeChange(name, set, link, snapshot, activate)
	if not StaticPopupDialogs or not StaticPopup_Show then return end
	local changed = snapshot.icon ~= link.icon or not SameGear(snapshot.equip, link.gear)
	if not changed and not activate then return end
	if pending and pending.name == name and pending.link == link and pending.activate == activate
		and pending.snapshot.icon == snapshot.icon and SameGear(pending.snapshot.equip, snapshot.equip) then return end
	local request = { name = name, link = link, snapshot = snapshot, activate = activate }
	pending = request
	StaticPopupDialogs.ITEMRACK_EQUIPMENT_MANAGER_SYNC = {
		text = "%s",
		button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", timeout = 0, hideOnEscape = true,
		OnAccept = function(_, accepted)
			if accepted ~= request or pending ~= request then return end
			pending = nil
			local currentSet, currentLink = LinkedSet(name)
			local native = NativeSnapshot(link.id)
			if Busy() or currentSet ~= set or currentLink ~= link or not native or native.name ~= name
				or native.skipped > 0 or native.icon ~= snapshot.icon or not SameGear(native.equip, snapshot.equip) then
				ItemRack.Print("Equipment Manager changed again or equipment is busy. Review the set and try again.")
				return
			end
			local _, _, _, equipped = Read(C_EquipmentSet, "GetEquipmentSetInfo", link.id)
			if activate and (not Plain(equipped, "boolean") or not equipped) then return end
			if changed then
				for slot = 1, 19 do
					if link.gear[slot] ~= native.equip[slot] then set.equip[slot] = native.equip[slot] end
				end
				set.icon = native.icon
				set.EquipmentManagerLink = { id = link.id, gear = native.equip, sourceGear=BaseGear(set), icon = native.icon }
				ItemRack:FireItemRackEvent("ITEMRACK_SET_SAVED", name, true)
			end
			if activate then ItemRack.EquipSet(name) end
		end,
		OnCancel = function(_, cancelled) if pending == cancelled then pending = nil end end,
	}
	local message = changed and "Update ItemRack set %s from Equipment Manager? Saved queues will be kept."
		or "Use the ItemRack queue context for %s?"
	StaticPopup_Show("ITEMRACK_EQUIPMENT_MANAGER_SYNC", message:format(name), nil, request)
end

function ItemRack.ManageEquipmentManagerLink(action, name)
	if not ItemRack.CanLinkEquipmentManager() or not ValidName(name) then return end
	local set, link = LinkedSet(name)
	local message
	if not set then
		message = "Select a saved ItemRack set."
	elseif action == "mirror" then
		if link then
			message = "That set already has an Equipment Manager mirror."
		else
			local saved
			message, saved = Export(name, true)
			if saved then set.SkipEquipmentManagerAutoLink = nil end
		end
	elseif action == "review" then
		local native = link and NativeSnapshot(link.id)
		if native and native.name == name and native.skipped == 0
			and (native.icon ~= link.icon or not SameGear(native.equip, link.gear)) then
			PromptNativeChange(name, set, link, native, false)
		else
			message = "No available Equipment Manager changes to review for that set."
		end
	elseif action == "unlink" then
		set.EquipmentManagerLink = nil
		set.SkipEquipmentManagerAutoLink = true
		message = "Automatic Equipment Manager sync disabled for " .. name .. ". Both copies were kept."
	end
	if message then ItemRack.Print(message) end
	return message
end

local function ObserveNative(event, succeeded, id)
	if mirrorWrite then return end
	local activate = event == "EQUIPMENT_SWAP_FINISHED"
	if activate then
		pending = nil
		if not Plain(succeeded, "boolean") or not succeeded or not Plain(id, "number") then return end
	end
	for name, set in pairs(ItemRackUser.Sets) do
		local link = set.EquipmentManagerLink
		if link and (not activate or link.id == id) then
			local native = NativeSnapshot(link.id)
			if native and native.name == name and native.skipped == 0 then
				PromptNativeChange(name, set, link, native, activate)
				if pending then return end
			end
		end
	end
end

local syncFrame
function ItemRack.InitEquipmentManagerSync()
	if syncFrame or not ItemRack.IsForever() or not C_EquipmentSet then return end
	syncFrame = CreateFrame("Frame")
	pcall(syncFrame.RegisterEvent, syncFrame, "EQUIPMENT_SETS_CHANGED")
	pcall(syncFrame.RegisterEvent, syncFrame, "EQUIPMENT_SWAP_FINISHED")
	syncFrame:SetScript("OnEvent", function(_, event, ...) ObserveNative(event, ...) end)
	ItemRack:RegisterExternalEventListener("ITEMRACK_SET_SAVED", MirrorSavedSet)
end

local function OutfitStatus()
	local api = C_TransmogOutfitInfo
	if not api or type(api.GetActiveOutfitID) ~= "function" then return "Transmog outfits are unavailable." end
	local enabled = Read(api, "IsTransmogEnabled")
	if Plain(enabled, "boolean") and not enabled then return "Transmog outfits are disabled on this client or character." end
	local id = Read(api, "GetActiveOutfitID")
	if not Plain(id, "number") then return "Active transmog outfit is unavailable." end
	if id == 0 then return "No active transmog outfit." end
	local info = Read(api, "GetOutfitInfo", id)
	local name = Plain(info, "table") and info.name
	return ("Active transmog outfit %d%s"):format(id, Plain(name, "string") and (" (" .. name .. ")") or "")
end

local traceFrame
local function Trace(enabled)
	if not enabled then
		if traceFrame then traceFrame:UnregisterAllEvents() end
		return "Outfit trace off."
	end
	if not C_TransmogOutfitInfo or type(C_TransmogOutfitInfo.GetActiveOutfitID) ~= "function" then
		return "Transmog outfits are unavailable."
	end
	traceFrame = traceFrame or CreateFrame("Frame")
	local event = "TRANSMOG_DISPLAYED_OUTFIT_CHANGED"
	if not pcall(traceFrame.RegisterEvent, traceFrame, event) or not traceFrame:IsEventRegistered(event) then
		return "Outfit change events are unavailable."
	end
	traceFrame:SetScript("OnEvent", function()
		ItemRack.Print(OutfitStatus())
	end)
	return "Outfit trace on until reload. " .. OutfitStatus()
end

function ItemRack.GetEquipmentManagerSets()
	local sets = {}
	local ids = Read(C_EquipmentSet, "GetEquipmentSetIDs")
	if not Plain(ids, "table") then return sets end
	for _, id in ipairs(ids) do
		local name = Read(C_EquipmentSet, "GetEquipmentSetInfo", id)
		if Plain(id, "number") and ValidName(name) then
			table.insert(sets, { id = id, name = name })
		end
	end
	table.sort(sets, function(a, b) return a.name < b.name end)
	return sets
end

-- Process a fixed selection. Gear swaps may finish inline or on a later frame.
function ItemRack.RunEquipmentManagerBatch(command, entries, progress, finished, cancelled)
	local index, accepted = 0, 0
	local function advance()
		index = index + 1
		local entry = entries[index]
		if not entry or (cancelled and cancelled()) then finished(accepted); return end
		local function complete(message, success)
			if success then accepted = accepted + 1 end
			progress(entry, message, success, index)
			if index < #entries and (command == "export" or command == "mirror") then
				-- Leave EndSetSwap before requesting another outfit.
				C_Timer.After(0, advance)
			else
				advance()
			end
		end
		if command == "import" or command == "importsync" then
			local name = Read(C_EquipmentSet, "GetEquipmentSetInfo", entry.key)
			if not Plain(name, "string") or name ~= entry.name then
				complete("Native set changed. Refresh and retry.")
			else
				complete(Import(entry.key, false, command == "importsync"))
			end
		elseif ItemRackUser.Sets[entry.key] ~= entry.set or entry.set.EquipmentManagerLink ~= entry.link then
			complete("Set or link changed. Refresh and retry.")
		elseif command == "unlink" then
			if entry.link then
				complete(ItemRack.ManageEquipmentManagerLink("unlink", entry.key), true)
			else
				complete("Already unlinked.")
			end
		elseif command == "mirror" or command == "export" then
			local message, saved, waiting = ItemRack.TransferEquipmentManagerSet(entry.key, command == "mirror", complete)
			if waiting then progress(entry, message, false, index, true)
			elseif message then complete(message, saved) end
		else
			complete("Unknown transfer action.")
		end
	end
	advance()
end

function ItemRack.IntegrationCommand(input)
	if not ItemRack.IsForever() then return end
	local command, argument = input:match("^(%S*)%s*(.-)%s*$")
	command = command:lower()
	local message
	if command == "list" then
		local ids = Read(C_EquipmentSet, "GetEquipmentSetIDs")
		if not Plain(ids, "table") then
			message = "Equipment Manager set list is unavailable."
		elseif #ids == 0 then
			message = "No Blizzard Equipment Manager sets."
		else
			for _, id in ipairs(ids) do
				local name, _, _, equipped = Read(C_EquipmentSet, "GetEquipmentSetInfo", id)
				if Plain(name, "string") then
					ItemRack.Print(("%d: %s%s"):format(id, name, Plain(equipped, "boolean") and equipped and " (equipped)" or ""))
				end
			end
		end
	elseif command == "preview" or command == "import" or command == "importsync" then
		local id = argument:match("^%d+$") and tonumber(argument)
		message = id and Import(id, command == "preview", command == "importsync") or "Run /itemrack integration list to find the native set ID."
	elseif command == "export" then
		message = Export(argument)
	elseif command == "mirror" or command == "review" or command == "unlink" then
		return ItemRack.ManageEquipmentManagerLink(command, argument)
	elseif command == "outfit" then
		message = OutfitStatus()
	elseif command == "trace" and (argument == "on" or argument == "off") then
		message = Trace(argument == "on")
	else
		message = "/itemrack integration list | preview <ID> | import <ID> | importsync <ID> | export <ItemRack set> | mirror <ItemRack set> | review <ItemRack set> | unlink <ItemRack set> | outfit | trace on/off"
	end
	if message then ItemRack.Print(message) end
	return message
end

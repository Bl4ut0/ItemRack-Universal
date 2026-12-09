-- ItemRackQueue.lua
local _

-- Compatibility shims for Item APIs (globals may not exist if deprecation fallbacks disabled)
-- GetItemCooldown exists in both C_Container and C_Item - prefer C_Container for consistency
local GetItemCooldown = _G.GetItemCooldown or (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown)
local GetItemSpell = _G.GetItemSpell or (C_Item and C_Item.GetItemSpell)
local IsEquippedItem = _G.IsEquippedItem or (C_Item and C_Item.IsEquippedItem)

-- Compatibility shim for GetSpellInfo (deprecated in 11.0.0, changed in 1.15.0)
local GetSpellInfo = GetSpellInfo or function(spellID)
	if not spellID then return nil end
	local info = C_Spell and C_Spell.GetSpellInfo(spellID)
	if info then
		local subtext = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(spellID)
		return info.name, subtext, info.iconID, info.castTime, info.minRange, info.maxRange, info.spellID
	end
end

-- Queue debug prints use the global system:
-- Enable:  /script ItemRack.DebugTags.Queue = true
-- Disable: /script ItemRack.DebugTags.Queue = false

function ItemRack.PeriodicQueueCheck()
	if ItemRack.QueueStateReady ~= true then
		return
	end
	if ItemRack.SpecialItems then ItemRack.SpecialItems.Poll() end
	-- Only process queues if global EnableQueues is ON and at least one slot is enabled.
	-- Check this before scanning bag locks (AnythingLocked) on every UNIT_AURA / 1s tick.
	if ItemRackUser.EnableQueues ~= "ON" then
		ItemRack.Debug("Queue","Global queues disabled (EnableQueues ~= ON)")
		return
	end
	local queuesEnabled = ItemRack.GetQueuesEnabled()
	local hasAnyEnabled = false
	for i=0,19 do
		if queuesEnabled[i] then
			hasAnyEnabled = true
			break
		end
	end
	if not hasAnyEnabled then
		return
	end
	if ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_skipped", { reason = "automatic_swap_suspended" }) end
		return
	end
	if ItemRack.SetSwapping or (ItemRack.HasActiveEquipmentTransaction and ItemRack.HasActiveEquipmentTransaction())
	or (ItemRack.AnythingLocked and ItemRack.AnythingLocked()) then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_skipped", { reason = ItemRack.SetSwapping and "set_swap_in_progress" or "inventory_locked" }) end
		return
	end
	if SpellIsTargeting() then
		ItemRack.Debug("Queue","SpellIsTargeting - skipping queue check")
		return
	end
	for i=0,19 do
		if queuesEnabled[i] then
			ItemRack.ProcessAutoQueue(i)
		end
	end
end

function ItemRack.ClearManualQueueChoice(slot)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.CancelIntent(slot) end
	if ItemRack.ManualQueueChoice then
		ItemRack.ManualQueueChoice[slot] = nil
	end
	if ItemRack.ManualQueueChoiceOwner then
		ItemRack.ManualQueueChoiceOwner[slot] = nil
	end
	if ItemRack.ManualQueueHold then
		ItemRack.ManualQueueHold[slot] = nil
	end
end

-- A deliberately bare queue seed can resolve any carried copy with the same
-- base ID. It becomes ambiguous as soon as the active queue also names a full
-- enchant/gem/suffix/rune identity for that item.
function ItemRack.QueueHasExplicitIdentityEntry(list,baseID)
	if not list or not baseID or baseID == 0 then return false end
	baseID = tostring(baseID)
	for i=1,#list do
		local entryID = list[i].id
		if entryID == 0 then break end
		if not ItemRack.IsBareItemID(entryID)
		and tostring(ItemRack.GetIRString(entryID,true)) == baseID then
			return true
		end
	end
	return false
end

function ItemRack.IsQueueEntryUnambiguous(list,index)
	local entry = list and list[index]
	if not entry or not entry.id or entry.id == 0 then return false end
	if not ItemRack.IsBareItemID(entry.id) then return true end
	local baseID = ItemRack.GetIRString(entry.id,true)
	return not ItemRack.QueueHasExplicitIdentityEntry(list,baseID)
end

-- Resolve full item identity before considering an intentional bare-ID
-- wildcard, regardless of queue order.
function ItemRack.FindQueueEntryIndex(list,currentID)
	if not list or not currentID or currentID == 0 then return nil end
	local legacyFallback
	for i=1,#list do
		local entryID = list[i].id
		if entryID == 0 then break end
		if ItemRack.MatchesStoredItemFields(entryID,currentID) then
			return i
		elseif not legacyFallback and ItemRack.IsBareItemID(entryID)
		and ItemRack.IsQueueEntryUnambiguous(list,i)
		and ItemRack.SameID(entryID,currentID) then
			legacyFallback = i
		end
	end
	return legacyFallback
end

function ItemRack.IsManualQueueChoice(slot, exactID, baseID, setname, list, owner)
	local choice = ItemRack.ManualQueueChoice and ItemRack.ManualQueueChoice[slot]
	if not choice then
		return false
	end
	local context
	if not list or owner == nil then
		context = ItemRack.GetQueueContext(slot,setname)
		list = list or context.list
		if owner == nil then owner = context.owner end
	end
	local recordedOwner = ItemRack.ManualQueueChoiceOwner and ItemRack.ManualQueueChoiceOwner[slot]
	if recordedOwner ~= nil and recordedOwner ~= owner then return false end
	if list then
		local choiceIndex = ItemRack.FindQueueEntryIndex(list,choice)
		if choiceIndex and not ItemRack.IsQueueEntryUnambiguous(list,choiceIndex) then
			return false
		end
	end
	return ItemRack.MatchesStoredItemID(choice, exactID)
end

function ItemRack.SetManualQueueChoice(slot, id, setname)
	if ItemRack.SpecialItems then ItemRack.SpecialItems.CancelIntent(slot) end
	if not slot or not id or id == 0 then
		ItemRack.ClearManualQueueChoice(slot)
		return
	end
	local context = ItemRack.GetQueueContext(slot,setname)
	local list = context and context.list
	local choiceID = id
	if list then
		local matchIndex = ItemRack.FindQueueEntryIndex(list,id)
		if matchIndex then
			choiceID = list[matchIndex].id
		end
	end
	ItemRack.ManualQueueChoice = ItemRack.ManualQueueChoice or {}
	ItemRack.ManualQueueChoiceOwner = ItemRack.ManualQueueChoiceOwner or {}
	ItemRack.ManualQueueChoice[slot] = choiceID
	ItemRack.ManualQueueChoiceOwner[slot] = context and context.owner
end

function ItemRack.HoldSlot(slot, id)
	slot = tonumber(slot)
	if not slot or slot < 0 or slot > 19 then
		if ItemRack.Print then ItemRack.Print("Usage: ItemRack.HoldSlot(slot, [itemID]) - slot must be 0-19") end
		return false
	end
	if id and type(id) == "string" then
		local numericID = id:match("(%d+)")
		if numericID then id = tonumber(numericID) end
	end
	if not id or id == "" or id == 0 then
		id = ItemRack.GetID(slot)
	end
	if not id or id == 0 or id == "0" then
		if ItemRack.Print then ItemRack.Print("No equipped item found in slot " .. slot .. " to hold.") end
		return false
	end
	ItemRack.SetManualQueueChoice(slot, id)
	ItemRack.ManualQueueHold = ItemRack.ManualQueueHold or {}
	ItemRack.ManualQueueHold[slot] = true
	if ItemRack.ManualToggledSet then
		ItemRack.ManualToggledSet = nil
	end
	local name = (ItemRack.GetInfoByID and select(1, ItemRack.GetInfoByID(id))) or tostring(id)
	if ItemRack.Print then ItemRack.Print("Manual hold active for slot " .. slot .. ": " .. name) end
	return true
end

function ItemRack.ClearHoldSlot(slot)
	slot = tonumber(slot)
	if not slot or slot < 0 or slot > 19 then
		if ItemRack.Print then ItemRack.Print("Usage: ItemRack.ClearHoldSlot(slot) - slot must be 0-19") end
		return false
	end
	ItemRack.ClearManualQueueChoice(slot)
	if ItemRack.ManualQueueHold then
		ItemRack.ManualQueueHold[slot] = nil
	end
	if ItemRack.ManualToggledSet then
		ItemRack.ManualToggledSet = nil
	end
	if ItemRack.Print then ItemRack.Print("Manual hold cleared for slot " .. slot .. ". AutoQueue resumed.") end
	return true
end

-- Pause (/itemrack pause <slot>) is saved per character in ItemRackUser, so it survives a
-- reload. A set swap keeps a paused slot's manual hold and choice, and AutoQueue leaves the
-- slot alone until ItemRack.ResumeQueue(slot).

-- A paused slot is active when Pause applies to all sets (default), or when the set that was
-- equipped at pause time is still the current set.
function ItemRack.IsQueuePaused(slot)
	slot = tonumber(slot)
	local pauses = ItemRackUser and ItemRackUser.QueuePaused
	if not slot or not pauses or not pauses[slot] then return false end
	if not ItemRackSettings or ItemRackSettings.QueuePauseAllSets ~= "OFF" then return true end
	local sets = ItemRackUser.QueuePausedSet
	return sets ~= nil and sets[slot] == ItemRackUser.CurrentSet
end

-- Red tint on the slot's queue icon while the slot is paused, the same colour the Pause Queue
-- item option uses. Clears back to white when the slot is not paused.
function ItemRack.SetQueuePausedIcon(slot)
	local icon = _G["ItemRackButton"..slot.."Queue"]
	if not icon then return end
	if ItemRack.IsQueuePaused(slot) then
		icon.ItemRackPauseTint = true
		icon:SetDesaturated(false)
		icon:SetVertexColor(1,.5,.5)
	elseif icon.ItemRackPauseTint then
		icon.ItemRackPauseTint = nil
		icon:SetVertexColor(1,1,1)
	end
end

function ItemRack.PauseQueue(slot)
	slot = tonumber(slot)
	if not slot or slot < 0 or slot > 19 or slot % 1 ~= 0 then
		if ItemRack.Print then ItemRack.Print("Usage: /itemrack pause <slot 0-19>") end
		return false
	end
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.QueuePaused = ItemRackUser.QueuePaused or {}
	ItemRackUser.QueuePausedSet = ItemRackUser.QueuePausedSet or {}
	ItemRackUser.QueuePaused[slot] = true
	ItemRackUser.QueuePausedSet[slot] = ItemRackUser.CurrentSet
	ItemRack.SetQueuePausedIcon(slot)
	if ItemRack.Print then ItemRack.Print("Queue paused for slot " .. slot .. ". Set swaps keep its hold until /itemrack resume " .. slot .. ".") end
	return true
end

function ItemRack.ResumeQueue(slot)
	slot = tonumber(slot)
	if not slot or slot < 0 or slot > 19 or slot % 1 ~= 0 then
		if ItemRack.Print then ItemRack.Print("Usage: /itemrack resume <slot 0-19>") end
		return false
	end
	if ItemRackUser and ItemRackUser.QueuePaused then ItemRackUser.QueuePaused[slot] = nil end
	if ItemRackUser and ItemRackUser.QueuePausedSet then ItemRackUser.QueuePausedSet[slot] = nil end
	ItemRack.SetQueuePausedIcon(slot)
	if ItemRack.Print then ItemRack.Print("Queue resumed for slot " .. slot .. ".") end
	return true
end

function ItemRack.IsSlotProtectedByManualToggle(slot)
	if not slot or not ItemRack.ManualToggledSet or not ItemRackUser or not ItemRackUser.Sets then
		return false
	end
	local set = ItemRackUser.Sets[ItemRack.ManualToggledSet]
	if not set or not set.equip or not set.equip[slot] or set.equip[slot] == 0 then
		return false
	end
	local exactID = ItemRack.GetID(slot)
	if not ItemRack.MatchesStoredItemID(set.equip[slot], exactID) then
		return false
	end
	-- If the toggled set defines a per-set queue for this slot and has queues enabled,
	-- allow AutoQueue to follow the set's own queue rules.
	if ItemRackUser.EnablePerSetQueues == "ON" and set.QueuesEnabled and set.QueuesEnabled[slot] and set.Queues and set.Queues[slot] then
		return false
	end
	return true
end

function ItemRack.GetQueueBurnKey(id, baseID)
	if id and id ~= 0 then
		local idText = tostring(id)
		local burnKey = idText:match(ItemRack.iSPatternItemFieldsFromIR) or idText
		local runeSuffix = idText:match("(:runeid:%d+)$")
		return runeSuffix and (burnKey..runeSuffix) or burnKey
	elseif baseID and baseID ~= 0 then
		return tostring(baseID)
	end
end

function ItemRack.IsQueueItemBurnt(slot, id, baseID)
	local burnKey = ItemRack.GetQueueBurnKey(id, baseID)
	if not burnKey or not slot then return false end
	local function HasBurnKey(key)
		if ItemRackUser and ItemRackUser.BurntQueueItems and ItemRackUser.BurntQueueItems[slot] and ItemRackUser.BurntQueueItems[slot][key] then
			return true
		end
		return ItemRack.BurntQueueItems and ItemRack.BurntQueueItems[slot] and ItemRack.BurntQueueItems[slot][key]
	end
	if HasBurnKey(burnKey) then return true end
	-- Burn state written before rune-aware keys applied to all copies of the
	-- item. Continue honoring that legacy key until the queue state is cleared.
	if ItemRack.HasRuneID(id) then
		local legacyKey = tostring(id):match(ItemRack.iSPatternItemFieldsFromIR)
		if legacyKey and legacyKey ~= burnKey and HasBurnKey(legacyKey) then
			return true
		end
	end
	return false
end

function ItemRack.SetQueueItemBurnt(slot, id, baseID)
	local burnKey = ItemRack.GetQueueBurnKey(id, baseID)
	if not slot or not burnKey then
		return
	end
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.BurntQueueItems = ItemRackUser.BurntQueueItems or {}
	ItemRackUser.BurntQueueItems[slot] = ItemRackUser.BurntQueueItems[slot] or {}
	ItemRackUser.BurntQueueItems[slot][burnKey] = true

	ItemRack.BurntQueueItems = ItemRackUser.BurntQueueItems
end

function ItemRack.MarkEquippedQueueItemBurnt(slot, exactID, baseID, list)
	if not slot or not exactID or exactID == 0 then
		return
	end
	list = list or ItemRack.GetQueues()[slot]
	if not list then
		return
	end
	local matchIndex = ItemRack.FindQueueEntryIndex(list,exactID)
	if matchIndex and list[matchIndex].swapOnUse then
		ItemRack.SetQueueItemBurnt(slot,list[matchIndex].id,baseID)
		if ItemRack.QueueDiagnostic then
			ItemRack.QueueDiagnostic("queue_item_burnt", { baseID = baseID, slot = slot })
		end
	end
end

-- Helper: Find next valid item in queue for a slot
function ItemRack.GetNextItemInQueue(slot)
	if not slot or IsInventoryItemLocked(slot) then return end
	if not ItemRack.IsEquippedSlotStateReady(slot) then return end
	if slot == 17 and ItemRack.IsOffhandBlocked() then return end

	local list = ItemRack.GetQueues()[slot]
	if not list then return end

	local baseID = ItemRack.GetIRString(GetInventoryItemLink("player",slot),true,true)
	if not baseID then return end

	local exactID = ItemRack.GetID(slot)
	
	-- Locate the full saved identity first. A bare-ID wildcard is used only when
	-- this queue has no explicit identity for the same item.
	local idx = ItemRack.FindQueueEntryIndex(list,exactID) or 0

	-- Look forward from current item
	for i=idx+1,#(list) do
		if list[i].id~=0 then -- 0 is stop marker
			local candidate = string.match(tostring(list[i].id),"(%d+)")
			if candidate and ItemRack.IsQueueEntryUnambiguous(list,i)
			and ItemRack.FindItemInBags(list[i].id) then
				return list[i].id
			end
		else
			break -- Hit stop marker
		end
	end
	
	-- Wrap around to start if nothing found after current
	for i=1,idx-1 do
		if list[i].id~=0 then
			local candidate = string.match(tostring(list[i].id),"(%d+)")
			if candidate and ItemRack.IsQueueEntryUnambiguous(list,i)
			and ItemRack.FindItemInBags(list[i].id) then
				return list[i].id
			end
		end
	end
end

-- Simpler function for manual queue cycling (right-click advance)
-- Finds next item in queue and equips it directly, or queues for after combat
function ItemRack.ManualQueueAdvance(slot)
	if not slot or IsInventoryItemLocked(slot) then
		ItemRack.Debug("Queue", "ManualAdvance: slot locked or invalid")
		return
	end
	if slot == 17 and ItemRack.IsOffhandBlocked() then
		ItemRack.Debug("Queue", "ManualAdvance: offhand slot is blocked by 2H weapon")
		return
	end
	
	local list = ItemRack.GetQueues()[slot]
	if not list or #list == 0 then
		ItemRack.Debug("Queue", "ManualAdvance: no queue for slot", slot)
		return
	end
	
	-- Get currently equipped item's exact ID and base ID
	-- In combat, we might already have an item pending organically. Evaluate from the pending item first.
	local pendingID = ItemRack.CombatQueue[slot]
	local equippedExactID
	if pendingID then
		equippedExactID = pendingID
	else
		if not ItemRack.IsEquippedSlotStateReady(slot) then
			ItemRack.Debug("Queue", "ManualAdvance: equipped item data is unresolved")
			return
		end
		equippedExactID = ItemRack.EquippedSnapshot[slot]
	end
	local equippedBaseID = ItemRack.GetIRString(equippedExactID, true)
	ItemRack.Debug("Queue", "ManualAdvance slot", slot, "equipped:", equippedBaseID)
	
	-- Find current item in queue (full identity first, with a bare-ID fallback
	-- only when no explicit entry makes that wildcard ambiguous).
	local currentIdx = ItemRack.FindQueueEntryIndex(list,equippedExactID) or 0
	
	ItemRack.Debug("Queue", "ManualAdvance currentIdx:", currentIdx)
	
	-- Helper to attempt swap
	local function tryEquip(index)
		if not ItemRack.IsQueueEntryUnambiguous(list,index) then
			ItemRack.Debug("Queue", "ManualAdvance: skipping ambiguous legacy entry", index)
			return false
		end
		local itemID = list[index].id
		local bag, bagSlot = ItemRack.FindItemInBags(itemID)
		if bag and bagSlot then
			ItemRack.Debug("Queue", "ManualAdvance equipping", itemID, "from bag", bag)
			ItemRack.EquipItemByID(itemID, slot, false, bag, bagSlot, "manual_queue")
			return true
		end
		return false
	end
	
	-- Try items after current index
	for i = currentIdx + 1, #list do
		if list[i].id == 0 then break end -- Stop marker
		local candidate = string.match(tostring(list[i].id),"(%d+)")
		if not ItemRack.IsQueueItemBurnt(slot, list[i].id, candidate) then
			if tryEquip(i) then return true end
		end
	end
	
	-- Wrap around to start of queue
	for i = 1, currentIdx - 1 do
		if list[i].id == 0 then break end
		local candidate = string.match(tostring(list[i].id),"(%d+)")
		if not ItemRack.IsQueueItemBurnt(slot, list[i].id, candidate) then
			if tryEquip(i) then return true end
		end
	end
	
	ItemRack.Debug("Queue", "ManualAdvance: no valid item found in bags")
	return false
end

-- Slot-aware default swap-in threshold helper:
-- Default overlap is 30 seconds for trinket slots (13, 14), and 0 seconds for all other equipment slots.
function ItemRack.GetDefaultSwapIn(slot)
	if slot == 13 or slot == 14 then
		return 30
	end
	return 0
end

function ItemRack.ClearBurntQueueItems(slot)
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.BurntQueueItems = ItemRackUser.BurntQueueItems or {}
	if slot then
		ItemRackUser.BurntQueueItems[slot] = nil
	else
		ItemRackUser.BurntQueueItems = {}
	end
	ItemRack.BurntQueueItems = ItemRackUser.BurntQueueItems
	if ItemRack.QueueDiagnostic then
		ItemRack.QueueDiagnostic("burnt_items_cleared", { slot = slot or "all" })
	end
end

function ItemRack.RecordEquipTime(slot, exactID, transitionTime, attempt)
	if not slot or not exactID or exactID == 0 then return end
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.EquipTimers = ItemRackUser.EquipTimers or {}
	local previousTimerRecord = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	local start, duration = GetInventoryItemCooldown("player", slot)
	start = tonumber(start)
	duration = tonumber(duration)
	local now = GetTime()
	local referenceTime = tonumber(transitionTime) or now
	attempt = tonumber(attempt) or 0
	local pendingUse = ItemRack.PendingReflectItemUse
	and ItemRack.PendingReflectItemUse[slot]
	local exactBaseID = tonumber(ItemRack.GetIRString(exactID, true))
	local pendingUseMatches = pendingUse and (
		(pendingUse.exactID and ItemRack.SameExactID(pendingUse.exactID, exactID))
		or (not pendingUse.exactID and pendingUse.baseID and pendingUse.baseID == exactBaseID)
	)
	local useCheckPending = pendingUseMatches
	and type(pendingUse.deadline) == "number" and now <= pendingUse.deadline
	and duration and duration >= 29 and duration <= 31

	local itemLink = GetInventoryItemLink and GetInventoryItemLink("player", slot)
	local hasOnUse = (ItemRack.GetProxyBuff and ItemRack.GetProxyBuff(exactBaseID))
		or (GetItemSpell and (
			GetItemSpell(exactID)
			or (exactBaseID and GetItemSpell(exactBaseID))
			or (itemLink and GetItemSpell(itemLink))
			or (ItemRack.IRStringToItemString and GetItemSpell(ItemRack.IRStringToItemString(exactID)))
		))
		or (ItemRack.ResolveProxy and ItemRack.ResolveProxy(exactID or exactBaseID))
		or (ItemRack.GetObservedItemCooldown and ItemRack.GetObservedItemCooldown(exactID, exactBaseID))

	local itemInfoPending = GetItemInfo and exactBaseID and GetItemInfo(exactBaseID) == nil
	local couldHavePenalty = hasOnUse or useCheckPending or itemInfoPending

	-- Blizzard can publish UNIT_INVENTORY_CHANGED before the new inventory
	-- cooldown is visible for on-use items. Keep this transition protected while
	-- the cooldown settles; treating 0/nil as "no penalty" here can make AutoQueue
	-- undo a valid equip before its 30-second penalty appears. Passive items
	-- without on-use effects never incur an equip cooldown in WoW and settle immediately.
	if couldHavePenalty and (not start or not duration or (start == 0 and duration == 0) or useCheckPending)
	and attempt < 4 then
		local pendingRecord = {
			id = exactID,
			time = referenceTime,
			transitionTime = referenceTime,
			hasPenalty = nil,
			pending = true,
			used = false
		}
		ItemRackUser.EquipTimers[slot] = pendingRecord
		ItemRack.EquipTimers = ItemRackUser.EquipTimers
		if ItemRack.AdvanceRecentRuneOnlyEquipTransitionRecord then
			ItemRack.AdvanceRecentRuneOnlyEquipTransitionRecord(slot,previousTimerRecord,pendingRecord,exactID)
		end
		if ItemRack.QueueDiagnostic then
			ItemRack.QueueDiagnostic("equip_timer_pending", { attempt = attempt, slot = slot })
		end

		local generation = ItemRack.QueueStateGeneration
		local deadline = now + 0.25
		local retry
		retry = function()
			if generation ~= ItemRack.QueueStateGeneration
			or not ItemRack.EquipTimers
			or ItemRack.EquipTimers[slot] ~= pendingRecord
			or not pendingRecord.pending
			or pendingRecord.used then
				return
			end

			local state, currentExactID = ItemRack.GetEquippedSlotState(slot)
			if state == "resolved" then
				if ItemRack.SameExactID(currentExactID, exactID) then
					ItemRack.RecordEquipTime(slot, exactID, referenceTime, attempt + 1)
				else
					ItemRack.ClearEquipTimer(slot)
				end
			elseif state == "empty" then
				ItemRack.ClearEquipTimer(slot)
			elseif GetTime() < deadline then
				C_Timer.After(0.05, retry)
			elseif ItemRack.ScheduleEquippedStateRetry then
				-- Leave the protective pending record in place. Reconciliation
				-- will restart classification once the exact slot resolves.
				ItemRack.ScheduleEquippedStateRetry()
			end
		end
		C_Timer.After(0.05, retry)
		return
	end

	local hasPenalty = false
	local cooldownOffset = start and start > 0 and math.abs(referenceTime - start)
	if cooldownOffset and cooldownOffset <= 1
	and duration and duration >= 29 and duration <= 31 then
		hasPenalty = true
	end
	ItemRackUser.EquipTimers[slot] = {
		id = exactID,
		time = hasPenalty and start or now,
		hasPenalty = hasPenalty,
		used = not hasPenalty -- Items without an equip penalty are unheld immediately
	}
	ItemRack.EquipTimers = ItemRackUser.EquipTimers
	if ItemRack.AdvanceRecentRuneOnlyEquipTransitionRecord then
		ItemRack.AdvanceRecentRuneOnlyEquipTransitionRecord(slot,previousTimerRecord,ItemRack.EquipTimers[slot],exactID)
	end
	if ItemRack.QueueDiagnostic then
		ItemRack.QueueDiagnostic("equip_timer_recorded", {
			hasPenalty = hasPenalty,
			slot = slot,
			used = ItemRackUser.EquipTimers[slot].used and true or false
		})
	end
end

function ItemRack.MarkEquippedItemUsed(slot)
	if not slot then return end
	ItemRackUser = ItemRackUser or {}
	ItemRackUser.EquipTimers = ItemRackUser.EquipTimers or {}
	if ItemRackUser.EquipTimers[slot] then
		ItemRackUser.EquipTimers[slot].used = true
		ItemRackUser.EquipTimers[slot].pending = nil
	end
	ItemRack.EquipTimers = ItemRackUser.EquipTimers
	if ItemRack.QueueDiagnostic then
		ItemRack.QueueDiagnostic("equipped_item_marked_used", { slot = slot })
	end
end

function ItemRack.IsRecentEquip(slot, exactID)
	if not slot or not exactID then return false end
	local record = ItemRack.EquipTimers and ItemRack.EquipTimers[slot]
	if not record then return false end
	if record.used then return false end -- Released immediately if used or if no equip penalty exists
	if ItemRack.SameExactID(record.id, exactID) then
		local baseID = ItemRack.GetIRString(exactID, true)
		if not ItemRack.IsQueueItemBurnt(slot, exactID, baseID) then
			return (GetTime() - record.time) < 30
		end
	end
	return false
end

function ItemRack.ResolveProxy(itemID)
	local numericID = tonumber(ItemRack.GetIRString and ItemRack.GetIRString(itemID,true) or itemID)
	return (numericID and ItemRack.CooldownProxies and ItemRack.CooldownProxies[numericID])
		or (ItemRack.SpecialItems and ItemRack.SpecialItems.GetProxy(itemID))
end
local ResolveProxy = ItemRack.ResolveProxy

-- Raw cooldown of the gating item, for display. Returns nil when itemID has no
-- proxy, so callers fall through to the item's own (absent) cooldown.
function ItemRack.GetProxyCooldown(itemID)
	if not GetItemCooldown then return nil end
	local proxy = ItemRack.ResolveProxy(itemID)
	if not proxy then return nil end
	return GetItemCooldown(proxy.id)
end

-- Substitutes the gating item's cooldown into a display triple, for the slot
-- buttons and flyout menu. Passes the original values through untouched when
-- itemID has no proxy.
function ItemRack.ApplyProxyCooldown(itemID, start, duration, enable)
	local proxyStart, proxyDuration, proxyEnable = ItemRack.GetProxyCooldown(itemID)
	if proxyStart then
		return proxyStart, proxyDuration, proxyEnable
	end
	return start, duration, enable
end

-- Stands in for GetItemSpell on proxied items so the existing buff-hold check
-- keeps them equipped for as long as the aura actually runs. Returns a localized
-- name to match what GetItemSpell yields; a literal name string is accepted
-- too. Callers prefer this over GetItemSpell: a CooldownProxies entry is an
-- authored declaration of what gates the item, so it wins over any on-use
-- spell the item also carries.
function ItemRack.GetProxyBuff(itemID)
	local proxy = ItemRack.ResolveProxy(itemID)
	if not proxy or not proxy.buff then return nil end
	if type(proxy.buff) == "number" then
		return (GetSpellInfo(proxy.buff)),proxy.buff
	end
	return proxy.buff
end

-- Remaining seconds on the gating item, for readiness. Distinct from
-- GetProxyCooldown above, which returns the raw triple for display. Returns 0
-- when the gating item is ready, and nil when itemID has no proxy, so the
-- caller can tell "ready" from "not proxied".
function ItemRack.GetProxyCooldownLeft(itemID)
	if not GetItemCooldown then return nil end
	local proxy = ItemRack.ResolveProxy(itemID)
	if not proxy then return nil end
	local start, duration = GetItemCooldown(proxy.id)
	start = tonumber(start)
	duration = tonumber(duration)
	if not start or not duration then return nil end
	if start == 0 or duration == 0 then return 0 end
	return math.max(start + duration - GetTime(), 0)
end

function ItemRack.GetItemCooldownLeft(itemID)
	if not itemID or itemID == 0 or not GetItemCooldown then return nil end
	local numericID = tonumber(itemID) or tonumber(string.match(tostring(itemID), "^(%d+)"))
	if not numericID then return nil end
	local proxied = ItemRack.GetProxyCooldownLeft and ItemRack.GetProxyCooldownLeft(numericID)
	if proxied then return proxied end
	local start, duration, enable = GetItemCooldown(numericID)
	start = tonumber(start)
	duration = tonumber(duration)
	local observed = ItemRack.ObserveItemCooldown(itemID,numericID,
		start,duration,enable,"queue")
	if observed.active then
		return math.max(observed.start + observed.duration - GetTime(),0)
	end
	-- A positive disabled sample is commonly the current loss-of-control
	-- duration, not evidence that this item is ready. Without a prior authority
	-- record, hold the queue until the item API becomes readable again.
	if enable == 0 and start and start > 0 and duration and duration > 0 then
		return nil
	end
	if observed.known then return 0 end
	return nil -- nil-safe: unknown/arena-stale state -> retry later
end

function ItemRack.IsCandidateReady(slot, candidateID, customReadyTime)
	local threshold = tonumber(customReadyTime)
	if threshold == nil then threshold = ItemRack.GetDefaultSwapIn(slot) end
	local timeLeft = ItemRack.GetItemCooldownLeft(candidateID)
	if ItemRack.SpecialItems and ItemRack.SpecialItems.IsCooldownPending(candidateID) then return false end
	if timeLeft == nil then return false end -- nil-safe: unknown cooldown state -> retry later (not ready)
	return timeLeft <= threshold
end

function ItemRack.ShouldHoldEquippedItem(slot, exactID, baseID, customReadyTime)
	if ItemRack.SpecialItems then
		if ItemRack.SpecialItems.ShouldHoldEffect(slot,exactID) then return true end
		if ItemRack.SpecialItems.IsCooldownPending(exactID) then return false end
	end
	if ItemRack.IsQueueItemBurnt(slot, exactID, baseID) then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("hold_decision", { hold = false, reason = "burnt", slot = slot }) end
		return false
	end
	if ItemRack.IsRecentEquip(slot, exactID) then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("hold_decision", { hold = true, reason = "equip_penalty", slot = slot }) end
		return true
	end
	local threshold = tonumber(customReadyTime)
	if threshold == nil then threshold = ItemRack.GetDefaultSwapIn(slot) end
	local timeLeft = ItemRack.GetItemCooldownLeft(exactID or baseID)
	if timeLeft == nil then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("hold_decision", { hold = true, reason = "unknown_cooldown", slot = slot }) end
		return true
	end -- nil-safe: unknown cooldown state -> hold current gear safely
	local hold = timeLeft <= threshold
	if ItemRack.QueueDiagnostic then
		-- Report the gating item when one stands in, so a dump explains a
		-- remaining time that belongs to no cooldown on the equipped item.
		local proxy = ItemRack.ResolveProxy(exactID or baseID)
		ItemRack.QueueDiagnostic("hold_decision", { hold = hold, proxy = proxy and proxy.id or nil, remaining = string.format("%.2f", timeLeft), slot = slot, threshold = threshold })
	end
	return hold
end

function ItemRack.ProcessAutoQueue(slot)
	if ItemRack.QueueStateReady ~= true then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_skipped", { reason = "state_not_ready", slot = slot }) end
		return
	end
	if not slot or ItemRack.NowCasting then return end
	if ItemRack.IsQueuePaused and ItemRack.IsQueuePaused(slot) then
		ItemRack.SetQueuePausedIcon(slot)
		return
	end
	if not ItemRack.IsEquippedSlotStateReady(slot) then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_skipped", { reason = "slot_unresolved", slot = slot }) end
		return
	end
	if IsInventoryItemLocked(slot) then return end
	if slot == 17 and ItemRack.IsOffhandBlocked() then return end

	local exactID = ItemRack.GetID(slot)
	local baseID = ItemRack.GetIRString(exactID,true)
	if not baseID then return end
	local start,duration,enable = GetInventoryItemCooldown("player",slot)
	start = tonumber(start)
	duration = tonumber(duration)
	local observed = ItemRack.ObserveItemCooldown(exactID,baseID,
		start,duration,enable,"autoqueue-equipped")
	if observed.active then
		start = observed.start
		duration = observed.duration
		enable = 1
	elseif not observed.known then
		return
	elseif enable == 0 and start and start > 0 and duration and duration > 0 then
		return -- uncorroborated loss-of-control duration; readiness is unknown
	else
		start,duration = 0,0
	end
	local icon = _G["ItemRackButton"..slot.."Queue"]
	
	local queueContext = ItemRack.GetQueueContext(slot)
	local list = queueContext.list
	if not queueContext.enabled then return end
	if ItemRack.SpecialItems and ItemRack.SpecialItems.ShouldHoldEffect(slot,exactID) then return end
	local keepValue, delayValue, priorityValue
	
	-- Find the equipped item in the queue to get its priority/keep/delay settings
	if list then
		local matchIdx = ItemRack.FindQueueEntryIndex(list,exactID) or 0
		
		if matchIdx > 0 then
			keepValue = list[matchIdx].keep
			delayValue = tonumber(list[matchIdx].delay)
			priorityValue = list[matchIdx].priority
		end
	end
	
	-- Visual updates logic (keep/delay/buff checks)
	local buff,spellID = ItemRack.GetProxyBuff(baseID)
	if not buff then buff,spellID=GetItemSpell(baseID) end
	if buff and ItemRack.FindPlayerAura(buff,spellID) then
		if icon then icon:SetDesaturated(true) end
		return
	end

	if keepValue then
		if icon then icon:SetVertexColor(1,.5,.5) end
		return
	end
	
	if delayValue and delayValue > 0 then
		if start > 0 and (GetTime() - start) <= delayValue then
			if icon then icon:SetDesaturated(true) end
			return
		end
	end

	if icon then
		icon:SetDesaturated(false)
		icon:SetVertexColor(1,1,1)
	end

	-- logic to actually swap
	local equippedCustomTime = nil
	if list then
		local matchIdx = ItemRack.FindQueueEntryIndex(list,exactID) or 0
		if matchIdx > 0 then
			equippedCustomTime = list[matchIdx].swapInEnabled and list[matchIdx].swapIn or nil
		end
	end
	local ready = ItemRack.ShouldHoldEquippedItem(slot, exactID, baseID, equippedCustomTime)
	if ready and ItemRack.CombatQueue[slot] and ItemRack.AutoQueueFlag and ItemRack.AutoQueueFlag[slot] then
		ItemRack.RemoveFromCombatQueue(slot)
	end

	if not list then return end

	-- NOTE: Legacy duration > 30 auto-burn inference REMOVED completely.
	-- Burn-on-use is 100% event-driven via ReflectItemUse() upon actual player activation.

	if ItemRack.ManualQueueChoice and ItemRack.ManualQueueChoice[slot]
	and not ItemRack.MatchesStoredItemID(ItemRack.ManualQueueChoice[slot], exactID) then
		-- Runtime processing may retire a hold that is no longer equipped.
		ItemRack.ClearManualQueueChoice(slot)
	end
	local nextItem, nextItemID = ItemRack.AutoQueueItemToEquip(slot, baseID, enable, ready, nil, queueContext)
	if nextItem then
		if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_candidate", { current = baseID, next = nextItemID, ready = ready and true or false, slot = slot }) end
		if not ItemRack.MatchesStoredItemID(nextItemID, exactID) then
			local bag,bagSlot = ItemRack.FindItemInBags(nextItemID)
			if bag and not (ItemRack.CombatQueue[slot]==nextItemID) then
				if ItemRack.QueueDiagnostic then ItemRack.QueueDiagnostic("autoqueue_equip_requested", { item = nextItemID, slot = slot }) end
				ItemRack.EquipItemByID(nextItemID,slot,true,bag,bagSlot,"autoqueue")
			end
		end
		
	end
end

function ItemRack.AutoQueueItemToEquip(slot, baseID, enable, ready, setname, queueContext, assumedExactID)
	if ItemRack.QueueStateReady ~= true then
		return nil
	end
	if not ItemRack.IsEquippedSlotStateReady(slot) then
		return nil
	end
	-- Casting/channeling already blocks ordinary equipment actions. Keep queue
	-- prediction and set recognition on that same shared state for every item.
	if ItemRack.NowCasting then return nil end
	queueContext = queueContext or ItemRack.GetQueueContext(slot,setname)
	local list = queueContext.list
	local candidate

	if not list then return nil end

	-- Respect per-item flags (keep, delay) on the currently-equipped item.
	-- These checks mirror what ProcessAutoQueue does at lines 224-234, but must also
	-- live here because IsSetEquipped calls AutoQueueItemToEquip directly.
	-- Without these checks, IsSetEquipped would falsely report the set as "not equipped"
	-- whenever a kept/delayed item is worn, causing movement events to re-equip the set
	-- and the set display to flip to "Custom".
	local exactID = assumedExactID or ItemRack.GetID(slot)
	if ItemRack.SpecialItems and ItemRack.SpecialItems.ShouldHoldEffect(slot,exactID) then return nil end
	local currentBurnt = ItemRack.IsQueueItemBurnt(slot, exactID, baseID)
	local manualHold = ItemRack.IsManualQueueChoice(slot, exactID, baseID,
		setname,list,queueContext.owner)
	local currentMatchIndex = ItemRack.FindQueueEntryIndex(list,exactID)
	local matchedCurrent = currentMatchIndex ~= nil
	if currentMatchIndex then
		local currentEntry = list[currentMatchIndex]
		local buff,spellID = ItemRack.GetProxyBuff(baseID)
		if not buff then buff,spellID=GetItemSpell(baseID) end
		if buff and ItemRack.FindPlayerAura(buff,spellID) then
			return nil
		end
		-- Pause Queue: item is flagged to stay equipped indefinitely
		if currentEntry.keep then
			return nil
		end
		-- Delay: item should not be swapped until delay seconds after use
		local delayValue = tonumber(currentEntry.delay)
		if delayValue and delayValue > 0 then
			local cooldown = ItemRack.GetObservedItemCooldown
			and ItemRack.GetObservedItemCooldown(exactID,baseID)
			local observedStart = cooldown and cooldown.start
			if observedStart and (GetTime() - observedStart) <= delayValue then
				return nil
			end
		end
	end
	if currentBurnt then
		ready = nil
	end

	if ItemRack.IsSlotProtectedByManualToggle and ItemRack.IsSlotProtectedByManualToggle(slot) then
		if ItemRack.QueueDiagnostic then
			ItemRack.QueueDiagnostic("autoqueue_candidate_skipped", {
				item = exactID,
				reason = "manual_toggled_set_hold",
				slot = slot,
				toggledSet = ItemRack.ManualToggledSet,
			})
		end
		return nil
	end

	-- reuse the loop structure but optimized for auto-queue logic (priority checks etc)
	-- This will return nil if no new item should be equipped.  
	--    - This is either because there is no auto queue or what we have equipped is already what we want.
	for i=1,#(list) do
		local entryID = list[i].id
		candidate = string.match(tostring(entryID),"(%d+)")
		-- If there is nothing at the top of our queue, return nil.
		if entryID==0 then
			return nil
		-- A bare entry can ask FindItemInBags for an arbitrary same-base copy.
		-- Once this queue has full identities for that item, only those explicit
		-- entries are eligible candidates.
		elseif not ItemRack.IsQueueEntryUnambiguous(list,i) then
			if ItemRack.QueueDiagnostic then
				ItemRack.QueueDiagnostic("autoqueue_candidate_skipped", { item = entryID, reason = "ambiguous_legacy_identity", slot = slot })
			end
		-- Skip burnt items
		elseif ItemRack.IsQueueItemBurnt(slot, entryID, candidate) then
			-- continue
		-- If baseID is near ready but our candidate IS baseID, return nil.
		elseif ready and i == currentMatchIndex then
			return nil
		else
			local itemSpell = (ItemRack.GetProxyBuff and ItemRack.GetProxyBuff(baseID))
				or (GetItemSpell and (GetItemSpell(exactID) or GetItemSpell(baseID)))
				or (ItemRack.ResolveProxy and ItemRack.ResolveProxy(exactID or baseID))
			local hasObservedCooldown = ItemRack.GetObservedItemCooldown and ItemRack.GetObservedItemCooldown(exactID,baseID)
			local isEquippedActive = itemSpell ~= nil or (hasObservedCooldown and hasObservedCooldown.duration and hasObservedCooldown.duration > 1.5)
			if not isEquippedActive and tonumber(enable) == 1 then
				isEquippedActive = true
			elseif not isEquippedActive and not assumedExactID and GetInventoryItemCooldown and slot then
				local _, _, slotEnable = GetInventoryItemCooldown("player", slot)
				if tonumber(slotEnable) == 1 then
					isEquippedActive = true
				end
			end

			local isEquippedInQueue = currentMatchIndex ~= nil
			local canSwap = not ready or (not isEquippedInQueue) or (not isEquippedActive) or list[i].priority
			local isPersistentHold = manualHold and ItemRack.ManualQueueHold and ItemRack.ManualQueueHold[slot]
			if manualHold and i ~= currentMatchIndex then
				if isPersistentHold or ready then
					canSwap = false
				end
			end
			if canSwap then
				local candidateCustomTime = list[i].swapInEnabled and list[i].swapIn or nil
				if ItemRack.IsCandidateReady(slot, entryID, candidateCustomTime) then
					-- Queue candidates must be carried in bags. An item equipped in the
					-- other ring/trinket slot cannot satisfy this slot or block later items.
					if ItemRack.FindItemInBags(entryID) then
						return candidate, entryID
					elseif ItemRack.QueueDiagnostic then
						ItemRack.QueueDiagnostic("autoqueue_candidate_skipped", { item = entryID, reason = "not_in_bags", slot = slot })
					end
				end
			end
		end
	end
	
	return nil
end

function ItemRack.ItemNearReady(id, slot, customReadyTime)
	if not id or id == 0 then return true end
	if not ItemRack.IsEquippedSlotStateReady(slot) then return true end
	local exactID = ItemRack.EquippedSnapshot[slot]
	local baseID = ItemRack.GetIRString(id, true)
	if exactID and ItemRack.MatchesStoredItemID(id, exactID) then
		return ItemRack.ShouldHoldEquippedItem(slot, exactID, baseID, customReadyTime)
	else
		return ItemRack.IsCandidateReady(slot, id, customReadyTime)
	end
end

function ItemRack.SetQueue(slot,newQueue)
	if not newQueue then
		ItemRack.GetQueuesEnabled()[slot] = nil
	elseif type(newQueue)=="table" then
		-- Always create a fresh table so we never mutate an inherited reference
		-- from a previous set in the event stack (the proxy's __newindex writes
		-- this into currentSet.Queues[slot])
		local fresh = {}
		for i=1,#(newQueue) do
			table.insert(fresh, newQueue[i])
		end
		ItemRack.GetQueues()[slot] = fresh
		if ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
			if ItemRackOptSubFrame7:IsVisible() and ItemRackOpt.SelectedSlot==slot then
				ItemRackOpt.SetupQueue(slot, ItemRackUser and ItemRackUser.CurrentSet)
			else
				ItemRackOpt.UpdateInv()
			end
		end
		ItemRack.GetQueuesEnabled()[slot] = true
	end
	ItemRack.UpdateCombatQueue()
end

function ItemRack.IsOffhandBlocked()
	local mhID = ItemRack.GetID(16)
	if mhID and mhID ~= 0 then
		local _, _, equipSlot = ItemRack.GetInfoByID(mhID)
		if equipSlot == "INVTYPE_2HWEAPON" then
			if ItemRack.HasTitansGrip then
				local mhLink = GetInventoryItemLink("player", 16)
				local subtype = mhLink and select(7, GetItemInfo(mhLink))
				if subtype and ItemRack.NoTitansGrip[subtype] then
					return true
				else
					return false
				end
			else
				return true
			end
		end
	end
	return false
end

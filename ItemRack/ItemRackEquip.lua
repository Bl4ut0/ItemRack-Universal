-- ItemRackEquip.lua : ItemRack.EquipSet and its supporting functions.
local GetContainerNumSlots, GetContainerItemLink, GetContainerItemCooldown, GetContainerItemInfo, GetItemCooldown, PickupContainerItem, ContainerIDToInventoryID
if C_Container then
	GetContainerNumSlots = C_Container.GetContainerNumSlots
	GetContainerItemLink = C_Container.GetContainerItemLink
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
	GetContainerNumSlots, GetContainerItemLink, GetContainerItemCooldown, GetContainerItemInfo, GetItemCooldown, PickupContainerItem, ContainerIDToInventoryID =
	_G.GetContainerNumSlots, _G.GetContainerItemLink, _G.GetContainerItemCooldown, _G.GetContainerItemInfo, _G.GetItemCooldown, _G.PickupContainerItem, _G.ContainerIDToInventoryID
end
local GetItemInfo = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo)

ItemRack.SwapList = {} -- table of item ids that want to swap in, indexed by slot
ItemRack.AbortSwap = nil -- reasons: 1=not enough room, 2=item on cursor, 3=in spell targeting mode, 4=item lock
ItemRack.AbortReasons = {"Not enough room.","Something is on the cursor.","In spell targeting mode.","Another swap is in progress."}

ItemRack.SetsWaiting = {} -- numerically indexed table of {"setname",func} ie {"pvp",ItemRack.EquipSet}
ItemRack.SetsWaitingTimeout = 10

function ItemRack.StopSetsWaitingWatchdog()
	ItemRack.SetsWaitingWatchGeneration = (ItemRack.SetsWaitingWatchGeneration or 0) + 1
	ItemRack.SetsWaitingStartedAt = nil
end

-- ITEM_LOCK_CHANGED can be lost when an item transaction overlaps a loading
-- screen. Poll the lock state as a fallback, then abandon only ItemRack's
-- pending callbacks if the client continues reporting the same hard lock.
-- This cannot clear a server/client item lock, but it prevents every later set
-- request from accumulating behind it and appearing as a permanent queue.
function ItemRack.StartSetsWaitingWatchdog()
	if ItemRack.SetsWaitingStartedAt then return end
	ItemRack.SetsWaitingStartedAt = GetTime()
	ItemRack.SetsWaitingWatchGeneration = (ItemRack.SetsWaitingWatchGeneration or 0) + 1
	local generation = ItemRack.SetsWaitingWatchGeneration

	local function PollSetsWaiting()
		if generation ~= ItemRack.SetsWaitingWatchGeneration then return end
		if #ItemRack.SetsWaiting == 0 then
			ItemRack.StopSetsWaitingWatchdog()
			return
		end

		local automaticSwapBlocked = ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked()
		local ordinarySwapBlocked = ItemRack.SetSwapping or ItemRack.NowCasting
			or (ItemRack.HasActiveEquipmentTransaction and ItemRack.HasActiveEquipmentTransaction())
		local hardLocked
		if not automaticSwapBlocked and not ordinarySwapBlocked then
			hardLocked = ItemRack.AnythingLocked()
		end
		if automaticSwapBlocked or ordinarySwapBlocked then
			-- Loading screens, summon confirmation, casting, and an ordinary
			-- multi-pass set swap do not prove an inventory lock is stuck. Give a
			-- real lock its full recovery window after those blockers finish.
			ItemRack.SetsWaitingStartedAt = GetTime()
		end
		if not automaticSwapBlocked and not ordinarySwapBlocked and not hardLocked then
			ItemRack.Debug("API", "SetsWaiting watchdog observed unlocked inventory; resuming without ITEM_LOCK_CHANGED")
			ItemRack.ProcessSetsWaiting()
			if #ItemRack.SetsWaiting == 0 then
				ItemRack.StopSetsWaitingWatchdog()
				return
			end
		elseif not automaticSwapBlocked and not ordinarySwapBlocked and hardLocked
		and (GetTime() - ItemRack.SetsWaitingStartedAt) >= ItemRack.SetsWaitingTimeout then
			local count = #ItemRack.SetsWaiting
			local reason = ItemRack.GetLockedReason()
			local retryRequest
			for i = count, 1, -1 do
				local request = ItemRack.SetsWaiting[i]
				if not request[5] and not request[6] and not request[7] then
					retryRequest = request
					break
				end
			end
			for i = count, 1, -1 do
				table.remove(ItemRack.SetsWaiting, i)
			end
			ItemRack.ClearLockList()
			if retryRequest then
				retryRequest[7] = true
				table.insert(ItemRack.SetsWaiting, retryRequest)
				ItemRack.SetsWaitingStartedAt = GetTime()
				ItemRack.Debug("API", "SetsWaiting watchdog retained the newest manual request and canceled", count - 1, "stale/automatic request(s):", reason)
				ItemRack.Print("WoW still reports "..reason.." locked. Retrying your most recent manual set once; older automatic requests were canceled.")
			else
				ItemRack.Debug("API", "SetsWaiting watchdog canceled", count, "request(s) after persistent lock:", reason)
				ItemRack.Print("Canceled "..count.." pending set swap(s): WoW still reports "..reason.." locked.")
				ItemRack.StopSetsWaitingWatchdog()
				return
			end
		end

		C_Timer.After(0.25, PollSetsWaiting)
	end

	C_Timer.After(0.25, PollSetsWaiting)
end

function ItemRack.PauseAutomaticSwapForWorldTransition(reason)
	local waitingAutomaticRequests = 0
	for _, queued in ipairs(ItemRack.SetsWaiting) do
		if queued[5] or queued[6] then
			waitingAutomaticRequests = waitingAutomaticRequests + 1
		end
	end
	if waitingAutomaticRequests > 0 then
		ItemRack.Debug("API", "Pausing", waitingAutomaticRequests, "automatic waiting set request(s):", reason or "automatic swap suspended")
	end
	if ItemRack.PendingQueueEquipSet
	and (ItemRack.PendingQueueEquipSet.isEventEquipment or ItemRack.PendingQueueEquipSet.isDeferredEquipment) then
		ItemRack.Debug("Equip", "Pausing event-driven pending queue-state set:", ItemRack.PendingQueueEquipSet.setname)
	end
	if ItemRack.SetSwapping and ItemRack.SetSwappingIsAutomatic then
		-- Preserve the remaining swap plan but do not issue another item API call
		-- until the destination is settled. This also lets a canceled summon
		-- continue the original event swap instead of leaving it half-equipped.
		ItemRack.Debug("Equip", "Pausing automatic multi-pass swap for world transition:", ItemRack.SetSwapping, reason or "")
	end
end

-- Legion artifact items that act as two items
ItemRack.PhantomItem = {
	[128293] = true, -- Blades of the Fallen Prince (frost death knight)
	[127830] = true, -- Twinblades of the Deceiver (havoc demon hunter)
	[128831] = true, -- Aldrachi Warblades (vengeance demon hunter)
	[128859] = true, -- Fangs of Ashamane (feral druid)
	[128822] = true, -- Claws of Ursoc (guardian druid)
	[133959] = true, -- Heart of the Phoenix (fire mage)
	[133948] = true, -- Fists of the Heavens (windwalker monk)
	[128867] = true, -- Oathseeker (prot pally)
	[133958] = true, -- Secrets of the Void (shadow priest)
	[128869] = true, -- The Kingslayers (assassin rogue)
	[134552] = true, -- The Dreadblades (outlaw rogue)
	[128479] = true, -- Fangs of the Devourer (subtlety rogue)
	[128936] = true, -- The Highkeeper's Ward (ele shaman)
	[128873] = true, -- Fury of the Stonemother (enh shaman)
	[128934] = true, -- Shield of the Sea Queen (resto shaman)
	[128943] = true, -- Skull of the Man'ari (demo lock)
	[134553] = true, -- Warswords of the Valarjar (fury warrior)
	[128289] = true, -- Scale of the Earth-Warder (prot warrior)
}

ItemRack.UniqueGems = {
	-- Wrath JC gems
	[36766] = 3, --bright-dragons-eye
	[36767] = 3, --solid-dragons-eye
	[42142] = 3, --bold-dragons-eye
	[42143] = 3, --delicate-dragons-eye
	[42144] = 3, --runed-dragons-eye
	[42145] = 3, --sparkling-dragons-eye
	[42146] = 3, --lustrous-dragons-eye
	[42148] = 3, --brilliant-dragons-eye
	[42149] = 3, --smooth-dragons-eye
	[42150] = 3, --quick-dragons-eye
	[42151] = 3, --subtle-dragons-eye
	[42152] = 3, --flashing-dragons-eye
	[42153] = 3, --fractured-dragons-eye
	[42154] = 3, --precise-dragons-eye
	[42155] = 3, --stormy-dragons-eye
	[42156] = 3, --rigid-dragons-eye
	[42157] = 3, --thick-dragons-eye
	[42158] = 3, --mystic-dragons-eye
	[49110] = 3, --nightmare-tear
	-- Other
	[27679] = 1, --sublime-mystic-dawnstone
	[27777] = 1, --stark-blood-garnet
	[27785] = 1, --notched-deep-peridot
	[27786] = 1, --barbed-deep-peridot
	[27809] = 1, --barbed-deep-peridot
	[27812] = 1, --stark-blood-garnet
	[27820] = 1, --notched-deep-peridot
	[28360] = 1, --mighty-blood-garnet
	[28361] = 1, --mighty-blood-garnet
	[28556] = 1, --swift-windfire-diamond
	[28557] = 1, --swift-starfire-diamond
	[30571] = 1, --don-rodrigos-heart
	[30598] = 1, --don-amancios-heart
	[32634] = 1, --unstable-amethyst
	[32635] = 1, --unstable-peridot
	[32636] = 1, --unstable-sapphire
	[32637] = 1, --unstable-citrine
	[32638] = 1, --unstable-topaz
	[32639] = 1, --unstable-talasite
	[32735] = 1, --radiant-spencerite
	[33131] = 1, --crimson-sun
	[33132] = 1, --delicate-fire-ruby
	[33133] = 1, --don-julios-heart
	[33134] = 1, --kailees-rose
	[33135] = 1, --falling-star
	[33137] = 1, --sparkling-falling-star
	[33138] = 1, --mystic-bladestone
	[33139] = 1, --brilliant-bladestone
	[33140] = 1, --blood-of-amber
	[33141] = 1, --great-bladestone
	[33142] = 1, --rigid-bladestone
	[33143] = 1, --stone-of-blades
	[33144] = 1, --facet-of-eternity
	[34256] = 1, --charmed-amani-jewel
	[34831] = 1, --eye-of-the-sea
	[42701] = 1, --enchanted-pearl
	[42702] = 1, --enchanted-tear
	[44066] = 1, --kharmaas-grace
	-- TBC PvP Ornate gems (unique-equipped, purchased with Honor points)
	[28362] = 1, --bold-ornate-ruby
	[28118] = 1, --runed-ornate-ruby
	[28363] = 1, --inscribed-ornate-topaz
	[28123] = 1, --potent-ornate-topaz
	[28119] = 1, --smooth-ornate-dawnstone
	[28120] = 1, --gleaming-ornate-dawnstone
	--[41492] = 1, --perfect-inscribed-citrine DEBUG
}
ItemRack.eqBackOfTheBusOffset = 100

function ItemRack.ProcessSetsWaiting()
	if ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
		if #ItemRack.SetsWaiting > 0 then
			ItemRack.StartSetsWaitingWatchdog()
		end
		return
	end
	local queued = ItemRack.SetsWaiting[1]
	if not queued then
		ItemRack.StopSetsWaitingWatchdog()
		return
	end
	local setwaiting = queued[1]
	local whichequip = queued[2]
	local disableSound = queued[3]
	local isSecureKeybind = queued[4]
	local isEventEquipment = queued[5]
	local isDeferredEquipment = queued[6]
	local isWatchdogRetry = queued[7]
	table.remove(ItemRack.SetsWaiting,1)
	-- Each dequeued request gives the next request its own recovery window
	-- instead of inheriting the first request's timeout budget.
	ItemRack.SetsWaitingStartedAt = GetTime()

	-- Safety: Skip sets that no longer exist (prevents getting stuck)
	if not ItemRackUser.Sets[setwaiting] then
		ItemRack.Debug("API", "ProcessSetsWaiting aborted: set no longer exists ->", setwaiting)
		-- Set was deleted, skip it and try the next one
		if #ItemRack.SetsWaiting > 0 then
			ItemRack.ProcessSetsWaiting()
		else
			ItemRack.StopSetsWaitingWatchdog()
		end
		return
	end

	ItemRack.Debug("API", "ProcessSetsWaiting executing callback for:", setwaiting)
	local previousEventEquipment = ItemRack.IsEventEquipment
	local previousDeferredEquipment = ItemRack.IsDeferredEquipment
	local previousWatchdogRetry = ItemRack.IsWatchdogRetry
	if isEventEquipment then
		ItemRack.IsEventEquipment = true
	end
	if isDeferredEquipment then
		ItemRack.IsDeferredEquipment = true
	end
	if isWatchdogRetry then
		ItemRack.IsWatchdogRetry = true
	end
	whichequip(setwaiting, disableSound, isSecureKeybind)
	ItemRack.IsEventEquipment = previousEventEquipment
	ItemRack.IsDeferredEquipment = previousDeferredEquipment
	ItemRack.IsWatchdogRetry = previousWatchdogRetry
	if #ItemRack.SetsWaiting == 0 then
		ItemRack.StopSetsWaitingWatchdog()
	else
		ItemRack.StartSetsWaitingWatchdog()
	end
end

function ItemRack.AddSetToSetsWaiting(setwaiting,whichequip,disableSound,isSecureKeybind)
	local wait = ItemRack.SetsWaiting
	local incomingEvent = ItemRack.IsEventEquipment and true or nil
	local incomingDeferred = ItemRack.IsDeferredEquipment and true or nil
	local incomingAutomatic = incomingEvent or incomingDeferred
	for i,request in ipairs(wait) do
		if request[1]==setwaiting and request[2]==whichequip then
			local existingAutomatic = request[5] or request[6]
			if not incomingAutomatic then
				-- Manual intent is authoritative. Replace automatic provenance and
				-- move this request to the tail so "newest manual request" remains
				-- true even when de-duplication collapses an older queue entry.
				request[3] = disableSound
				request[4] = isSecureKeybind
				request[5] = nil
				request[6] = nil
				request[7] = nil
				table.remove(wait,i)
				table.insert(wait,request)
				if ItemRack.SetsWaitingStartedAt then
					ItemRack.SetsWaitingStartedAt = GetTime()
				end
			elseif existingAutomatic then
				-- Automatic duplicates may merge provenance, but they must never
				-- downgrade an already queued manual request.
				request[3] = disableSound
				request[4] = isSecureKeybind
				request[5] = request[5] or incomingEvent
				request[6] = request[6] or incomingDeferred
				if ItemRack.IsWatchdogRetry then
					request[7] = true
				end
			end
			ItemRack.Debug("API", "AddSetToSetsWaiting merged duplicate for:", setwaiting, incomingAutomatic and "automatic" or "manual")
			ItemRack.StartSetsWaitingWatchdog()
			return
		end
	end
	ItemRack.Debug("API", "AddSetToSetsWaiting added set to API lock queue:", setwaiting)
	table.insert(wait,{setwaiting,whichequip,disableSound,isSecureKeybind,incomingEvent,incomingDeferred,ItemRack.IsWatchdogRetry and true or nil})
	ItemRack.StartSetsWaitingWatchdog()
end

function ItemRack.OrderSwaps(swap)
	for k,v in pairs(swap) do
		if swap[k] and swap[k] ~= 0 then
			local itemID, enchantID, gem1, gem2, gem3 = ItemRack.GetEnhancements(swap[k])
			if (ItemRack.UniqueGems[gem1] or ItemRack.UniqueGems[gem2] or ItemRack.UniqueGems[gem3])
			and k < ItemRack.eqBackOfTheBusOffset then
				swap[k+ItemRack.eqBackOfTheBusOffset] = v

				local wornID = ItemRack.GetID(k)
				local wornHasUniqueGem = false
				if wornID and wornID ~= 0 then
					local _, _, wGem1, wGem2, wGem3 = ItemRack.GetEnhancements(wornID)
					if ItemRack.UniqueGems[wGem1] or ItemRack.UniqueGems[wGem2] or ItemRack.UniqueGems[wGem3] then
						wornHasUniqueGem = true
					end
				end

				if wornHasUniqueGem then
					swap[k] = 0 -- unequip worn item with unique gem early
				else
					swap[k] = nil
				end
			end
		end
	end
end

function ItemRack.IsWeaponOnlySet(setname)
	local set = setname and ItemRackUser.Sets[setname]
	if not set or not set.equip then return false end
	local hasWeapons = false
	for slot, item in pairs(set.equip) do
		if type(slot) == "number" then
			if slot < 16 or slot > 18 then
				return false
			end
			if item and item ~= 0 then
				hasWeapons = true
			end
		end
	end
	return hasWeapons
end

function ItemRack.PreventLiveOldsetCycle(targetSet, proposedOldSet)
	if not targetSet or not proposedOldSet or targetSet == proposedOldSet then
		return
	end
	if not ItemRackUser or not ItemRackUser.Sets then
		return
	end

	-- Search proposedOldSet's oldset chain to see if targetSet is already present.
	-- If proposedOldSet (or an ancestor in its chain) points to targetSet,
	-- setting targetSet.oldset = proposedOldSet would create a live circular loop (e.g. SetA -> SetB -> SetA).
	local current = proposedOldSet
	local parentPointingToTarget = nil
	local visited = { [targetSet] = true }

	while current do
		if visited[current] then
			break
		end
		visited[current] = true

		local nextOld = ItemRackUser.Sets[current] and ItemRackUser.Sets[current].oldset
		if nextOld == targetSet then
			parentPointingToTarget = current
			break
		end
		current = nextOld
	end

	if parentPointingToTarget and ItemRackUser.Sets[parentPointingToTarget] then
		-- Splice targetSet out of the chain: point parentPointingToTarget to targetSet's current oldset
		local targetOldSet = ItemRackUser.Sets[targetSet] and ItemRackUser.Sets[targetSet].oldset
		if targetOldSet == parentPointingToTarget then
			targetOldSet = nil
		end
		ItemRackUser.Sets[parentPointingToTarget].oldset = targetOldSet
		ItemRack.Debug("Equip", "Live cycle prevented: spliced '" .. tostring(targetSet) .. "' out of '" .. tostring(parentPointingToTarget) .. "' oldset chain.")
	elseif proposedOldSet == targetSet then
		ItemRackUser.Sets[proposedOldSet].oldset = nil
	end
end

function ItemRack.PreflightSetSwap(setname)
	local set = ItemRackUser.Sets[setname]
	if not set or type(set.equip) ~= "table" then
		return nil, "invalid_set"
	end
	ItemRack.ClearLockList()
	local swap = {}
	local missing = {}
	local requiredFreeSlots = 0

	-- Reserve already-satisfied physical copies before locating the remaining
	-- targets.  Without this, one worn item can be incorrectly promised to two
	-- slots that request the same identity.
	for slot=0,19 do
		local target = set.equip[slot]
		if target and target ~= 0
		and ItemRack.MatchesStoredItemID(target,ItemRack.GetID(slot))
		and ItemRack.LockList[-2] then
			ItemRack.LockList[-2][slot] = 1
		end
	end

	-- Reserve every exact unsatisfied copy before permitting compatibility
	-- fallbacks. Otherwise an early missing variant can consume a later slot's
	-- exact enchanted/gemmed copy merely because both share a base item ID.
	local exactSources = {}
	for targetSlot=0,19 do
		local target = set.equip[targetSlot]
		if target and target ~= 0
		and not ItemRack.MatchesStoredItemID(target,ItemRack.GetID(targetSlot)) then
			local inv,bag = ItemRack.FindItem(target,1,true)
			if inv or bag then exactSources[targetSlot] = true end
		end
	end

	for targetSlot=0,19 do
		local target = set.equip[targetSlot]
		if target ~= nil then
			local current = ItemRack.GetID(targetSlot)
			if target == 0 then
				if current ~= 0 then
					swap[targetSlot] = 0
					requiredFreeSlots = requiredFreeSlots + 1
				end
			elseif not ItemRack.MatchesStoredItemID(target,current) then
				if exactSources[targetSlot] then
					swap[targetSlot] = target
				else
					local inv,bag = ItemRack.FindItem(target,1)
					if not inv and not bag then
						table.insert(missing,{ slot=targetSlot, id=target })
					elseif inv ~= targetSlot then
						swap[targetSlot] = target
					end
				end
			end
		end
	end

	-- A non-Titan's-Grip two-hander needs a separate temporary bag slot for an
	-- equipped offhand unless that offhand was already counted as an explicit
	-- empty target.
	local mainTarget = set.equip[16]
	if mainTarget and mainTarget ~= 0 and swap[16]
	and select(3,ItemRack.GetInfoByID(mainTarget)) == "INVTYPE_2HWEAPON"
	and GetInventoryItemLink("player",17) and set.equip[17] ~= 0 then
		local canDualWieldTwoHand = false
		if ItemRack.HasTitansGrip then
			local _,sourceBag,sourceSlot = ItemRack.FindItem(mainTarget)
			local subtype = sourceBag and select(7,GetItemInfo(GetContainerItemLink(sourceBag,sourceSlot)))
			canDualWieldTwoHand = not ItemRack.NoTitansGrip[subtype or ""]
		end
		if not canDualWieldTwoHand then
			requiredFreeSlots = requiredFreeSlots + 1
		end
	end

	local freeSlots = 0
	for bag=4,0,-1 do
		if ItemRack.ValidBag(bag) then
			for slot=1,GetContainerNumSlots(bag) do
				if not GetContainerItemLink(bag,slot) then
					freeSlots = freeSlots + 1
				end
			end
		end
	end
	ItemRack.ClearLockList()

	local missingReason
	if #missing > 0 then
		local labels = {}
		for _,entry in ipairs(missing) do
			table.insert(labels,"slot "..tostring(entry.slot).." ["..tostring(ItemRack.GetInfoByID(entry.id)).."]")
		end
		missingReason = "missing_items: "..table.concat(labels,", ")
	end
	if freeSlots < requiredFreeSlots then
		return nil, "no_space: requires "..tostring(requiredFreeSlots)..", available "..tostring(freeSlots)
	end
	return swap, missingReason, missing
end

function ItemRack.EquipSet(setname, disableSound, isSecureKeybind)
	ItemRack.Debug("Equip", "EquipSet invoked for set:", setname or "nil")
	if not setname or not ItemRackUser.Sets[setname] then
		ItemRack.Print("Set \""..tostring(setname).."\" doesn't exist.")
		return
	end
	-- A set-associated specialization cast may still be in progress. Capture a
	-- newer explicit set choice before any readiness, lock, combat, or casting
	-- return so the destination specialization event cannot overwrite it. All
	-- set-selection entry points converge here; automatic and internal replays
	-- carry separate provenance and must not supersede manual intent.
	local pendingSpecSet = ItemRack.PendingSpecSet
	if pendingSpecSet and not ItemRack.IsEventEquipment and not ItemRack.IsDeferredEquipment
	and string.sub(setname,1,1) ~= "~" then
		pendingSpecSet.latestManualSet = setname
		if ItemRack.ReleaseEventSlotsForManualChange then
			ItemRack.ReleaseEventSlotsForManualChange(ItemRackUser.Sets[setname].equip)
		end
		ItemRack.Debug("Events", "Newer manual set superseded associated spec-set intent:",
			pendingSpecSet.setname, "->", setname)
	end
	if not ItemRack.IsEventEquipment and not ItemRack.IsDeferredEquipment and string.sub(setname,1,1) ~= "~" then
		if ItemRack.CancelDeferredSetRequests then ItemRack.CancelDeferredSetRequests() end
		if ItemRack.ManualToggledSet and ItemRack.ManualToggledSet ~= setname then
			ItemRack.ManualToggledSet = nil
		end
	end
	local unresolvedSetSlot
	if ItemRackUser.EnableQueues == "ON" and ItemRack.QueueStateReady == true then
		for slot in pairs(ItemRackUser.Sets[setname].equip) do
			if type(slot) == "number" and not ItemRack.IsEquippedSlotStateReady(slot) then
				unresolvedSetSlot = slot
				break
			end
		end
	end
	if (ItemRackUser.EnableQueues == "ON" and ItemRack.QueueStateReady ~= true) or unresolvedSetSlot then
		ItemRack.PendingQueueRequestSequence = (ItemRack.PendingQueueRequestSequence or 0) + 1
		local eventPlan = ItemRack.IsEventEquipment and ItemRack.EventFramePlans
			and ItemRack.EventFramePlans[setname]
		local pending = {
			id = ItemRack.PendingQueueRequestSequence,
			setname = setname,
			disableSound = disableSound,
			isSecureKeybind = isSecureKeybind,
			isEventEquipment = ItemRack.IsEventEquipment and true or nil,
			isDeferredEquipment = ItemRack.IsDeferredEquipment and true or nil,
			isAutomatic = (ItemRack.IsEventEquipment or ItemRack.IsDeferredEquipment) and true or nil,
			eventFrameRevision = eventPlan and eventPlan.revision or nil,
		}
		local existing = ItemRack.PendingQueueEquipSet
		if existing and pending.isAutomatic and not existing.isAutomatic then
			ItemRack.Debug("Equip", "Manual pending set retained over automatic request:", existing.setname, setname)
			if pending.eventFrameRevision and ItemRack.EventFramePlanFinished then
				ItemRack.EventFramePlanFinished(setname,false,"manual_pending_precedence")
			end
			return "superseded"
		end
		if existing then
			ItemRack.CancelPendingQueueEquipSet(existing,
				pending.isAutomatic and "newer_automatic_intent" or "newer_manual_intent")
		end
		ItemRack.PendingQueueEquipSet = pending
		ItemRack.PendingQueueStateEventReason = "Deferred EquipSet"
		if ItemRack.ScheduleQueueStateRetry then
			ItemRack.ScheduleQueueStateRetry()
		end
		if unresolvedSetSlot and ItemRack.ScheduleEquippedStateRetry then
			ItemRack.ScheduleEquippedStateRetry()
		end
		ItemRack.Debug("Equip", "EquipSet deferred until exact equipped state is ready:", setname, unresolvedSetSlot or "")
		return "deferred"
	end
	local existingPending = ItemRack.PendingQueueEquipSet
	if existingPending then
		local incomingAutomatic = (ItemRack.IsEventEquipment or ItemRack.IsDeferredEquipment) and true or nil
		if incomingAutomatic and not existingPending.isAutomatic then
			ItemRack.Debug("Equip", "Ready automatic set deferred behind manual pending intent:", setname)
			local eventPlan = ItemRack.IsEventEquipment and ItemRack.EventFramePlans
				and ItemRack.EventFramePlans[setname]
			if eventPlan and ItemRack.EventFramePlanFinished then
				ItemRack.EventFramePlanFinished(setname,false,"manual_pending_precedence")
			end
			return "superseded"
		end
		ItemRack.CancelPendingQueueEquipSet(existingPending,
			incomingAutomatic and "newer_automatic_intent" or "newer_manual_intent")
	end
	if ItemRack.SetSwapping or ItemRack.HasActiveEquipmentTransaction() or ItemRack.AnythingLocked() then
		local blockReason = ItemRack.SetSwapping and ("SetSwapping("..tostring(ItemRack.SetSwapping)..")") or ItemRack.GetLockedReason()
		ItemRack.Debug("Equip", "EquipSet deferred set:", setname, "- locked item:", blockReason)
		local eventPlan = ItemRack.IsEventEquipment and ItemRack.EventFramePlans
			and ItemRack.EventFramePlans[setname]
		if eventPlan and ItemRack.EventFramePlanFinished then
			-- Canonical automatic intent is already retained as frame targets. Do
			-- not duplicate it into the unversioned legacy waiting queue.
			ItemRack.EventFramePlanFinished(setname,false,"event_plan_inventory_busy")
			return "deferred"
		end
		-- a swap is in progress, add this set to the wait list and leave
		ItemRack.AddSetToSetsWaiting(setname,ItemRack.EquipSet, disableSound, isSecureKeybind)
		return
	end
	local set = ItemRackUser.Sets[setname]
	local swap = ItemRack.SwapList
	for i in pairs(swap) do
		swap[i] = nil
	end
	local inCombat = InCombatLockdown()
	local isInternalSet = setname and string.sub(setname, 1, 1) == "~" -- Internal sets like ~Unequip, ~CombatQueue, ~DualWieldRetry
	local plannedSwap, preflightReason, missingItems = ItemRack.PreflightSetSwap(setname)
	if not plannedSwap then
		ItemRack.FailSetSwap(setname, preflightReason, string.match(preflightReason or "","^no_space") and 1 or 4)
		return
	end
	if missingItems and #missingItems > 0 then
		ItemRack.Print("Set \""..tostring(setname).."\" skipped unavailable items ("..
			tostring(preflightReason)..") and will equip the items that are present.")
	end
	for slot,target in pairs(plannedSwap) do
		swap[slot] = target
	end

	local currentSpec = GetActiveTalentGroup and GetActiveTalentGroup()
	local numGroups = GetNumTalentGroups and GetNumTalentGroups() or 0
	local willSwitchSpec = (set.AssociatedSpec and numGroups > 1 and currentSpec and currentSpec ~= set.AssociatedSpec)
	local canDualWield = ItemRack.CanPlayerDualWield and ItemRack.CanPlayerDualWield()

	-- Defer or skip offhand weapon if the player cannot currently dual-wield
	if swap[17] and swap[17] ~= 0 then
		local _, _, itemType = ItemRack.GetInfoByID(swap[17])
		local isOffhandWeapon = (itemType == "INVTYPE_WEAPON" or itemType == "INVTYPE_WEAPONOFFHAND" or itemType == "INVTYPE_2HWEAPON")
		if isOffhandWeapon and not canDualWield then
			if willSwitchSpec then
				ItemRack.Debug("Equip", "Deferring offhand weapon for spec transition:", setname, swap[17])
				swap[17] = nil
				if ItemRack.ScheduleDualWieldRetry then
					ItemRack.ScheduleDualWieldRetry(setname, set.AssociatedSpec)
				end
			else
				ItemRack.Debug("Equip", "Skipping offhand weapon: Dual Wield not learned:", swap[17])
				swap[17] = nil
				ItemRack.Print("Cannot equip offhand weapon: Dual Wield proficiency required.")
			end
		end
	end

	for _, field in ipairs({ "equip", "Queues", "QueuesEnabled", "QueueSync" }) do
		local source = set[field]
		if type(source) == "table" then
			for i in pairs(source) do
				if type(i) == "number" and not (ItemRack.IsQueuePaused and ItemRack.IsQueuePaused(i)) then
					if ItemRack.ManualQueueChoice then
						ItemRack.ClearManualQueueChoice(i)
					end
					if not isInternalSet and ItemRack.ClearBurntQueueItems then
						ItemRack.ClearBurntQueueItems(i)
					end
				end
			end
		end
	end

	-- Snapshot current gear BEFORE checking if set is already equipped.
	-- Even when no swaps are needed (set already worn), we must record what was
	-- previously equipped so that UnequipSet can restore it later.
	-- Without this, events like "stop moving" or "leave zone" find an empty
	-- set.old table and silently fail to restore any gear.
	if not isInternalSet then
		ItemRack.PendingSetHistory = ItemRack.PendingSetHistory or {}
		if not ItemRack.PendingSetHistory[setname] then
			local previousOld = {}
			for slot,id in pairs(set.old or {}) do previousOld[slot] = id end
			ItemRack.PendingSetHistory[setname] = {
				hadOld = set.old ~= nil,
				old = previousOld,
				oldset = set.oldset,
				currentSet = ItemRackUser.CurrentSet,
			}
		end
		set.old = set.old or {}
		if ItemRackUser.CurrentSet == setname and next(set.old) then
			-- Set is already actively tracking History. Do not overwrite.
			ItemRack.Debug("Equip", "Skipping set.old snapshot. Set is already CurrentSet and has history.")
		else
			for i in pairs(set.old) do
				set.old[i] = nil -- wipe old items
			end
			local proposedOldSet = ItemRackUser.CurrentSet
			if proposedOldSet == setname then
				proposedOldSet = nil
			end
			if proposedOldSet and proposedOldSet ~= setname then
				ItemRack.PreventLiveOldsetCycle(setname, proposedOldSet)
			end
			set.oldset = proposedOldSet
			-- Pre-populate old with current gear for every slot this set defines.
			for i in pairs(set.equip) do
				if type(i) == "number" then
					set.old[i] = ItemRack.GetID(i)
				end
			end
		end
	end

	-- at this point, ItemRack.SwapList has only what needs to be swapped, indexed by slot
	if not next(swap) then
		ItemRack.Debug("Equip", "Set", setname, "already perfectly equipped. swap table is empty.")
		ItemRack.EndSetSwap(setname) -- end swap if set already equipped
		return
	end

	if ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Equip) then
		local swapStr = ""
		for k,v in pairs(swap) do swapStr = swapStr .. k..":"..v.." " end
		ItemRack.Debug("Equip", "EquipSet swap list generated:", swapStr)
	end

	-- Ordinary Lua transactions cannot perform protected pickups during combat,
	-- even for weapons. Secure hotkeys equip permitted weapons through their macro
	-- before reaching this reconciliation path; any remaining slots must defer.
	if InCombatLockdown() or ItemRack.IsPlayerReallyDead() or ItemRack.NowCasting then
		local reason = InCombatLockdown() and "combat" or (ItemRack.NowCasting and "casting" or "dead")
		local eventPlan = ItemRack.IsEventEquipment and ItemRack.EventFramePlans
			and ItemRack.EventFramePlans[setname]
		if eventPlan and ItemRack.EventFramePlanFinished then
			-- The frame reducer remains the sole owner of automatic work. A race
			-- into combat/casting is retried from its current revision instead of
			-- leaking anonymous slots into CombatQueue.
			for slot in pairs(ItemRack.SwapList) do ItemRack.SwapList[slot] = nil end
			ItemRack.EventFramePlanFinished(setname,false,"event_plan_"..reason)
			return "deferred"
		end
		ItemRack.Debug("Equip", "EquipSet checking swap deferrals: set=" .. tostring(setname) .. " reason=" .. reason .. " slots queued:")
		for i in pairs(swap) do
			local isWeaponSlot = (i >= 16 and i <= 18)
			local secureMacroMismatch = isWeaponSlot and isSecureKeybind
			do
				local detail = secureMacroMismatch and "secure macro left an item-identity mismatch" or reason
				ItemRack.Debug("Equip", "  slot " .. tostring(i) .. " -> " .. tostring(swap[i]) .. " DEFERRED to CombatQueue (" .. detail .. ")")
				ItemRack.AddToCombatQueue(i,swap[i],nil,isInternalSet and set.oldset or setname)
				swap[i] = nil
				if set.old then
					set.old[i] = ItemRack.GetID(i)
					ItemRack.CombatSet = setname
				elseif set.oldset then
					ItemRack.CombatSet = set.oldset
				end
			end
		end
	end
	if not next(swap) then
		return
	end

	ItemRack.OrderSwaps(swap) -- bump items with unique gems to the end of the line

	local iterateResult = ItemRack.IterateSwapList(setname, disableSound) -- submit one observed transaction step
	if iterateResult == "failed" then
		return
	end
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.SetSwapping = setname
		ItemRack.SetSwappingDisableSound = disableSound
		ItemRack.SetSwappingIsAutomatic = (ItemRack.IsEventEquipment or ItemRack.IsDeferredEquipment) and true or nil
		ItemRack.Debug("Equip", "Move submitted; waiting for observed endpoint state:", setname)
		ItemRack.StartSetSwapTimeout()
		return
	end
	if not next(swap) then
		if not ItemRack.AnythingLocked() then
			ItemRack.EndSetSwap(setname)
		else
			-- Pickup APIs are asynchronous. A one-item set can have no remaining
			-- SwapList entries while its equipment/bag transaction is still locked.
			-- Keep it tracked until the client confirms the unlock instead of
			-- declaring completion and allowing another event swap to stack on it.
			ItemRack.SetSwapping = setname
			ItemRack.SetSwappingDisableSound = disableSound
			ItemRack.SetSwappingIsAutomatic = (ItemRack.IsEventEquipment or ItemRack.IsDeferredEquipment) and true or nil
			ItemRack.Debug("Equip", "First-pass moves submitted; waiting for client unlock before completing set:", setname, ItemRack.GetLockedReason())
			ItemRack.StartSetSwapTimeout()
		end
		return
	end

	-- If we're in combat and weapon swaps failed (e.g. cursor issue), move remaining
	-- items to CombatQueue instead of entering SetSwapping wait state, which can get
	-- stuck. The CombatQueue will process them cleanly when combat ends.
	if InCombatLockdown() then
		for i in pairs(swap) do
			ItemRack.AddToCombatQueue(i,swap[i],nil,isInternalSet and set.oldset or setname)
			if set.old then
				set.old[i] = ItemRack.GetID(i)
				ItemRack.CombatSet = setname
			end
			swap[i] = nil
		end
		return
	end

	-- a second pass is needed. ItemRack.SwapList (swap) has the list of remaining items to swap.
	-- With ItemRack.SetSwapping defined, ITEM_LOCK_CHANGED will call LockChangedDuringSetSwap()
	-- to determine when to run a second pass.
	ItemRack.SetSwapping = setname
	ItemRack.SetSwappingDisableSound = disableSound
	ItemRack.SetSwappingIsAutomatic = (ItemRack.IsEventEquipment or ItemRack.IsDeferredEquipment) and true or nil

	-- Safety timeout: if SetSwapping is never cleared (e.g. locks never fire for a failed swap),
	-- force-clear after 5s to prevent the permanent "stuck until logout" state.
	ItemRack.StartSetSwapTimeout()
end

-- Starts (or restarts) a 5-second safety timer that force-clears SetSwapping if it
-- hasn't been resolved by then. Prevents the addon from getting permanently stuck.
function ItemRack.StartSetSwapTimeout()
	if ItemRack.SetSwapTimeout then
		ItemRack.SetSwapTimeout:Cancel()
	end
	ItemRack.SetSwapTimeout = C_Timer.NewTimer(5, function()
		if ItemRack.SetSwapping then
			if ItemRack.ActiveEquipmentTransaction then
				-- The transaction service owns retry/timeout classification.  This
				-- watchdog may request an observation, but must never resubmit a move
				-- merely because an ITEM_LOCK_CHANGED event was lost.
				ItemRack.SetSwapTimeout = nil
				ItemRack.ReconcileEquipmentTransaction("set_watchdog")
				if ItemRack.ActiveEquipmentTransaction and ItemRack.SetSwapping then
					ItemRack.StartSetSwapTimeout()
				end
				return
			end
			if ItemRack.SetSwappingIsAutomatic
			and ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked() then
				ItemRack.SetSwapTimeout = nil
				ItemRack.StartSetSwapTimeout()
				return
			end
			if not ItemRack.AnythingLocked() then
				ItemRack.SetSwapTimeout = nil
				ItemRack.Debug("Equip", "SetSwapping watchdog observed unlocked inventory; resuming without ITEM_LOCK_CHANGED")
				ItemRack.LockChangedDuringSetSwap()
				return
			end
			local timedOutSet = ItemRack.SetSwapping
			local lockReason = ItemRack.GetLockedReason()
			ItemRack.Debug("Equip", "SetSwapping safety timeout - force clearing stuck state for:", timedOutSet)
			ItemRack.SetSwapping = nil
			ItemRack.SetSwappingDisableSound = nil
			ItemRack.SetSwappingIsAutomatic = nil
			ItemRack.SetSwapTimeout = nil
			-- Clear any remaining swap list entries that can't complete
			for i in pairs(ItemRack.SwapList) do
				ItemRack.SwapList[i] = nil
			end
			ItemRack.ClearLockList()
			ItemRack.UpdateCurrentSet()
			ItemRack.Print("Set swap timed out for \""..tostring(timedOutSet).."\": WoW still reports "..tostring(lockReason).." locked. ItemRack reconciled the displayed set state.")
			-- Try to process any sets that were waiting
			if #ItemRack.SetsWaiting > 0 and not ItemRack.AnythingLocked() and not ItemRack.NowCasting
			and not (ItemRack.IsAutomaticSwapBlocked and ItemRack.IsAutomaticSwapBlocked()) then
				ItemRack.ProcessSetsWaiting()
			end
		end
	end)
end

function ItemRack.AnythingLocked()
	-- Guard: if the cursor is holding an item (e.g. from a failed swap), treat as locked
	if CursorHasItem() then
		return 1
	end
	for i=1,19 do
		if IsInventoryItemLocked(i) then
			return 1
		end
	end
	local canProbeLoc = C_Item and type(C_Item.IsLocked) == "function"
		and type(C_Item.DoesItemExist) == "function"
		and ItemLocation and type(ItemLocation.CreateEmpty) == "function"
	if canProbeLoc then
		local loc = ItemRack.BagLockProbeLocation
		if not loc then
			loc = ItemLocation:CreateEmpty()
			ItemRack.BagLockProbeLocation = loc
		end
		if type(loc.SetBagAndSlot) == "function" then
			for i=0,4 do
				for j=1,GetContainerNumSlots(i) do
					loc:SetBagAndSlot(i,j)
					if C_Item.DoesItemExist(loc) and C_Item.IsLocked(loc) then
						return 1
					end
				end
			end
			return
		end
	end
	for i=0,4 do
		for j=1,GetContainerNumSlots(i) do
			if select(3,GetContainerItemInfo(i,j)) then
				return 1
			end
		end
	end
end

function ItemRack.GetLockedReason()
	if CursorHasItem() then
		return "CursorHasItem"
	end
	for i=1,19 do
		if IsInventoryItemLocked(i) then
			return "InventorySlot("..i..")"
		end
	end
	for i=0,4 do
		for j=1,GetContainerNumSlots(i) do
			if select(3,GetContainerItemInfo(i,j)) then
				return "ContainerSlot("..i..","..j..")"
			end
		end
	end
	return "None"
end

function ItemRack.LockChangedDuringSetSwap()
	local setname = ItemRack.SetSwapping
	if not setname then return end
	if ItemRack.ActiveEquipmentTransaction then
		ItemRack.ReconcileEquipmentTransaction("set_resume")
		-- Completion callbacks can resume or finish the set before returning.
		if ItemRack.ActiveEquipmentTransaction or ItemRack.SetSwapping ~= setname then return end
	end
	if not ItemRack.AnythingLocked() then
		local disableSound = ItemRack.SetSwappingDisableSound
		local isAutomatic = ItemRack.SetSwappingIsAutomatic
		ItemRack.Debug("API", "Locks cleared. Resuming interrupted swap list for:", setname)
		ItemRack.SetSwapping = nil
		ItemRack.SetSwappingDisableSound = nil
		ItemRack.SetSwappingIsAutomatic = nil
		local iterateResult = ItemRack.IterateSwapList(setname, disableSound)
		if iterateResult == "failed" then return end
		if ItemRack.ActiveEquipmentTransaction then
			ItemRack.SetSwapping = setname
			ItemRack.SetSwappingDisableSound = disableSound
			ItemRack.SetSwappingIsAutomatic = isAutomatic
			ItemRack.StartSetSwapTimeout()
			return
		end

		-- Re-check: if the second pass locked new items or left work undone,
		-- re-enter swap-waiting mode instead of immediately starting the next swap.
		if next(ItemRack.SwapList) or ItemRack.AnythingLocked() then
			ItemRack.Debug("API", "Secondary locks detected. Pausing swap again for:", setname)
			ItemRack.SetSwapping = setname
			ItemRack.SetSwappingDisableSound = disableSound
			ItemRack.SetSwappingIsAutomatic = isAutomatic
			-- Restart the safety timeout for this new waiting period
			ItemRack.StartSetSwapTimeout()
			return
		end

		ItemRack.EndSetSwap(setname)

		if next(ItemRack.CombatQueue) and not ItemRack.NowCasting and not InCombatLockdown() then
			ItemRack.ProcessCombatQueue()
			if ItemRack.AnythingLocked() then
				return
			end
		end

		if #ItemRack.SetsWaiting > 0 and not ItemRack.NowCasting then
			-- Defer to next frame to let lock state fully settle before starting
			-- the next swap. This prevents the "Internal bag error" from rapid swaps.
			C_Timer.After(0, function()
				if not ItemRack.AnythingLocked() and not ItemRack.NowCasting and #ItemRack.SetsWaiting > 0 then
					ItemRack.ProcessSetsWaiting()
				end
			end)
		end
	end
end

-- Bind-on-Equip bag items raise Blizzard's equip confirmation. ItemRack cannot
-- accept that prompt, so a set containing one can fail with no explanation.
function ItemRack.IsBindOnEquipBagItem(bag,slot)
	local ok, result = pcall(function()
		if ItemRack.IsSoulbound(bag,slot) then return false end
		ItemRackTooltip:SetBagItem(bag,slot)
		for i=2,5 do
			local line = _G["ItemRackTooltipTextLeft"..i]
			local text = line and line:GetText()
			if text == ITEM_BIND_ON_EQUIP then return true end
		end
		return false
	end)
	return ok and result == true
end

-- Returns readable names of set items currently in bags that are Bind on Equip.
function ItemRack.GetBindOnEquipSetItems(setname)
	local names = {}
	local set = ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[setname]
	if not set or type(set.equip) ~= "table" then return names end
	for _, id in pairs(set.equip) do
		if id and id ~= 0 and id ~= "0" and id ~= "" then
			local bag, slot = ItemRack.FindItemInBags(id)
			if bag and ItemRack.IsBindOnEquipBagItem(bag,slot) then
				local baseID = tonumber(string.match(tostring(id),"^(%d+)"))
				local name = baseID and GetItemInfo and GetItemInfo(baseID) or tostring(id)
				names[#names+1] = name
			end
		end
	end
	table.sort(names)
	return names
end

function ItemRack.FailSetSwap(setname, reason, abortCode)
	local isEventFramePlan = ItemRack.EventFramePlans and ItemRack.EventFramePlans[setname]
	if ItemRack.SetSwapTimeout then
		ItemRack.SetSwapTimeout:Cancel()
		ItemRack.SetSwapTimeout = nil
	end
	ItemRack.SetSwapping = nil
	ItemRack.SetSwappingDisableSound = nil
	ItemRack.SetSwappingIsAutomatic = nil
	ItemRack.AbortSwap = abortCode or 4
	for slot in pairs(ItemRack.SwapList) do
		ItemRack.SwapList[slot] = nil
	end
	ItemRack.ClearLockList()
	if setname and ItemRack.SetConfirmedMoves then
		ItemRack.SetConfirmedMoves[setname] = nil
	end
	local history = ItemRack.PendingSetHistory and ItemRack.PendingSetHistory[setname]
	if history and ItemRackUser.Sets[setname] then
		local set = ItemRackUser.Sets[setname]
		if history.hadOld then
			set.old = {}
			for slot,id in pairs(history.old) do set.old[slot] = id end
		else
			set.old = nil
		end
		set.oldset = history.oldset
		ItemRackUser.CurrentSet = history.currentSet
	end
	if history then
		ItemRack.PendingSetHistory[setname] = nil
	end
	ItemRack.Debug("Equip", "Set swap failed:", setname or "nil", reason or "unknown")
	if not isEventFramePlan then
		ItemRack.Print("Set swap failed for \""..tostring(setname).."\" ("..tostring(reason or "unknown").."). Previous gear was restored when possible.")
		-- Diagnostic hint only: it must never prevent the failure restoration below.
		local hintOK, boeItems = pcall(ItemRack.GetBindOnEquipSetItems, setname)
		if hintOK and type(boeItems) == "table" and #boeItems > 0 then
			ItemRack.Print("Bind on Equip items in this set may raise Blizzard's equip confirmation, which ItemRack cannot accept: "..table.concat(boeItems,", ")..". Equip each once manually, then retry.")
		end
	end
	if ItemRack.UpdateCurrentSet then
		C_Timer.After(0,ItemRack.UpdateCurrentSet)
	end
	if ItemRack.EventFramePlans and ItemRack.EventFramePlans[setname]
	and ItemRack.EventFramePlanFinished then
		ItemRack.EventFramePlanFinished(setname,false,reason)
	end
end

function ItemRack.SubmitSetMoves(setname, disableSound, steps)
	ItemRack.SetConfirmedMoves = ItemRack.SetConfirmedMoves or {}
	ItemRack.SetConfirmedMoves[setname] = ItemRack.SetConfirmedMoves[setname] or {}
	local function ContinueSet(request)
		for _,step in ipairs(request.steps or {}) do
			if step.status == "confirmed" then
				table.insert(ItemRack.SetConfirmedMoves[setname],step)
			end
		end
		if ItemRack.SetSwapping == setname then
			ItemRack.LockChangedDuringSetSwap()
		end
	end
	local function FailSet(request)
		local failureReason = request.reason or request.status
		local confirmed = ItemRack.SetConfirmedMoves[setname]
		if not confirmed or #confirmed == 0 then
			ItemRack.FailSetSwap(setname, failureReason, 4)
			return
		end
		local rollbackSteps = {}
		for index=#confirmed,1,-1 do
			local original = confirmed[index]
			table.insert(rollbackSteps,ItemRack.NewEquipmentMove(
				original.to.bag,original.to.slot,original.from.bag,original.from.slot
			))
		end
		ItemRack.SetConfirmedMoves[setname] = nil
		local function RollbackComplete()
			ItemRack.FailSetSwap(setname, failureReason, 4)
		end
		local function RollbackFailed(rollbackRequest)
			ItemRack.FailSetSwap(setname, failureReason..":set_rollback_"..tostring(rollbackRequest.reason or rollbackRequest.status), 4)
		end
		local rollbackResult, rollbackRequest, rollbackReason = ItemRack.StartEquipmentTransaction({
			kind = "set_rollback",
			origin = "recovery",
			owner = { kind = "set_rollback", setname = setname },
			steps = rollbackSteps,
			onComplete = RollbackComplete,
			onFailure = RollbackFailed,
		})
		if rollbackResult == "submitted" then
			ItemRack.Debug("Equip", "Rolling back previously confirmed set moves:", setname, #rollbackSteps)
			ItemRack.StartSetSwapTimeout()
		elseif not rollbackRequest or not rollbackRequest.finished then
			ItemRack.FailSetSwap(setname, failureReason..":set_rollback_"..tostring(rollbackReason or rollbackResult), 4)
		end
	end
	local eventPlan = ItemRack.EventFramePlans and ItemRack.EventFramePlans[setname]
	if eventPlan and ItemRackUser.EventState
	and eventPlan.revision ~= ItemRackUser.EventState.revision then
		FailSet({ status="failed", reason="stale_event_owner" })
		return "failed", nil, "stale_event_owner"
	end
	local result, request, reason = ItemRack.StartEquipmentTransaction({
		kind = "set_step",
		origin = (ItemRack.IsEventEquipment and "event")
			or (ItemRack.IsDeferredEquipment and "deferred") or "set",
		owner = { kind = "set", setname = setname },
		steps = steps,
		disableSound = disableSound or ItemRackSettings.DisableSwapSound == "ON",
		onComplete = ContinueSet,
		onFailure = FailSet,
	})
	if result ~= "submitted" then
		ItemRack.Debug("Equip", "Set move was not submitted:", setname, reason or result)
		if not request or not request.finished then
			ItemRack.FailSetSwap(setname, reason or result, 4)
		end
	end
	return result, request, reason
end

function ItemRack.GetSwapOrder()
	local order = {}
	table.insert(order, 0)
	for i = 1, 19 do
		table.insert(order, i)
	end
	local offset = ItemRack.eqBackOfTheBusOffset or 100
	table.insert(order, 0 + offset)
	for i = 1, 19 do
		table.insert(order, i + offset)
	end
	return order
end

function ItemRack.IterateSwapList(setname, disableSound)
	ItemRack.Debug("Equip", "IterateSwapList running for set:", setname)
	local set = ItemRackUser.Sets[setname]
	local swap = ItemRack.SwapList
	if ItemRack.ActiveEquipmentTransaction then
		return "pending"
	end
	if not set then
		-- A paused swap may outlive the set it was started from.
		ItemRack.FailSetSwap(setname, "set_missing", 4)
		return "failed"
	end

	ItemRack.AbortSwap = nil
	ItemRack.ClearLockList()

	-- Rebuild preflight's reservations from current locations for this pass.
	-- Clearing the lock list must not let an earlier compatibility fallback
	-- steal a later exact copy, or one already satisfying an untouched slot.
	for i=0,19 do
		local target = set.equip[i]
		if target and target ~= 0
		and ItemRack.MatchesStoredItemID(target,ItemRack.GetID(i)) then
			ItemRack.LockList[-2][i] = 1
		end
	end
	local swapOrder = (ItemRack.GetSwapOrder and ItemRack.GetSwapOrder()) or {
		0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,
		100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119
	}
	local exactSources = {}
	for _, k in ipairs(swapOrder) do
		local i = k >= ItemRack.eqBackOfTheBusOffset and k-ItemRack.eqBackOfTheBusOffset or k
		local target = swap[k]
		if target and target ~= 0
		and not ItemRack.MatchesStoredItemID(target,ItemRack.GetID(i)) then
			local inv,bag,slot = ItemRack.FindItem(target,1,true)
			if inv or bag then exactSources[k] = { inv=inv, bag=bag, slot=slot } end
		end
	end

	local treatAs2H = nil
	local skip, inv, bag, slot
	local batchSteps = {}
	local swappedSlots = {}

	for _, k in ipairs(swapOrder) do
		local i = k
		if k >= ItemRack.eqBackOfTheBusOffset then
			i = k-ItemRack.eqBackOfTheBusOffset
		end
		if skip or ItemRack.AbortSwap then
			skip = nil
		elseif swap[k] then
			if swap[k] ~= 0 and ItemRack.MatchesStoredItemID(swap[k],ItemRack.GetID(i)) then
				-- A prior observed step may already have fulfilled this slot (for
				-- example the other half of a ring/trinket exchange).
				swap[k] = nil
			elseif swap[k]==0 then -- if intended to be empty
				bag,slot = ItemRack.FindSpace()
				if bag then
					if set.old then
						if set.old[i] == nil then set.old[i] = ItemRack.GetID(i) end
					end
					ItemRack.Debug("Equip", "IterateSwapList emptying slot", i, "to bag", bag, "slot", slot)
					table.insert(batchSteps, ItemRack.NewEquipmentMove(i,nil,bag,slot))
					swappedSlots[k] = true
				else
					ItemRack.Debug("Equip", "IterateSwapList aborted: No space to empty slot", i)
					ItemRack.FailSetSwap(setname, "no_space", 1)
					return "failed"
				end
			else
				local source = exactSources[k]
				if source then
					inv,bag,slot = source.inv,source.bag,source.slot
				else
					inv,bag,slot = ItemRack.FindItem(swap[k],1)
				end
				-- Lookup and exact-copy reservations describe the observed inventory,
				-- not the state after the moves we have only planned. If this source
				-- is about to be displaced, confirm the prefix and locate it again
				-- on the next pass rather than moving a new occupant of that slot.
				local sourceChangedByPlan = false
				for _,planned in ipairs(batchSteps) do
					for _,endpoint in ipairs({planned.from,planned.to}) do
						if (inv and endpoint.bag == inv and endpoint.slot == nil)
						or (bag and endpoint.bag == bag and endpoint.slot == slot) then
							sourceChangedByPlan = true
						end
					end
				end
				if sourceChangedByPlan then break end
				ItemRack.Debug("Equip", "IterateSwapList FindItem returned: inv=", inv, "bag=", bag, "slot=", slot, "for intended ID:", swap[k])
				if bag then
					if i==16 and ItemRack.HasTitansGrip then
						local subtype = select(7,GetItemInfo(GetContainerItemLink(bag,slot)))
						if subtype and ItemRack.NoTitansGrip[subtype] then
							treatAs2H = 1
						end
					end
					-- TODO: Polarms, Fishing Poles and Staves (7th GetItemInfo) cannot
					-- be equipped alongside Two-Handed Axes, Two-Handed Maces and Two-Handed Swords
					if (not ItemRack.HasTitansGrip or treatAs2H) and select(3,ItemRack.GetInfoByID(swap[k]))=="INVTYPE_2HWEAPON" then
						ItemRack.Debug("Equip", "IterateSwapList determined 2H Weapon logic for:", swap[k])
						-- this is a 2H weapon. swap both slots at once if offhand equipped
						if set.old then
							if set.old[i] == nil then set.old[i] = ItemRack.GetID(i) end
							if set.old[i+1] == nil then set.old[i+1] = ItemRack.GetID(i+1) end
						end
						if GetInventoryItemLink("player",17) then
							local freeBag,freeSlot = ItemRack.FindSpace()
							if freeBag then
								ItemRack.Debug("Equip", "IterateSwapList emptying offhand to bag", freeBag, "slot", freeSlot)
								table.insert(batchSteps,ItemRack.NewEquipmentMove(17,nil,freeBag,freeSlot))
							else
								ItemRack.Debug("Equip", "IterateSwapList aborted: No space for offhand removal.")
								ItemRack.FailSetSwap(setname, "no_space_for_offhand", 1)
								return "failed"
							end
						end
						ItemRack.Debug("Equip", "IterateSwapList swapping 2H weapon from bag", bag, "slot", slot, "to slot 16")
						local equipMove = ItemRack.NewEquipmentMove(bag,slot,16,nil)
						equipMove.expectedSource = ItemRack.GetID(bag,slot)
						table.insert(batchSteps,equipMove)
						swappedSlots[k] = true
						swappedSlots[k+1] = true
						skip = 1
					else
						if set.old then
							if set.old[i] == nil then set.old[i] = ItemRack.GetID(i) end
						end
						ItemRack.Debug("Equip", "IterateSwapList executing normal move from bag", bag, "slot", slot, "--> slot", i)
						local move = ItemRack.NewEquipmentMove(bag,slot,i,nil)
						move.expectedSource = ItemRack.GetID(bag,slot)
						table.insert(batchSteps, move)
						swappedSlots[k] = true
					end
				elseif inv==(i+1) and ItemRack.MatchesStoredItemID(swap[k+1],ItemRack.GetID(i)) then
					-- item is in other slot and other slot wants to go to this one
					ItemRack.Debug("Equip", "IterateSwapList executing localized inner-slot shuffle from slot", i, "to", i+1)
					if set.old then
						if set.old[i] == nil then set.old[i] = ItemRack.GetID(i) end
						if set.old[i+1] == nil then set.old[i+1] = ItemRack.GetID(i+1) end
					end
					local move = ItemRack.NewEquipmentMove(i,nil,i+1,nil)
					move.expectedSource = ItemRack.GetID(i)
					table.insert(batchSteps, move)
					swappedSlots[k] = true
					swappedSlots[k+1] = true
					skip = 1
				elseif inv then
					if set.old then
						if set.old[inv] == nil then set.old[inv] = ItemRack.GetID(inv) end
						if set.old[i] == nil then set.old[i] = ItemRack.GetID(i) end
					end
					-- A shield/off-hand-only item cannot return to main hand, and a
					-- main-hand-only weapon cannot return to off hand. Park such a
					-- destination first; legal reciprocal weapon exchanges above
					-- still need no temporary bag space.
					local displaced = ItemRack.GetID(i)
					local displacedType = select(3,ItemRack.GetInfoByID(displaced))
					local needsParking = (inv == 16 and i == 17 and
						(displacedType == "INVTYPE_SHIELD" or displacedType == "INVTYPE_HOLDABLE"
						or displacedType == "INVTYPE_WEAPONOFFHAND"))
						or (inv == 17 and i == 16 and
						(displacedType == "INVTYPE_WEAPONMAINHAND" or displacedType == "INVTYPE_2HWEAPON"))
					if displaced ~= 0 and needsParking then
						local freeBag,freeSlot = ItemRack.FindSpace()
						if not freeBag then
							ItemRack.FailSetSwap(setname,"no_space_for_weapon_displacement",1)
							return "failed"
						end
						local park = ItemRack.NewEquipmentMove(i,nil,freeBag,freeSlot)
						park.expectedSource = displaced
						table.insert(batchSteps,park)
					end
					local move = ItemRack.NewEquipmentMove(inv,nil,i,nil)
					move.expectedSource = ItemRack.GetID(inv)
					table.insert(batchSteps,move)
					swappedSlots[k] = true
				else
					ItemRack.FailSetSwap(setname, "source_missing", 4)
					return "failed"
				end
			end
		end
	end

	if #batchSteps > 0 then
		local result = ItemRack.SubmitSetMoves(setname, disableSound, batchSteps)
		if result == "submitted" then
			for slotKey in pairs(swappedSlots) do
				swap[slotKey] = nil
			end
			return "submitted"
		else
			return "failed"
		end
	end
	-- Only print abort message if there are no remaining items to retry.
	-- During multi-pass swaps, AbortSwap=4 (locked items) is expected and will
	-- be retried via SetSwapping — printing "Another swap is in progress" here is misleading.
	if ItemRack.AbortSwap and not InCombatLockdown() and not next(swap) then
		ItemRack.Print("Swap stopped. "..(ItemRack.AbortReasons[ItemRack.AbortSwap] or ""))
	end
	if ItemRack.AbortSwap then
		ItemRack.ClearLockList()
	end
	return "idle"
end

function ItemRack.EndSetSwap(setname)
	ItemRack.Debug("Equip", "EndSetSwap called for set:", setname or "nil")
	ItemRack.ClearLockList()
	ItemRack.SetSwapping = nil
	ItemRack.SetSwappingDisableSound = nil
	ItemRack.SetSwappingIsAutomatic = nil
	if setname and ItemRack.SetConfirmedMoves then
		ItemRack.SetConfirmedMoves[setname] = nil
	end
	-- Cancel safety timeout since swap completed normally
	if ItemRack.SetSwapTimeout then
		ItemRack.SetSwapTimeout:Cancel()
		ItemRack.SetSwapTimeout = nil
	end
	local isEventPlan = setname and ItemRack.EventFramePlans and ItemRack.EventFramePlans[setname] and ItemRack.EventFramePlanFinished
	if setname then
		local completedSet = ItemRackUser.Sets[setname]
		if completedSet and not string.match(setname,"^~")
		and ItemRack.ReleaseEventSlotsForManualChange then
			ItemRack.ReleaseEventSlotsForManualChange(completedSet.equip)
		end
		if completedSet and completedSet.ShowHelm ~= nil then
			ShowHelm(completedSet.ShowHelm == 1)
		end
		if completedSet and completedSet.ShowCloak ~= nil then
			ShowCloak(completedSet.ShowCloak == 1)
		end
		if ItemRack.PendingSetHistory then
			ItemRack.PendingSetHistory[setname] = nil
		end
		if not string.match(setname,"^~") then --do not list internal sets, prefixed with ~
			ItemRackUser.CurrentSet = setname
			ItemRack.HybridSet = nil
			ItemRack.CustomHybridOwner = nil
			if ItemRack.CombatSet and ItemRack.CombatSet ~= setname and not next(ItemRack.CombatQueue or {}) then
				ItemRack.CombatSet = nil
			end
			C_Timer.After(0.5, ItemRack.UpdateCurrentSet)

			-- Dual Spec Support: Auto-Swap Spec if Set is bound
			local set = ItemRackUser.Sets[setname]
			if set.AssociatedSpec then
				if GetActiveTalentGroup and GetNumTalentGroups then
					local currentSpec = GetActiveTalentGroup()
					local numGroups = GetNumTalentGroups()
					local neededSpec = set.AssociatedSpec

					if numGroups > 1 and currentSpec ~= neededSpec then
						ItemRack.Print("Set "..setname.." requires Spec "..neededSpec.." (Current: "..currentSpec.."). Switching...")
						if SetActiveTalentGroup then
							-- Preserve the exact set that initiated this spec switch. The
							-- destination Specialization event may point at a different set
							-- that shares the same spec and must not overwrite this choice.
							local request = {
								setname = setname,
								spec = neededSpec,
								expiresAt = GetTime() + 15,
							}
							ItemRack.PendingSpecSet = request
							ItemRack.Debug("Events", "Associated set requested spec switch:", setname, "->", neededSpec)
							C_Timer.After(15,function()
								if ItemRack.PendingSpecSet == request then
									ItemRack.Debug("Events", "Associated spec-set request expired:", setname)
									ItemRack.PendingSpecSet = nil
								end
							end)
							SetActiveTalentGroup(neededSpec)
						end
					else
						-- Diagnostic for when it doesn't switch
						-- ItemRack.Print("Spec Check: No switch needed. neededSpec="..tostring(neededSpec).." current="..tostring(currentSpec).." numGroups="..tostring(numGroups))
					end
				end
			end
		elseif ItemRackUser.Sets[setname].oldset then
			-- Internal set (e.g. ~Unequip, ~CombatQueue) finished restoring gear.
			-- Set CurrentSet back to the set name stored in oldset.
			local restoredSet = ItemRackUser.Sets[setname].oldset
			if setname~="~CombatQueue" or ItemRack.CombatQueueRestoreGeneration==(ItemRack.ManualSetGeneration or 0) then
				ItemRackUser.CurrentSet = restoredSet
			end
			if ItemRack.PendingSetHistory then
				ItemRack.PendingSetHistory[restoredSet] = nil
			end
			ItemRackUser.Sets[setname].oldset = nil
			C_Timer.After(0.5, ItemRack.UpdateCurrentSet)
		end
		if ItemRack.SyncEquippedSetToEquipmentManager then
			ItemRack.SyncEquippedSetToEquipmentManager(setname)
		end
		if not isEventPlan and ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
			-- Only jump to the equipped set if the user isn't currently editing one
			if not (ItemRackOptSubFrame2 and ItemRackOptSubFrame2:IsVisible() and ItemRackOpt.HasUnsavedSetChanges and ItemRackOpt.HasUnsavedSetChanges())
			and not (ItemRackOptSubFrame5 and ItemRackOptSubFrame5:IsVisible()) then
				ItemRackOpt.ChangeEditingSet()
			end
		end

		ItemRack.UpdateCombatQueue() -- update button gear icon if per set queues is active
	end
	if isEventPlan then
		ItemRack.EventFramePlanFinished(setname,true)
	elseif ItemRackUser and ItemRackUser.EnableQueues == "ON" and ItemRack.PeriodicQueueCheck then
		ItemRack.PeriodicQueueCheck()
		if C_Timer and C_Timer.After then
			C_Timer.After(0, ItemRack.PeriodicQueueCheck)
		end
	end
--	ItemRack.Print("End of set swap. CurrentSet: "..tostring(ItemRackUser.CurrentSet))
end

-- moves an item from bag,slot to bag,slot (slot is nil for bag=inv)
function ItemRack.MoveItem(fromBag,fromSlot,toBag,toSlot)
	if not fromSlot and ItemRack.PhantomItem[GetInventoryItemID("player",fromBag) or 1] then
		ItemRack.AbortSwap = 4
		return "failed", nil, "phantom_source"
	end
	local result, request, reason = ItemRack.StartEquipmentTransaction({
		kind = "move",
		origin = "legacy_move_adapter",
		steps = { ItemRack.NewEquipmentMove(fromBag,fromSlot,toBag,toSlot) },
		disableSound = ItemRackSettings.DisableSwapSound == "ON",
	})
	if result == "blocked" then
		ItemRack.AbortSwap = reason == "cursor_occupied" and 2
			or (reason == "spell_targeting" and 3 or 4)
	elseif result == "failed" then
		ItemRack.AbortSwap = 4
	else
		ItemRack.AbortSwap = nil
	end
	return result, request, reason
end

function ItemRack.IsSetEquipped(setname,exact,physicalOnly)
	if setname and ItemRackUser.Sets[setname] then
		local set = ItemRackUser.Sets[setname].equip
		local id
		local matchesStored = ItemRack.MatchesStoredItemID

		-- Special handling for Trinkets and Rings to allow swapped slots
		local check11_12 = (set[11] or set[12])
		local check13_14 = (set[13] or set[14])

		local checkSlots = {}
		for i in pairs(set) do
			if type(i) == "number" then
				checkSlots[i] = true
			end
		end
		if not physicalOnly and ItemRackUser.EnableQueues == "ON" and ItemRackUser.EnablePerSetQueues == "ON" then
			local setQueues = ItemRackUser.Sets[setname].Queues
			if type(setQueues) == "table" then
				for i in pairs(setQueues) do
					if type(i) == "number" and type(setQueues[i]) == "table" and #setQueues[i] > 0 then
						local setQueuesEnabled = ItemRackUser.Sets[setname].QueuesEnabled
						if not setQueuesEnabled or setQueuesEnabled[i] then
							checkSlots[i] = true
						end
					end
				end
			end
		end

		local emptyQueueContext = ItemRack.EmptyQueueContext
		if not emptyQueueContext then
			emptyQueueContext = { owner=false, list=nil, enabled=false }
			ItemRack.EmptyQueueContext = emptyQueueContext
		end
		local anyChecked = false
		for i in pairs(checkSlots) do
			local queueContext = (not physicalOnly and ItemRackUser.EnableQueues == "ON")
				and ItemRack.GetQueueContext(i,setname) or emptyQueueContext
			local slotQueue = queueContext.list
			-- Queue substitution belongs to active-set policy checks. Inferring a
			-- different worn set must be based on its explicit saved equipment.
			local hasActiveQueue = not physicalOnly and ItemRackUser.EnableQueues == "ON" and slotQueue and #slotQueue > 0 and queueContext.enabled
			if hasActiveQueue
			and (ItemRack.QueueStateReady ~= true or not ItemRack.IsEquippedSlotStateReady(i)) then
				return false
			end
			id = ItemRack.GetID(i)
			local match = false

			if set[i] then
				anyChecked = true
				if (exact and set[i]==id) or (not exact and matchesStored(set[i],id)) then
					match = true
				elseif not exact then
					-- Try cross-slot check for Rings (11/12)
					if (i==11 or i==12) and check11_12 then
						local otherID = ItemRack.GetID(i==11 and 12 or 11)
						if matchesStored(set[i], otherID) then match = true end
					-- Try cross-slot check for Trinkets (13/14)
					elseif (i==13 or i==14) and check13_14 then
						local otherID = ItemRack.GetID(i==13 and 14 or 13)
						if matchesStored(set[i], otherID) then match = true end
					end
				end
			end

			-- If auto-queues are globally enabled and this slot has an active
			-- queue, accept whichever queued item is intentionally active for
			-- this set context. Dormant queue settings must not make an unchanged
			-- equipment set appear as "Custom".
			if hasActiveQueue then
				anyChecked = true
				local currentBaseID = ItemRack.GetIRString(id,true)
				local currentCustomTime
				local currentInQueue = false
				if currentBaseID and currentBaseID ~= 0 then
					-- Use the queue's exact-first migration boundary here too. A
					-- legacy wildcard beside rune-specific entries cannot establish
					-- that an unlisted rune copy is intentionally active for the set.
					local currentQueueIndex = ItemRack.FindQueueEntryIndex(slotQueue,id)
					if currentQueueIndex then
						local currentEntry = slotQueue[currentQueueIndex]
						currentInQueue = true
						currentCustomTime = currentEntry.swapInEnabled and currentEntry.swapIn or nil
					end
					local start,duration,enable = GetInventoryItemCooldown("player",i)
					local ready
					if ItemRack.ShouldHoldEquippedItem then
						ready = ItemRack.ShouldHoldEquippedItem(i,id,currentBaseID,currentCustomTime)
					else
						ready = ItemRack.ItemNearReady(currentBaseID,i,currentCustomTime)
					end
					local _, active = ItemRack.AutoQueueItemToEquip(i, currentBaseID, enable, ready, setname, queueContext)
					if currentInQueue then
						match = not active or matchesStored(active, id)
					elseif set[i] then
						-- The slot specifies an explicit set item (e.g. Diamond Flask).
						-- If that explicit item is currently equipped, match is already true.
						-- Do not invalidate it just because a background queue has candidates.
					else
						match = not active or matchesStored(active, id)
					end
				elseif set[i] then
					match = false
				else
					local _, active = ItemRack.AutoQueueItemToEquip(i, 0, 0, false, setname, queueContext)
					match = not active
				end
			end

			if not match then
				if ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Equip) then
					ItemRack.Debug("Equip", "IsSetEquipped mismatch: set="..tostring(setname).." slot="..tostring(i).." expected="..tostring(set[i]).." equipped="..tostring(id).." queues="..tostring(ItemRackUser.EnableQueues))
				end
				return false
			end
		end

		return anyChecked
	end
end

function ItemRack.UnequipSet(setname, disableSound)
	-- Unequips a set. If 'parentSet' is found, it patches the stack.
	-- Otherwise, it restores the set's 'old' to 'ItemRackUser.CurrentSet' via '~Unequip'.
	if setname and ItemRackUser.Sets[setname] then
		if not ItemRack.IsEventEquipment and not ItemRack.IsDeferredEquipment
		and string.sub(setname,1,1)~="~" and ItemRack.CancelDeferredSetRequests then
			ItemRack.CancelDeferredSetRequests()
		end
		ItemRack.Debug("Equip", "UnequipSet called for:", setname, "- CurrentSet is:", ItemRackUser.CurrentSet)
		-- Manual toggle-off is just as authoritative as choosing a different set
		-- while an associated specialization cast is pending. Record it before a
		-- lock can defer the restore. Canonical automatic event removals use PopEvent
		-- and therefore never enter this legacy/manual path with false provenance.
		local pendingSpecSet = ItemRack.PendingSpecSet
		if pendingSpecSet and not ItemRack.IsEventEquipment and not ItemRack.IsDeferredEquipment
		and string.sub(setname,1,1) ~= "~" then
			pendingSpecSet.cancelledByManualUnequip = true
			pendingSpecSet.latestManualSet = nil
			if ItemRack.ReleaseEventSlotsForManualChange then
				ItemRack.ReleaseEventSlotsForManualChange(ItemRackUser.Sets[setname].equip)
			end
			ItemRack.Debug("Events", "Manual unequip superseded associated spec-set intent:", setname)
		end
		if ItemRack.ManualToggledSet == setname then
			ItemRack.ManualToggledSet = nil
		end
		if ItemRack.SetSwapping or ItemRack.AnythingLocked() then
			local blockReason = ItemRack.SetSwapping and ("SetSwapping("..tostring(ItemRack.SetSwapping)..")") or ItemRack.GetLockedReason()
			ItemRack.Debug("Equip", "UnequipSet deferred set:", setname, "- locked item:", blockReason)
			ItemRack.AddSetToSetsWaiting(setname,ItemRack.UnequipSet, disableSound)
			return
		end

		-- Stack Splicing Logic:
		-- Check if another set (e.g. "Zoomies") is currently holding this set (e.g. "Drank") as its 'oldset'.
		-- If so, we are unequipping a set that is "buried" in the stack (Drinking stopped while Mounted).
		-- We must splice it out: update parent's oldset, restore items, but DO NOT update CurrentSet.
		local parentSet = nil
		for sName, sData in pairs(ItemRackUser.Sets) do
			if not string.match(sName, "^~") and sData.oldset == setname and sName ~= setname then -- ensure not self-referential
				parentSet = sName
				break
			end
		end

		local old = ItemRackUser.Sets[setname].old
		local unequip = ItemRackUser.Sets["~Unequip"].equip
		for i in pairs(unequip) do
			unequip[i] = nil
		end
		if old then
			for i in pairs(old) do
				if type(i) == "number" then
					unequip[i] = old[i]
				end
			end
		end

		local shouldRestore = false
		local isPendingOrSwapping = false
		if ItemRack.SetSwapping == setname then
			isPendingOrSwapping = true
		elseif ItemRack.SetsWaiting then
			for _, q in ipairs(ItemRack.SetsWaiting) do
				if q[1] == setname then
					isPendingOrSwapping = true
					break
				end
			end
		end

		if ItemRackUser.CurrentSet == setname then
			ItemRack.Debug("Equip", "Top of stack normal unequip. shouldRestore = true")
			shouldRestore = true
			ItemRackUser.Sets["~Unequip"].oldset = ItemRackUser.Sets[setname].oldset
			ItemRackUser.Sets["~Unequip"].ShowHelm = nil
			ItemRackUser.Sets["~Unequip"].ShowCloak = nil
			if ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset] then
				ItemRackUser.Sets["~Unequip"].ShowHelm = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowHelm
				ItemRackUser.Sets["~Unequip"].ShowCloak = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowCloak
			end
		elseif isPendingOrSwapping then
			ItemRack.Debug("Equip", "Pending API locks detected for top stack. shouldRestore = true")
			shouldRestore = true
			ItemRackUser.Sets["~Unequip"].oldset = ItemRackUser.Sets[setname].oldset
			ItemRackUser.Sets["~Unequip"].ShowHelm = nil
			ItemRackUser.Sets["~Unequip"].ShowCloak = nil
			if ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset] then
				ItemRackUser.Sets["~Unequip"].ShowHelm = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowHelm
				ItemRackUser.Sets["~Unequip"].ShowCloak = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowCloak
			end
		elseif ItemRack.IsSetEquipped(setname) and (not ItemRackUser.CurrentSet or not ItemRackUser.Sets[ItemRackUser.CurrentSet] or not ItemRack.IsSetEquipped(ItemRackUser.CurrentSet)) then
			ItemRack.Debug("Equip", "Physical gear still matches set and CurrentSet drifted stale. shouldRestore = true")
			shouldRestore = true
			ItemRackUser.Sets["~Unequip"].oldset = ItemRackUser.Sets[setname].oldset
			ItemRackUser.Sets["~Unequip"].ShowHelm = nil
			ItemRackUser.Sets["~Unequip"].ShowCloak = nil
			if ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset] then
				ItemRackUser.Sets["~Unequip"].ShowHelm = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowHelm
				ItemRackUser.Sets["~Unequip"].ShowCloak = ItemRackUser.Sets[ItemRackUser.Sets["~Unequip"].oldset].ShowCloak
			end
		elseif parentSet then
			ItemRack.Debug("Equip", "parentSet found:", parentSet, "- Stack splicing.")
			ItemRackUser.Sets[parentSet].oldset = ItemRackUser.Sets[setname].oldset

			if ItemRackUser.EventStack then
				for _, eName in ipairs(ItemRackUser.EventStack) do
					if ItemRack.GetEventSet and ItemRack.GetEventSet(eName) == parentSet then
						shouldRestore = true
						break
					end
				end
			end
			ItemRack.Debug("Equip", "parentSet shouldRestore evaluated to:", shouldRestore)
			ItemRackUser.Sets["~Unequip"].oldset = nil
			ItemRackUser.Sets["~Unequip"].ShowHelm = nil
			ItemRackUser.Sets["~Unequip"].ShowCloak = nil
		end

		if shouldRestore then
			if ItemRack.DebugAll or (ItemRack.DebugTags and ItemRack.DebugTags.Equip) then
				local dbgStr = ""
				for k,v in pairs(ItemRackUser.Sets["~Unequip"].equip) do
					dbgStr = dbgStr .. tostring(k)..":"..tostring(v).." "
				end
				ItemRack.Debug("Equip", "DIAGNOSTIC - ~Unequip contains:", (dbgStr == "" and "EMPTY" or dbgStr))
				ItemRack.Debug("Equip", "Equipping ~Unequip to restore items.")
			end
			ItemRack.EquipSet("~Unequip", disableSound)
		else
			ItemRack.Debug("Equip", "shouldRestore is FALSE (CurrentSet doesn't match and not buried). Wiping .old data for setname:", setname)
			-- Restore was suppressed (manual override). Clean up stale old/oldset
			-- on the popped set so it doesn't linger in SavedVariables.
			if old then
				for k in pairs(old) do
					old[k] = nil
				end
			end
			ItemRackUser.Sets[setname].oldset = nil
		end
	end
end

function ItemRack.ToggleSet(setname,exact,disableSound,isSecureKeybind)
	if not setname then return end

	-- In-combat manual toggle handler:
	-- If this set has pending items in CombatQueue, the second toggle click
	-- cleanly cancels the queued combat swap (replicating legacy combat-queue toggling).
	if (InCombatLockdown and InCombatLockdown()) or (ItemRack.IsPlayerReallyDead and ItemRack.IsPlayerReallyDead()) then
		if ItemRack.IsSetPendingInCombatQueue and ItemRack.IsSetPendingInCombatQueue(setname) then
			ItemRack.CancelCombatQueueSet(setname)
			return
		elseif ItemRack.CombatSet and ItemRack.CombatSet ~= setname and ItemRack.CombatSet ~= "~Unequip" then
			-- Overriding an existing queued combat set with a new manual set choice
			ItemRack.CancelCombatQueueSet(ItemRack.CombatSet)
		end
	end

	-- When manually toggling, purge any pending automatic sets waiting behind locks
	if ItemRack.PurgeAutomaticSetsWaiting then
		ItemRack.PurgeAutomaticSetsWaiting()
	end
	if ItemRack.CancelPendingQueueEquipSet and ItemRack.PendingQueueEquipSet and ItemRack.PendingQueueEquipSet.isAutomatic then
		ItemRack.CancelPendingQueueEquipSet(ItemRack.PendingQueueEquipSet, "manual_toggle_precedence")
	end

	local currentSet = ItemRackUser and ItemRackUser.CurrentSet
	local otherSetActive = currentSet and currentSet ~= setname
		and ItemRackUser.Sets and ItemRackUser.Sets[currentSet]
		and ItemRack.IsSetEquipped(currentSet,exact)
	if otherSetActive and ItemRackUser.Sets then
		for sName, sData in pairs(ItemRackUser.Sets) do
			if not string.match(sName, "^~") and sData.oldset == setname and sName ~= setname then
				otherSetActive = false
				break
			end
		end
	end
	local set = ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[setname]
	local isEquipped = ItemRack.IsSetEquipped(setname,exact)
	if not otherSetActive and currentSet == setname and (isEquipped or (set and set.old)) then
		ItemRack.ManualToggledSet = nil
		ItemRack.UnequipSet(setname,disableSound)
	else
		ItemRack.ManualToggledSet = setname
		if ItemRack.ReleaseEventSlotsForManualChange and set and set.equip then
			ItemRack.ReleaseEventSlotsForManualChange(set.equip)
		end
		ItemRack.EquipSet(setname,disableSound,isSecureKeybind)
	end
end

function ItemRack.IsSetPendingInCombatQueue(setname)
	if not setname or not ItemRackUser or not ItemRackUser.Sets or not ItemRackUser.Sets[setname] then
		return false
	end
	if ItemRack.CombatQueueSetOwner then
		for slot,owner in pairs(ItemRack.CombatQueueSetOwner) do
			if owner==setname and ItemRack.CombatQueue and ItemRack.CombatQueue[slot]~=nil then return true end
		end
		return false
	end
	if ItemRack.CombatSet == setname then
		return true
	end
	local set = ItemRackUser.Sets[setname]
	if not set.equip then return false end
	local foundPending = false
	for slot, targetID in pairs(set.equip) do
		if type(slot) == "number" and targetID and targetID ~= 0 then
			local queued = ItemRack.CombatQueue and ItemRack.CombatQueue[slot]
			if queued then
				if ItemRack.MatchesStoredItemID(targetID, queued) then
					foundPending = true
				else
					return false
				end
			end
		end
	end
	return foundPending
end

function ItemRack.CancelCombatQueueSet(setname)
	if not setname or not ItemRackUser or not ItemRackUser.Sets or not ItemRackUser.Sets[setname] then
		return
	end
	local set = ItemRackUser.Sets[setname]
	if ItemRack.CombatQueueSetOwner then
		for slot,owner in pairs(ItemRack.CombatQueueSetOwner) do
			if owner==setname then ItemRack.RemoveFromCombatQueue(slot) end
		end
	elseif set.equip then
		for slot, targetID in pairs(set.equip) do
		if type(slot) == "number" and targetID and targetID ~= 0 then
			local queued = ItemRack.CombatQueue and ItemRack.CombatQueue[slot]
			if queued and ItemRack.MatchesStoredItemID(targetID, queued) then
				ItemRack.RemoveFromCombatQueue(slot)
			end
		end
		end
	end
	if ItemRack.CombatSet == setname then
		ItemRack.CombatSet = nil
	end
	if set.old and not ItemRack.IsSetEquipped(setname) then
		for i in pairs(set.old) do
			set.old[i] = nil
		end
	end
	if ItemRack.UpdateCombatQueue then
		ItemRack.UpdateCombatQueue()
	end
	if ItemRack.Print then ItemRack.Print("Cancelled queued combat swap for \""..tostring(setname).."\".") end
end

function ItemRack.PurgeAutomaticSetsWaiting()
	if not ItemRack.SetsWaiting then return end
	local i = 1
	while i <= #ItemRack.SetsWaiting do
		local queued = ItemRack.SetsWaiting[i]
		local isAutomatic = queued and (queued[5] or queued[6])
		if isAutomatic then
			table.remove(ItemRack.SetsWaiting, i)
		else
			i = i + 1
		end
	end
end

const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

const transactionSource = fs.readFileSync('ItemRack/ItemRackTransaction.lua', 'utf8');
const equipSource = fs.readFileSync('ItemRack/ItemRackEquip.lua', 'utf8');

function runCase(name, setup, assertions) {
  runLua(`${setup}\n${transactionSource}\n${assertions}`, `transaction-engine:${name}`);
}

const common = String.raw`
local now = 0
local timers = {}
local clearCursorCalls = 0

function GetTime() return now end
C_Timer = {
  After = function(delay, callback)
    table.insert(timers, { due = now + delay, callback = callback })
  end,
}
function RunTimers(limit)
  local runs = 0
  while #timers > 0 do
    table.sort(timers, function(a, b) return a.due < b.due end)
    local timer = table.remove(timers, 1)
    now = timer.due
    timer.callback()
    runs = runs + 1
    assert(runs < (limit or 200), "timer loop did not settle")
  end
end

INVSLOT_AMMO, INVSLOT_RANGED = 0, 18
C_Container = nil
ItemRackSettings = { DisableSwapSound = "OFF" }
ItemRack = {
  Debug = function() end,
  SameExactID = function(a, b) return a == b end,
  MatchesStoredItemID = function(a, b) return a == b end,
  MuteSwapSounds = function() end,
}
function SpellIsTargeting() return false end
function IsInventoryItemLocked() return false end
function GetContainerItemInfo() return nil, nil, false end
function ClearCursor() clearCursorCalls = clearCursorCalls + 1; cursor = nil end
`;

runCase(
  'item-scoped swap audio and accepted/rejected destination observation',
  `${common}
local bags = { [0] = { [1] = 9001 } }
local inventory = { [13] = 8001 }
cursor = nil
local rejectDestination = false
local muteCalls = 0
local locked = true
ItemRackSettings.DisableSwapSound = "ON"
function IsInventoryItemLocked() return locked end
function ItemRack.MuteSwapSounds(source, destination)
  assert(source == 9001 and destination == 8001, "mute must receive exact item identities")
  muteCalls = muteCalls + 1
  if rejectDestination then error("audio backend failed") end
end
function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function PickupContainerItem(bag, slot)
  assert(muteCalls == (rejectDestination and 2 or 1), "sound window must start before the first pickup")
  local held = cursor
  cursor = bags[bag][slot]
  bags[bag][slot] = held
end
function PickupInventoryItem(slot)
  if rejectDestination and cursor ~= nil then return end
  local held = cursor
  cursor = inventory[slot]
  inventory[slot] = held
end
`,
  String.raw`
local completed, failed = 0, 0
local result, accepted = ItemRack.StartEquipmentTransaction({
  origin = "manual_popup",
  steps = { ItemRack.NewEquipmentMove(0, 1, 13, nil) },
  onComplete = function() completed = completed + 1 end,
  onFailure = function() failed = failed + 1 end,
})
assert(result == "submitted", "accepted move must first be submitted")
assert(ItemRack.ActiveEquipmentTransaction == accepted, "submitted move must remain observable")
assert(completed == 0, "submission must not synchronously report completion")
assert(muteCalls == 0, "a locked step must not start its mute window")
locked = false
RunTimers()
assert(muteCalls == 1, "the deferred step must start one item-scoped window")
assert(accepted.status == "complete" and completed == 1 and failed == 0, "observed destination must complete once")
assert(inventory[13] == 9001 and bags[0][1] == 8001 and cursor == nil, "accepted swap must exchange exact endpoints")

bags[0][1], inventory[13], rejectDestination = 9001, 8001, true
local rejectedResult, rejected = ItemRack.StartEquipmentTransaction({
  origin = "manual_popup",
  steps = { ItemRack.NewEquipmentMove(0, 1, 13, nil) },
  onComplete = function() completed = completed + 1 end,
  onFailure = function() failed = failed + 1 end,
})
assert(rejectedResult == "submitted", "a no-op API call is still only a submission")
RunTimers()
assert(muteCalls == 2, "the rejected move still reached its item-scoped audio call")
assert(rejected.status == "failed", "unchanged endpoints must be rejected, never completed")
assert(rejected.reason == "destination_rejected", "rejection must retain a precise terminal reason")
assert(bags[0][1] == 9001 and inventory[13] == 8001, "rejected move must restore its source and preserve destination")
assert(completed == 1 and failed == 1, "each request must finalize exactly once")
assert(clearCursorCalls == 0, "normal accepted/rejected swaps must not need ClearCursor")
`
);

runCase(
  'two-hand second-step rejection rolls back offhand',
  `${common}
local bags = { [0] = { [1] = 9001, [2] = nil } }
local inventory = { [16] = 8001, [17] = 7001 }
cursor = nil
function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function PickupContainerItem(bag, slot)
  local held = cursor
  cursor = bags[bag][slot]
  bags[bag][slot] = held
end
function PickupInventoryItem(slot)
  if slot == 16 and cursor == 9001 then return end
  local held = cursor
  cursor = inventory[slot]
  inventory[slot] = held
end
`,
  String.raw`
local requestResult, request = ItemRack.StartEquipmentTransaction({
  origin = "manual_popup",
  steps = {
    ItemRack.NewEquipmentMove(17, nil, 0, 2),
    ItemRack.NewEquipmentMove(0, 1, 16, nil),
  },
})
assert(requestResult == "submitted", "two-hand request must submit its first step")
RunTimers()
assert(request.status == "failed_rolled_back", "a rejected second step must explicitly roll back confirmed work")
assert(request.reason == "destination_rejected", "rollback must preserve the initiating failure")
assert(inventory[16] == 8001 and inventory[17] == 7001, "rollback must restore both original weapon slots")
assert(bags[0][1] == 9001 and bags[0][2] == nil and cursor == nil, "rollback must restore both bag sources and cursor")
assert(ItemRack.ActiveEquipmentTransaction == nil, "rolled-back request must leave no active transaction")
`
);

runCase(
  'preexisting cursor is never consumed or cleared',
  `${common}
local bags = { [0] = { [1] = 9001 } }
local inventory = { [13] = 8001 }
cursor = 1234
function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function PickupContainerItem() error("must not submit with a user cursor") end
function PickupInventoryItem() error("must not submit with a user cursor") end
`,
  String.raw`
local result, request, reason = ItemRack.StartEquipmentTransaction({
  steps = { ItemRack.NewEquipmentMove(0, 1, 13, nil) },
})
assert(result == "blocked" and request == nil and reason == "cursor_occupied", "user cursor must block preflight")
assert(cursor == 1234 and clearCursorCalls == 0, "ItemRack must never clear a cursor it did not create")
assert(ItemRack.ActiveEquipmentTransaction == nil, "blocked preflight must create no transaction")
`
);

runCase(
  'multi-slot set commits only after observation and rolls back later failure',
  String.raw`
local now, timers = 0, {}
local bags = { [0] = { [1] = 9001, [2] = 9002, [3] = nil, [4] = nil } }
local inventory = { [13] = 8001, [14] = 8002 }
local cursor = nil
local rejectSlot14 = false
local prints = 0

INVSLOT_AMMO, INVSLOT_RANGED = 0, 18
C_Container = nil
ItemRackSettings = { DisableSwapSound = "OFF" }
ItemRackUser = {
  EnableQueues = "OFF",
  CurrentSet = "Base",
  Sets = {
    Base = { equip = { [13] = 8001, [14] = 8002 } },
    Test = { equip = { [13] = 9001, [14] = 9002 }, old = { [1] = 1234 }, oldset = "OriginalHistory" },
  },
}
ItemRack = {
  LockList = { [-2] = {}, [-1] = {}, [0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = {}, [6] = {}, [7] = {}, [8] = {}, [9] = {}, [10] = {}, [11] = {} },
  eqBackOfTheBusOffset = 100,
  Debug = function() end,
  Print = function() prints = prints + 1 end,
  SameExactID = function(a,b) return a == b end,
  MatchesStoredItemID = function(a,b) return a == b end,
  GetEnhancements = function() return 0,0,0,0,0 end,
  GetInfoByID = function(id) return "item"..tostring(id), nil, "INVTYPE_TRINKET" end,
  GetID = function(bag,slot)
    if slot then return bags[bag] and bags[bag][slot] or 0 end
    return inventory[bag] or 0
  end,
  ClearLockList = function()
    for _,list in pairs(ItemRack.LockList) do for key in pairs(list) do list[key] = nil end end
  end,
  FindItem = function(id,lock)
    for bag=0,0 do
      for slot=1,4 do
        if bags[bag][slot] == id and not ItemRack.LockList[bag][slot] then
          if lock then ItemRack.LockList[bag][slot] = 1 end
          return nil,bag,slot
        end
      end
    end
    for slot=0,19 do
      if inventory[slot] == id and not ItemRack.LockList[-2][slot] then
        if lock then ItemRack.LockList[-2][slot] = 1 end
        return slot
      end
    end
  end,
  ValidBag = function(bag) return bag == 0 end,
  IsPlayerReallyDead = function() return false end,
  MuteSwapSounds = function() end,
  ClearBurntQueueItems = function() end,
  UpdateCurrentSet = function() ItemRack.currentSetUpdates = (ItemRack.currentSetUpdates or 0) + 1 end,
  UpdateCombatQueue = function() end,
  AddToCombatQueue = function() error("no combat deferral expected") end,
}
function GetTime() return now end
C_Timer = {
  After = function(delay, callback) table.insert(timers, { due = now + delay, callback = callback }) end,
  NewTimer = function(delay, callback)
    local handle = { canceled = false }
    function handle:Cancel() self.canceled = true end
    table.insert(timers, { due = now + delay, callback = function() if not handle.canceled then callback() end end })
    return handle
  end,
}
function RunTimers()
  local count = 0
  while #timers > 0 do
    table.sort(timers, function(a,b) return a.due < b.due end)
    local timer = table.remove(timers,1)
    now = timer.due
    timer.callback()
    count = count + 1
    assert(count < 300, "set transaction timers failed to settle")
  end
end
function InCombatLockdown() return false end
function CursorHasItem() return cursor ~= nil end
function GetCursorInfo() if cursor then return "item" end end
function ClearCursor() cursor = nil end
function SpellIsTargeting() return false end
function IsInventoryItemLocked() return false end
function GetContainerNumSlots(bag) return bag == 0 and 4 or 0 end
function GetContainerItemInfo() return nil,nil,false end
function GetContainerItemLink(bag,slot) return bags[bag] and bags[bag][slot] end
function GetInventoryItemID(_,slot) return inventory[slot] end
function GetInventoryItemLink(_,slot) return inventory[slot] end
function GetItemInfo() return nil,nil,nil,nil,nil,nil,"Trinkets" end
function PickupContainerItem(bag,slot)
  local held = cursor; cursor = bags[bag][slot]; bags[bag][slot] = held
end
function PickupInventoryItem(slot)
  if rejectSlot14 and slot == 14 and cursor == 9002 then return end
  local held = cursor; cursor = inventory[slot]; inventory[slot] = held
end
function ShowHelm() end
function ShowCloak() end
`,
  `${equipSource}
local initialResult = ItemRack.EquipSet("Test")
assert(ItemRackUser.CurrentSet == "Base", "set submission must not synchronously commit CurrentSet")
assert(ItemRack.ActiveEquipmentTransaction ~= nil and ItemRack.SetSwapping == "Test", "first set step must remain observable")
RunTimers()
assert(ItemRackUser.CurrentSet == "Test", "set must commit only after every destination was observed")
assert(inventory[13] == 9001 and inventory[14] == 9002, "both requested set items must be equipped")
assert(bags[0][1] == 8001 and bags[0][2] == 8002 and cursor == nil, "both displaced items must return to exact sources")
assert(ItemRackUser.Sets.Test.old[13] == 8001 and ItemRackUser.Sets.Test.old[14] == 8002, "successful set must retain pre-transaction history")

-- Reset the world and prove a later rejected step rolls the earlier confirmed
-- step back before metadata is finalized.
bags[0][1], bags[0][2], inventory[13], inventory[14] = 9001,9002,8001,8002
ItemRackUser.CurrentSet = "Base"
ItemRackUser.Sets.Test.old = { [1] = 1234 }
ItemRackUser.Sets.Test.oldset = "OriginalHistory"
rejectSlot14 = true
prints = 0
ItemRack.EquipSet("Test")
RunTimers()
assert(ItemRackUser.CurrentSet == "Base", "failed multi-slot set must leave CurrentSet unchanged")
assert(inventory[13] == 8001 and inventory[14] == 8002, "later failure must roll back earlier confirmed set moves")
assert(bags[0][1] == 9001 and bags[0][2] == 9002 and cursor == nil, "set rollback must restore exact bag endpoints")
assert(ItemRackUser.Sets.Test.old[1] == 1234 and ItemRackUser.Sets.Test.old[13] == nil, "failed set must restore its prior history snapshot")
assert(ItemRackUser.Sets.Test.oldset == "OriginalHistory", "failed set must restore its prior oldset link")
assert(ItemRack.ActiveEquipmentTransaction == nil and ItemRack.SetSwapping == nil and ItemRack.SetSwapTimeout == nil, "failed set must leave no active transaction or watchdog")
assert(prints == 1, "failed set transaction must report exactly once")

-- curseforge-event-plan-resume-reentrant-completion
${extractFunction('ItemRack/ItemRackEvents.lua', 'ItemRack.EventFramePlanFinished')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.ScheduleAutomaticSwapResume')}
rejectSlot14 = false
prints = 0
local name = "~EventFrame:9"
ItemRackUser.Sets[name] = { equip = { [13] = 9001 } }
ItemRack.EventFramePlans = { [name] = { revision = 9, targets = { [13] = 9001 }, restoreSetName = "Base" } }
ItemRack.EventFramePlanActive = name
ItemRack.EnsureEventFrameState = function() return { revision = 9 } end
ItemRack.RefreshEventStackProjection = function() end
ItemRack.IsAutomaticSwapBlocked = function() return false end
ItemRack.RunAllEvents = function() end
ItemRack.IsEventEquipment = true
ItemRack.EquipSet(name)
ItemRack.IsEventEquipment = nil
assert(ItemRack.SetSwapping == name and ItemRack.ActiveEquipmentTransaction)
-- Fire the live automatic resume callback before the ordinary transaction poll.
local resume
local newTimer = C_Timer.NewTimer
C_Timer.NewTimer = function(_, callback) resume = callback; return { Cancel = function() end } end
ItemRack.ScheduleAutomaticSwapResume("world transition", 0.05)
C_Timer.NewTimer = newTimer
resume()
RunTimers()
assert(inventory[13] == 9001 and not ItemRack.EventFramePlanActive and not ItemRackUser.Sets[name])
assert(not ItemRack.SetSwapping and not ItemRack.ActiveEquipmentTransaction and not ItemRack.SetSwapTimeout)
assert(ItemRackUser.CurrentSet == "Base" and prints == 0, "completed event must not report a missing set")
`
);

// Issue #29 audit: an inventory-origin move must not silently adopt the new
// occupant of a location changed by an earlier planned move.
runCase('issue-29-rejects-stale-expected-source-before-pickup', `${common}
cursor=nil
function CursorHasItem() return cursor~=nil end
function SpellIsTargeting() return false end
local pickups=0
function ItemRack.GetID(bag,slot)
  if slot then return 9001 end
  return bag==16 and 8001 or 8002
end
function PickupContainerItem() pickups=pickups+1 end
function PickupInventoryItem() pickups=pickups+1 end
`, `
local first=ItemRack.NewEquipmentMove(0,1,16,nil)
local stale=ItemRack.NewEquipmentMove(16,nil,17,nil)
stale.expectedSource=8001
local failures=0
local status,request,reason=ItemRack.StartEquipmentTransaction({steps={first,stale},onFailure=function() failures=failures+1 end})
assert(status=="failed" and reason=="source_changed_2","virtual preflight must reject an inventory source identity changed by a prior step")
assert(pickups==0 and cursor==nil,"invalid dependent plans must perform no pickup")
assert(request.finished and failures==1 and ItemRack.ActiveEquipmentTransaction==nil,"preflight rejection must terminate once without transaction residue")
`);

runCase(
  'ranged weapon and ammo engine co-dependency prevents destination_rejected across transaction frames (Issue 37 regression)',
  `${common}
local bags = { [0] = { [1] = 18042, [2] = 21459 } } -- bag 0 slot 1: Arrows (18042), slot 2: Crossbow (21459)
local inventory = { [0] = 15997, [18] = 23557 } -- slot 0: Bullets (15997), slot 18: Gun (23557)
cursor = nil
local pickupCalls = {}

function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function PickupContainerItem(bag, slot)
  table.insert(pickupCalls, { kind = "bag", bag = bag, slot = slot, held = cursor })
  local held = cursor
  cursor = bags[bag][slot]
  bags[bag][slot] = held
end
function PickupInventoryItem(slot)
  table.insert(pickupCalls, { kind = "inv", slot = slot, held = cursor })
  -- WoW engine rule: equipping Crossbow (21459) into slot 18 while Bullets (15997) are in slot 0 REJECTS!
  if slot == 18 and cursor == 21459 and inventory[0] == 15997 then
    return -- engine destination_rejected! Cursor retains Crossbow!
  end
  local held = cursor
  cursor = inventory[slot]
  inventory[slot] = held
end
`,
  String.raw`
local stepAmmo = ItemRack.NewEquipmentMove(0, 1, 0, nil)
local stepRanged = ItemRack.NewEquipmentMove(0, 2, 18, nil)
local completed, failed = 0, 0

local status, request = ItemRack.StartEquipmentTransaction({
  steps = { stepAmmo, stepRanged },
  onComplete = function() completed = completed + 1 end,
  onFailure = function() failed = failed + 1 end,
})

assert(status == "submitted", "transaction must be submitted")
assert(request.steps[1].status == "submitted", "step 1 (Ammo) must be submitted in Frame 1")
assert(request.steps[2].status == "planned", "step 2 (Ranged) MUST remain planned and not submitted in Frame 1 due to engine co-dependency")

RunTimers()

assert(request.status == "complete", "transaction must complete successfully across frames")
assert(completed == 1 and failed == 0, "transaction must report completion exactly once without failure")
assert(inventory[0] == 18042, "slot 0 (Ammo) must be equipped with Arrows")
assert(inventory[18] == 21459, "slot 18 (Ranged) must be equipped with Crossbow")
assert(bags[0][1] == 15997, "displaced Bullets must be returned to bag 0 slot 1")
assert(bags[0][2] == 23557, "displaced Gun must be returned to bag 0 slot 2")
assert(cursor == nil, "cursor must remain clear")
`
);

runCase(
  'asynchronous server latency and stack merging on slot 0 allows clean single-click ranged set swap (Rummelboxer99 Issue 37 hardened regression)',
  `${common}
local bags = { [0] = { [1] = 18042, [2] = 21459, [3] = 15997 } } -- displaced bullets may merge into slot 3
local inventory = { [0] = 15997, [18] = 23557 } -- slot 0: Bullets, slot 18: Gun
local lockedInv = {}
local lockedBags = {}
cursor = nil
local pendingAcks = {}

function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function GetCursorInfo()
  if cursor then return "item", cursor end
  return nil
end
function IsInventoryItemLocked(slot)
  return lockedInv[slot] == true
end
function GetContainerItemInfo(bag, slot)
  local key = tostring(bag) .. "," .. tostring(slot)
  return nil, nil, lockedBags[key] == true
end

function PickupContainerItem(bag, slot)
  local held = cursor
  local key = tostring(bag) .. "," .. tostring(slot)
  if not held then
    cursor = bags[bag][slot]
    -- Neither endpoint of this ammo move advertises a lock. Keep the old
    -- identity visible for >100ms so both unchanged observations really run.
    lockedBags[key] = not (bag == 0 and slot == 1)
  else
    cursor = nil
    -- Ammo (slot 1) can stack-merge in bags, changing its representation:
    local returnedItem = held
    if bag == 0 and slot == 1 then
      returnedItem = 0 -- displaced bullets merged into the existing slot 3 stack
    end
    table.insert(pendingAcks, { due = now + 0.18, apply = function()
      lockedBags[key] = false
      bags[bag][slot] = returnedItem
    end })
  end
end

function PickupInventoryItem(slot)
  if slot == 18 and cursor == 21459 and inventory[0] == 15997 then
    return -- engine destination_rejected! Cursor retains Crossbow!
  end
  if slot == 0 then
    -- Real WoW Classic engine quirk: slot 0 (ammo) does NOT trigger IsInventoryItemLocked!
    local held = cursor
    cursor = inventory[slot]
    table.insert(pendingAcks, { due = now + 0.18, apply = function()
      inventory[slot] = held
    end })
    return
  end
  if slot == 18 then
    -- Normal equipment slots lock until server ACK
    local held = cursor
    cursor = inventory[slot]
    lockedInv[slot] = true
    table.insert(pendingAcks, { due = now + 0.08, apply = function()
      lockedInv[slot] = false
      inventory[slot] = held
    end })
    return
  end
  local held = cursor
  cursor = inventory[slot]
  inventory[slot] = held
end

function RunAsyncTimers(limit)
  local runs = 0
  while (#timers > 0 or #pendingAcks > 0) and runs < (limit or 100) do
    runs = runs + 1
    table.sort(timers, function(a, b) return a.due < b.due end)
    table.sort(pendingAcks, function(a, b) return a.due < b.due end)
    local nextTimerDue = timers[1] and timers[1].due or 999999
    local nextAckDue = pendingAcks[1] and pendingAcks[1].due or 999999
    if nextAckDue <= nextTimerDue and nextAckDue < 999999 then
      local ack = table.remove(pendingAcks, 1)
      now = ack.due
      ack.apply()
      ItemRack.ReconcileEquipmentTransaction("UNIT_INVENTORY_CHANGED")
    elseif nextTimerDue < 999999 then
      local t = table.remove(timers, 1)
      now = t.due
      t.callback()
    end
  end
end
`,
  String.raw`
local stepAmmo = ItemRack.NewEquipmentMove(0, 1, 0, nil)
local stepRanged = ItemRack.NewEquipmentMove(0, 2, 18, nil)
local completed, failed = 0, 0

local status, request = ItemRack.StartEquipmentTransaction({
  steps = { stepAmmo, stepRanged },
  onComplete = function() completed = completed + 1 end,
  onFailure = function() failed = failed + 1 end,
})

local survivedUnlockedWindow=false
C_Timer.After(0.12,function()
  assert(ItemRack.ActiveEquipmentTransaction==request and request.steps[1].status=='submitted',
    'issue-37-unlocked-ammo-ack-window: ammo must survive two unchanged samples before the server ACK')
  assert(request.steps[2].status=='planned','dependent ranged pickup must wait for confirmed ammo')
  survivedUnlockedWindow=true
end)
RunAsyncTimers()

assert(request.status == "complete", "transaction must complete successfully across asynchronous network frames")
assert(completed == 1 and failed == 0, "transaction must report completion exactly once without failure")
assert(inventory[0] == 18042, "slot 0 (Ammo) must be equipped with Arrows")
assert(inventory[18] == 21459, "slot 18 (Ranged) must be equipped with Crossbow")
assert(survivedUnlockedWindow and bags[0][1]==0 and bags[0][3]==15997,
  'ack-window coverage must include a real stack merge rather than changing the ammo base identity')
assert(ItemRack.ActiveEquipmentTransaction==nil,'successful ammo swap must release transaction ownership')
assert(cursor == nil, "cursor must remain clear")
`
);

console.log('[TRANSACTION ENGINE LUA] 35 production-Lua assertions passed.');


// Reported by CurseForge user yzbelta: a set containing an unbound Bind on Equip
// item failed with api_error and no explanation. The failure path must name
// the Bind on Equip items, and must ignore soulbound and absent items.
{
  const equipSource = 'ItemRack/ItemRackEquip.lua';
  runLua(String.raw`
ITEM_BIND_ON_EQUIP = "Binds when equipped"
ITEM_SOULBOUND = "Soulbound"
local bagTexts = {}
local bagBound = {}
ItemRackTooltip = { SetBagItem = function(self,bag,slot) self.current = bag..":"..slot end }
_G = _G or {}
ItemRackTooltipTextLeft2 = { GetText = function() return bagTexts[ItemRackTooltip.current] end }
ItemRackTooltipTextLeft3 = { GetText = function() return nil end }
ItemRackTooltipTextLeft4 = { GetText = function() return nil end }
ItemRackTooltipTextLeft5 = { GetText = function() return nil end }
ItemRack = {
  IsSoulbound = function(bag,slot) return bagBound[bag..":"..slot] and 1 or nil end,
  FindItemInBags = function(id)
    local positions = { ["111"]={0,1}, ["222"]={0,2}, ["333"]={0,3} }
    local base = tostring(id):match("^(%d+)")
    local p = positions[base]
    if p then return p[1], p[2] end
    return nil, nil
  end,
}
GetItemInfo = function(id) return "Item "..tostring(id) end
ItemRackUser = { Sets = {} }

${extractFunction(equipSource, 'ItemRack.IsBindOnEquipBagItem')}
${extractFunction(equipSource, 'ItemRack.GetBindOnEquipSetItems')}

bagTexts["0:1"] = ITEM_BIND_ON_EQUIP   -- unbound BoE: must be reported
bagTexts["0:2"] = ITEM_BIND_ON_EQUIP   -- soulbound: must not be reported
bagBound["0:2"] = true
bagTexts["0:3"] = "Plain"              -- unbound non-BoE: must not be reported

ItemRackUser.Sets.Mixed = { equip = { [13]="111", [14]="222", [15]="333", [16]=0 } }
ItemRackUser.Sets.Clean = { equip = { [13]="333" } }
local boe = ItemRack.GetBindOnEquipSetItems("Mixed")
assert(#boe == 1 and boe[1] == "Item 111",
  'boe-set-swap-alert: only unbound Bind on Equip items may be named')
assert(#ItemRack.GetBindOnEquipSetItems("Clean") == 0,
  'boe-set-swap-alert: sets without Bind on Equip items must print nothing extra')
assert(#ItemRack.GetBindOnEquipSetItems("Missing") == 0,
  'boe-set-swap-alert: unknown sets must be safe')
print('[BIND ON EQUIP ALERT LUA] Unbound Bind on Equip items are named; soulbound, plain and absent items are ignored.')
`, 'boe-set-swap-alert');
}

// Diagnostic guard: a client pickup error must survive into the last-failure
// record (for /itemrack dump) instead of collapsing into the generic api_error.
runCase(
  'client pickup error text is retained for dump diagnostics',
  `${common}
local bags = { [0] = { [1] = 9001 } }
local inventory = { [13] = 8001 }
cursor = nil
function ItemRack.GetID(bag, slot)
  if slot then return bags[bag] and bags[bag][slot] or 0 end
  return inventory[bag] or 0
end
function CursorHasItem() return cursor ~= nil end
function PickupContainerItem(bag, slot) error("Invalid item location (test pickup)") end
function PickupInventoryItem(slot) error("Invalid item location (test pickup)") end
`,
  String.raw`
local result, request = ItemRack.StartEquipmentTransaction({
  origin = "manual_popup",
  steps = { ItemRack.NewEquipmentMove(0, 1, 13, nil) },
})
RunTimers()
local failure = ItemRack.LastTransactionFailure
assert(failure ~= nil, "a failed submission must record a last-failure entry")
assert(failure.reason == "api_error", "the generic reason must remain api_error")
assert(string.find(failure.submitError or "", "Invalid item location", 1, true),
  "the raw client error text must be retained for the dump")
assert(failure.from and failure.from.bag == 0 and failure.from.slot == 1,
  "the failing source location must be recorded")
`
);

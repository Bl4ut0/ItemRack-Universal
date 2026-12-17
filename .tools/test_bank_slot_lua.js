const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression: "That item doesn't go in that container" on right-click set transfer to bank.
// Report (Forever 1.60.1, build 71139): the bank's first slot held an item, but
// GetContainerItemLink returned nil for it (item data not loaded), so FindBankSpace
// treated it as free and sent the Fishing Pole onto it. Occupancy must come from the
// item ID, which is reported for occupied slots without needing the item data.
const file = 'ItemRack/ItemRack.lua';
const functions = [
  'ItemRack.BagSlotIsEmpty',
  'ItemRack.ValidBag',
  'ItemRack.FindBankSpace',
  'ItemRack.FindSpace',
].map((name) => extractFunction(file, name)).join('\n');

runLua(String.raw`
unpack = unpack or table.unpack
ItemRack = {}
ItemRack.BankOpen = 1
ItemRack.BankSlots = { -1, 5 }
ItemRack.LockList = { [-1] = {}, [5] = {}, [4] = {}, [3] = {}, [2] = {}, [1] = {}, [0] = {} }

-- Bag 5 has no slots so bag -1 is the only bank candidate; pairs() order is not relied on.
local slots = { [-1] = 4, [5] = 0, [4] = 2, [0] = 0 }
local occupiedIDs = { [-1] = { [1] = 123 }, [4] = { [1] = 6256 } }
GetContainerNumSlots = function(b) return slots[b] or 0 end
GetContainerNumFreeSlots = function(b) return 1, 0 end
-- Occupied slots report an item ID, but their item link is not loaded yet (nil).
GetContainerItemID = function(b, s) local o = occupiedIDs[b]; return o and o[s] end
GetContainerItemLink = function(b, s) return nil end

${functions}

-- 0. Bank bags are tried before the main container (-1), which refused a Fishing Pole on
-- Forever while bank bag 6 accepted it. Bag 6 has a free slot here, so it must be chosen.
ItemRack.BankSlots = { -1, 5, 6 }
ItemRack.LockList[6] = {}
slots[6] = 2
local b0, s0 = ItemRack.FindBankSpace()
assert(b0 == 6 and s0 == 1, "a free bank bag slot must be chosen before the main bank container (got " .. tostring(b0) .. "," .. tostring(s0) .. ")")
slots[6] = 0
ItemRack.BankSlots = { -1, 5 }
ItemRack.LockList[-1] = {}
ItemRack.LockList[5] = {}
-- 1. The occupied, unloaded bank slot 1 is skipped; slot 2 is the first real free slot.
local b, s = ItemRack.FindBankSpace()
assert(b == -1 and s == 2, "bank deposit must skip an occupied slot whose link is not loaded (got " .. tostring(b) .. "," .. tostring(s) .. ")")

-- 2. Bag-side search has the same rule: bag 4 slot 1 is occupied, so slot 2 is chosen.
local fb, fs = ItemRack.FindSpace()
assert(fb == 4 and fs == 2, "bag search must skip an occupied slot whose link is not loaded (got " .. tostring(fb) .. "," .. tostring(fs) .. ")")

-- 3. An empty slot (no item ID, no link) is still accepted.
occupiedIDs[-1] = {}
ItemRack.LockList[-1] = {}
b, s = ItemRack.FindBankSpace()
assert(b == -1 and s == 1, "an empty bank slot must still be used")
`, 'bank-deposit-occupied-unloaded-slot');

console.log('test_bank_slot_lua: all checks passed');

// Regression: Forever (TOC 16001) is inside the Classic TOC range. Its bank is retail-style
// character bank tabs, with tab 6 as the main bank, so it must not get the Classic list.
const resolveBankSlots = extractFunction(file, 'ItemRack.ResolveBankSlots');
runLua(String.raw`
ItemRack = {}
local mode = "forever"
function ItemRack.IsForever() return mode == "forever" end
function ItemRack.IsClassic() return mode == "forever" or mode == "classic" end
function ItemRack.IsBCC() return mode == "bcc" end
function ItemRack.IsWrath() return false end
function ItemRack.IsCata() return false end
${resolveBankSlots}
local function has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

local f = ItemRack.ResolveBankSlots()
assert(has(f, 6) and not has(f, -1), "Forever must use bank tabs (6 included, -1 excluded)")

mode = "classic"
local c = ItemRack.ResolveBankSlots()
assert(has(c, -1) and has(c, 5), "Classic must keep container -1 and bank bags")
`, 'bank-slots-by-client');
console.log('test_bank_slot_lua: client bank lists passed');

const reservationFunctions = [
  'ItemRack.ResolveBankSlots',
  'InitializeLockList',
  'ItemRack.FindItem',
  'ItemRack.FindInBank',
  'ItemRack.ClearLockList',
].map((name) => extractFunction(file, name)).join('\n');
const preflight = extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.PreflightSetSwap');

runLua(String.raw`
ItemRack = { BankOpen = 1, LockList = {}, KnownItems = {} }
ItemRackUser = { Sets = { Raid = { equip = { [13] = "226986:variant" } } } }
function ItemRack.IsForever() return true end
function ItemRack.UpdateIRString(id) return id end
function ItemRack.HasRuneID() return false end
function ItemRack.ValidBag(bag) return bag == 13 or bag == 14 end
function ItemRack.GetID(bag, slot)
    if (bag == 13 and slot == 5) or (bag == 14 and slot == 1) then return "226986:variant" end
    return 0
end
function ItemRack.MatchesStoredItemFields(expected, actual) return expected == actual end
ItemRack.MatchesStoredItemID = ItemRack.MatchesStoredItemFields
ItemRack.SameID = ItemRack.MatchesStoredItemFields
function GetContainerNumSlots(bag) return bag == 13 and 5 or (bag == 14 and 1 or 0) end
mod = math.fmod

${reservationFunctions}
${preflight}

ItemRack.BankSlots = ItemRack.ResolveBankSlots()
InitializeLockList()
local swap, reason, missing = ItemRack.PreflightSetSwap("Raid")
assert(swap[13] == "226986:variant" and not reason and #missing == 0,
    "set preflight must find the exact item in Forever bank container 13")

ItemRack.KnownItems["226986:variant"] = 1305
local _, bag, slot = ItemRack.FindItem("226986:variant", 1, true)
assert(bag == 13 and slot == 5, "cached bank locations must be reservable")
bag, slot = ItemRack.FindInBank("226986:variant", 1, true)
assert(bag == 14 and slot == 1, "a second lookup must skip the reserved copy")
ItemRack.ClearLockList()
assert(not next(ItemRack.LockList[13]) and not next(ItemRack.LockList[14]),
    "clearing reservations must also clear the higher bank tabs")
`, 'forever-bank-tab-set-swap-reservations');

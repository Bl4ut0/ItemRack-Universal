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

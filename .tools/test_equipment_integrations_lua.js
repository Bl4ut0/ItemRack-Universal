const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

const integration = fs.readFileSync('ItemRack/ItemRackIntegrations.lua', 'utf8');
const slash = extractFunction('ItemRack/ItemRack.lua', 'ItemRack.SlashHandler');
runLua(String.raw`
ItemRackUser = { Sets = { ["Trial equip"] = { equip = { [1] = "42:3", [2] = 0 } } } }
local combat, locked, active = false, false, false
local worn = { [1] = "42:3", [2] = 0 }
local last, creates, ignored, expectedName = nil, 0, { [2] = true, [5] = true }, "Trial equip"
function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end
function GetInventoryItemID(_, slot) if slot == 1 then return 42 end end
ItemRack = {
  Print = function(message) last = message end,
  IsForever = function() return true end,
  GetID = function(slot) return worn[slot] end,
  MatchesStoredItemID = function(expected, live) return expected == live end,
  HasActiveEquipmentTransaction = function() return active end,
  AnythingLocked = function() return locked end,
}
${integration}
${slash}
local function command(input, expected)
  last = nil
  ItemRack.SlashHandler("integration " .. input)
  assert(last and last:find(expected, 1, true), tostring(last))
end

command("list", "unavailable")
C_EquipmentSet = {
  GetEquipmentSetIDs = function() return { 0 } end,
  GetEquipmentSetInfo = function(id) if id == 0 then return "Native", 123, 0, true end end,
  GetItemIDs = function() return { [1] = 42, [2] = 88, [3] = 77, [5] = 99 } end,
  GetItemLocations = function() return { [1] = 9, [2] = 0, [3] = 1, [4] = -1, [5] = -1 } end,
  IsSlotIgnoredForSave = function(slot) return ignored[slot] == true end,
  ClearIgnoredSlotsForSave = function() ignored = {} end,
  IgnoreSlotForSave = function(slot) ignored[slot] = true end,
  CreateEquipmentSet = function(name, icon)
    creates = creates + 1
    assert(name == expectedName and icon == "134400")
    assert(not ignored[1] and not ignored[2] and ignored[3] and ignored[19])
  end,
}
command("list", "0: Native (equipped)")
command("preview 0", "3 slots, 1 unavailable")
assert(ItemRackUser.Sets.Native == nil)
command("import 0", "Imported")
local imported = ItemRackUser.Sets.Native
assert(imported.icon == 123 and imported.equip[1] == "42" and imported.equip[2] == 0)
assert(imported.equip[3] == nil and imported.equip[4] == nil and imported.equip[5] == "99")
command("import 0", "already has")
assert(ItemRackUser.Sets.Native == imported)
print("equipment-manager-import-preview-and-slot-semantics")

ItemRackUser.Sets.native = ItemRackUser.Sets["Trial equip"]
command("export native", "already has")
combat = true
command("export Trial equip", "Wait for combat")
combat, locked = false, true
command("export Trial equip", "Wait for combat")
locked, active = false, true
command("export Trial equip", "Wait for combat")
active, worn[1] = false, "42:4"
command("export Trial equip", "exact slots")
worn[1] = 0
command("export Trial equip", "exact slots")
assert(creates == 0 and ignored[2] and ignored[5])
worn[1] = "42:3"
command("export Trial equip", "Export requested")
assert(creates == 1 and ignored[2] and ignored[5] and not ignored[3] and not ignored[19])
C_EquipmentSet.CreateEquipmentSet = function() error("native refusal") end
command("export Trial equip", "refused")
assert(ignored[2] and ignored[5] and not ignored[3])
print("equipment-manager-export-collision-combat-identity-and-cleanup")

command("trace on", "unavailable")
local current = 7
C_TransmogOutfitInfo = {
  GetActiveOutfitID = function() return current end,
  GetOutfitInfo = function(id) return {name = "Outfit " .. id} end,
}
local frame = {}
function CreateFrame() return frame end
function frame:RegisterEvent(event) self.event = event end
function frame:IsEventRegistered(event) return self.event == event end
function frame:UnregisterAllEvents() self.event = nil end
function frame:SetScript(_, callback) self.callback = callback end
command("outfit", "7 (Outfit 7)")
command("trace on", "7 (Outfit 7)")
assert(frame.event == "TRANSMOG_DISPLAYED_OUTFIT_CHANGED")
current = 8
frame.callback()
assert(last:find("8 (Outfit 8)", 1, true))
command("trace off", "trace off")
assert(frame.event == nil)
print("outfit-trace-reads-active-id-on-payload-free-event")

-- equipment-manager-forever-linked-sync
local mirror = ItemRackUser.Sets["Trial equip"]
mirror.Queues = { [1] = { { id = "42" } } }
local queues = mirror.Queues
local nativeID, nativeItem, nativeIcon, writes = nil, 42, 134400, 0
local function snapshotSaved(icon)
  writes = writes + 1
  nativeItem = tonumber(worn[1]:match("^%d+"))
  nativeIcon = tonumber(icon)
end
C_EquipmentSet.GetEquipmentSetIDs = function() return nativeID and {nativeID} or {} end
C_EquipmentSet.GetEquipmentSetInfo = function(id)
  if nativeID and id == nativeID then return "Trial equip", nativeIcon, nativeID, true end
end
C_EquipmentSet.GetEquipmentSetID = function() return nativeID end
C_EquipmentSet.GetItemIDs = function() return { [1] = nativeItem } end
C_EquipmentSet.GetItemLocations = function() return { [1] = 9, [2] = 0 } end
C_EquipmentSet.CreateEquipmentSet = function(_, icon) nativeID = 0; snapshotSaved(icon) end
C_EquipmentSet.SaveEquipmentSet = function(id, icon) assert(id == 0); snapshotSaved(icon) end
local saved, prompt, adopted
StaticPopupDialogs = {}
function StaticPopup_Show(_, title, _, data) prompt = data end
function ItemRack:RegisterExternalEventListener(_, callback) saved = callback end
function ItemRack:FireItemRackEvent(event, ...) saved(event, ...) end
ItemRack.EquipSet = function(name) adopted = name end
ItemRack.IsForever = function() return false end
ItemRack.InitEquipmentManagerSync()
ItemRack.IntegrationCommand("mirror Trial equip")
assert(not saved and not nativeID)
ItemRack.IsForever = function() return true end
ItemRack.InitEquipmentManagerSync()
command("mirror Trial equip", "mirror saved")
assert(mirror.EquipmentManagerLink.id == 0 and writes == 1)
mirror.equip[1], worn[1] = "43:3", "43:3"
ItemRack:FireItemRackEvent("ITEMRACK_SET_SAVED", "Trial equip")
assert(writes == 2 and nativeItem == 43 and mirror.EquipmentManagerLink.gear[1] == "43")
nativeItem = 44
frame.callback(frame, "EQUIPMENT_SETS_CHANGED")
assert(prompt and mirror.equip[1] == "43:3" and mirror.Queues == queues)
ItemRack:FireItemRackEvent("ITEMRACK_SET_SAVED", "Trial equip")
assert(writes == 2 and nativeItem == 44, "outgoing saves must not overwrite an unapproved native edit")
StaticPopupDialogs.ITEMRACK_EQUIPMENT_MANAGER_SYNC.OnAccept(nil, prompt)
assert(mirror.equip[1] == "44" and mirror.Queues == queues and not adopted and writes == 2)
prompt = nil
frame.callback(frame, "EQUIPMENT_SWAP_FINISHED", false, 0)
assert(not prompt and not adopted)
frame.callback(frame, "EQUIPMENT_SWAP_FINISHED", true, 0)
assert(prompt and not adopted)
StaticPopupDialogs.ITEMRACK_EQUIPMENT_MANAGER_SYNC.OnAccept(nil, prompt)
assert(adopted == "Trial equip" and mirror.Queues == queues and writes == 2)
command("unlink Trial equip", "sync disabled")
assert(not mirror.EquipmentManagerLink and mirror.SkipEquipmentManagerAutoLink)
print("equipment-manager-forever-linked-sync")

-- The Sets button dispatches an explicit action for the exact selected set.
ItemRackOpt = {}
ItemRackOptSetsName = { GetText = function() return "Trial equip" end }
ItemRackOpt.HasUnsavedSetChanges = function() return false end
local shown, enabled
ItemRackOptSetsEquipmentSync = {
  SetShown = function(_, value) shown = value end,
  SetEnabled = function(_, value) enabled = value end,
}
${extractFunction('ItemRackOptions/ItemRackOptions.lua', 'ItemRackOpt.UpdateEquipmentManagerButton')}
${extractFunction('ItemRackOptions/ItemRackOptions.lua', 'ItemRackOpt.OpenEquipmentManagerSync')}
ItemRack.IsForever = function() return false end
ItemRackOpt.UpdateEquipmentManagerButton("Trial equip")
assert(not shown and not enabled)
ItemRack.IsForever = function() return true end
ItemRackOpt.UpdateEquipmentManagerButton("missing")
assert(shown and not enabled)
ItemRackOpt.UpdateEquipmentManagerButton("Trial equip")
assert(shown and enabled)
ItemRackOpt.OpenEquipmentManagerSync()
assert(prompt == mirror and StaticPopupDialogs.ITEMRACK_MANAGE_EQUIPMENT_SYNC.button1 == "Link")
nativeID, worn[1] = nil, "44"
local save = StaticPopupDialogs.ITEMRACK_MANAGE_EQUIPMENT_SYNC.OnAccept
save(nil, {})
assert(not nativeID, "a stale popup must not act on another set")
save(nil, prompt)
assert(mirror.EquipmentManagerLink and not mirror.SkipEquipmentManagerAutoLink)
ItemRackOpt.OpenEquipmentManagerSync()
assert(StaticPopupDialogs.ITEMRACK_MANAGE_EQUIPMENT_SYNC.button1 == "Unlink")
StaticPopupDialogs.ITEMRACK_MANAGE_EQUIPMENT_SYNC.OnAccept(nil, prompt)
assert(not mirror.EquipmentManagerLink and nativeID == 0)
print("equipment-manager-sets-panel-link-and-unlink")

-- All-set opt-in uses the actual successful set completion callback.
${extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.EndSetSwap')}
ItemRack.Debug = function() end
ItemRack.ClearLockList = function() end
ItemRack.UpdateCombatQueue = function() end
ItemRack.UpdateCurrentSet = function() end
C_Timer = { After = function() end }
local auto = { equip = { [1] = "44", [2] = 0 } }
ItemRackUser.Sets["Trial equip"] = auto
nativeID = nil
ItemRack.EndSetSwap("Trial equip")
assert(not nativeID, "automatic linking is off by default")
ItemRackUser.AutoLinkEquipmentSets = "ON"
worn[1] = "45"
ItemRack.EndSetSwap("Trial equip")
assert(not nativeID, "partial completion must not export the wrong gear")
worn[1] = "44"
ItemRack.EndSetSwap("Trial equip")
assert(auto.EquipmentManagerLink and nativeID == 0)
local before = writes
ItemRack.EndSetSwap("Trial equip")
assert(writes == before, "an unchanged set must not rewrite the native copy")
auto.equip[1], worn[1] = "45", "44"
ItemRack:FireItemRackEvent("ITEMRACK_SET_SAVED", "Trial equip")
assert(writes == before, "defer a changed set until the target gear is worn")
worn[1] = "45"
ItemRack.EndSetSwap("Trial equip")
assert(writes == before + 1 and nativeItem == 45, "equipping applies the saved edit")
ItemRack.ManageEquipmentManagerLink("unlink", "Trial equip")
nativeID = nil
ItemRack.EndSetSwap("Trial equip")
assert(not nativeID, "unlink opts a set out of auto-linking")
print("equipment-manager-auto-links-after-set-completion")
`);

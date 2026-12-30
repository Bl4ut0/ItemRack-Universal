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
local listeners, prompt, adopted = {}
StaticPopupDialogs = {}
function StaticPopup_Show(_, title, _, data) prompt = data end
function ItemRack:RegisterExternalEventListener(event, callback) listeners[event] = callback end
function ItemRack:FireItemRackEvent(event, ...) if listeners[event] then listeners[event](event, ...) end end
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

ItemRackOpt = {}
ItemRackOptSetsName = { GetText = function() return "" end }
local shown, enabled
ItemRackOptSetsEquipmentSync = {
 SetShown=function(_,value) shown=value end, SetEnabled=function(_,value) enabled=value end,
}
local controls = {}
local function widget(name)
 return setmetatable({
  GetName=function() return name end,
  CreateFontString=function() return widget() end,
  SetText=function(self,value) self.text=value end,
  SetEnabled=function(self,value) self.enabled=value end,
  SetScript=function(self,event,fn) self[event]=fn end,
 }, {__index=function() return function() end end})
end
UISpecialFrames = {}
CreateFrame = function(kind, name)
 local object=widget(name)
 if kind=="Button" then table.insert(controls,object) end
 return object
end
${extractFunction('ItemRackOptions/ItemRackOptions.lua', 'ItemRackOpt.UpdateEquipmentManagerButton')}
${extractFunction('ItemRackOptions/ItemRackOptions.lua', 'ItemRackOpt.OpenEquipmentManagerSync')}
ItemRack.IsForever = function() return false end
ItemRackOpt.UpdateEquipmentManagerButton()
assert(not shown and not enabled)
ItemRack.IsForever = function() return true end
ItemRackOpt.UpdateEquipmentManagerButton()
assert(shown and enabled, "catalog opens without a selection")
local name=C_EquipmentSet.GetEquipmentSetInfo(0)
ItemRackUser.Sets[name]=nil
ItemRackOpt.OpenEquipmentManagerSync()
local function click(text, occurrence)
 occurrence = occurrence or 1
 for _,control in ipairs(controls) do
  if control.text==text then
   occurrence = occurrence - 1
   if occurrence == 0 then control:OnClick(); return end
  end
 end
 error("Missing catalog button: "..text)
end
click(name)
click("Link")
local imported=ItemRackUser.Sets[name]
assert(imported and imported.EquipmentManagerLink.id==0 and writes==2)
assert(imported.equip~=imported.EquipmentManagerLink.gear)
click(name,2)
click("Unlink")
assert(not imported.EquipmentManagerLink and nativeID==0)
print("equipment-manager-two-catalog-import-and-sync")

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

local asked, status
ItemRack.EquipSet = function(name) asked = name end
auto.equip[0] = 0
worn[1] = "44"
before = writes
local function transferStatus(message) status = message end
local result = ItemRack.TransferEquipmentManagerSet("Trial equip", true, transferStatus)
assert(result:find("Equipping", 1, true) and asked == "Trial equip" and writes == before,
  "mirror must request equip and wait for completion")
worn[1] = "45"
ItemRack.EndSetSwap("Trial equip")
assert(nativeID == 0 and auto.EquipmentManagerLink and writes == before+1 and status:find("mirror saved", 1, true),
  "mirror writes once after the target gear settles and ignores ammo slot 0")
ItemRack.ManageEquipmentManagerLink("unlink", "Trial equip")
before = writes
result = ItemRack.TransferEquipmentManagerSet("Trial equip", true, transferStatus)
assert(result:find("Linked the existing", 1, true) and auto.EquipmentManagerLink and writes == before,
  "same-name matching gear links without a native write")
ItemRack.ManageEquipmentManagerLink("unlink", "Trial equip")
nativeItem = 46
result = ItemRack.TransferEquipmentManagerSet("Trial equip", true, transferStatus)
assert(result:find("different gear", 1, true) and not auto.EquipmentManagerLink and writes == before)
local window = ItemRackOpt.EquipmentManagerWindow
nativeID = nil
window:OnUpdate(0.5)
for _,control in ipairs(controls) do
 assert(control.setKey ~= 0, "visible catalog must remove a deleted native row")
end
print("equipment-manager-transfer-after-equip-and-safe-existing-link")
-- equipment-manager-standard-without-mirror
local standard={equip={[1]=worn[1],[2]=0}}
C_EquipmentSet.GetEquipmentSetInfo=function(id) if id==nativeID then return "Standard",nativeIcon,id end end
ItemRackUser.Sets={Standard=standard}
ItemRackOptSetsName.GetText=function() return "Standard" end
local dirty=true
ItemRackOpt.HasUnsavedSetChanges=function() return dirty end
window:Refresh()
click("Standard")
local function enabledButton(text)
 for _,button in ipairs(controls) do
  if button.text==text then return button.enabled end
 end
 error("Missing transfer button: "..text)
end
assert(enabledButton("Add >") and enabledButton("Link") and enabledButton("Remove"))
assert(not enabledButton("Sync"))
before=writes
click("Add >")
assert(writes==before, "unsaved edits must not be transferred")
dirty=false
click("Add >")
assert(writes==before+1 and nativeID==0 and not standard.EquipmentManagerLink)
window:Refresh()
click("Standard",1)
click("Standard",2)
assert(enabledButton("Link") and not enabledButton("Add >") and not enabledButton("Remove"))
click("Link")
assert(standard.EquipmentManagerLink.id==0 and writes==before+1)
ItemRackOptSetsName.GetText=function() return "" end
click("Standard",2)
assert(enabledButton("Unlink") and enabledButton("Sync"))
-- Sync reconciles ItemRack edits to Blizzard even if Blizzard drifted
standard.equip[1]="47"
worn[1]="47"
nativeItem=99
click("Standard",1)
click("Sync")
assert(writes==before+2 and nativeItem==47 and standard.EquipmentManagerLink.gear[1]=="47",
  "explicit Sync pushes edited ItemRack set to Blizzard")
worn[1]="45"
click("Standard",2)
assert(enabledButton("Unlink"))
click("Unlink")
assert(not standard.EquipmentManagerLink and nativeID==0 and writes==before+2)
before=before+1
print("equipment-manager-standard-pair-link-and-unlink")
print("equipment-manager-standard-without-mirror")
-- Model the saved hunter's slot policy, with alternative native empty slots.
local priorIDs, priorLocations = C_EquipmentSet.GetItemIDs, C_EquipmentSet.GetItemLocations
standard.equip = {[0]="2515:0", [1]="4724:0", [16]="251533:0", [17]=0, [18]="6469:32"}
local nativeGear = {[1]=4724,[16]=251533,[18]=6469}
local locations = {[1]=9,[4]=0,[13]=0,[14]=0,[16]=9,[17]=1,[18]=9}
C_EquipmentSet.GetItemIDs=function() return nativeGear end
C_EquipmentSet.GetItemLocations=function() return locations end
local _, linked=ItemRack.TransferEquipmentManagerSet("Standard",true,transferStatus)
assert(linked and writes==before+1, "standard-empty-versus-ignored-link")
assert(standard.equip[17]==0 and standard.equip[4]==nil and standard.equip[0]=="2515:0")
assert(standard.EquipmentManagerLink.gear[4]==0 and standard.EquipmentManagerLink.gear[17]==nil)
ItemRack.SyncEquippedSetToEquipmentManager("Standard",true)
assert(writes==before+1, "unchanged policies must not trigger a mirror rewrite")
ItemRack.ManageEquipmentManagerLink("unlink","Standard")
locations[13]=9
nativeGear[13]=12345
command("importsync 0","slot 13")
assert(not standard.EquipmentManagerLink and last:find("12345") and last:find("ignored"))
nativeGear[13]=nil
result=ItemRack.TransferEquipmentManagerSet("Standard",true,transferStatus)
assert(not standard.EquipmentManagerLink and result:find("unavailable") and result:find("13"))
locations[13]=0
command("importsync 0","Linked existing")
assert(standard.EquipmentManagerLink and writes==before+1)
C_EquipmentSet.GetItemIDs, C_EquipmentSet.GetItemLocations = priorIDs, priorLocations
print("standard-empty-versus-ignored-link")
local catalog = {}
for id=1,12 do catalog[id] = ("Set %02d"):format(id) end
C_EquipmentSet.GetEquipmentSetIDs = function()
 local ids={}
 for id in pairs(catalog) do table.insert(ids,id) end
 return ids
end
C_EquipmentSet.GetEquipmentSetInfo = function(id) return catalog[id],134400,id end
C_EquipmentSet.DeleteEquipmentSet = function(id) catalog[id] = nil end
ItemRackUser.Sets = {}
window:Refresh()
click("Set 01")
window:ScrollColumn("right", -1)
window:ScrollColumn("right", -1)
click("Set 12")
window:OnUpdate(0.5)
click("< Add")
local sets=ItemRackUser.Sets
assert(sets["Set 01"] and sets["Set 12"] and not sets["Set 02"])
local first=sets["Set 01"]
first.Queues=queues
sets["Set 12"].equip[1]="999"
window:ScrollColumn("right", 1)
window:ScrollColumn("right", 1)
for i=1,10 do click(("Set %02d"):format(i), i==1 and 2 or 1) end
window:ScrollColumn("right", -1)
window:ScrollColumn("right", -1)
click("Set 11")
click("Set 12", 2)
click("Link")
assert(sets["Set 01"]==first and first.Queues==queues and first.EquipmentManagerLink.id==1)
assert(not sets["Set 12"].EquipmentManagerLink and sets["Set 12"].equip[1]=="999")
for id=1,11 do
 assert(sets[catalog[id]].EquipmentManagerLink.id==id)
end
-- Unlink via single toggle button
click("Set 12", 1) -- clear failed selection on scrolled right list
click("Set 01", 1)
click("Set 02", 1)
click("Unlink")
assert(not sets["Set 01"].EquipmentManagerLink and not sets["Set 02"].EquipmentManagerLink)
-- Reused IDs drop stale selections
click("Set 11", 1)
catalog[11]="Replaced"
window:OnUpdate(.5)
assert(not enabledButton("Link"), "reused IDs must drop stale selections")
click("Link")
assert(not sets.Replaced and sets["Set 10"].EquipmentManagerLink, "reused IDs must drop stale selections")
-- Remove deletes from active side and clears link
click("Set 03", 2)
click("Remove")
assert(catalog[3] == nil and not sets["Set 03"].EquipmentManagerLink, "Remove on Blizzard side deletes native set and clears link")
click("Set 01", 1)
click("Remove")
assert(sets["Set 01"] == nil, "Remove on ItemRack side deletes ItemRack set")
print("equipment-manager-multi-page-selection-and-link-conflicts")
local edited
ItemRackOpt.ChangeEditingSet=function(key) edited=key end
ItemRackOpt.HasUnsavedSetChanges=function() return false end
local function doubleClick(text)
 for _,control in ipairs(controls) do
  if control.text==text and control.OnDoubleClick then control:OnDoubleClick(); return end
 end
 error("Missing double-clickable ItemRack row: "..text)
end
ItemRackOpt.SetModified=true
doubleClick("Set 02")
assert(not edited, "unsaved changes block loading another set on double-click")
ItemRackOpt.SetModified=false
doubleClick("Set 02")
assert(edited=="Set 02", "double-clicking an ItemRack row loads it in Sets editor")
print("equipment-manager-editor-and-unsaved-changes")

local scheduled, timeouts = {}, {}
C_Timer.After=function(delay,callback)
 table.insert(delay==0 and scheduled or timeouts, callback)
end
catalog={}
local queue={}
for i=1,2 do
 local key="Outfit "..i
 sets[key]={equip={[1]=tostring(50+i),[2]=0}}
 queue[i]={key=key,set=sets[key]}
end
local done, sent = nil, {}
C_EquipmentSet.CreateEquipmentSet=function(key) table.insert(sent,key) end
ItemRack.RunEquipmentManagerBatch("export",queue,function() end,function(n) done=n end)
assert(asked=="Outfit 1" and not done and #sent==0)
worn[1]="51"
ItemRack.SyncEquippedSetToEquipmentManager(asked)
assert(sent[1]=="Outfit 1" and #scheduled==1 and asked=="Outfit 1")
scheduled[1]()
assert(asked=="Outfit 2" and not done)
timeouts[1]()
assert(not done)
worn[1]="52"
ItemRack.SyncEquippedSetToEquipmentManager(asked)
timeouts[2]()
assert(done==2 and #sent==2 and sent[2]=="Outfit 2")
local cancelled=false
done=nil
ItemRack.RunEquipmentManagerBatch("export",queue,function() end,function(n) done=n end,
 function() return cancelled end)
cancelled=true
timeouts[3]()
scheduled[2]()
assert(done==0 and #sent==2 and asked=="Outfit 1", "closing Sync must stop queued swaps")
print("equipment-manager-serialized-batch-export")

`);

const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

const coreFile = 'ItemRack/ItemRack.lua';
const core = fs.readFileSync(coreFile, 'utf8');

const clearBinding = extractFunction(coreFile, 'ItemRack.ClearBindingAction');
const beginBinding = extractFunction(coreFile, 'ItemRack.BeginSetBinding');
const processBinding = extractFunction(coreFile, 'ItemRack.ProcessPendingSetBinding');
const runBinding = extractFunction(coreFile, 'ItemRack.RunSetBinding');
const weaponMacro = extractFunction(coreFile, 'ItemRack.GetWeaponBindingMacro');
const pendingBindingDisplay = extractFunction(coreFile, 'ItemRack.GetPendingSetBindingDisplayID');
const updateCombatQueue = extractFunction(coreFile, 'ItemRack.UpdateCombatQueue');
const inventoryTooltip = extractFunction(coreFile, 'ItemRack.InventoryTooltip');
const configureButton = weaponMacro + '\n' + extractFunction(coreFile, 'ItemRack.ConfigureSetBindingButton');
const neutralizeButton = extractFunction(coreFile, 'ItemRack.NeutralizeSetBindingButton');
const queueBindings = extractFunction(coreFile, 'ItemRack.QueueSetBindingsAfterCombat');
const setBindings = extractFunction(coreFile, 'ItemRack.SetSetBindings');
const saveBindings = extractFunction(coreFile, 'ItemRack.SaveCurrentBindings');
const bindingsChanged = extractFunction(coreFile, 'ItemRack.OnBindingsChanged');
const activeTalentGroupChanged = extractFunction(coreFile, 'ItemRack.OnActiveTalentGroupChanged');

function runCase(name, setup, functions, assertions) {
  runLua(`${setup}\n${functions.join('\n')}\n${assertions}`, `set-binding:${name}`);
}

let checks = 0;

runCase(
  'pre-click intent and logical repeat toggles',
  `
local combat = true
ItemRackUser = { Sets={ Alpha={ equip={ [16]="target" } } } }
ItemRackSettings = { EquipToggle="ON" }
ItemRack = {
  SetBindingRequestSequence=0,
  QueueStateGeneration=7,
  Debug=function() end,
  IsSetEquipped=function() return false end,
}
function InCombatLockdown() return combat end
function GetTime() return 42 end
`,
  [beginBinding],
  `
local first = ItemRack.BeginSetBinding("Alpha")
assert(first.intent == "equip" and first.observedEquipped == false,
  "first toggle press must capture equip against pre-click gear")
assert(first.inCombat and first.queueGeneration == 7 and first.createdAt == 42,
  "request must retain diagnostic combat/generation metadata")
ItemRack.PendingSetBindingRequest = first
local second = ItemRack.BeginSetBinding("Alpha")
assert(second.intent == "unequip", "second unchanged combat press must invert logical pending intent")
ItemRack.PendingSetBindingRequest = second
local third = ItemRack.BeginSetBinding("Alpha")
assert(third.intent == "equip", "third unchanged combat press must invert the newest intent again")
ItemRackSettings.EquipToggle = "OFF"
ItemRack.IsSetEquipped = function() return true end
local fourth = ItemRack.BeginSetBinding("Alpha")
assert(fourth.intent == "equip", "non-toggle bindings must always capture equip")
assert(ItemRack.BeginSetBinding("Missing") == nil, "missing sets must not produce requests")
`
);
checks += 7;

runCase(
  'combat containment and out-of-combat drain',
  `
local combat,equips,unequips = true,0,0
ItemRackUser = { Sets={ Alpha={ equip={} } } }
ItemRackSettings = { EquipToggle="ON" }
ItemRack = {
  Debug=function() end,
  IsPlayerReallyDead=function() return false end,
  EquipSet=function(name) assert(name == "Alpha"); equips=equips+1 end,
  UnequipSet=function() unequips=unequips+1 end,
}
function InCombatLockdown() return combat end
`,
  [beginBinding, processBinding, runBinding],
  `
local request={ kind="secure_set_binding", id=1, setname="Alpha", intent="equip", observedEquipped=false }
local status,reason = ItemRack.RunSetBinding("Alpha",request)
assert(status == "deferred" and reason == "protected", "combat click must be retained, not executed")
assert(ItemRack.PendingSetBindingRequest == request, "combat click must retain the exact explicit request")
assert(equips == 0 and unequips == 0, "combat click must make no insecure equipment call")
combat=false
local processed,intent = ItemRack.ProcessPendingSetBinding("test regen")
assert(processed and intent == "equip", "regen must drain the captured action")
assert(ItemRack.PendingSetBindingRequest == nil, "drained intent must transfer ownership exactly once")
assert(equips == 1 and unequips == 0, "drain must execute only the captured equip action")
assert(ItemRack.ProcessPendingSetBinding() == false and equips == 1,
  "an already drained request must never replay")
`
);
checks += 7;

runCase(
  'newest manual request wins with fixed unequip action',
  `
local combat,trace = true,{}
ItemRackUser = { Sets={ Alpha={equip={}}, Beta={equip={}} } }
ItemRackSettings = { EquipToggle="ON" }
ItemRack = {
  Debug=function() end,
  IsPlayerReallyDead=function() return false end,
  EquipSet=function(name) table.insert(trace,"equip:"..name) end,
  UnequipSet=function(name) table.insert(trace,"unequip:"..name) end,
}
function InCombatLockdown() return combat end
`,
  [beginBinding, processBinding, runBinding],
  `
ItemRack.RunSetBinding("Alpha",{kind="secure_set_binding",id=1,setname="Alpha",intent="equip"})
ItemRack.RunSetBinding("Beta",{kind="secure_set_binding",id=2,setname="Beta",intent="unequip"})
assert(ItemRack.PendingSetBindingRequest.id == 2 and ItemRack.PendingSetBindingRequest.setname == "Beta",
  "newest manual set binding must replace the older pending request")
combat=false
ItemRack.ProcessPendingSetBinding("regen")
assert(#trace == 1 and trace[1] == "unequip:Beta",
  "drain must preserve the newest request's explicit action without re-evaluating toggle state")
`
);
checks += 2;

runCase(
  'invalid request drops and manual precedence cancels automatic readiness work',
  `
local canceled,equipped = nil,0
ItemRackUser = { Sets={ Alpha={equip={}} } }
ItemRack = {
  Debug=function() end,
  IsPlayerReallyDead=function() return false end,
  EquipSet=function() equipped=equipped+1 end,
  UnequipSet=function() error("unexpected unequip") end,
}
function InCombatLockdown() return false end
`,
  [processBinding],
  `
ItemRack.PendingSetBindingRequest={kind="secure_set_binding",id=1,setname="Deleted",intent="equip"}
local ok,reason=ItemRack.ProcessPendingSetBinding("deleted")
assert(not ok and reason == "invalid" and ItemRack.PendingSetBindingRequest == nil,
  "deleted-set request must be discarded deterministically")
local automatic={setname="~EventFrame:2",isAutomatic=true}
ItemRack.PendingQueueEquipSet=automatic
ItemRack.CancelPendingQueueEquipSet=function(value,why)
  assert(value == automatic); canceled=why; ItemRack.PendingQueueEquipSet=nil
end
ItemRack.PendingSetBindingRequest={kind="secure_set_binding",id=2,setname="Alpha",intent="equip"}
assert(ItemRack.ProcessPendingSetBinding("ready"), "valid manual intent must execute")
assert(canceled == "set_binding_manual_precedence", "manual binding must cancel older automatic readiness intent")
assert(equipped == 1, "manual intent must execute after automatic cancellation")
`
);
checks += 4;

runCase(
  'secure button is a no-op carrier',
  `
local combat,equips = false,0
local attributes,scripts = {},{}
local button={
  GetName=function() return "BindingAlpha" end,
  SetAttribute=function(_,name,value) attributes[name]=value end,
  SetScript=function(_,name,value) scripts[name]=value end,
}
ItemRackUser={Sets={Alpha={equip={ [16]="weapon" }}}}
ItemRackSettings={EquipToggle="ON"}
ItemRack={
  SetBindingButtons={}, SetBindingRequestSequence=0,
  Debug=function() end,
  IsSetEquipped=function() return false end,
  IsPlayerReallyDead=function() return false end,
  EquipSet=function() equips=equips+1 end,
  UnequipSet=function() error("unexpected unequip") end,
}
function InCombatLockdown() return combat end
function GetTime() return 1 end
`,
  [beginBinding, processBinding, runBinding, configureButton, neutralizeButton],
  `
assert(ItemRack.ConfigureSetBindingButton(button,"Alpha"), "button must configure out of combat")
assert(attributes.type == "macro" and attributes.macrotext == "" and attributes.useOnKeyDown == false,
  "secure carrier must have an empty macro action on key-up")
assert(type(scripts.PreClick) == "function" and type(scripts.PostClick) == "function",
  "configured carrier must capture and dispatch around its no-op secure phase")
combat=true
scripts.PreClick()
scripts.PostClick()
assert(equips == 0 and ItemRack.PendingSetBindingRequest and ItemRack.PendingSetBindingRequest.setname == "Alpha",
  "PreClick -> secure no-op -> PostClick must only retain intent during combat")
combat=false
ItemRack.ProcessPendingSetBinding("regen")
assert(equips == 1, "retained carrier intent must execute after combat")
assert(ItemRack.NeutralizeSetBindingButton(button), "button must neutralize out of combat")
assert(attributes.macrotext == "" and scripts.PreClick == nil and scripts.PostClick == nil,
  "neutralization must remove both callbacks while retaining an empty secure action")
`
);
checks += 7;

runCase(
  'binding reconciliation imports safely and neutralizes stale frames',
  `
local bindings,keyActions,frames = {},{},{}
local saves = 0
local function NewButton(name)
  local attributes,scripts={},{}
  local button={attributes=attributes,scripts=scripts}
  function button:GetName() return name end
  function button:SetAttribute(key,value) attributes[key]=value end
  function button:SetScript(key,value) scripts[key]=value end
  frames[name]=button
  return button
end
local stale=NewButton("StaleButton")
bindings["CLICK StaleButton:LeftButton"]="CTRL-S"
keyActions["CTRL-S"]="CLICK StaleButton:LeftButton"
bindings["CLICK ButtonDeleted:LeftButton"]="CTRL-D"
keyActions["CTRL-D"]="CLICK ButtonDeleted:LeftButton"
keyActions["CTRL-X"]="JUMP"
ItemRackUser={Sets={Active={equip={},key="CTRL-A"},Conflict={equip={},key="CTRL-X"}}}
ItemRack={
  SetBindingButtons={StaleButton=stale}, RunAfterCombat={},
  Debug=function() end,
  GetSetBindingButtonPrefix=function() return "Button" end,
  GetSetBindingButtonName=function(name) return "Button"..name end,
  SaveCurrentBindings=function() saves=saves+1 end,
}
function InCombatLockdown() return false end
function GetBindingKey(action) return bindings[action] end
function GetBindingAction(key) return keyActions[key] or "" end
function GetNumBindings() return 1 end
function GetBinding(index)
  if index == 1 then return "CLICK ButtonDeleted:LeftButton" end
end
function SetBindingClick(key,buttonName)
  local action="CLICK "..buttonName..":LeftButton"
  bindings[action]=key; keyActions[key]=action; return true
end
function SetBinding(key)
  local action=keyActions[key]
  if action then bindings[action]=nil end
  keyActions[key]=nil
  return true
end
function CreateFrame(_,name) return NewButton(name) end
`,
  [clearBinding, configureButton, neutralizeButton, queueBindings, setBindings],
  `
ItemRack.SetSetBindings()
local active=frames.ButtonActive
assert(active and active.attributes.macrotext == "" and type(active.scripts.PreClick) == "function",
  "saved free key must create a configured no-op carrier")
assert(bindings["CLICK ButtonActive:LeftButton"] == "CTRL-A",
  "free saved key must import into the active Blizzard binding table")
assert(ItemRackUser.Sets.Conflict.key == nil and bindings["CLICK ButtonConflict:LeftButton"] == nil,
  "saved set key must never replace an unrelated active action")
assert(keyActions["CTRL-X"] == "JUMP", "conflicting normal binding must remain untouched")
assert(bindings["CLICK StaleButton:LeftButton"] == nil and keyActions["CTRL-S"] == nil,
  "orphaned registered set action must be cleared")
assert(bindings["CLICK ButtonDeleted:LeftButton"] == nil and keyActions["CTRL-D"] == nil,
  "cross-reload orphan in this character's set namespace must be enumerated and cleared")
assert(stale.scripts.PreClick == nil and stale.scripts.PostClick == nil and stale.attributes.macrotext == "",
  "orphaned frame must be neutralized after its binding is cleared")
assert(saves == 1 and ItemRack.SetBindingsReconciling == nil,
  "all reconciliation mutations must batch into one save and release the guard")
`
);
checks += 8;

runCase(
  'combat reconciliation is coalesced',
  `
ItemRackUser={Sets={}}
ItemRack={RunAfterCombat={},SetBindingButtons={}}
function InCombatLockdown() return true end
function CreateFrame() error("protected frame must not be created in combat") end
`,
  [queueBindings, setBindings],
  `
ItemRack.SetSetBindings()
ItemRack.SetSetBindings()
assert(#ItemRack.RunAfterCombat == 1 and ItemRack.RunAfterCombat[1] == "SetSetBindings",
  "repeated combat reconciliation requests must coalesce")
`
);
checks += 1;

runCase('weapon-only combat binding targets audio and is never replayed', `
local combat=false
local muted={}
ItemRackUser={Sets={Weapons={equip={[16]="123:7:0:0:0:0:0:0",[17]="456"}}}}
ItemRackSettings={EquipToggle="ON",DisableSwapSound="ON"}
ItemRack={SetBindingButtons={},SetBindingRequestSequence=0,Debug=function() end,IsSetEquipped=function() return false end,
IsPlayerReallyDead=function() return false end}
function ItemRack.GetID(slot) return slot == 16 and "789" or "456" end
function ItemRack.SameExactID(a,b) return a == b end
function ItemRack.MuteSwapSounds(source,destination) table.insert(muted,{source,destination}) end
function ItemRack.IRStringToItemString(id) return "item:"..id end
function InCombatLockdown() return combat end
local attributes,scripts={},{}
local button={GetName=function() return "WeaponBinding" end,
SetAttribute=function(_,key,value) attributes[key]=value end,
SetScript=function(_,key,value) scripts[key]=value end}
`, [beginBinding,configureButton,runBinding,processBinding], `
ItemRack.ConfigureSetBindingButton(button,"Weapons")
assert(attributes.macrotext=="/stopmacro [nocombat]\\n/equipslot 16 item:123:7:0:0:0:0:0:0\\n/equipslot 17 item:456",
 "weapon-only binding must preserve saved item fields and deterministic slot order")
scripts.PreClick()
assert(#muted == 0, "out-of-combat weapon moves must use the normal transaction audio hook")
combat=true
ItemRack.PendingSetBindingRequest={setname="Older"}
scripts.PreClick()
assert(#muted == 1 and muted[1][1] == "123:7:0:0:0:0:0:0" and muted[1][2] == "789",
 "the secure pre-click must target only the changed weapon's incoming and outgoing item")
ItemRack.IsSetEquipped=function() return true end -- observed secure completion
scripts.PostClick()
assert(ItemRack.PendingSetBindingRequest==nil,"secure combat weapon action must supersede old intent without replay")
ItemRackUser.Sets.Weapons.equip[1]="789"
assert(ItemRack.GetWeaponBindingMacro("Weapons")=="","mixed armor sets must stay deferred")
ItemRackUser.Sets.Weapons.equip[1]=nil
ItemRackUser.Sets.Weapons.equip[17]=0
assert(ItemRack.GetWeaponBindingMacro("Weapons")=="","empty-slot requests must use the planner")
ItemRackUser.Sets.Weapons.equip[17]="456:runeid:7"
assert(ItemRack.GetWeaponBindingMacro("Weapons")=="","rune-specific requests must never lose identity in a secure macro")
ItemRackUser.Sets.Weapons.equip[17]="456\\n/run bad()"
assert(ItemRack.GetWeaponBindingMacro("Weapons")=="","saved item text must not inject macro commands")
ItemRackUser.Sets.Weapons.equip[17]="456"
ItemRackUser.Sets.Weapons.AssociatedSpec=1
assert(ItemRack.GetWeaponBindingMacro("Weapons")~="","single-spec or active-spec weapon sets must keep their combat weapon macro")
function GetNumTalentGroups() return 2 end
function GetActiveTalentGroup() return 1 end
assert(ItemRack.GetWeaponBindingMacro("Weapons")~="","dual-spec weapon sets matching the active spec must keep their combat weapon macro")
ItemRackUser.Sets.Weapons.AssociatedSpec=2
assert(ItemRack.GetWeaponBindingMacro("Weapons")=="","cross-spec specialization changes must use the planner")
ItemRackUser.Sets.Weapons.AssociatedSpec=nil
GetNumTalentGroups=nil
GetActiveTalentGroup=nil
ItemRackUser.Sets.Weapons.equip[1]="789"
ItemRackSettings.CombatSetWeapons="ON"
combat=false
ItemRack.ConfigureSetBindingButton(button,"Weapons")
assert(attributes.macrotext:find("/equipslot 16 item:123",1,true) and not attributes.macrotext:find("/equipslot 1 ",1,true),
 "opt-in full sets must include only weapons in the protected macro")
ItemRack.IsSetEquipped=function() return false end
local equips=0
ItemRack.EquipSet=function(name) assert(name=="Weapons"); equips=equips+1 end
combat=true
scripts.PreClick(); scripts.PostClick()
assert(equips==0 and ItemRack.PendingSetBindingRequest.intent=="equip",
 "full set combat click must defer remaining gear with explicit equip intent")
scripts.PreClick(); scripts.PostClick()
assert(ItemRack.PendingSetBindingRequest.intent=="equip","repeated combat weapon presses must not schedule unequip")
combat=false
ItemRack.ProcessPendingSetBinding("regen")
assert(equips==1 and ItemRack.PendingSetBindingRequest==nil,"combat exit must finish the full set once")
ItemRackSettings.CombatSetWeapons="OFF"
ItemRack.ConfigureSetBindingButton(button,"Weapons")
assert(attributes.macrotext=="","turning the setting off must remove full-set weapon macros")
ItemRackUser.Sets.Weapons.equip[1]=nil
ItemRack.ConfigureSetBindingButton(button,"Weapons")
combat=true
scripts.PreClick(); scripts.PostClick()
assert(ItemRack.PendingSetBindingRequest.intent=="equip","rejected or wrong-copy weapon actions must retain an after-combat repair request")
`);
checks += 17;

// GitHub #30 follow-up (y00, 4.54-beta1): a full-set secure hotkey equipped
// slots 16-18 in combat and retained the remaining gear, but neither the
// character sheet nor quick-access buttons showed the pending item icons.
runCase('issue-30-secure-full-set-pending-overlays', `
local combat=true
local equipped={[1]="old-armor",[16]="old-weapon"}
local equips=0
local function overlay()
  return {
    shown=false,texture=nil,alpha=nil,
    SetTexture=function(self,value) self.texture=value end,
    SetAlpha=function(self,value) self.alpha=value end,
    Show=function(self) self.shown=true end,
    Hide=function(self) self.shown=false end,
  }
end
ItemRackUser={
  EnableQueues="ON",
  Buttons={[1]={},[16]={}},
  Sets={Full={equip={[1]="new-armor",[16]="new-weapon"}}},
}
ItemRackSettings={EquipToggle="OFF",ShowTooltips="ON",DisableTooltipsInCombat="OFF"}
ItemRack={
  CombatQueue={},SetBindingRequestSequence=0,NowCasting=nil,
  SlotInfo={},Debug=function() end,
  IsPlayerReallyDead=function() return false end,
  GetQueuesEnabled=function() return {} end,
  GetEquippedSlotState=function(slot) return "resolved",equipped[slot] end,
  MatchesStoredItemID=function(expected,actual) return expected==actual end,
  GetInfoByID=function(id) return tostring(id),"texture:"..tostring(id) end,
  EquipSet=function(name) assert(name=="Full"); equips=equips+1 end,
  StartTimer=function() end,
}
for slot=1,19 do
  ItemRack.SlotInfo[slot]={name="Slot"..slot}
  _G["CharacterSlot"..slot.."Queue"]=overlay()
end
ItemRackButton1Queue=overlay()
ItemRackButton16Queue=overlay()
function InCombatLockdown() return combat end
`, [pendingBindingDisplay,updateCombatQueue,inventoryTooltip,beginBinding,processBinding,runBinding], `
local request=ItemRack.BeginSetBinding("Full")
local status,reason=ItemRack.RunSetBinding("Full",request)
assert(status=="deferred" and reason=="protected",
  "reported secure full-set request must remain pending during combat")
assert(ItemRackButton1Queue.shown and ItemRackButton1Queue.texture=="texture:new-armor" and ItemRackButton1Queue.alpha==1,
  "quick-access armor button must show the pending saved-set item")
assert(CharacterSlot1Queue.shown and CharacterSlot1Queue.texture=="texture:new-armor",
  "character-sheet armor slot must show the pending saved-set item")
ItemRack.InventoryTooltip({GetID=function() return 1 end})
assert(ItemRack.TooltipBag=="new-armor",
  "quick-access pending icon tooltip must describe the projected target item")
assert(ItemRackButton16Queue.shown and CharacterSlot16Queue.shown,
  "unobserved secure weapon completion must remain visibly pending")
assert(next(ItemRack.CombatQueue)==nil,
  "visual projection must not duplicate the set-binding request into the execution queue")
equipped[16]="new-weapon"
ItemRack.UpdateCombatQueue()
assert(not ItemRackButton16Queue.shown and not CharacterSlot16Queue.shown,
  "observed secure weapon completion must clear its icon while armor remains pending")
assert(ItemRackButton1Queue.shown and CharacterSlot1Queue.shown,
  "refreshing secure weapon completion must preserve deferred armor icons")
combat=false
local processed,intent=ItemRack.ProcessPendingSetBinding("combat ended")
assert(processed and intent=="equip" and equips==1,
  "combat exit must still transfer the original request exactly once")
assert(not ItemRackButton1Queue.shown and not CharacterSlot1Queue.shown,
  "consuming the request must clear both pending overlays")
`);
checks += 11;

// Forever 1.60.1 report: "Usage: SaveBindings(1||2)" at PLAYER_LOGIN. The client
// returned binding set 0 while a saved set key was being reconciled.
runCase(
  'binding save waits for a valid binding set',
  `
local bindingSet,saves,reconciles = 0,{},0
ItemRack={
  SetSetBindings=function() reconciles=reconciles+1 end,
}
function GetCurrentBindingSet() return bindingSet end
function SaveBindings(which)
  if which ~= 1 and which ~= 2 then error("Usage: SaveBindings(1||2)") end
  table.insert(saves,which)
end
`,
  [saveBindings, bindingsChanged],
  `
ItemRack.SaveCurrentBindings()
assert(#saves == 0 and ItemRack.BindingSavePending == true,
  "binding set 0 must defer the save instead of reaching SaveBindings")
ItemRack.OnBindingsChanged()
assert(#saves == 0 and ItemRack.BindingSavePending == true and reconciles == 1,
  "a bindings update while the set is still 0 must keep the save pending")
bindingSet=2
ItemRack.OnBindingsChanged()
assert(#saves == 1 and saves[1] == 2 and ItemRack.BindingSavePending == nil,
  "the deferred save must land once on the first valid binding set")
ItemRack.OnBindingsChanged()
assert(#saves == 1 and reconciles == 3,
  "a completed deferred save must not repeat on later bindings updates")
bindingSet=1
ItemRack.SaveCurrentBindings()
assert(#saves == 2 and saves[2] == 1 and ItemRack.BindingSavePending == nil,
  "account and character binding sets must still save immediately")
`
);
checks += 5;


// User log report (v4.56-beta1): weapon-only set "temp" (slot 16 = "1383::::::::6:1485::11:::::::")
// had AssociatedSpec=1 and CombatSetWeapons="OFF". Pressing the bound key in combat
// deferred the weapon swap until combat ended instead of executing the secure macro.
runCase(
  'reported-weapon-only-associated-spec-combat-keybind',
  `
local combat = false
local activeSpec = 1
local numGroups = 1
local reconciles = 0
ItemRackUser = {
  Sets = {
    temp = {
      oldset = "temp2",
      key = "9",
      equip = { [16] = "1383::::::::6:1485::11:::::::" },
      AssociatedSpec = 1,
      icon = 132611,
      old = { [16] = "37::::::::7:1485::75:::::::" },
    },
  },
}
ItemRackSettings = { EquipToggle = "OFF", CombatSetWeapons = "OFF" }
ItemRack = {
  SetBindingButtons = {},
  SetBindingRequestSequence = 0,
  Debug = function() end,
  IsSetEquipped = function() return false end,
  IsPlayerReallyDead = function() return false end,
  UpdateClassSpecificStuff = function() end,
  SetSetBindings = function() reconciles = reconciles + 1 end,
  iSPatternItemFieldsFromIR = "^(%-?%d+:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*)",
}
${extractFunction(coreFile, 'ItemRack.IRStringToItemString')}
function InCombatLockdown() return combat end
function GetActiveTalentGroup() return activeSpec end
function GetNumTalentGroups() return numGroups end
local attributes, scripts = {}, {}
local button = {
  GetName = function() return "ItemRackSetBinding_temp" end,
  SetAttribute = function(_, key, value) attributes[key] = value end,
  SetScript = function(_, key, value) scripts[key] = value end,
}
`,
  [beginBinding, configureButton, runBinding, processBinding, activeTalentGroupChanged],
  `
ItemRack.ConfigureSetBindingButton(button, "temp")
assert(attributes.macrotext == "/stopmacro [nocombat]\\n/equipslot 16 item:1383:::::::",
  "reported weapon-only set with AssociatedSpec=1 and CombatSetWeapons=OFF must still build a secure equipslot macro")
combat = true
scripts.PreClick()
ItemRack.IsSetEquipped = function() return true end
scripts.PostClick()
assert(ItemRack.PendingSetBindingRequest == nil,
  "completed combat weapon swap for AssociatedSpec=1 set must not leave a deferred post-combat request")
combat = false
numGroups = 2
activeSpec = 2
ItemRack.ConfigureSetBindingButton(button, "temp")
assert(attributes.macrotext == "",
  "when dual-spec is active and AssociatedSpec differs from current spec, weapon macro must defer to the spec-switching planner")
ItemRack.OnActiveTalentGroupChanged()
assert(reconciles == 1,
  "changing active talent group must reconcile set bindings so active-spec weapon macros stay in sync")
`
);
checks += 4;

console.log(`[SET BINDING LUA] ${checks} intent, containment, and reconciliation checks passed.`);

const smartEquip = extractFunction(coreFile, 'ItemRack.SmartEquipSet');
const slashHandler = extractFunction(coreFile, 'ItemRack.SlashHandler');
const menuOnClick = extractFunction(coreFile, 'ItemRack.MenuOnClick');

runLua(String.raw`
local calls = {}
local function record(action, setname)
    calls[#calls + 1] = action .. ":" .. setname
end
ItemRack = { BankOpen = 1, Menu = { "Raid Set" }, menuOpen = 20 }
ItemRackSettings = {}
ItemRackUser = { Sets = { ["Raid Set"] = {} } }
ItemRackMenuFrame = { Hide = function() end }
local missing, shift = 1, false
function ItemRack.MissingItems() return missing end
function ItemRack.GetBankedSet(name) record("withdraw", name) end
function ItemRack.PutBankedSet(name) record("deposit", name) end
function ItemRack.EquipSet(name) record("equip", name) end
function ItemRack.ToggleSet(name) record("toggle", name) end
function ItemRack.Print(message) calls[#calls + 1] = message end
function ItemRack.Debug() end
function ItemRack.ClearLockList() end
function ItemRack.StopTimer() end
function IsShiftKeyDown() return shift end
function IsAltKeyDown() return false end
function InCombatLockdown() return false end

${smartEquip}
${slashHandler}
${menuOnClick}

local button = {
    SetChecked = function() end,
    GetName = function() return "ItemRackMenu1" end,
    GetID = function() return 1 end,
}
ItemRack.SlashHandler("equip Raid Set")
ItemRack.SlashHandler("smartequip Raid Set")
ItemRack.MenuOnClick(button, "LeftButton")
assert(calls[1] == "equip:Raid Set" and calls[2] == "withdraw:Raid Set" and calls[3] == calls[2])

missing = nil
ItemRack.SlashHandler("smartEquip Raid Set")
ItemRack.MenuOnClick(button, "LeftButton")
assert(calls[4] == "deposit:Raid Set" and calls[5] == calls[4])

shift = true
ItemRack.MenuOnClick(button, "LeftButton")
assert(calls[6] == "equip:Raid Set", "Shift-click must still equip directly")

ItemRack.BankOpen = nil
ItemRack.SlashHandler("smartequip Raid Set")
assert(calls[7] == "equip:Raid Set")
ItemRackSettings.EquipToggle = "ON"
ItemRack.SlashHandler("smartequip Raid Set")
ItemRack.SlashHandler("equip Raid Set")
assert(calls[8] == "toggle:Raid Set" and calls[9] == "equip:Raid Set")

ItemRack.SlashHandler("smartequip")
ItemRack.SlashHandler("smartequip Absent Set")
assert(calls[10]:match("^Usage:") and calls[11]:match("not found"))
assert(#calls == 11)
`, 'smartequip-matches-set-menu-without-changing-equip');

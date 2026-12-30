const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

runLua(String.raw`
local records={}
ItemRack={DebugTags={},EventHandlers={},IsEngravingActive=function() return false end,
 QueueDiagnostic=function(event,details) records[#records+1]={event=event,details=details} end}
ItemRackUser={CurrentSet='Bear'}
function InCombatLockdown() return true end
local secret={}
function issecretvalue(value) return value==secret end
${extractFunction('ItemRack/ItemRack.lua','ItemRack.OnBlockedAction')}
${extractFunction('ItemRack/ItemRack.lua','ItemRack.InitEventHandlers')}
${extractFunction('ItemRack/ItemRack.lua','ItemRack.OnEvent')}
ItemRack.InitEventHandlers()
ItemRack.OnEvent(nil,'ADDON_ACTION_BLOCKED','ItemRack','ShowHelm()')
assert(#records==0,'blocked-action-diagnostics: default play must not record or print blocked-action diagnostics')
ItemRack.DebugTags.Queue=true;ItemRack.SetSwapping='Bear';ItemRack.ActiveEquipmentTransaction={};ItemRack.IsEventEquipment=true
ItemRack.OnEvent(nil,'ADDON_ACTION_BLOCKED','ItemRack','ShowHelm()')
assert(#records==1 and records[1].event=='blocked_action' and records[1].details.action=='ShowHelm()'
 and records[1].details.combat and records[1].details.swapping=='Bear' and records[1].details.automatic
 and records[1].details.transaction and records[1].details.set=='Bear','blocked action must retain the supplied API and execution context')
ItemRack.OnEvent(nil,'ADDON_ACTION_FORBIDDEN','OtherAddon',secret)
assert(records[2].details.addon=='OtherAddon' and records[2].details.action=='<secret>',
 'other addon attribution and unreadable values must survive without text inspection')
print('[BLOCKED ACTION LUA] Dispatcher, opt-in capture, attribution, context and secret guards passed.')
`, 'reported-druid-blocked-action-diagnostics');

const reducer = fs.readFileSync('ItemRack/ItemRackEventState.lua', 'utf8');
const events = fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8');

// Review of the reported Cat -> Bear -> Cat hypothesis. Execute the actual
// stance processor, reducer, preflight, EquipSet and completion together.
runLua(String.raw`
local form,combat=2,false
local inventory={[13]='shared13',[14]='shared14'}
local timers={}
local plans,moves=0,0
function IsMounted() return false end
function UnitOnTaxi() return false end
function GetTime() return 0 end
function InCombatLockdown() return combat end
function GetShapeshiftForm() return form end
function GetNumShapeshiftForms() return 2 end
function GetShapeshiftFormInfo(i) return 123,i==1 and 'Bear Form' or 'Cat Form',i==form,true end
function UnitClass() return 'Druid','DRUID' end
function IsInInstance() return false,nil end
function GetUnitSpeed() return 0 end
function GetActiveTalentGroup() return 1 end
function GetNumTalentGroups() return 2 end
function ShowHelm() error('standard stance plans must not call ShowHelm') end
function ShowCloak() error('standard stance plans must not call ShowCloak') end
function SetActiveTalentGroup() error('standard stance plans must not switch talent groups') end
C_AddOns,C_Spell,C_Talent=nil,nil,nil
C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
ItemRackSettings={EventsVersion=20}
ItemRack={Debug=function() end,Print=function() end,SwapList={},LockList={[-2]={}},
 ClearLockList=function() ItemRack.LockList[-2]={} end,
 GetID=function(slot) return inventory[slot] or 0 end,
 GetEquippedSlotState=function(slot) return inventory[slot] and 'resolved' or 'empty',inventory[slot] or 0 end,
 MatchesStoredItemID=function(a,b) return a==b end,
 ValidBag=function() return false end,
 IsAutomaticSwapBlocked=function() return false end,
 IsPlayerReallyDead=function() return false end,
 HasActiveEquipmentTransaction=function() return false end,
 AnythingLocked=function() return false end,
 UpdateCombatQueue=function() end,UpdateCurrentSet=function() end,
 IterateSwapList=function() moves=moves+1;error('already-worn gear must not submit moves') end}
ItemRackUser={EnableQueues='OFF',EnableEvents='ON',CurrentSet='Base',EventStack={},
 Events={Enabled={Bear=1,Cat=1},Set={Bear='Shared',Cat='Shared'}},
 Sets={Base={equip={}},Shared={equip={[13]='shared13',[14]='shared14'},ShowHelm=1,ShowCloak=1,AssociatedSpec=2}}}
ItemRackEvents={Bear={Type='Stance',Stance='Bear Form',Unequip=1},Cat={Type='Stance',Stance='Cat Form',Unequip=1}}
${reducer}
${events}
${['PreflightSetSwap','EquipSet','EndSetSwap'].map(n=>extractFunction('ItemRack/ItemRackEquip.lua','ItemRack.'+n)).join('\n')}
local actualEquip=ItemRack.EquipSet
ItemRack.EquipSet=function(name,...)
 plans=plans+1
 assert(name:match('^~EventFrame:') and not ItemRackUser.Sets[name].AssociatedSpec
  and ItemRackUser.Sets[name].ShowHelm==nil and ItemRackUser.Sets[name].ShowCloak==nil,
  'form plans must contain item targets without saved-set side effects')
 return actualEquip(name,...)
end
local function drain()
 local passes=0
 while #timers>0 do passes=passes+1;assert(passes<30,'event timers must settle');table.remove(timers,1)() end
end
for _,shared in ipairs({true,false}) do
 ItemRackUser.EventState=ItemRack.EventFrames.NewState();ItemRackUser.EventStack={};ItemRackUser.CurrentSet='Base'
 ItemRack.EventFramePendingTargets={};ItemRack.EventFramePlans={};ItemRack.EventFramePlanActive=nil
 ItemRackUser.Sets.CatPartial={equip={[13]='shared13'},ShowHelm=1,ShowCloak=1,AssociatedSpec=2}
 ItemRackUser.Events.Set.Cat=shared and 'Shared' or 'CatPartial'
 for _,nextForm in ipairs({2,1,2}) do
  form=nextForm;ItemRack.ProcessStanceEvent();drain()
  assert(#ItemRackUser.EventStack==1 and ItemRackUser.EventStack[1]==(form==1 and 'Bear' or 'Cat'),
   'cat-bear-shared-gear: exactly the current form must own the event frame')
  assert(moves==0 and not ItemRack.EventFramePlanActive and inventory[13]=='shared13' and inventory[14]=='shared14',
   'identical or overlapping worn gear must complete without an equipment transaction')
  local before=plans;ItemRack.ProcessStanceEvent();drain()
  assert(plans==before,'repeated unchanged form must not create another plan')
 end
 combat=true;form=1;local before=plans;ItemRack.ProcessStanceEvent();drain()
 assert(plans==before and moves==0,'combat must not submit stance equipment work')
 combat=false;ItemRack.TryReconcileEventFrames();drain()
 assert(moves==0 and not ItemRack.EventFramePlanActive,'combat exit must resolve identical gear without moves')
end
assert(plans==0,'unchanged shared/overlapping forms should be filtered before EquipSet')
-- Also exercise the downstream boundary if a retained pending target becomes
-- satisfied before submission (the reducer correctly filters the cases above).
ItemRack.EventFramePendingTargets={[13]='shared13'}
ItemRack.TryReconcileEventFrames();drain()
assert(plans==1 and moves==0 and not ItemRack.EventFramePlanActive,
 'a satisfied pending target must complete through real EquipSet without side-effect APIs')
print('[DRUID SHARED GEAR LUA] Actual stance/reducer/preflight/equip/completion, shared/partial sets and combat deferral passed.')
`, 'reported-druid-cat-bear-shared-gear-review');

runLua(String.raw`
function IsMounted() return false end
function UnitOnTaxi() return false end
function GetTime() return 0 end
function InCombatLockdown() return false end
function GetShapeshiftForm() return 0 end
function GetRealZoneText() return "" end
function GetSubZoneText() return "" end
function IsInInstance() return false,nil end
function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,nil end
function UnitClass() return "Shaman","SHAMAN" end
function GetUnitSpeed() return 0 end
C_Timer = { After=function(_,callback) callback() end }
C_AddOns, C_Spell, C_Talent = nil,nil,nil

local inventory = { [13]="Base13", [14]="Base14" }
ItemRack = {
  BuildID = "DevTest",
  Debug = function() end,
  Print = function() end,
  PreflightSetSwap = function() return {} end,
  GetID = function(slot) return inventory[slot] or 0 end,
  GetEquippedSlotState = function(slot)
    if inventory[slot] then return "resolved",inventory[slot] end
    return "empty",0
  end,
  IsAutomaticSwapBlocked = function() return true end,
  UpdateCurrentSet = function() end,
}
ItemRackSettings = { EventsVersion=20 }
ItemRackUser = {
  EnableEvents = "ON",
  Events = {
    Enabled = { Ghostwolf=1, Mounted=1, City=1, LowerX=1, MiddleY=1, UpperX=1 },
    Set = {
      Ghostwolf="Zoom", Mounted="Zoom", City="CitySet",
      LowerX="XSet", MiddleY="YSet", UpperX="XSet",
    },
  },
  Sets = {
    Zoom = { equip={ [13]="Crop" } },
    CitySet = { equip={ [14]="City14" } },
    XSet = { equip={ [13]="X" } },
    YSet = { equip={ [13]="Y" } },
  },
  EventStack = {},
}
ItemRackEvents = {
  Ghostwolf={ Type="Stance", Unequip=1 },
  Mounted={ Type="Buff", Unequip=1 },
  City={ Type="Zone", Unequip=1 },
  LowerX={ Type="Buff", Unequip=1 },
  MiddleY={ Type="Buff", Unequip=1 },
  UpperX={ Type="Buff", Unequip=1 },
}

${reducer}
${events}

ItemRack.EventFrameBatchDepth = 1
local checks = 0
local function check(value,message) assert(value,message); checks = checks + 1 end

local ghost = ItemRack.PushEvent("Ghostwolf")
local mounted = ItemRack.PushEvent("Mounted")
check(ghost.changed and mounted.changed and ghost.frameId ~= mounted.frameId, "shared sets require distinct event frames")
check(#ItemRackUser.EventStack == 2, "EventStack must project both logical owners")
local removeGhost = ItemRack.PopEvent("Ghostwolf")
check(removeGhost.removed and removeGhost.targets[13] == nil, "buried shared owner must not change visible gear")
local mountedFrame = ItemRackUser.EventState.frames[ItemRackUser.EventState.byEvent.Mounted]
check(mountedFrame.slots[13].prior == "Base13", "remaining shared owner must inherit base history")
local stale = ItemRack.PopEvent("Ghostwolf",1)
check(not stale.removed and next(stale.targets) == nil, "stale second pop must be a total no-op")
local removeMounted = ItemRack.PopEvent("Mounted")
check(removeMounted.targets[13] == "Base13", "final shared owner must restore base")

-- CurseForge baniro_: a movement-gated mount event restored the trinket but
-- discarded the manually selected set name, causing per-set queues to resolve
-- through Custom. The final frame plan must restore both layers.
ItemRackUser.EventState = ItemRack.EventFrames.NewState()
ItemRackUser.EventStack = {}
ItemRackUser.Sets.BaseSet = { equip={ [13]="Base13" }, Queues={ [14]={ "Queue14" } } }
ItemRackUser.CurrentSet = "BaseSet"
ItemRack.EventFramePendingTargets = {}
ItemRack.EventFrameBatchDepth = 1
local logicalMount = ItemRack.PushEvent("Mounted")
check(ItemRackUser.EventState.baseSetName == "BaseSet",
  "first event frame must retain the manual base-set identity")
ItemRackUser.CurrentSet = "Zoom"
ItemRack.EventFramePendingTargets = {}
local logicalRestore = ItemRack.PopEvent("Mounted")
check(logicalRestore.restoredSetName == "BaseSet" and logicalRestore.restoreLogicalSet,
  "final event removal must carry its logical base-set restoration")
local restorePlan = "~EventFrame:"..tostring(ItemRackUser.EventState.revision)
ItemRack.EventFramePlans = {
  [restorePlan]={
    revision=ItemRackUser.EventState.revision,
    targets=logicalRestore.targets,
    restoreSetName=ItemRack.EventFramePendingSetName,
  },
}
ItemRack.EventFramePlanActive = restorePlan
ItemRackUser.Sets[restorePlan] = { equip=logicalRestore.targets }
ItemRack.EventFramePendingTargets = {}
ItemRack.EventFramePendingSetName = nil
ItemRack.EventFramePlanFinished(restorePlan,true)
check(ItemRackUser.CurrentSet == "BaseSet",
  "successful mount restore must recover the prior set and its queue context")

local lower = ItemRack.PushEvent("LowerX")
local middle = ItemRack.PushEvent("MiddleY")
local upper = ItemRack.PushEvent("UpperX")
check(lower.frameId ~= upper.frameId and #ItemRackUser.EventStack == 3, "X-Y-X must retain three independent frames")
local removeMiddle = ItemRack.PopEvent("MiddleY")
check(removeMiddle.targets[13] == nil, "buried Y must not overwrite upper X")
local upperFrame = ItemRackUser.EventState.frames[ItemRackUser.EventState.byEvent.UpperX]
check(upperFrame.slots[13].prior == "X", "upper X must inherit lower X through removed Y")
check(ItemRack.ReleaseEventSlotsForManualChange({ [13]=true }), "manual change must release automatic ownership")
local afterManual = ItemRack.PopEvent("UpperX")
check(afterManual.removed and next(afterManual.targets) == nil, "released manual slot must never be restored by an old event")
check(ItemRackUser.EventState.revision > 0, "integrated operations must advance canonical revision")

-- EnsureEventFrameState owns the SavedVariables boundary: it captures an
-- immutable recovery copy, migrates once, and never derives prior history from
-- the gear merely observed at login.
ItemRackUser = {
  EnableEvents="ON",
  Events={ Enabled={ Mounted=1 }, Set={ Mounted="Zoom" } },
  Sets={ Zoom={ equip={ [13]="Crop" }, old={ [13]="LegacyBase" } } },
  EventStack={ "Mounted" },
}
ItemRackEvents = { Mounted={ Type="Buff", Unequip=1, Active=true } }
inventory[13] = "Crop"
local migrated = ItemRack.EnsureEventFrameState()
local migratedFrame = migrated.frames[migrated.byEvent.Mounted]
check(ItemRackUser.EventStateMigrationVersion == 1 and migratedFrame ~= nil,
  "SavedVariables initialization must version and migrate a legacy event stack")
check(migratedFrame.slots[13].prior == "LegacyBase",
  "legacy set.old must remain the migrated restoration baseline")
check(ItemRackUser.LegacyEventStateBackup.eventStack[1] == "Mounted" and
  ItemRackUser.LegacyEventStateBackup.sets.Zoom.old[13] == "LegacyBase",
  "the recovery backup must preserve both logical order and per-set history")
check(ItemRackUser.EventStateMigrationReport.source == "event_stack",
  "the persisted migration report must identify its evidence source")
local revision = migrated.revision
check(ItemRack.EnsureEventFrameState() == migrated and migrated.revision == revision,
  "the SavedVariables migration boundary must be idempotent")

local futureState = { schema=2, opaque={ keep="unchanged" } }
ItemRackUser = {
  Events={ Enabled={}, Set={} }, Sets={}, EventStack={ "Unknown" }, EventState=futureState,
}
ItemRack.EventStateSchemaUnsupported = nil
local safeRuntimeState = ItemRack.EnsureEventFrameState()
check(ItemRack.EventStateSchemaUnsupported and ItemRackUser.EventState == futureState and
  safeRuntimeState ~= futureState and safeRuntimeState.schema == 1,
  "a future event schema must remain untouched behind a fail-closed runtime state")

ItemRackUser = {
  EnableEvents="ON",
  Events={ Enabled={ Mounted=1 }, Set={ Mounted="Zoom" } },
  Sets={ Zoom={ equip={ [13]="Crop" }, old={ [13]="RecoveredBase" } } },
  EventStack={ "Mounted" },
  LegacyEventStateBackup="damaged earlier backup",
}
ItemRackEvents = { Mounted={ Type="Buff", Unequip=1, Active=true } }
ItemRack.EventStateSchemaUnsupported = nil
local recovered = ItemRack.EnsureEventFrameState()
check(ItemRackUser.UnknownLegacyEventStateBackup == "damaged earlier backup" and
  type(ItemRackUser.LegacyEventStateBackup) == "table" and
  recovered.frames[recovered.byEvent.Mounted].slots[13].prior == "RecoveredBase",
  "a malformed legacy backup must be preserved without blocking a fresh migration snapshot")

-- ScriptEventToggle test:
local togglePopCalled = false
local togglePushCalled = false
local origPop = ItemRack.ScriptEventUnequip
local origPush = ItemRack.ScriptEventEquip
ItemRack.ScriptEventUnequip = function(eventName, disableSound)
  togglePopCalled = true
  return origPop(eventName, disableSound)
end
ItemRack.ScriptEventEquip = function(eventName, setname, disableSound)
  togglePushCalled = true
  return origPush(eventName, setname, disableSound)
end

-- 1. When event has set active, ScriptEventToggle calls ScriptEventUnequip
togglePopCalled = false
togglePushCalled = false
ItemRack.ScriptEventToggle("Mounted", "Zoom")
check(togglePopCalled == true and togglePushCalled == false,
  "ScriptEventToggle on already active event set must pop/unequip the event")

-- 2. When event does NOT have set active, ScriptEventToggle calls ScriptEventEquip
togglePopCalled = false
togglePushCalled = false
ItemRack.ScriptEventToggle("Mounted", "Zoom")
check(togglePushCalled == true and togglePopCalled == false,
  "ScriptEventToggle on inactive event set must push/equip the event")

ItemRack.ScriptEventUnequip = origPop
ItemRack.ScriptEventEquip = origPush

print(string.format("[EVENT INTEGRATION LUA] %d production Push/Pop checks passed.",checks))
`, 'event-integration');

// Reported-by CurseForge (Darkspear Islands PvP zone request, 4.60-beta2).
// Existing users keep their PVP zone table, so the bundled zone is added once
// by a targeted migration instead of through the EventsVersion default reset.
// The migration must not re-add a zone the user removed afterward.
{
  const eventsSource = fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8');
  const pvpBlock = eventsSource.slice(eventsSource.indexOf('["PVP"] = {'), eventsSource.indexOf('["City"] = {'));
  if (!/\["Darkspear Islands"\] = 1/.test(pvpBlock)) {
    throw new Error('darkspear-pvp-zone: bundled PVP default must include Darkspear Islands');
  }
  const migrationSource = eventsSource.slice(
    eventsSource.indexOf('ItemRack.DefaultZoneAdditions = {'),
    eventsSource.indexOf('function ItemRack.CopyDefaultEvent')
  );
  runLua(String.raw`
ItemRackSettings = { EventsVersion = 20 }
ItemRackEvents = {
  PVP = { Type = "Zone", Unequip = 1, Zones = { ["Alterac Valley"] = 1, ["Eye of the Storm"] = 1 } },
  Other = { Type = "Zone", Zones = { ["Dalaran"] = 1 } },
}
ItemRack = {}
${migrationSource}
ItemRack.MigrateDefaultZoneAdditions()
assert(ItemRackEvents.PVP.Zones["Darkspear Islands"] == 1, 'darkspear-pvp-zone: existing PVP events must gain the zone')
assert(ItemRackEvents.PVP.Zones["Alterac Valley"] == 1 and ItemRackEvents.Other.Zones.Dalaran == 1,
  'darkspear-pvp-zone: migration must preserve the user custom zones and other events')
ItemRackEvents.PVP.Zones["Darkspear Islands"] = nil
ItemRack.MigrateDefaultZoneAdditions()
assert(ItemRackEvents.PVP.Zones["Darkspear Islands"] == nil,
  'darkspear-pvp-zone: a zone the user removed must not be re-added on later loads')
ItemRackEvents = {}
ItemRack.MigrateDefaultZoneAdditions()
assert(ItemRackSettings.DefaultZoneAdditionsApplied["PVP:Darkspear Islands"] == 1,
  'darkspear-pvp-zone: absent events must not error')
print('[DARKSPEAR ZONE LUA] Default inclusion, one-time migration, preserved custom zones and removal persistence passed.')
`, 'darkspear-pvp-zone');
}

runLua(String.raw`
local secret = setmetatable({}, { __eq = function() error('secret comparison') end })
function issecretvalue(value) return rawequal(value, secret) end
function UnitChannelInfo() return secret end
ItemRack = {
  NowCasting = 'cast-1',
  NowChannelingSpell = 'Mind Flay',
  CombatQueue = {},
  SetsWaiting = {},
  Debug = function() end,
  ProcessCombatQueue = function() end,
  RunAllEvents = function() end,
  RetryBlockedEventFrames = function() end,
  ProcessPendingSetBinding = function() end,
  OnSpellSucceed = function() end,
  AnythingLocked = function() return false end,
}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.OnCastingStop')}
local ok, err = pcall(ItemRack.OnCastingStop, nil, 'UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast-1')
assert(ok, 'forever-secret-channel-name: OnCastingStop must not compare a secret channel name: '..tostring(err))
assert(ItemRack.NowCasting == nil, 'secret channel names must still release the casting hold')
print('[SECRET CHANNEL NAME LUA] OnCastingStop ignored a secret UnitChannelInfo value.')
`, 'forever-secret-channel-name');

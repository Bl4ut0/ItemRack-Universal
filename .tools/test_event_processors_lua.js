const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

const reducer = fs.readFileSync('ItemRack/ItemRackEventState.lua', 'utf8');
const events = fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8');
const equipSet = extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.EquipSet');
const unequipSet = extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.UnequipSet');

runLua(String.raw`
local now = 100
local movingSpeed = 0
local currentStance = 0
local playerClass = "SHAMAN"
local formCount = 2
local modernFormInfo = false
local forms = { { name="Form One" }, { name="Form Two" } }
local spellNames = {}
local currentSpec = 1
local mounted = false
local swimming = false
local submerged = false
local isDead = false
local instanceType = nil
local auras = {}
local inventory = { [13]="Base13", [14]="Base14", [15]="Base15" }
local scheduled = {}

function IsMounted() return mounted end
function IsSwimming() return swimming end
function IsSubmerged() return submerged end
function UnitIsDeadOrGhost() return isDead end
function GetContainerNumSlots() return 16 end
function UnitOnTaxi() return false end
function GetTime() return now end
function InCombatLockdown() return false end
function GetShapeshiftForm() return currentStance end
function GetNumShapeshiftForms() return formCount end
function GetShapeshiftFormInfo(index)
  local form = forms[index]
  if not form then return end
  if modernFormInfo then return 123,index == currentStance,true,form.spellID end
  return 123,form.name,index == currentStance,true,form.spellID
end
function GetSpellInfo(spellID) return spellNames[spellID] end
function GetActiveTalentGroup() return currentSpec end
function GetRealZoneText() return "" end
function GetSubZoneText() return "" end
function IsInInstance() return instanceType ~= nil,instanceType end
function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,nil end
function UnitClass() return playerClass,playerClass end
function GetUnitSpeed() return movingSpeed end
function CanDualWield() return false end
C_AddOns, C_Spell, C_Talent = nil,nil,nil
C_Timer = {
  After = function(delay, callback)
    table.insert(scheduled,{ delay=delay, callback=callback })
  end,
}
AuraUtil = {
  FindAuraByName = function(name)
    return auras[name] and name or nil
  end,
}

ItemRack = {
  BuildID = "ProcessorTest",
  Debug = function() end,
  Print = function() end,
  PreflightSetSwap = function() return true end,
  GetID = function(slot) return inventory[slot] or 0 end,
  IsAutomaticSwapBlocked = function() return false end,
  UpdateCurrentSet = function() end,
  ReflectEventsRunning = function() end,
  CreateTimer = function() end,
  StartTimer = function() end,
  StopTimer = function() end,
}
ItemRackSettings = { EventsVersion=20 }
ItemRackUser = { EnableEvents="ON", Events={ Enabled={}, Set={} }, Sets={}, EventStack={} }
ItemRackEvents = {}

${reducer}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.FindPlayerAura')}
${events}
${equipSet}
${unequipSet}

local checks = 0
local function check(value,message) assert(value,message); checks = checks + 1 end
local function count(tbl)
  local result = 0
  for _ in pairs(tbl or {}) do result = result + 1 end
  return result
end
local function runScheduled(index)
  local pending = table.remove(scheduled,index or 1)
  assert(pending,"expected a scheduled callback")
  pending.callback()
  return pending.delay
end
local function reset()
  ItemRackUser = {
    EnableEvents="ON",
    Events={ Enabled={}, Set={} },
    Sets={},
    EventStack={},
    EventState=ItemRack.EventFrames.NewState(),
  }
  ItemRackEvents = {}
  ItemRack.EventFramePendingTargets = {}
  ItemRack.EventFramePendingRevision = nil
  ItemRack.EventFramePendingSetName = nil
  ItemRack.EventFramePendingDisableSound = nil
  ItemRack.EventFramePlans = {}
  ItemRack.EventFrameBatchDepth = 1
  ItemRack.EventFramePlanActive = nil
  ItemRack.EventFramePlanBlockedReason = nil
  ItemRack.EventFrameBlockedActivations = {}
  ItemRack.EventGenerations = {}
  ItemRack.LastLastSpec = nil
  ItemRack.PendingSpecSet = nil
  ItemRack.LastOnMovementState = nil
  ItemRack.OnMovementGeneration = nil
  ItemRack.OnMovementDelayElapsedGeneration = nil
  ItemRack.PendingOnMovementGeneration = nil
  ItemRack.LastZoneChangeTime = nil
  scheduled = {}
  auras = {}
  movingSpeed = 0
  currentStance = 0
  playerClass = "SHAMAN"
  formCount = 2
  modernFormInfo = false
  forms = { { name="Form One" }, { name="Form Two" } }
  spellNames = {}
  C_Spell = nil
  currentSpec = 1
  mounted = false
  swimming = false
  submerged = false
  isDead = false
  instanceType = nil
  inventory = { [13]="Base13", [14]="Base14", [15]="Base15" }
end
local function addEvent(name,data,setname,equip)
  ItemRackEvents[name] = data
  ItemRackUser.Events.Enabled[name] = 1
  ItemRackUser.Events.Set[name] = setname
  ItemRackUser.Sets[setname] = { equip=equip }
end

-- Stance transitions collect every match and impose name order, independent of
-- insertion/pairs order. Leaving removes logical ownership even for Keep gear.
reset()
addEvent("ZuluStance",{ Type="Stance", Stance=1, Unequip=1 },"ZuluSet",{ [14]="Zulu14" })
addEvent("AlphaStance",{ Type="Stance", Stance=1 },"AlphaSet",{ [13]="Alpha13" })
currentStance = 1
ItemRack.ProcessStanceEvent()
check(#ItemRackUser.EventStack == 2, "all matching stance events must activate")
check(ItemRackUser.EventStack[1] == "AlphaStance" and ItemRackUser.EventStack[2] == "ZuluStance",
  "stance frame order must be deterministic")
check(ItemRackEvents.AlphaStance.Active and ItemRackEvents.ZuluStance.Active,
  "stance Active flags must project owned frames")
currentStance = 2
ItemRack.ProcessStanceEvent()
check(#ItemRackUser.EventStack == 0, "all ended stance frames must be removed")
check(ItemRack.EventFramePendingTargets[13] == nil,
  "an unsubmitted Unequip=false stance target must be cancelled when it ends")
check(ItemRack.EventFramePendingTargets[14] == "Base14",
  "an Unequip=true stance target must restore its observed base")

-- Bl4ut0's v4.47 live report (2026-09-17): Ghost Wolf reports current
-- form=1, available bar forms=0, and previously resolved to nil. The dump
-- enables Primary Spec and Mounted alongside Ghost Wolf with a shared travel
-- set. Model only the observed equipment endpoint below; ownership/processor
-- transitions and plan completion execute production Lua.
reset()
formCount = 0
check(ItemRack.GetStanceNumber(1) == 1 and ItemRack.GetStanceNumber("1") == 1,
  "Ghost Wolf stance 1 must resolve even without a shapeshift bar")
check(ItemRack.GetStanceNumber(0) == 0,
  "humanoid stance 0 must resolve even without a shapeshift bar")
check(ItemRack.GetStanceNumber("Unknown Form") == nil,
  "an unavailable named form must not invent a numeric stance")
local function finishObservedPlan()
  if not next(ItemRack.EventFramePendingTargets) then return end
  local state = ItemRack.EnsureEventFrameState()
  local planName = "~EventFrame:"..tostring(state.revision)
  local targets = ItemRack.EventFramePendingTargets
  ItemRack.EventFramePlans[planName] = {
    revision=state.revision, targets=targets,
    restoreSetName=ItemRack.EventFramePendingSetName,
  }
  ItemRack.EventFramePlanActive = planName
  ItemRackUser.Sets[planName] = { equip=targets }
  ItemRack.EventFramePendingTargets = {}
  ItemRack.EventFramePendingSetName = nil
  for slot,id in pairs(targets) do inventory[slot] = id end
  ItemRack.EventFramePlanFinished(planName,true)
end
addEvent("Primary Spec",{ Type="Specialization", Spec=1, Unequip=1 },"BaseSet",{ [13]="Base13" })
addEvent("Shaman Ghostwolf",{ Type="Stance", Stance=1, Unequip=1 },"TravelSet",{ [13]="Crop" })
addEvent("Mounted",{ Type="Buff", Anymount=1, OnMovement=1, OnMovementDelay=false, Unequip=1 },"TravelSet",{ [13]="Crop" })
ItemRackUser.Sets.BaseSet.Queues = { [14]={ "Queue14" } }
ItemRackUser.CurrentSet = "BaseSet"
ItemRack.ProcessSpecializationEvent(true)
currentStance = 1
ItemRack.ProcessStanceEvent()
finishObservedPlan()
check(ItemRackEvents["Shaman Ghostwolf"].Active and inventory[13] == "Crop"
  and ItemRackUser.CurrentSet == "TravelSet",
  "zero-bar Ghost Wolf must activate above Primary Spec and equip travel gear")
scheduled = {}
mounted, movingSpeed = true,7
ItemRack.ProcessBuffEvent()
check(not ItemRackEvents.Mounted.Active and #scheduled == 1,
  "new mount ownership must still wait for the client stabilization gate")
now = now + 1
runScheduled()
finishObservedPlan()
currentStance = 0
ItemRack.ProcessStanceEvent()
finishObservedPlan()
check(not ItemRackEvents["Shaman Ghostwolf"].Active and ItemRackEvents.Mounted.Active
  and inventory[13] == "Crop",
  "leaving Ghost Wolf must not restore over Mounted sharing its travel set")
scheduled = {}
movingSpeed = 0
ItemRack.ProcessBuffEvent()
check(#scheduled == 0, "OnMovementDelay=false must retain immediate stop restoration")
finishObservedPlan()
check(#ItemRackUser.EventStack == 1 and ItemRackUser.EventStack[1] == "Primary Spec"
  and inventory[13] == "Base13" and ItemRackUser.CurrentSet == "BaseSet"
  and ItemRackUser.Sets.BaseSet.Queues[14][1] == "Queue14",
  "final travel exit must restore Primary Spec gear and its original queue context")
currentStance = 1
instanceType = "pvp"
ItemRackEvents["Shaman Ghostwolf"].NotInPVP = true
ItemRack.ProcessStanceEvent()
check(not ItemRackEvents["Shaman Ghostwolf"].Active,
  "numeric Ghost Wolf compatibility must preserve PVP exclusions")

-- Modern clients return active/castable booleans, not a name, as the second
-- and third form-info values. Resolve names via the spell ID, including
-- localized player-entered names and English packaged defaults.
reset()
playerClass,modernFormInfo,formCount = "DRUID",true,2
forms = { { spellID=24858 }, { spellID=33891 } }
spellNames = { [24858]="Localized Moonkin", [33891]="Localized Tree" }
C_Spell = { GetSpellName=function(id) return spellNames[id] end }
check(ItemRack.GetStanceNumber("Moonkin Form") == 1
  and ItemRack.GetStanceNumber("Tree of Life") == 2,
  "packaged named forms must match modern spell IDs independent of locale")
check(ItemRack.GetStanceNumber("Localized Moonkin") == 1,
  "custom localized stance names must match the modern spell-name API")
check(ItemRack.GetStanceNumber(nil) == nil and ItemRack.GetStanceNumber(false) == nil,
  "malformed stance values must never match missing form names")
addEvent("Moonkin",{ Type="Stance", Stance="Moonkin Form", Unequip=1 },"MoonkinSet",{ [13]="Moonkin13" })
currentStance = 1
ItemRack.ProcessStanceEvent()
check(ItemRackEvents.Moonkin.Active and ItemRack.EventFramePendingTargets[13] == "Moonkin13",
  "modern named forms must activate the production stance processor")
C_Spell = { GetSpellInfo=function(id) return { name=spellNames[id] } end }
check(ItemRack.GetStanceNumber("Localized Tree") == 2,
  "modern spell-info tables must support named forms when GetSpellName is absent")
C_Spell = nil
check(ItemRack.GetStanceNumber("Localized Tree") == 2,
  "global GetSpellInfo must remain a supported compatibility path")
forms = { { spellID=768 }, { spellID=783 } }
spellNames = { [768]="Localized Cat", [783]="Localized Travel" }
check(ItemRack.GetStanceNumber(3) == 1 and ItemRack.GetStanceNumber(4) == 2,
  "default Druid numeric identities must map learned localized forms by spell ID")
modernFormInfo = false
forms = { { name="Bear Form", spellID=5487 }, { name="Travel Form", spellID=783 } }
check(ItemRack.GetStanceNumber("Bear Form") == 1 and ItemRack.GetStanceNumber(4) == 2,
  "legacy named form-info return values must remain compatible")

-- Neighboring compatibility: numeric identities must not depend on a form
-- bar for Warriors, Rogues, or Shamans. Repeated evaluations cannot manufacture
-- extra frames; transitions, including humanoid 0, must retire the prior owner.
for _,class in ipairs({ "WARRIOR", "ROGUE", "SHAMAN" }) do
  reset()
  playerClass,formCount = class,0
  for stance=0,3 do
    check(ItemRack.GetStanceNumber(stance) == stance,
      class.." numeric stance must resolve without bar entries")
  end
end
reset()
playerClass,formCount = "WARRIOR",0
for stance=0,3 do
  addEvent("Warrior"..stance,{ Type="Stance", Stance=stance, Unequip=1 },
    "WarriorSet"..stance,{ [13]="WarriorItem"..stance })
end
for stance=0,3 do
  currentStance = stance
  ItemRack.ProcessStanceEvent()
  finishObservedPlan()
  check(#ItemRackUser.EventStack == 1 and ItemRackEvents["Warrior"..stance].Active
    and inventory[13] == "WarriorItem"..stance,
    "stance transition must equip only the new owner, including humanoid 0")
  local revision = ItemRackUser.EventState.revision
  ItemRack.ProcessStanceEvent()
  check(ItemRackUser.EventState.revision == revision
    and not next(ItemRack.EventFramePendingTargets),
    "repeated unchanged stance evaluation must create no frame or gear churn")
end
reset()
playerClass,modernFormInfo,formCount = "DRUID",true,2
forms = { { spellID=9634 }, { spellID=1066 } }
check(ItemRack.GetStanceNumber(1) == 1 and ItemRack.GetStanceNumber(2) == 2,
  "Dire Bear and Aquatic numeric defaults must resolve without spell-name APIs")
forms = { { spellID=999999 }, {} }
check(ItemRack.GetStanceNumber("Unknown Form") == nil,
  "unknown spell IDs and absent identities must not activate a named stance")

-- Multiple Buff+OnMovement owners share one generation-bound expiry. One
-- callback retires all of them in sorted order rather than one pairs() winner.
reset()
addEvent("ZuluMove",{ Type="Buff", Buff="Move Z", OnMovement=1, Unequip=1 },"ZuluMoveSet",{ [14]="Move14" })
addEvent("AlphaMove",{ Type="Buff", Buff="Move A", OnMovement=1, Unequip=1 },"AlphaMoveSet",{ [13]="Move13" })
auras["Move A"],auras["Move Z"] = true,true
movingSpeed = 7
ItemRack.ProcessBuffEvent()
check(ItemRackUser.EventStack[1] == "AlphaMove" and ItemRackUser.EventStack[2] == "ZuluMove",
  "Buff activation order must be deterministic")
ItemRack.EventFramePendingTargets = {}
movingSpeed = 0
ItemRack.ProcessBuffEvent()
check(#ItemRackUser.EventStack == 2 and #scheduled == 1,
  "stopping must retain all movement owners and schedule one shared debounce")
runScheduled()
check(#ItemRackUser.EventStack == 0, "one movement expiry must retire every stopped event")
check(ItemRack.EventFramePendingTargets[13] == "Base13"
  and ItemRack.EventFramePendingTargets[14] == "Base14",
  "movement expiry must coalesce every restoration slot")

-- A callback from the stopped epoch cannot pop frames after movement resumes.
reset()
addEvent("Move",{ Type="Buff", Buff="Move", OnMovement=1, Unequip=1 },"MoveSet",{ [13]="Move13" })
auras.Move = true
movingSpeed = 4
ItemRack.ProcessBuffEvent()
ItemRack.EventFramePendingTargets = {}
movingSpeed = 0
ItemRack.ProcessBuffEvent()
local staleGeneration = ItemRack.OnMovementGeneration
check(#scheduled == 1, "stop epoch must schedule its debounce")
movingSpeed = 4
ItemRack.ProcessBuffEvent()
runScheduled()
check(ItemRackUser.EventState.byEvent.Move ~= nil and ItemRackEvents.Move.Active,
  "stale stop callback must not pop after movement resumes")
check(ItemRack.OnMovementGeneration ~= staleGeneration,
  "movement resume must advance the callback generation")

-- A never-submitted non-restoring Buff activation is cancellation, not stale
-- future intent. This is the Unequip=false counterpart to observed keep-gear.
reset()
addEvent("KeepMove",{ Type="Buff", Buff="Keep", OnMovement=1, OnMovementDelay=false },"KeepSet",{ [13]="Keep13" })
auras.Keep = true
movingSpeed = 3
ItemRack.ProcessBuffEvent()
check(ItemRack.EventFramePendingTargets[13] == "Keep13", "keep event must initially request its target")
movingSpeed = 0
ItemRack.ProcessBuffEvent()
check(ItemRackUser.EventState.byEvent.KeepMove == nil, "instant stopped keep event must release its frame")
check(ItemRack.EventFramePendingTargets[13] == nil, "released keep event must cancel its unsubmitted target")

-- Specialization processing activates and retires every matching event in a
-- deterministic batch, rather than retaining one arbitrary eventToEquip value.
reset()
addEvent("ZuluSpec",{ Type="Specialization", Spec=1, Unequip=1 },"ZuluSpecSet",{ [14]="Spec14" })
addEvent("AlphaSpec",{ Type="Specialization", Spec=1, Unequip=1 },"AlphaSpecSet",{ [13]="Spec13" })
addEvent("SecondSpec",{ Type="Specialization", Spec=2, Unequip=1 },"SecondSpecSet",{ [15]="Spec15" })
currentSpec = 1
ItemRack.ProcessSpecializationEvent()
check(ItemRackUser.EventStack[1] == "AlphaSpec" and ItemRackUser.EventStack[2] == "ZuluSpec",
  "all current-spec events must activate in deterministic order")
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(#ItemRackUser.EventStack == 1 and ItemRackUser.EventStack[1] == "SecondSpec",
  "spec transition must remove all old owners before adding the destination owners")
check(not ItemRackEvents.AlphaSpec.Active and not ItemRackEvents.ZuluSpec.Active
  and ItemRackEvents.SecondSpec.Active, "specialization Active flags must match frame ownership")

-- GitHub #21: an explicitly selected associated set wins over a different
-- destination-spec default; the request is consumed exactly once.
reset()
addEvent("Primary",{ Type="Specialization", Spec=1, Unequip=1 },"PrimarySet",{ [13]="Primary13" })
addEvent("Secondary",{ Type="Specialization", Spec=2, Unequip=1 },"DefaultSecondary",{ [13]="Default13" })
ItemRackUser.Sets.ManualSecondary = { equip={ [13]="Manual13" } }
currentSpec = 1
ItemRack.ProcessSpecializationEvent()
ItemRack.ReleaseEventSlotsForManualChange({ [13]=true })
ItemRack.EventFramePendingTargets = {}
ItemRackUser.CurrentSet = "ManualSecondary"
ItemRack.PendingSpecSet = { setname="ManualSecondary", spec=2, expiresAt=now+15 }
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRack.PendingSpecSet == nil, "associated-set request must be consumed by the transition")
check(ItemRackUser.CurrentSet == "ManualSecondary", "destination default must not replace explicit set intent")
check(ItemRackUser.EventState.byEvent.Secondary == nil,
  "different destination default must not acquire ownership during preservation")
check(ItemRack.EventFramePendingTargets[13] == nil,
  "suppressed destination default must submit no gear target")

-- If the destination event maps to the selected set, it may adopt a logical
-- frame without generating a redundant physical move.
reset()
addEvent("SecondaryManual",{ Type="Specialization", Spec=2, Unequip=1 },"ManualSecondary",{ [13]="Manual13" })
inventory[13] = "Manual13"
ItemRackUser.CurrentSet = "ManualSecondary"
ItemRack.PendingSpecSet = { setname="ManualSecondary", spec=2, expiresAt=now+15 }
ItemRack.LastLastSpec = 1
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRackUser.EventState.byEvent.SecondaryManual ~= nil and ItemRackEvents.SecondaryManual.Active,
  "matching destination event must adopt a frame")
check(ItemRack.EventFramePendingTargets[13] == nil,
  "same-set adoption must not submit a redundant equipment move")

-- Every explicit set-equip entry converges on EquipSet. It must record manual
-- intent before a readiness/casting return; automatic and internal calls must
-- not replace that intent, and the newest manual request wins.
reset()
ItemRackUser.Sets.Initiator = { equip={} }
ItemRackUser.Sets.ManualB = { equip={} }
ItemRackUser.Sets.ManualC = { equip={} }
ItemRackUser.Sets.Automatic = { equip={} }
ItemRackUser.Sets["~Internal"] = { equip={} }
ItemRackUser.EnableQueues = "ON"
ItemRack.QueueStateReady = false
ItemRack.ScheduleQueueStateRetry = function() end
ItemRack.PendingSpecSet = { setname="Initiator", spec=2, expiresAt=now+15 }
check(ItemRack.EquipSet("ManualB") == "deferred" and
  ItemRack.PendingSpecSet.latestManualSet == "ManualB",
  "manual intent must be captured before queue readiness defers EquipSet")
ItemRack.IsEventEquipment = true
ItemRack.EquipSet("Automatic")
ItemRack.IsEventEquipment = nil
check(ItemRack.PendingSpecSet.latestManualSet == "ManualB",
  "event equipment must not supersede a pending manual specialization intent")
ItemRack.PendingQueueEquipSet = nil
ItemRack.IsDeferredEquipment = true
ItemRack.EquipSet("Automatic")
ItemRack.IsDeferredEquipment = nil
check(ItemRack.PendingSpecSet.latestManualSet == "ManualB",
  "deferred automatic equipment must not supersede manual intent")
ItemRack.PendingQueueEquipSet = nil
ItemRack.EquipSet("~Internal")
check(ItemRack.PendingSpecSet.latestManualSet == "ManualB",
  "internal restoration sets must not supersede manual intent")
ItemRack.PendingQueueEquipSet = nil
ItemRack.EquipSet("ManualC")
check(ItemRack.PendingSpecSet.latestManualSet == "ManualC",
  "multiple manual selections must use last-write-wins precedence")

-- Toggling the initiating set off is a newer manual decision too. Capture it
-- before a lock defers the restore and suppress the destination default once.
reset()
addEvent("DestinationDefault",{ Type="Specialization", Spec=2, Unequip=1 },
  "DefaultSet",{ [13]="Default13" })
ItemRackUser.Sets.Initiator = { equip={ [13]="Initial13" }, old={} }
ItemRackUser.CurrentSet = "Initiator"
ItemRack.PendingSpecSet = { setname="Initiator", spec=2, expiresAt=now+15 }
ItemRack.LastLastSpec = 1
ItemRack.SetSwapping = "Other"
ItemRack.AddSetToSetsWaiting = function() end
ItemRack.UnequipSet("Initiator")
ItemRack.SetSwapping = nil
check(ItemRack.PendingSpecSet.cancelledByManualUnequip and
  ItemRack.PendingSpecSet.latestManualSet == nil,
  "manual toggle-off must supersede a pending associated-set intent before lock deferral")
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRack.PendingSpecSet == nil and
  ItemRackUser.EventState.byEvent.DestinationDefault == nil and
  ItemRack.EventFramePendingTargets[13] == nil,
  "the expected spec transition must not immediately undo the newer manual unequip")

-- A newer manual set remains authoritative even while CurrentSet still names
-- the associated set that initiated the cast.
reset()
addEvent("Primary",{ Type="Specialization", Spec=1, Unequip=1 },"PrimarySet",{ [13]="Primary13" })
addEvent("DestinationDefault",{ Type="Specialization", Spec=2, Unequip=1 },"DefaultSet",{ [13]="Default13" })
ItemRackUser.Sets.ManualB = { equip={ [13]="ManualB13" } }
currentSpec = 1
ItemRack.ProcessSpecializationEvent()
ItemRackUser.CurrentSet = "PrimarySet"
ItemRack.PendingSpecSet = {
  setname="PrimarySet", latestManualSet="ManualB", spec=2, expiresAt=now+15,
}
ItemRack.ReleaseEventSlotsForManualChange(ItemRackUser.Sets.ManualB.equip)
ItemRack.EventFramePendingTargets = {}
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRack.PendingSpecSet == nil and
  ItemRackUser.EventState.byEvent.DestinationDefault == nil,
  "a newer queued manual set must suppress a different destination default")
check(ItemRack.EventFramePendingTargets[13] == nil,
  "suppressed destination defaults must not submit physical gear")

-- If the destination event maps to that newer manual set, it may adopt the
-- logical frame even before CurrentSet catches up.
reset()
addEvent("ManualDestination",{ Type="Specialization", Spec=2, Unequip=1 },"ManualB",{ [13]="ManualB13" })
ItemRackUser.Sets.Initiator = { equip={ [13]="Initial13" } }
inventory[13] = "ManualB13"
ItemRackUser.CurrentSet = "Initiator"
ItemRack.PendingSpecSet = {
  setname="Initiator", latestManualSet="ManualB", spec=2, expiresAt=now+15,
}
ItemRack.LastLastSpec = 1
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRackUser.EventState.byEvent.ManualDestination ~= nil and
  ItemRackEvents.ManualDestination.Active,
  "a matching destination event must adopt the newer manual set")
check(ItemRack.EventFramePendingTargets[13] == nil,
  "newer same-set adoption must avoid a redundant physical target")

-- Forced same-spec reconciliation is not proof that the in-flight cast
-- completed. Leave the request for the real transition (or its timeout).
reset()
addEvent("Primary",{ Type="Specialization", Spec=1, Unequip=1 },"PrimarySet",{ [13]="Primary13" })
ItemRackUser.PendingMarker = true
ItemRack.PendingSpecSet = { setname="PrimarySet", spec=2, expiresAt=now+15 }
ItemRack.LastLastSpec = 1
currentSpec = 1
ItemRack.ProcessSpecializationEvent(true)
check(ItemRack.PendingSpecSet ~= nil,
  "forced same-spec processing must not consume an in-flight associated-set request")

-- Expired/deleted overrides are not allowed to suppress a valid destination.
reset()
addEvent("Destination",{ Type="Specialization", Spec=2, Unequip=1 },"DefaultSet",{ [13]="Default13" })
ItemRackUser.Sets.Initiator = { equip={} }
ItemRackUser.CurrentSet = "Initiator"
ItemRack.PendingSpecSet = {
  setname="Initiator", latestManualSet="DeletedSet", spec=2, expiresAt=now-1,
}
ItemRack.LastLastSpec = 1
currentSpec = 2
ItemRack.ProcessSpecializationEvent()
check(ItemRack.PendingSpecSet == nil and ItemRackEvents.Destination.Active,
  "an expired or deleted manual override must fall back to the destination default")

-- Changing course to a different specialization consumes the stale request
-- and evaluates that specialization normally.
reset()
ItemRackUser.Sets.Initiator = { equip={} }
ItemRackUser.CurrentSet = "Initiator"
ItemRack.PendingSpecSet = { setname="Initiator", spec=2, expiresAt=now+15 }
ItemRack.LastLastSpec = 1
currentSpec = 3
ItemRack.ProcessSpecializationEvent()
check(ItemRack.PendingSpecSet == nil,
  "a transition to an unexpected specialization must consume the stale request")

-- Forever 1.60.1 (Camelot): PLAYER_TALENT_UPDATE and ACTIVE_COMBAT_CONFIG_CHANGED
-- must dispatch Specialization transitions when GetActiveTalentGroup changes.
reset()
ItemRackUser.Buttons = {}
ItemRack.Broker = {}
function GetContainerNumSlots() return 16 end
GetActiveTalentGroup = function() return currentSpec end
local activeTimers = {}
local createdFrame = {
  _events = {},
  RegisterEvent = function(self, ev) self._events[ev] = true end,
  UnregisterEvent = function(self, ev) self._events[ev] = nil end,
  UnregisterAllEvents = function(self) self._events = {} end,
  IsEventRegistered = function(self, ev) return self._events[ev] == true end,
}
ItemRackEventProcessingFrame = createdFrame
ItemRack.IsForever = function() return true end
ItemRack.StartTimer = function(name)
  activeTimers[#activeTimers + 1] = name
  if name == "SpecChangeTimer" then ItemRack.ProcessSpecializationEvent() end
end
ItemRack.StopTimer = function() end
addEvent("Primary Spec",{ Type="Specialization", Spec=1, Unequip=1 },"PrimarySet",{ [13]="Primary13" })
addEvent("Secondary Spec",{ Type="Specialization", Spec=2, Unequip=1 },"SecondarySet",{ [13]="Secondary13" })
ItemRack.LastLastSpec = 1
currentSpec = 1
ItemRack.RegisterEvents()
check(createdFrame:IsEventRegistered("PLAYER_TALENT_UPDATE") and createdFrame:IsEventRegistered("ACTIVE_COMBAT_CONFIG_CHANGED"),
  "Forever specialization registration must listen for PLAYER_TALENT_UPDATE and ACTIVE_COMBAT_CONFIG_CHANGED")
activeTimers = {}
ItemRack.ProcessingFrameOnEvent(createdFrame, "PLAYER_TALENT_UPDATE")
check(#activeTimers == 1 and activeTimers[1] == "SpecChangeTimer" and not ItemRackEvents["Secondary Spec"].Active,
  "same-spec PLAYER_TALENT_UPDATE must not equip Secondary Spec")
currentSpec = 2
ItemRack.ProcessingFrameOnEvent(createdFrame, "PLAYER_TALENT_UPDATE")
finishObservedPlan()
check(ItemRackEvents["Secondary Spec"].Active and inventory[13] == "Secondary13" and ItemRackUser.CurrentSet == "SecondarySet",
  "forever-camelot-dual-spec: PLAYER_TALENT_UPDATE on spec change must activate Secondary Spec gear")
currentSpec = 1
ItemRack.ProcessingFrameOnEvent(createdFrame, "ACTIVE_COMBAT_CONFIG_CHANGED", 101)
finishObservedPlan()
check(ItemRackEvents["Primary Spec"].Active and inventory[13] == "Primary13" and ItemRackUser.CurrentSet == "PrimarySet",
  "forever-camelot-dual-spec: ACTIVE_COMBAT_CONFIG_CHANGED on spec change must activate Primary Spec gear")

-- Regression: Primary Spec (Bis) active -> manually equip Shadow (no spec switch!) ->
-- Mount (ZoomZoom) -> Dismount/Stop -> must unroll back to Shadow (never Bis/Shadow Hybrid).
reset()
ItemRack.QueueStateReady = true
ItemRack.IsEquippedSlotStateReady = function() return true end
ItemRack.PendingQueueEquipSet = nil
ItemRack.CancelPendingQueueEquipSet = function() ItemRack.PendingQueueEquipSet = nil end
ItemRack.GetTextureBySlot = function() return "MockTex" end
ItemRack.ClearLockList = function() end
ItemRack.UpdateCombatQueue = function() end
ItemRack.AnythingLocked = function() return false end
ItemRack.HasActiveEquipmentTransaction = function() return false end
ItemRack.IsPlayerReallyDead = function() return false end
ItemRack.PreventLiveOldsetCycle = function() end
ItemRack.OrderSwaps = function() end
ItemRack.StartSetSwapTimeout = function() end
ItemRack.PreflightSetSwap = function(setname)
  local equip = ItemRackUser.Sets[setname] and ItemRackUser.Sets[setname].equip or {}
  local diff = {}
  for slot, target in pairs(equip) do
    if type(slot) == "number" and inventory[slot] ~= target then
      diff[slot] = target
    end
  end
  return diff
end
ItemRack.IterateSwapList = function(setname)
  for slot, id in pairs(ItemRack.SwapList or {}) do
    inventory[slot] = id
    ItemRack.SwapList[slot] = nil
  end
end
${extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.EndSetSwap')}

inventory = { [1]="Other1", [13]="Other13" }
addEvent("Primary Spec",{ Type="Specialization", Spec=1, Unequip=1 },"Bis",{ [1]="Bis1", [13]="Bis13" })
addEvent("Secondary Spec",{ Type="Specialization", Spec=2, Unequip=1 },"SecondarySet",{ [1]="Sec1", [13]="Sec13" })
addEvent("Mounted",{ Type="Buff", Anymount=1, OnMovement=1, OnMovementDelay=false, Unequip=1 },"ZoomZoom",{ [13]="Crop" })
ItemRackUser.Sets.Shadow = { equip={ [1]="Shadow1", [13]="Shadow13" } }
currentSpec = 1
ItemRack.LastLastSpec = 1
-- Activate Primary Spec once earlier (like previous session / SavedVariables EventStack)
ItemRack.ProcessSpecializationEvent(true)
finishObservedPlan()
check(ItemRackUser.EventStack[1] == "Primary Spec" and ItemRackUser.CurrentSet == "Bis",
  "precondition: Primary Spec frame begins on stack pointing at Bis")
-- Manually click Shadow (no spec switch!)
ItemRack.SwapList = {}
ItemRack.EquipSet("Shadow")
check(#ItemRackUser.EventStack == 0 and not ItemRackEvents["Primary Spec"].Active and ItemRackUser.CurrentSet == "Shadow",
  "spec-manual-shadow-mount-unroll: full manual Shadow equip must retire empty Primary Spec frame without re-triggering on unchanged spec")
-- Verify unchanged spec event refresh never steals Shadow back to Bis
ItemRack.ProcessSpecializationEvent()
check(#ItemRackUser.EventStack == 0 and ItemRackUser.CurrentSet == "Shadow",
  "spec-manual-shadow-mount-unroll: unchanged Spec 1 check must stay silent over manual Shadow set")
-- Mount up + move -> ZoomZoom equips Crop
scheduled = {}
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent()
now = now + 1; runScheduled()
finishObservedPlan()
check(ItemRackEvents.Mounted.Active and inventory[13] == "Crop" and ItemRackUser.EventState.baseSetName == "Shadow",
  "spec-manual-shadow-mount-unroll: Mounted over manual Shadow must anchor baseSetName to Shadow")
-- Dismount / stop -> ZoomZoom unrolls back to Shadow gear AND CurrentSet == Shadow!
movingSpeed = 0
ItemRack.ProcessBuffEvent()
finishObservedPlan()
check(#ItemRackUser.EventStack == 0 and inventory[13] == "Shadow13" and ItemRackUser.CurrentSet == "Shadow",
  "spec-manual-shadow-mount-unroll: popping Mounted must restore Shadow gear and CurrentSet without Bis hijacking")
-- Actually switching Spec 1 -> 2 -> 1 later cleanly reactivates Bis
currentSpec = 2; ItemRack.ProcessSpecializationEvent(); finishObservedPlan()
check(ItemRackEvents["Secondary Spec"].Active and ItemRackUser.CurrentSet == "SecondarySet",
  "spec-manual-shadow-mount-unroll: switching to Spec 2 activates SecondarySet")
currentSpec = 1; ItemRack.ProcessSpecializationEvent(); finishObservedPlan()
check(ItemRackEvents["Primary Spec"].Active and ItemRackUser.CurrentSet == "Bis" and inventory[13] == "Bis13",
  "spec-manual-shadow-mount-unroll: actual Spec 2 -> Spec 1 switch must reactivate Bis")

-- Regression: PopEvent (~EventFrame) AutoQueue reconciliation via production TryReconcileEventFrames
-- picks ready queued candidate BestReady in 1 swap and calls PeriodicQueueCheck after CurrentSet restores.
reset()
ItemRack.EventFrameBatchDepth = 0
ItemRack.QueueStateReady = true
ItemRack.PendingQueueEquipSet = nil
inventory = { [13]="Old13" }
addEvent("Mounted",{ Type="Buff", Anymount=1, OnMovement=1, OnMovementDelay=false, Unequip=1 },"ZoomZoom",{ [13]="Crop" })
ItemRackUser.EnableQueues = "ON"
ItemRackUser.EnablePerSetQueues = "ON"
ItemRackUser.Sets.Base = { equip={ [13]="Old13" }, QueuesEnabled={ [13]=true }, Queues={ [13]={ {id="BestReady"}, {id="Old13"} } } }
ItemRackUser.CurrentSet = "Base"
local periodicCalls = 0
local origPeriodic = ItemRack.PeriodicQueueCheck
ItemRack.PeriodicQueueCheck = function()
  if ItemRackUser.CurrentSet == "Base" then periodicCalls = periodicCalls + 1 end
end
ItemRack.GetIRString = function(v, base) return v end
ItemRack.MatchesStoredItemID = function(a, b) return a == b end
ItemRack.GetQueueContext = function(slot, setname)
  return { owner = "Base", enabled = true, list = ItemRackUser.Sets.Base.Queues[13] }
end
ItemRack.FindQueueEntryIndex = function(list, id)
  for i, entry in ipairs(list or {}) do if entry.id == id then return i end end
end
ItemRack.FindItemInBags = function(id) return id == "BestReady" and 0 or nil, 1 end
ItemRack.ShouldHoldEquippedItem = function(slot, id) return false end
ItemRack.AutoQueueItemToEquip = function(slot, baseID, enable, ready, setname, context, assumedExactID)
  if assumedExactID == "Old13" then return "BestReady", "BestReady" end
  return nil
end
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); now = now + 1; runScheduled()
check(ItemRackEvents.Mounted.Active and inventory[13] == "Crop",
  "precondition: Mounted equipped Crop over Old13 via production TryReconcileEventFrames")
movingSpeed = 0
ItemRack.ProcessBuffEvent()
check(inventory[13] == "BestReady" and ItemRackUser.CurrentSet == "Base" and periodicCalls >= 1,
  "~EventFrame AutoQueue reconciliation must equip ready candidate BestReady directly on exit and run PeriodicQueueCheck")
ItemRack.PeriodicQueueCheck = origPeriodic

-- Regression: Swimming state detection, seamless custom 'local set = "..."' preservation,
-- Set Picker assignment (Events.Set), approval guard, and exit restoration (restoreOnExit).
reset()
inventory = { [13]="Base13", [15]="Base15" }
ItemRackUser.Sets.Base = { equip={ [13]="Base13", [15]="Base15" } }
ItemRackUser.Sets.Swim = { equip={ [13]="Swim13", [15]="Swim15" } }
ItemRackUser.Sets.CustomSwim = { equip={ [13]="Custom13", [15]="Custom15" } }
ItemRackUser.Sets.OverrideSwim = { equip={ [13]="Override13", [15]="Override15" } }
ItemRackUser.Sets.Manual = { equip={ [13]="Manual13", [15]="Manual15" } }
ItemRackUser.CurrentSet = "Base"

-- 1. Script events without explicit Unequip must still set restoreOnExit = true on ScriptEventEquip/ScriptEventUnequip.
ItemRackEvents.CustomScript = { Type="Script", Trigger="PLAYER_ENTERING_WORLD", Script="EquipEventSet('Swim')" }
ItemRackUser.Events.Enabled.CustomScript = 1
local customPush = ItemRack.ScriptEventEquip("CustomScript", "Swim")
finishObservedPlan()
check(customPush and inventory[13] == "Swim13" and inventory[15] == "Swim15",
  "swimming-regression: Type=Script event must equip its target set on ScriptEventEquip")
local customPop = ItemRack.ScriptEventUnequip("CustomScript")
finishObservedPlan()
check(customPop.removed and customPop.targets[13] == "Base13" and inventory[13] == "Base13" and inventory[15] == "Base15"
  and ItemRackUser.CurrentSet == "Base",
  "swimming-regression: Type=Script event must restore prior gear and base set when popped (restoreOnExit)")

-- #47: dismount starts an async restore before Swimming takes ownership.
-- Base and Swimming share slot 14; Riding temporarily wears a different item.
reset()
ItemRack.EventFramePendingRestoredSlots = {}
ItemRackUser.Sets.Base = { equip={ [13]="Base13", [14]="Base14" } }
ItemRackUser.CurrentSet = "Base"
addEvent("Mounted",{ Type="Buff", Anymount=1, Unequip=1 },"Riding",{ [13]="Base13", [14]="Crop" })
addEvent("Swimming",{
  Type="Script", Trigger=ItemRack.DefaultEvents.Swimming.Trigger,
  Script=ItemRack.StackedSwimmingScript,
},"Swim",{ [13]="Swim13", [14]="Base14" })
ItemRack.PushEvent("Mounted")
finishObservedPlan()
check(inventory[14] == "Crop", "issue47-swim-after-dismount: first equip riding trinket")
ItemRack.PopEvent("Mounted")
local realEquipSetForShore = ItemRack.EquipSet
local shorePlanName
ItemRack.EquipSet = function(setname) shorePlanName = setname end
ItemRack.TryReconcileEventFrames()
ItemRack.EquipSet = realEquipSetForShore
check(shorePlanName and inventory[14] == "Crop",
  "issue47-swim-after-dismount: restore was submitted but client still shows riding trinket")
swimming = true
ItemRack.ProcessSwimmingEvent()
for slot,id in pairs(ItemRack.EventFramePlans[shorePlanName].targets) do inventory[slot] = id end
ItemRack.EventFramePlanFinished(shorePlanName,true)
finishObservedPlan()
check(inventory[14] == "Base14" and inventory[13] == "Swim13",
  "issue47-swim-after-dismount: swimming uses intended equipment after async settle")
swimming = false
ItemRack.ProcessSwimmingEvent()
finishObservedPlan()
check(inventory[14] == "Base14" and inventory[13] == "Base13"
  and ItemRackUser.CurrentSet == "Base" and #ItemRackUser.EventStack == 0,
  "issue47-swim-after-dismount: shoreline must not restore the expired riding gear or set")

-- 2. Default bundled Swimming script stays untouched while Set Picker Events.Set.Swimming drives
-- surface swimming (no MIRROR_TIMER_START), seabed walking (IsSubmerged without IsSwimming), and exit restore.
reset()
inventory = { [13]="Base13", [15]="Base15" }
ItemRackUser.Sets.Base = { equip={ [13]="Base13", [15]="Base15" } }
ItemRackUser.Sets.Swim = { equip={ [13]="Swim13", [15]="Swim15" } }
ItemRackUser.Sets.Manual = { equip={ [13]="Manual13", [15]="Manual15" } }
ItemRackUser.CurrentSet = "Base"
ItemRackEvents.Swimming = {
  Type="Script",
  Trigger=ItemRack.DefaultEvents.Swimming.Trigger,
  Script=ItemRack.StackedSwimmingScript,
}
ItemRackUser.Events.Enabled.Swimming = 1
ItemRackUser.Events.Set.Swimming = "Swim"
check(ItemRack.CanUseSetPickerForEvent("Swimming") == true,
  "swimming-regression: bundled canonical Swimming event must be eligible for the Set Picker")
check(ItemRackEvents.Swimming.Script == ItemRack.StackedSwimmingScript,
  "swimming-regression: Swimming Script text must remain unmodified")

swimming, submerged = true, false
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(ItemRackEvents.Swimming.Active == true and inventory[13] == "Swim13" and inventory[15] == "Swim15"
  and ItemRackUser.CurrentSet == "Swim",
  "swimming-regression: surface swimming (IsSwimming=true, no MIRROR_TIMER_START) must equip Swim via 0.5s check")

swimming, submerged = false, true
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(ItemRackEvents.Swimming.Active == true and inventory[13] == "Swim13" and inventory[15] == "Swim15",
  "swimming-regression: seabed walking (IsSwimming=false, IsSubmerged=true) must keep Swim equipped")

swimming, submerged = false, false
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(not ItemRackEvents.Swimming.Active and #ItemRackUser.EventStack == 0
  and inventory[13] == "Base13" and inventory[15] == "Base15" and ItemRackUser.CurrentSet == "Base",
  "swimming-regression: exiting water must pop Swimming and restore land gear and base CurrentSet")

-- 3. Manual swap while still swimming must not be hijacked on subsequent 0.5s ticks; leaving & re-entering re-equips.
swimming, submerged = true, false
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(inventory[13] == "Swim13", "swimming-regression: re-entering water equips Swim")
ItemRack.ReleaseEventSlotsForManualChange(ItemRackUser.Sets.Manual.equip)
inventory[13] = "Manual13"; inventory[15] = "Manual15"
ItemRackUser.CurrentSet = "Manual"
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(inventory[13] == "Manual13" and inventory[15] == "Manual15",
  "swimming-regression: manual gear change in water must hold across subsequent poll ticks")
swimming, submerged = false, false
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(inventory[13] == "Manual13" and not ItemRackEvents.Swimming.Active and #ItemRackUser.EventStack == 0,
  "swimming-regression: exiting water after manual override pops Swimming without clobbering manual gear")
swimming, submerged = true, false
ItemRack.CheckForMountedEvents()
finishObservedPlan()
check(inventory[13] == "Swim13" and ItemRackEvents.Swimming.Active == true,
  "swimming-regression: leaving water resets edge state so next entry equips Swim again")

-- 4. Existing users with 'local set = "CustomSwim"' work seamlessly without Set Picker changes,
-- and an explicit Events.Set override takes precedence over the script literal.
reset()
inventory = { [13]="Base13", [15]="Base15" }
ItemRackUser.Sets.Base = { equip={ [13]="Base13", [15]="Base15" } }
ItemRackUser.Sets.CustomSwim = { equip={ [13]="Custom13", [15]="Custom15" } }
ItemRackUser.Sets.OverrideSwim = { equip={ [13]="Override13", [15]="Override15" } }
ItemRackUser.CurrentSet = "Base"
local customSwimScript = string.gsub(ItemRack.StackedSwimmingScript, '"Name of set"', '"CustomSwim"', 1)
ItemRackEvents.Swimming = {
  Type="Script",
  Trigger="MIRROR_TIMER_START",
  Script=customSwimScript,
}
ItemRackUser.Events.Enabled.Swimming = 1
assert(ItemRack.ApproveScriptEventFromInterface("Swimming"))
check(ItemRack.ResolveSwimmingSetName("Swimming") == "CustomSwim"
  and ItemRack.GetEventSet("Swimming") == "CustomSwim",
  "swimming-regression: existing user script 'local set = \"CustomSwim\"' must resolve without UI edits")
swimming, submerged = true, true
ItemRack.ProcessingFrameOnEvent(nil, "MIRROR_TIMER_START", "BREATH")
finishObservedPlan()
check(inventory[13] == "Custom13" and inventory[15] == "Custom15" and _G.SwimmingEvent == nil,
  "swimming-regression: MIRROR_TIMER_START triggers immediate equip via ProcessSwimmingEvent without global timer leak")

ItemRackUser.Events.Set.Swimming = "OverrideSwim"
ItemRack.ProcessSwimmingEvent()
finishObservedPlan()
check(inventory[13] == "Override13" and inventory[15] == "Override15",
  "swimming-regression: explicit Events.Set override must take precedence and swap live while in water")
swimming, submerged = false, false
ItemRack.ProcessSwimmingEvent()
finishObservedPlan()
check(inventory[13] == "Base13" and inventory[15] == "Base15" and ItemRackEvents.Swimming.Script == customSwimScript,
  "swimming-regression: exit restores base gear while preserving existing user Script string intact")

-- 5. Unapproved / tampered Swimming scripts must stay blocked and disabled; non-canonical custom Script triggers still run.
reset()
inventory = { [13]="Base13" }
ItemRackUser.Sets.Base = { equip={ [13]="Base13" } }
ItemRackUser.Sets.Swim = { equip={ [13]="Swim13" } }
ItemRackUser.CurrentSet = "Base"
ItemRackEvents.Swimming = {
  Type="Script",
  Trigger="MIRROR_TIMER_START",
  Script=ItemRack.StackedSwimmingScript .. "\nTamperedSwim = 1",
}
ItemRackUser.Events.Enabled.Swimming = 1
ItemRackUser.Events.Set.Swimming = "Swim"
swimming = true
check(ItemRack.CanUseSetPickerForEvent("Swimming") == false,
  "swimming-regression: tampered Swimming script must not expose Set Picker")
local customRan = 0
function RecordCustomScriptRun() customRan = customRan + 1 end
ItemRackEvents.CustomWaterTrigger = {
  Type="Script",
  Trigger="MIRROR_TIMER_START",
  Script="RecordCustomScriptRun(); EquipEventSet('Swim')",
}
ItemRackUser.Events.Enabled.CustomWaterTrigger = 1
assert(ItemRack.ApproveScriptEventFromInterface("CustomWaterTrigger"))
ItemRack.ProcessingFrameOnEvent(nil, "MIRROR_TIMER_START", "BREATH")
finishObservedPlan()
check(ItemRackUser.Events.Enabled.Swimming == nil and _G.TamperedSwim == nil,
  "swimming-regression: unapproved Swimming script must stay blocked and disabled")
check(customRan == 1 and inventory[13] == "Swim13",
  "swimming-regression: approved non-canonical Script event on MIRROR_TIMER_START must continue executing normally")

reset()
local comparisons = 0
movingSpeed = setmetatable({}, {__lt=function() comparisons=comparisons+1; error("secret comparison") end})
function issecretvalue(value) return rawequal(value,movingSpeed) end
local fallbackMoving = ItemRack.IsPlayerMoving
${extractFunction('ItemRack/ItemRack.lua','ItemRack.IsPlayerMoving')}
ItemRack.ProcessingFrameOnEvent(nil,"PLAYER_STARTED_MOVING")
assert(fallbackMoving() and ItemRack.IsPlayerMoving())
ItemRack.ProcessingFrameOnEvent(nil,"PLAYER_STOPPED_MOVING")
assert(not fallbackMoving() and not ItemRack.IsPlayerMoving())
check(comparisons==0,"forever-secret-speed-56: even caught comparisons are blocked")
issecretvalue=nil
movingSpeed=7
check(fallbackMoving() and ItemRack.IsPlayerMoving(),"normal speed on legacy clients")

local indicator
ItemRackButton20Queue={Show=function() indicator=true end,Hide=function() indicator=false end}
ItemRackUser.Buttons={[20]=true}
ItemRackUser.Events.Enabled.Mounted=true
ItemRackUser.CurrentSet="HEAL"
ItemRackUser.Sets.HEAL={icon=135940}
local LDB={NewDataObject=function(_,_,data) return data end}
local LDBIcon={Register=function() end}
ItemRack.ShowMinimap=function() end
ItemRack.ReflectLock=function() end
${extractFunction('ItemRack/ItemRack.lua','ItemRack.GetTextureBySlot')}
${extractFunction('ItemRack/ItemRack.lua','ItemRack.InitBroker')}
ItemRack.InitBroker()
ItemRack.ReflectEventsRunning()
check(indicator and ItemRack.Broker.text=="HEAL" and ItemRack.Broker.icon==135940,
 "titan-broker-57: active events must preserve the saved set at login")
ItemRack.Broker.text,ItemRack.Broker.icon="Tank",132341
ItemRack.ReflectEventsRunning()
ItemRack.ReflectEventsRunning()
ItemRackUser.EnableEvents="OFF"
ItemRack.ReflectEventsRunning()
check(indicator==false and ItemRack.Broker.text=="Tank" and ItemRack.Broker.icon==132341,
 "titan-broker-57: event refresh must never restore stale broker data")
print(string.format("[EVENT PROCESSORS LUA] %d deterministic processor checks passed.",checks))
`, 'event-processors');

// A data-source broker display models Titan Panel ("ItemRack: <Set>") in issue #57.
runLua(String.raw`
_G.CUSTOM = "Custom"
local wornSet = "Heal"
local displayedText
local dataFields
local LDB = {
  NewDataObject = function(_, _, data)
    dataFields = data
    displayedText = data.text
    return setmetatable({}, {
      __index = data,
      __newindex = function(_, key, value)
        data[key] = value
        if key == "text" then displayedText = value end
      end,
    })
  end,
}
local LDBIcon = { Register = function() end }
ItemRackSettings = {}
ItemRackUser = {
  CurrentSet = "Heal", EnableQueues = "OFF", EnablePerSetQueues = "OFF",
  Sets = {
    Heal = { icon = 135940, equip = { [10] = "H" } },
    Tank = { icon = 132341, equip = { [10] = "T" } },
  }
}
ItemRack = {
  ShowMinimap = function() end,
  ReflectLock = function() end,
  IsSetEquipped = function(name) return wornSet == name end,
}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.InitBroker')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.GetTextureBySlot')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.UpdateCurrentSet')}
ItemRack.InitBroker()
assert(dataFields.type == "data source" and dataFields.label == "ItemRack",
  "titan-launcher-label-57: register as data source with fixed ItemRack label")
assert(displayedText == "Heal", "titan-launcher-label-57: initial display")
wornSet = "Tank"
ItemRack.UpdateCurrentSet()
assert(ItemRack.Broker.text == "Tank" and ItemRack.Broker.icon == 132341,
  "titan-launcher-label-57: recognized tank set")
assert(displayedText == "Tank" and dataFields.label == "ItemRack",
  "titan-launcher-label-57: text follows set changes while label stays fixed")
ItemRack.UnresolvedEquippedSlots = {[10]=true}
wornSet = "Heal"
ItemRack.UpdateCurrentSet()
assert(displayedText == "Tank", "titan-launcher-label-57: unresolved inventory preserves text")
ItemRack.UnresolvedEquippedSlots = {}
ItemRackUser.EnablePerSetQueues = "ON"
ItemRackUser.EnableQueues = "ON"
ItemRack.QueueStateReady = true
ItemRack.UpdateCurrentSet()
assert(displayedText == "Tank (Heal)" and dataFields.label == "ItemRack",
  "titan-launcher-label-57: hybrid text updates while label stays fixed")
wornSet = nil
ItemRack.UpdateCurrentSet()
assert(displayedText == "Custom" and dataFields.label == "ItemRack",
  "titan-launcher-label-57: custom text updates while label stays fixed")
ItemRackUser.CurrentSet = nil
ItemRack.InitBroker()
assert(displayedText == "Custom" and dataFields.label == "ItemRack",
  "titan-launcher-label-57: initial text without a selected set falls back to Custom")
print("[TITAN LAUNCHER LABEL] titan-launcher-label-57 passed.")
`, 'titan-launcher-label-57');

// Verify ItemRack.lua's top-level Forever GetNumSpecGroups -> GetNumTalentGroups shim directly
const coreSource = fs.readFileSync('ItemRack/ItemRack.lua', 'utf8');
const shimMatch = /(if not GetActiveTalentGroup[\s\S]*?elseif _G\.GetNumSpecGroups then[\s\S]*?end\s*\nend)/.exec(coreSource);
if (!shimMatch) throw new Error('Missing GetNumSpecGroups shim in ItemRack/ItemRack.lua');
runLua(String.raw`
ItemRack = {}
local specActive = 1
local specGroups = 2
GetNumTalentGroups = nil
GetActiveTalentGroup = nil
function GetNumSpecGroups() return specGroups end
C_SpecializationInfo = {
  GetActiveSpecGroup = function() return specActive end,
  SetActiveSpecGroup = function(idx) specActive = idx end,
}
wowver, wowbuild, wowtoc = "1.60.1", "70959", 16001
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.IsForever')}
${shimMatch[1]}
assert(GetActiveTalentGroup and GetActiveTalentGroup() == 1, "Forever GetActiveTalentGroup must alias C_SpecializationInfo.GetActiveSpecGroup")
assert(GetNumTalentGroups and GetNumTalentGroups() == 2, "forever-dual-spec: GetNumTalentGroups must fall back to global GetNumSpecGroups")
print('[FOREVER SPEC SHIM LUA] Global GetNumSpecGroups fallback passed.')
`, 'forever-num-spec-groups-shim');

// Performance audit regression:
// 1. SpecChangeTimer is one-shot (stops & hides ItemRackFrame after firing once)
// 2. ItemRack.OnUpdate reverse iteration does not skip adjacent expiring timers or kill self-rearming timers
// 3. RegisterEvents / ProcessingFrameOnEvent scopes UNIT_AURA to player unless a UNIT_AURA Script event is enabled,
//    gates MountedEventsTicker on Anymount/Swimming events, and caches ProcessScriptTriggers loadstring chunks
// 4. PeriodicQueueCheck skips AnythingLocked when queues are idle, AnythingLocked reuses ItemLocation without
//    GetContainerItemInfo allocations, and QueueFieldProxy reuses per-set proxy tables
const equipFile = 'ItemRack/ItemRackEquip.lua';
const queueFile = 'ItemRack/ItemRackQueue.lua';
runLua(String.raw`
local checks = 0
local function check(cond, msg)
  assert(cond, msg)
  checks = checks + 1
end

ItemRack = { TimerPool = {}, Timers = {}, DebugTags = {} }
ItemRackFrame = {
  shown = false,
  Show = function(self) self.shown = true end,
  Hide = function(self) self.shown = false end,
  IsVisible = function(self) return self.shown end,
}
${['CreateTimer','IsTimerActive','StartTimer','StopTimer','OnUpdate','RegisterPlayerUnitEvent',
  'GetQueueContext','QueueFieldProxy','GetQueues','GetQueuesEnabled']
  .map(n => extractFunction('ItemRack/ItemRack.lua', n === 'QueueFieldProxy' ? n : `ItemRack.${n}`)).join('\n')}
${fs.readFileSync('ItemRack/ItemRackQueuePolicy.lua', 'utf8')}

-- 1 & 2) Timer pool: simultaneous one-shot expiry + self-rearming timer + one-shot SpecChangeTimer
local firedA, firedB, firedRearm = 0, 0, 0
ItemRack.CreateTimer('OneShotA', function() firedA = firedA + 1 end, 0.5)
ItemRack.CreateTimer('OneShotB', function() firedB = firedB + 1 end, 0.5)
ItemRack.CreateTimer('SelfRearm', function()
  firedRearm = firedRearm + 1
  if firedRearm == 1 then ItemRack.StartTimer('SelfRearm', 0.2) end
end, 0.5)
ItemRack.StartTimer('OneShotA')
ItemRack.StartTimer('OneShotB')
ItemRack.StartTimer('SelfRearm')
check(ItemRackFrame.shown == true, 'starting timers must show ItemRackFrame')
ItemRack.OnUpdate(ItemRackFrame, 0.6)
check(firedA == 1 and firedB == 1,
  'perf-audit: reverse OnUpdate iteration must fire both simultaneous one-shot timers without skipping')
check(ItemRack.IsTimerActive('OneShotA') == nil and ItemRack.IsTimerActive('OneShotB') == nil,
  'perf-audit: completed one-shot timers must be removed')
check(firedRearm == 1 and ItemRack.IsTimerActive('SelfRearm') ~= nil and ItemRackFrame.shown == true,
  'perf-audit: self-rearming one-shot timer must stay active after re-arming inside its callback')
ItemRack.OnUpdate(ItemRackFrame, 0.3)
check(firedRearm == 2 and #ItemRack.Timers == 0 and ItemRackFrame.shown == false,
  'perf-audit: ItemRackFrame must Hide once the final one-shot timer finishes')

local eventsSource = ${JSON.stringify(fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8'))}
check(eventsSource:find('ItemRack%.CreateTimer%("SpecChangeTimer",ItemRack%.ProcessSpecializationEvent,0%.5%)') ~= nil,
  'perf-audit: SpecChangeTimer must be registered as a one-shot timer (no repeating rep=1 flag)')

-- 3) RegisterEvents / ProcessingFrameOnEvent UNIT_AURA scoping, MountedEventsTicker gating, and loadstring cache
local loadstringCalls = 0
local realLoadstring = loadstring or load
loadstring = function(chunk, ...)
  loadstringCalls = loadstringCalls + 1
  return realLoadstring(chunk, ...)
end

local unitRegistrations = {}
local globalRegistrations = {}
local tickersCreated = 0
C_Timer = {
  NewTicker = function(interval, cb)
    tickersCreated = tickersCreated + 1
    return { interval = interval, cb = cb, cancelled = false, Cancel = function(self) self.cancelled = true end }
  end,
  After = function(_, cb) end,
}

local bagSlotReads = 0
function GetContainerNumSlots(b)
  bagSlotReads = bagSlotReads + 1
  return 16
end
function IsInInstance() return false, 'none' end
function GetInstanceInfo() return nil end
function GetRealZoneText() return '' end
function GetSubZoneText() return '' end
function UnitClass() return 'WARRIOR', 'WARRIOR' end
function InCombatLockdown() return false end
function GetShapeshiftForm() return 0 end
function GetNumShapeshiftForms() return 0 end
function GetUnitSpeed() return 0 end
function CanDualWield() return false end
function UnitIsDeadOrGhost() return false end
function IsMounted() return false end
function UnitOnTaxi() return false end
function IsSwimming() return false end
function IsSubmerged() return false end
function GetTime() return 50 end
StaticPopupDialogs = {}

ItemRackUser = {
  EnableEvents = 'ON',
  EnableQueues = 'OFF',
  EnablePerSetQueues = 'ON',
  CurrentSet = 'MainSet',
  Buttons = {},
  Sets = {
    MainSet = { equip = { [13] = '100' }, Queues = { [13] = { { id='100' } } }, QueuesEnabled = { [13] = true } },
    AltSet = { equip = { [13] = '200' }, Queues = { [13] = { { id='200' } } }, QueuesEnabled = { [13] = false } },
  },
  Events = { Enabled = {}, Set = {} },
}
ItemRackSettings = {}
ItemRackEvents = {}
ItemRackEventProcessingFrame = {
  _events = {},
  RegisterEvent = function(self, ev) self._events[ev] = true; globalRegistrations[ev] = (globalRegistrations[ev] or 0) + 1 end,
  RegisterUnitEvent = function(self, ev, unit) self._events[ev] = true; unitRegistrations[ev] = unit end,
  UnregisterEvent = function(self, ev) self._events[ev] = nil end,
  UnregisterAllEvents = function(self) self._events = {}; unitRegistrations = {}; globalRegistrations = {} end,
  IsEventRegistered = function(self, ev) return self._events[ev] == true end,
}
ItemRack.Debug = function() end
ItemRack.Print = function() end
ItemRack.ReflectEventsRunning = function() end
ItemRack.IsForever = function() return false end
ItemRack.FindPlayerAura = function() return nil end
ItemRack.GetID = function() return 0 end
ItemRack.PreflightSetSwap = function() return true end
ItemRack.UpdateCurrentSet = function() end
ItemRack.Broker = {}
${fs.readFileSync('ItemRack/ItemRackEventState.lua', 'utf8')}
${fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8')}

ItemRack.InitEvents()
ItemRackEvents.MyBuff = { Type = 'Buff', Buff = 'Power Infusion', Unequip = 1 }
ItemRackUser.Events.Enabled.MyBuff = true
ItemRackUser.Events.Set.MyBuff = 'AltSet'
tickersCreated = 0
ItemRack.RegisterEvents()
check(unitRegistrations.UNIT_AURA == 'player' and globalRegistrations.UNIT_AURA == nil,
  'perf-audit: Buff events without UNIT_AURA Script triggers must use RegisterUnitEvent("UNIT_AURA", "player")')
check(tickersCreated == 0 and ItemRack.MountedEventsTicker == nil,
  'perf-audit: MountedEventsTicker must stay stopped when no Anymount or Swimming event is enabled')

bagSlotReads = 0
ItemRack.StopTimer('EventsBuffTimer')
ItemRack.ProcessingFrameOnEvent(ItemRackEventProcessingFrame, 'UNIT_AURA', 'raid12')
check(bagSlotReads == 0 and ItemRack.IsTimerActive('EventsBuffTimer') == nil,
  'perf-audit: non-player UNIT_AURA must exit immediately without querying bags or starting EventsBuffTimer')

ItemRack.ProcessingFrameOnEvent(ItemRackEventProcessingFrame, 'UNIT_AURA', 'player')
check(ItemRack.IsTimerActive('EventsBuffTimer') ~= nil,
  'perf-audit: player UNIT_AURA must still arm EventsBuffTimer')
ItemRack.StopTimer('EventsBuffTimer')

-- Enable Anymount + approved UNIT_AURA Script trigger and verify global registration + loadstring caching
ItemRackEvents.MountBuff = { Type = 'Buff', Anymount = 1, Unequip = 1 }
ItemRackUser.Events.Enabled.MountBuff = true
ItemRackUser.Events.Set.MountBuff = 'AltSet'
_G.ScriptAuraHits = 0
ItemRackEvents.TargetAuraWatch = {
  Type = 'Script',
  Trigger = 'UNIT_AURA',
  Script = 'if arg1 == "target" then ScriptAuraHits = ScriptAuraHits + 1 end',
}
ItemRackUser.Events.Enabled.TargetAuraWatch = true
assert(ItemRack.ApproveScriptEventFromInterface('TargetAuraWatch'))
ItemRack.RegisterEvents()
check(globalRegistrations.UNIT_AURA == 1 and ItemRack.MountedEventsTicker ~= nil,
  'perf-audit: UNIT_AURA Script trigger must enable global UNIT_AURA and Anymount must start MountedEventsTicker')

loadstringCalls = 0
for _ = 1, 5 do
  ItemRack.ProcessingFrameOnEvent(ItemRackEventProcessingFrame, 'UNIT_AURA', 'target')
end
check(_G.ScriptAuraHits == 5 and loadstringCalls == 1,
  'perf-audit: ProcessScriptTriggers must compile unchanged Script once across repeated firings (got '..tostring(loadstringCalls)..')')

-- Edit & re-approve script -> cache must invalidate and compile the updated script once at runtime
ItemRackEvents.TargetAuraWatch.Script = 'if arg1 == "target" then ScriptAuraHits = ScriptAuraHits + 10 end'
assert(ItemRack.ApproveScriptEventFromInterface('TargetAuraWatch'))
loadstringCalls = 0
ItemRack.ProcessingFrameOnEvent(ItemRackEventProcessingFrame, 'UNIT_AURA', 'target')
ItemRack.ProcessingFrameOnEvent(ItemRackEventProcessingFrame, 'UNIT_AURA', 'target')
check(_G.ScriptAuraHits == 25 and loadstringCalls == 1,
  'perf-audit: editing Script text must invalidate compiled cache and recompile once across repeated firings')
loadstring = realLoadstring

-- 4) PeriodicQueueCheck idle fast-return, AnythingLocked ItemLocation reuse, and QueueFieldProxy cache
local lockChecks = 0
local containerInfoCalls = 0
function CursorHasItem() return false end
function IsInventoryItemLocked() return false end
function SpellIsTargeting() return false end
function GetContainerItemInfo()
  containerInfoCalls = containerInfoCalls + 1
  return nil
end
local lockedBagSlot = nil
local createdLocations = 0
ItemLocation = {
  CreateEmpty = function()
    createdLocations = createdLocations + 1
    return {
      SetBagAndSlot = function(self, b, s) self.b, self.s = b, s end,
    }
  end,
}
C_Item = {
  DoesItemExist = function(loc) return loc.b == 2 and (loc.s == 3 or loc.s == 4) end,
  IsLocked = function(loc) return lockedBagSlot and loc.b == lockedBagSlot[1] and loc.s == lockedBagSlot[2] or false end,
}
${extractFunction(equipFile, 'ItemRack.AnythingLocked')}
local rawAnythingLocked = ItemRack.AnythingLocked
ItemRack.AnythingLocked = function()
  lockChecks = lockChecks + 1
  return rawAnythingLocked()
end
${extractFunction(queueFile, 'ItemRack.PeriodicQueueCheck')}

ItemRack.QueueStateReady = true
ItemRackUser.EnableQueues = 'OFF'
ItemRack.PeriodicQueueCheck()
check(lockChecks == 0, 'perf-audit: PeriodicQueueCheck must not scan bag locks when EnableQueues is OFF')

ItemRackUser.EnableQueues = 'ON'
ItemRackUser.CurrentSet = 'AltSet' -- AltSet has QueuesEnabled[13] = false
ItemRack.PeriodicQueueCheck()
check(lockChecks == 0, 'perf-audit: PeriodicQueueCheck must not scan bag locks when zero slots are enabled')

check(rawAnythingLocked() == nil and createdLocations == 1 and containerInfoCalls == 0,
  'perf-audit: AnythingLocked must reuse one ItemLocation and allocate zero GetContainerItemInfo tables')
lockedBagSlot = { 2, 4 }
check(rawAnythingLocked() == 1 and createdLocations == 1 and containerInfoCalls == 0,
  'perf-audit: AnythingLocked ItemLocation probe must detect locked bag items without GetContainerItemInfo')

ItemRackUser.CurrentSet = 'MainSet'
local q1, q2 = ItemRack.GetQueues(), ItemRack.GetQueues()
local e1, e2 = ItemRack.GetQueuesEnabled(), ItemRack.GetQueuesEnabled()
check(rawequal(q1, q2) and rawequal(e1, e2) and e1[13] == true,
  'perf-audit: QueueFieldProxy must reuse per-set proxy tables and resolve active context')
ItemRackUser.CurrentSet = 'AltSet'
check(ItemRack.GetQueuesEnabled()[13] == false,
  'perf-audit: cached QueueFieldProxy must reflect CurrentSet switches accurately')

print(string.format('[PERF AUDIT TIMERS EVENTS & PROXIES LUA] %d timer, UNIT_AURA, script-cache, lock and proxy checks passed.', checks))
`, 'performance-audit-timers-events-and-proxies');

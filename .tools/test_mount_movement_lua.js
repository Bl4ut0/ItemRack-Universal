const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

const reducer = fs.readFileSync('ItemRack/ItemRackEventState.lua', 'utf8');
const events = fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8');

runLua(String.raw`
local now = 100
local movingSpeed = 0
local mounted = false
local combat = false
local bagsReady = 16
local automaticBlocked = false
local dead = false
local inventory = { [13]="Base13", [14]="Base14" }
local scheduled = {}
local secretSpeed

function IsMounted() return mounted end
function UnitOnTaxi() return false end
function GetTime() return now end
function InCombatLockdown() return combat end
function GetContainerNumSlots() return bagsReady end
function UnitIsDeadOrGhost() return dead end
function IsInInstance() return false, nil end
function GetUnitSpeed()
  if secretSpeed then return secretSpeed end
  return movingSpeed
end
function IsSwimming() return false end
function IsSubmerged() return false end
function GetRealZoneText() return "" end
function GetSubZoneText() return "" end
function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,nil end
function UnitClass() return "WARRIOR","WARRIOR" end
function GetShapeshiftForm() return 0 end
function GetNumShapeshiftForms() return 0 end
function GetActiveTalentGroup() return 1 end
function CanDualWield() return false end
C_AddOns, C_Spell, C_Talent = nil, nil, nil
C_Timer = {
  After = function(delay, callback)
    table.insert(scheduled, { delay=delay, callback=callback })
  end,
  NewTicker = function() return { Cancel=function() end } end,
  NewTimer = function(_, callback) return { Cancel=function() end } end,
}
AuraUtil = { FindAuraByName = function() return nil end }

ItemRack = {
  BuildID = "MountMovementTest",
  Debug = function() end,
  Print = function() end,
  GetID = function(slot) return inventory[slot] or 0 end,
  IsAutomaticSwapBlocked = function() return automaticBlocked end,
  UpdateCurrentSet = function() end,
  ReflectEventsRunning = function() end,
  CreateTimer = function() end,
  StartTimer = function(name)
    if name == "EventsBuffTimer" then ItemRack.ProcessBuffEvent() end
  end,
  StopTimer = function() end,
  QueueStateReady = true,
  IsEquippedSlotStateReady = function() return true end,
  MatchesStoredItemID = function(a, b) return a == b end,
  AnythingLocked = function() return false end,
  HasActiveEquipmentTransaction = function() return false end,
  IsPlayerReallyDead = function() return dead end,
  PreventLiveOldsetCycle = function() end,
  OrderSwaps = function() end,
  StartSetSwapTimeout = function() end,
  ClearLockList = function() end,
  UpdateCombatQueue = function() end,
  GetTextureBySlot = function() return "MockTex" end,
  CancelPendingQueueEquipSet = function() ItemRack.PendingQueueEquipSet = nil end,
  ProcessCombatQueue = function() end,
  RefreshQuickAccessMenuSnapshots = function() end,
  ProcessPendingSetBinding = function() end,
  SwapList = {},
  SetsWaiting = {},
  CombatQueue = {},
  PreflightSetSwap = function(setname)
    local equip = ItemRackUser.Sets[setname] and ItemRackUser.Sets[setname].equip or {}
    local diff = {}
    for slot, target in pairs(equip) do
      if type(slot) == "number" and inventory[slot] ~= target then
        diff[slot] = target
      end
    end
    return diff
  end,
  IterateSwapList = function()
    for slot, id in pairs(ItemRack.SwapList or {}) do
      inventory[slot] = id
      ItemRack.SwapList[slot] = nil
    end
  end,
}
ItemRackSettings = { EventsVersion=20 }
ItemRackUser = {
  EnableEvents="ON", EnableQueues="OFF",
  Events={ Enabled={}, Set={} }, Sets={}, EventStack={},
}
ItemRackEvents = {}

${reducer}
${events}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.IsPlayerMoving')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.FindPlayerAura')}
${extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.EquipSet')}
${extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.EndSetSwap')}
${extractFunction('ItemRack/ItemRackEquip.lua', 'ItemRack.IsSetEquipped')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.OnLeavingCombatOrDeath')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.DelayedCombatQueue')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.RunAllEvents')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.PollMovement')}

local checks = 0
local function check(value, message)
  assert(value, message)
  checks = checks + 1
end
local function runScheduled()
  local guard = 0
  while #scheduled > 0 do
    guard = guard + 1
    assert(guard < 40, "scheduled callbacks must settle")
    local pending = table.remove(scheduled, 1)
    pending.callback()
  end
end
local function settleMount()
  now = now + 1
  runScheduled()
end
local function wearing(id) return inventory[13] == id end
local function reset()
  now = 100
  movingSpeed = 0
  mounted = false
  combat = false
  bagsReady = 16
  automaticBlocked = false
  dead = false
  secretSpeed = nil
  issecretvalue = nil
  inventory = { [13]="Base13", [14]="Base14" }
  scheduled = {}
  ItemRackUser = {
    EnableEvents="ON", EnableQueues="OFF", CurrentSet="Base",
    Events={ Enabled={ Mounted=1 }, Set={ Mounted="MountSet" } },
    Sets={
      Base={ equip={ [13]="Base13", [14]="Base14" } },
      MountSet={ equip={ [13]="Crop", [14]="Base14" } },
    },
    EventStack={},
    EventState=ItemRack.EventFrames.NewState(),
  }
  ItemRackEvents = {
    Mounted={ Type="Buff", Anymount=1, OnMovement=1, OnMovementDelay=false, Unequip=1 },
  }
  ItemRack.EventFramePendingTargets = {}
  ItemRack.EventFramePendingRevision = nil
  ItemRack.EventFramePendingSetName = nil
  ItemRack.EventFramePendingDisableSound = nil
  ItemRack.EventFramePendingRestoredSlots = {}
  ItemRack.EventFramePlans = {}
  ItemRack.EventFrameBatchDepth = 0
  ItemRack.EventFramePlanActive = nil
  ItemRack.EventFramePlanBlockedReason = nil
  ItemRack.EventFrameBlockedActivations = {}
  ItemRack.EventGenerations = {}
  ItemRack.LastOnMovementState = nil
  ItemRack.OnMovementGeneration = nil
  ItemRack.OnMovementDelayElapsedGeneration = nil
  ItemRack.PendingOnMovementGeneration = nil
  ItemRack.LastZoneChangeTime = nil
  ItemRack.PlayerIsMoving = nil
  ItemRack.SwapList = {}
  ItemRack.SetsWaiting = {}
  ItemRack.CombatQueue = {}
  ItemRack.SetSwapping = nil
  ItemRack.NowCasting = nil
  ItemRack.PendingQueueEquipSet = nil
  ItemRack.ForceSpecializationCheck = nil
  ItemRack.QueueStateReady = true
  ItemRack.ResetMountEventStability()
end
local function enableSecretSpeed()
  secretSpeed = setmetatable({}, {
    __lt=function() error("secret comparison") end,
    __le=function() error("secret comparison") end,
    __eq=function() error("secret comparison") end,
  })
  issecretvalue = function(value) return rawequal(value, secretSpeed) end
end

-- Happy path: mounted+moving equips the mount set; stopping restores Base.
reset()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent()
settleMount()
check(wearing("Crop") and ItemRackEvents.Mounted.Active,
  "mount-move-stop: mounted and moving must equip the mount set")
movingSpeed = 0
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(wearing("Base13") and not ItemRackUser.EventState.byEvent.Mounted,
  "mount-move-stop: stopping while mounted must restore the pre-mount set")

-- Happy path: dismount while the mount set is worn restores Base.
reset()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
mounted, movingSpeed = false, 0
ItemRack.CheckForMountedEvents()
check(wearing("Base13"),
  "mount-dismount: dismounting must restore the pre-mount set")

-- Secret speed uses movement events and never compares the secret value.
reset()
enableSecretSpeed()
mounted = true
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STARTED_MOVING")
settleMount()
check(wearing("Crop"),
  "secret-speed: STARTED_MOVING must equip the mount set when speed is secret")
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(wearing("Base13"),
  "secret-speed: STOPPED_MOVING must restore the pre-mount set")

-- Missed STOPPED_MOVING while mounted and actually stationary, with readable
-- speed. The 0.5s mounted poller must re-derive movement and restore Base.
reset()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
check(wearing("Crop"), "missed-stop-readable: precondition mount set")
movingSpeed = 0
ItemRack.PlayerIsMoving = true
ItemRack.CheckForMountedEvents()
check(wearing("Base13"),
  "missed-stop-readable: mounted poller must restore Base when speed is 0")

-- Missed STOPPED_MOVING with secret speed: PlayerIsMoving stays true until a
-- later stop/dismount/world settle. Dismounting must still restore Base from
-- the actually worn mount-set items.
reset()
enableSecretSpeed()
mounted = true
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STARTED_MOVING"); settleMount()
check(wearing("Crop"), "missed-stop-secret: precondition mount set")
ItemRack.PlayerIsMoving = true
mounted = false
ItemRack.CheckForMountedEvents()
check(wearing("Base13"),
  "missed-stop-secret: dismount must restore Base even if PlayerIsMoving stayed true")

-- Movement events that arrive while automatic swaps are suspended must still
-- update PlayerIsMoving, otherwise Forever secret-speed fallback stays stuck.
reset()
enableSecretSpeed()
mounted = true
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STARTED_MOVING"); settleMount()
automaticBlocked = true
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(ItemRack.PlayerIsMoving == false,
  "blocked-stop-event: STOPPED_MOVING must record not-moving during a world hold")
automaticBlocked = false
mounted = true
movingSpeed = 0
ItemRack.ProcessBuffEvent()
check(wearing("Base13"),
  "blocked-stop-event: after the hold, mounted stationary must restore Base")

-- Bags-not-ready must not drop movement state either.
reset()
enableSecretSpeed()
mounted = true
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STARTED_MOVING"); settleMount()
bagsReady = 0
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(ItemRack.PlayerIsMoving == false,
  "bags-not-ready-stop: STOPPED_MOVING must record not-moving before bag readiness")

-- Combat: stop/dismount while fighting queues the restore; leaving combat
-- must apply it. A regen that still reports lockdown must heal on the delayed
-- combat-queue pass.
reset()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
combat = true
mounted, movingSpeed = false, 0
ItemRack.CheckForMountedEvents()
check(wearing("Crop"),
  "combat-dismount: restore must wait while InCombatLockdown")
combat = false
ItemRack.OnLeavingCombatOrDeath()
check(wearing("Base13"),
  "combat-dismount: PLAYER_REGEN_ENABLED must restore Base")

reset()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
combat = true
mounted, movingSpeed = false, 0
ItemRack.CheckForMountedEvents()
-- Forever can fire PLAYER_REGEN_ENABLED before lockdown lifts.
ItemRack.OnLeavingCombatOrDeath()
check(wearing("Crop"),
  "combat-dismount-late-lockdown: restore still waits while lockdown remains")
combat = false
ItemRack.DelayedCombatQueue()
check(wearing("Base13"),
  "combat-dismount-late-lockdown: delayed combat queue must finish the restore")

-- Stuck state: dismounted, not moving, mount-set items still worn, event
-- frame already gone. Automation must restore Base from equipped items.
reset()
inventory[13] = "Crop"
ItemRackUser.CurrentSet = "MountSet"
ItemRackUser.EventRestoreSet = "Base"
ItemRackUser.EventRestoreGear = { [13]="Base13", [14]="Base14" }
mounted, movingSpeed = false, 0
ItemRack.ProcessBuffEvent()
ItemRack.CheckForMountedEvents()
check(wearing("Base13"),
  "stuck-dismounted-mount-set: must restore Base by comparing worn items")

-- After that stuck state, mount -> move -> stop must still restore Base
-- rather than snapshotting the mount set as its own restore target.
reset()
inventory[13] = "Crop"
ItemRackUser.CurrentSet = "MountSet"
ItemRackUser.EventRestoreSet = "Base"
ItemRackUser.EventRestoreGear = { [13]="Base13", [14]="Base14" }
mounted, movingSpeed = false, 0
ItemRack.ProcessBuffEvent()
ItemRack.CheckForMountedEvents()
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
check(wearing("Crop"), "stuck-then-cycle: remount+move wears the mount set")
movingSpeed = 0
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(wearing("Base13"),
  "stuck-then-cycle: stop after recovery must restore Base, not the mount set")
mounted = false
ItemRack.CheckForMountedEvents()
check(wearing("Base13"),
  "stuck-then-cycle: later dismount must keep Base equipped")

-- Reload while dismounted and still wearing the mount set.
reset()
inventory[13] = "Crop"
ItemRackUser.CurrentSet = "MountSet"
ItemRackUser.EventRestoreSet = "Base"
ItemRackUser.EventRestoreGear = { [13]="Base13", [14]="Base14" }
ItemRackUser.EventState = ItemRack.EventFrames.NewState()
ItemRack.PlayerIsMoving = nil
mounted, movingSpeed = false, 0
ItemRack.ResetMountEventStability()
ItemRack.RunAllEvents("reload")
check(wearing("Base13"),
  "reload-dismounted-mount-set: reload must restore Base from worn items")

-- Manual primary-set hotkey while stuck must leave a recoverable automation
-- state: the next mount/move/stop cycle restores Base.
reset()
inventory[13] = "Crop"
ItemRackUser.CurrentSet = "MountSet"
ItemRack.EquipSet("Base")
check(wearing("Base13"), "manual-hotkey: primary set equips")
mounted, movingSpeed = true, 7
ItemRack.ProcessBuffEvent(); settleMount()
check(wearing("Crop"), "manual-hotkey: remount+move equips mount set")
movingSpeed = 0
ItemRack.ProcessingFrameOnEvent(nil, "PLAYER_STOPPED_MOVING")
check(wearing("Base13"), "manual-hotkey: stop restores Base")

print(string.format("[MOUNT MOVEMENT LUA] %d mount/move/stop/dismount/combat/reload checks passed.", checks))
`, 'reported-mount-set-stuck-automation');

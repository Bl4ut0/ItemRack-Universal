const { extractFunction, runLua } = require('./lib/lua_harness');
const fs = require('fs');

runLua(String.raw`
local checks = 0
local function check(cond, msg)
  assert(cond, msg)
  checks = checks + 1
end

local currentZone = 'Elwynn Forest'
local currentSubZone = ''
local instanceType = 'none'
local inCombat = false
local mounted = false
local inventory = { [13] = 'Base13', [14] = 'Base14', [15] = 'Base15' }

function GetRealZoneText() return currentZone end
function GetSubZoneText() return currentSubZone end
function IsInInstance() return instanceType ~= 'none', instanceType end
function GetInstanceInfo() return nil end
function InCombatLockdown() return inCombat end
function UnitIsDeadOrGhost() return false end
function IsMounted() return mounted end
function UnitOnTaxi() return false end
function IsSwimming() return false end
function IsSubmerged() return false end
function GetContainerNumSlots() return 16 end
function GetTime() return 100 end
function GetShapeshiftForm() return 0 end
function GetNumShapeshiftForms() return 0 end
function GetUnitSpeed() return 0 end
function CanDualWield() return false end
function UnitClass() return 'WARRIOR', 'WARRIOR' end
StaticPopupDialogs = {}
C_Timer = { After = function(_, cb) end, NewTicker = function() return { Cancel = function() end } end }

local registeredEvents = {}
ItemRackEventProcessingFrame = {
  RegisterEvent = function(self, ev) registeredEvents[ev] = true end,
  RegisterUnitEvent = function(self, ev, unit) registeredEvents[ev] = unit end,
  UnregisterEvent = function(self, ev) registeredEvents[ev] = nil end,
  UnregisterAllEvents = function(self) registeredEvents = {} end,
  IsEventRegistered = function(self, ev) return registeredEvents[ev] ~= nil end,
}

ItemRack = {
  BuildID = 'BiomeTest',
  Debug = function() end,
  Print = function() end,
  ReflectEventsRunning = function() end,
  IsForever = function() return true end,
  CreateTimer = function() end,
  StartTimer = function() end,
  StopTimer = function() end,
  GetID = function(slot) return inventory[slot] or 0 end,
  IsAutomaticSwapBlocked = function() return false end,
  IsPlayerReallyDead = function() return false end,
  HasActiveEquipmentTransaction = function() return false end,
  AnythingLocked = function() return false end,
  UpdateCurrentSet = function() end,
  FindPlayerAura = function() return nil end,
  PreflightSetSwap = function() return true end,
  Broker = {},
}

ItemRackUser = {
  EnableEvents = 'ON',
  CurrentSet = 'BaseSet',
  Buttons = {},
  Sets = {
    BaseSet = { equip = { [13] = 'Base13', [14] = 'Base14', [15] = 'Base15' } },
    HauntedSet = { equip = { [14] = 'Haunted14' } },
    DesertMountSet = { equip = { [13] = '274648:0:0:0:0:0:0:0' } }, -- The Desert Rose
    CitySocialSet = { equip = { [15] = 'SocialCloak15' } },
  },
  Events = {
    Enabled = {},
    Set = {},
  },
}
ItemRackEvents = {}
ItemRackSettings = { EventsVersion = 20 }

local swapHistory = {}
function ItemRack.EquipSet(setname)
  local set = ItemRackUser.Sets[setname]
  if set and set.equip then
    for slot, id in pairs(set.equip) do
      inventory[slot] = id
    end
  end
  swapHistory[#swapHistory + 1] = setname
  if ItemRack.EventFramePlanFinished then
    ItemRack.EventFramePlanFinished(setname, true)
  end
end
function ItemRack.QueueEventFrameTargets(result)
  if not result or not result.targets then return end
  for slot, target in pairs(result.targets) do
    inventory[slot] = target
  end
end

${fs.readFileSync('ItemRack/ItemRackBiomesForever.lua', 'utf8')}
${fs.readFileSync('ItemRack/ItemRackEventState.lua', 'utf8')}
${fs.readFileSync('ItemRack/ItemRackEvents.lua', 'utf8')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.OnEnteringCombat')}
${extractFunction('ItemRack/ItemRack.lua', 'ItemRack.RunAllEvents')}

ItemRack.InitEvents()

-- 1) Multi-tag zone matching: Swamp of Sorrows -> Forest + Swamp + Haunted
local sosBiomes = ItemRack.GetActiveBiomes('Swamp of Sorrows', '')
check(sosBiomes.Forest and sosBiomes.Swamp and sosBiomes.Haunted and not sosBiomes.Desert,
  'biome: Swamp of Sorrows must match Forest, Swamp, and Haunted simultaneously')

-- 2) Native C_Biome API integration merges cleanly with curated tags
C_Biome = { GetActiveBiomes = function() return { 'Volcanic', Snow = true } end }
local nativeBiomes = ItemRack.GetActiveBiomes('Elwynn Forest', '')
check(nativeBiomes.Volcanic and nativeBiomes.Snow and nativeBiomes.Forest,
  'biome: C_Biome.GetActiveBiomes must merge with zone tags')
C_Biome = nil

-- 3) Biome event activation & clean unwind
ItemRackEvents.HauntedBiome = { Type = 'Biome', Biomes = { Haunted = true }, Unequip = 1 }
ItemRackUser.Events.Enabled.HauntedBiome = 1
ItemRackUser.Events.Set.HauntedBiome = 'HauntedSet'
ItemRack.RegisterEvents()
check(registeredEvents.ZONE_CHANGED_NEW_AREA and registeredEvents.ZONE_CHANGED_INDOORS and registeredEvents.PLAYER_ENTERING_WORLD,
  'biome: RegisterEvents must register zone and world entry events for Biome')
check(inventory[14] == 'Base14' and not ItemRackEvents.HauntedBiome.Active,
  'biome: Elwynn Forest must not activate HauntedBiome')

currentZone = 'Tirisfal Glades'
ItemRack.ProcessBiomeEvent('ZONE_CHANGED_NEW_AREA')
check(ItemRackEvents.HauntedBiome.Active == true and inventory[14] == 'Haunted14',
  'biome: entering Tirisfal Glades must activate HauntedBiome and equip Haunted14')

currentZone = 'Elwynn Forest'
ItemRack.ProcessBiomeEvent('ZONE_CHANGED_NEW_AREA')
check(not ItemRackEvents.HauntedBiome.Active and inventory[14] == 'Base14',
  'biome: leaving Tirisfal Glades must unwind HauntedBiome back to Base14')

-- 4) DualState event: The Desert Rose (Desert Biome + Mounted) with zero polling
ItemRackEvents.DesertBiome = { Type = 'Biome', Biomes = { Desert = true }, Unequip = 1 }
ItemRackEvents.MountedState = { Type = 'Buff', Anymount = 1, Unequip = 1 }
ItemRackEvents.DesertRose = { Type = 'DualState', RequiresAll = { 'DesertBiome', 'MountedState' }, Unequip = 1 }
ItemRackUser.Events.Enabled.DesertBiome = 1
ItemRackUser.Events.Enabled.MountedState = 1
ItemRackUser.Events.Enabled.DesertRose = 1
ItemRackUser.Events.Set.DesertRose = 'DesertMountSet'
ItemRack.RegisterEvents()

-- Entering Tanaris (Desert) while unmounted must NOT equip The Desert Rose
currentZone = 'Tanaris'
ItemRack.ProcessBiomeEvent('ZONE_CHANGED_NEW_AREA')
check(ItemRackEvents.DesertBiome.Active == true and not ItemRackEvents.DesertRose.Active and inventory[13] == 'Base13',
  'dual-state: Desert biome alone without Mounted must not equip The Desert Rose')

-- Mounting in Tanaris must activate DesertRose and equip The Desert Rose (274648)
ItemRackEvents.MountedState.Active = true
ItemRack.EvaluateDualStateEvents()
check(ItemRackEvents.DesertRose.Active == true and inventory[13] == '274648:0:0:0:0:0:0:0',
  'dual-state: Desert biome + Mounted must equip The Desert Rose (274648)')

-- Dismounting in Tanaris must unwind The Desert Rose back to Base13
ItemRackEvents.MountedState.Active = nil
ItemRack.EvaluateDualStateEvents()
check(not ItemRackEvents.DesertRose.Active and inventory[13] == 'Base13',
  'dual-state: dismounting in Desert must unwind The Desert Rose back to Base13')

-- 5) Social / City set with OutOfCombatOnly
ItemRackEvents.CitySocial = { Type = 'Biome', Biomes = { City = true }, OutOfCombatOnly = 1, Unequip = 1 }
ItemRackUser.Events.Enabled.CitySocial = 1
ItemRackUser.Events.Set.CitySocial = 'CitySocialSet'
currentZone = 'Stormwind City'
ItemRack.ProcessBiomeEvent('ZONE_CHANGED_NEW_AREA')
check(ItemRackEvents.CitySocial.Active == true and inventory[15] == 'SocialCloak15',
  'social: Stormwind City out of combat must equip CitySocialSet')

inCombat = true
ItemRack.ProcessBiomeEvent('PLAYER_REGEN_DISABLED')
check(not ItemRackEvents.CitySocial.Active,
  'social: entering combat with OutOfCombatOnly must deactivate CitySocial')

-- Production combat enter/exit never used to re-evaluate Biome events.
inCombat = false
ItemRack.ProcessBiomeEvent('ZONE_CHANGED_NEW_AREA')
check(ItemRackEvents.CitySocial.Active == true and inventory[15] == 'SocialCloak15',
  'social: leaving the combat fixture must restore CitySocial before the production path check')
inCombat = true
ItemRack.OnEnteringCombat()
check(not ItemRackEvents.CitySocial.Active,
  'social: OnEnteringCombat must drop an OutOfCombatOnly biome set')
inCombat = false
ItemRack.inCombat = nil
ItemRack.RunAllEvents('OnLeavingCombatOrDeath')
ItemRack.TryReconcileEventFrames(true)
check(ItemRackEvents.CitySocial.Active == true and inventory[15] == 'SocialCloak15',
  'social: combat exit RunAllEvents must restore the OutOfCombatOnly biome set')

print(string.format('[BIOME & DUAL-STATE LUA] %d Forever biome, C_Biome, DualState (Desert Rose) and Social checks passed.', checks))
`, 'biome-and-dual-state');

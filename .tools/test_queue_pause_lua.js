const fs = require('fs');
const assert = require('assert');
const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression for GitHub #40: /itemrack pause <slot> keeps a slot's manual hold and choice
// through set swaps from macros, AutoQueue leaves the slot alone until resumed, and the
// "Pause applies to all sets" setting limits a pause to the set it was used in.
const queueFile = 'ItemRack/ItemRackQueue.lua';
const equipFile = 'ItemRack/ItemRackEquip.lua';
const fns = [
  extractFunction(queueFile, 'ItemRack.IsQueuePaused'),
  extractFunction(queueFile, 'ItemRack.SetQueuePausedIcon'),
  extractFunction(queueFile, 'ItemRack.PauseQueue'),
  extractFunction(queueFile, 'ItemRack.ResumeQueue'),
].join('\n');

runLua(String.raw`
ItemRack = {}
ItemRack.Printed = {}
function ItemRack.Print(msg) ItemRack.Printed[#ItemRack.Printed + 1] = msg end
ItemRackUser = { CurrentSet = "Fish" }
ItemRackSettings = { QueuePauseAllSets = "ON" }
${fns}

-- 1. Pause and resume toggle the slot's state and reject bad slots.
assert(ItemRack.PauseQueue(5) == true and ItemRack.IsQueuePaused(5), "PauseQueue must mark the slot paused")
assert(ItemRack.PauseQueue(25) == false and not ItemRack.IsQueuePaused(25), "slot 25 must be rejected")
assert(ItemRack.ResumeQueue(5) == true and not ItemRack.IsQueuePaused(5), "ResumeQueue must clear the pause")
assert(ItemRack.ResumeQueue(-1) == false, "slot -1 must be rejected")

-- 2. All sets (default): the pause holds across set changes.
ItemRack.PauseQueue(6)
ItemRackUser.CurrentSet = "Combat"
assert(ItemRack.IsQueuePaused(6), "with Pause applies to all sets, a pause holds in another set")
ItemRack.ResumeQueue(6)

-- 3. This set only: the pause holds in the set it was used in and not in another set.
ItemRackSettings.QueuePauseAllSets = "OFF"
ItemRackUser.CurrentSet = "Fish"
ItemRack.PauseQueue(7)
assert(ItemRack.IsQueuePaused(7), "a per-set pause holds in the set it was used in")
ItemRackUser.CurrentSet = "Combat"
assert(not ItemRack.IsQueuePaused(7), "a per-set pause must not hold in another set")
ItemRackUser.CurrentSet = "Fish"
assert(ItemRack.IsQueuePaused(7), "a per-set pause holds again when its set returns")
`, 'queue-pause-scope');

// The set-swap clear and AutoQueue both go through the helper.
const equipSource = fs.readFileSync(equipFile, 'utf8');
assert.ok(equipSource.includes('ItemRack.IsQueuePaused and ItemRack.IsQueuePaused(i)'),
  'EquipSet must skip the manual hold and burnt-item clear for paused slots');
const queueSource = fs.readFileSync(queueFile, 'utf8');
const autoQueueStart = queueSource.indexOf('function ItemRack.ProcessAutoQueue(slot)');
const autoQueueBody = queueSource.slice(autoQueueStart, autoQueueStart + 900);
assert.ok(autoQueueBody.includes('if ItemRack.IsQueuePaused and ItemRack.IsQueuePaused(slot) then'),
  'ProcessAutoQueue must skip paused slots');

// Persistence: the pause lives in ItemRackUser (saved per character), so a reload that reads the
// saved tables back must still hold the slot.
runLua(String.raw`
ItemRack = {}
ItemRack.Printed = {}
function ItemRack.Print(msg) ItemRack.Printed[#ItemRack.Printed + 1] = msg end
ItemRackUser = { CurrentSet = "Fish" }
ItemRackSettings = { QueuePauseAllSets = "OFF" }
${extractFunction(queueFile, 'ItemRack.IsQueuePaused')}
${extractFunction(queueFile, 'ItemRack.SetQueuePausedIcon')}
${extractFunction(queueFile, 'ItemRack.PauseQueue')}
${extractFunction(queueFile, 'ItemRack.ResumeQueue')}

ItemRack.PauseQueue(9)
local saved = { QueuePaused = ItemRackUser.QueuePaused, QueuePausedSet = ItemRackUser.QueuePausedSet }
ItemRackUser = { CurrentSet = "Fish", QueuePaused = saved.QueuePaused, QueuePausedSet = saved.QueuePausedSet }
assert(ItemRack.IsQueuePaused(9), "a pause must survive a reload")
ItemRackUser.CurrentSet = "Combat"
assert(not ItemRack.IsQueuePaused(9), "a reloaded per-set pause must still only hold in its own set")
ItemRackUser.CurrentSet = "Fish"
ItemRack.ResumeQueue(9)
assert(not ItemRack.IsQueuePaused(9), "resume must clear a reloaded pause")
`, 'queue-pause-reload');

// The queue icon turns red while paused and clears on resume.
runLua(String.raw`
ItemRack = {}
ItemRack.Printed = {}
function ItemRack.Print(msg) ItemRack.Printed[#ItemRack.Printed + 1] = msg end
ItemRackUser = { CurrentSet = "Fish" }
ItemRackSettings = { QueuePauseAllSets = "ON" }
ItemRackButton5Queue = { r = 1, g = 1, b = 1, SetVertexColor = function(self, r, g, b) self.r, self.g, self.b = r, g, b end, SetDesaturated = function(self) end }
${fns}

ItemRack.PauseQueue(5)
assert(ItemRackButton5Queue.g == 0.5 and ItemRackButton5Queue.r == 1, "a paused slot's queue icon must turn red")
ItemRack.ResumeQueue(5)
assert(ItemRackButton5Queue.g == 1 and ItemRackButton5Queue.b == 1, "a resumed slot's queue icon must clear back to white")
`, 'queue-pause-icon');

console.log('test_queue_pause_lua: all checks passed');

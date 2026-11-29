const fs = require('fs');
const assert = require('assert');
const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression for GitHub #40: /itemrack pause <slot> keeps a slot's manual hold and choice
// through set swaps from macros, and AutoQueue leaves the slot alone until /itemrack resume.
const queueFile = 'ItemRack/ItemRackQueue.lua';
const equipFile = 'ItemRack/ItemRackEquip.lua';

runLua(String.raw`
ItemRack = {}
ItemRack.Printed = {}
function ItemRack.Print(msg) ItemRack.Printed[#ItemRack.Printed + 1] = msg end
${extractFunction(queueFile, 'ItemRack.PauseQueue')}
${extractFunction(queueFile, 'ItemRack.ResumeQueue')}

-- 1. Pause and resume toggle the slot's state.
assert(ItemRack.PauseQueue(5) == true and ItemRack.QueuePaused[5] == true, "PauseQueue must mark the slot paused")
assert(ItemRack.PauseQueue(25) == false and ItemRack.QueuePaused[25] == nil, "slot 25 must be rejected")
assert(ItemRack.ResumeQueue(5) == true and ItemRack.QueuePaused[5] == nil, "ResumeQueue must clear the pause")
assert(ItemRack.ResumeQueue(-1) == false, "slot -1 must be rejected")
`, 'queue-pause-state');

// The set-swap clear skips paused slots, and AutoQueue returns early for them. Both run inside
// large functions, so they are checked against the source text.
const equipSource = fs.readFileSync(equipFile, 'utf8');
assert.ok(/type\(i\) == "number" and not \(ItemRack\.QueuePaused and ItemRack\.QueuePaused\[i\]\)/.test(equipSource),
  'EquipSet must skip the manual hold and burnt-item clear for paused slots');
const queueSource = fs.readFileSync(queueFile, 'utf8');
const autoQueueStart = queueSource.indexOf('function ItemRack.ProcessAutoQueue(slot)');
const autoQueueBody = queueSource.slice(autoQueueStart, autoQueueStart + 600);
assert.ok(autoQueueBody.includes('if ItemRack.QueuePaused and ItemRack.QueuePaused[slot] then return end'),
  'ProcessAutoQueue must skip paused slots');

console.log('test_queue_pause_lua: all checks passed');

const fs = require('fs');
const assert = require('assert');
const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression for GitHub #19: large cooldown numbers can use a chosen client font, and the
// options button cycles through the fonts with the default unchanged.
const coreFile = 'ItemRack/ItemRack.lua';
const optFile = 'ItemRackOptions/ItemRackOptions.lua';
const core = fs.readFileSync(coreFile, 'utf8');

// The font list is a table in ItemRack.lua; take it from the source so the test checks the real list.
const listMatch = core.match(/ItemRack\.CooldownFonts = \{ ([^}]*) \}/);
assert.ok(listMatch, 'ItemRack.CooldownFonts must be defined in ItemRack.lua');
const labelsMatch = core.match(/ItemRack\.CooldownFontLabels = \{([\s\S]*?)\n\}/);
assert.ok(labelsMatch, 'ItemRack.CooldownFontLabels must be defined in ItemRack.lua');

runLua(String.raw`
ItemRack = {}
ItemRackSettings = {}
ItemRack.CooldownFonts = { ${listMatch[1]} }
ItemRack.CooldownFontLabels = {${labelsMatch[1]}}
${extractFunction(coreFile, 'ItemRack.GetCooldownFontPath')}

-- Default is the existing font, and an unknown saved value falls back to it.
assert(ItemRack.GetCooldownFontPath() == "Fonts\\FRIZQT__.TTF", "default large-number font must be Friz Quadrata")
ItemRackSettings.CooldownFont = "ARIALN.TTF"
assert(ItemRack.GetCooldownFontPath() == "Fonts\\ARIALN.TTF", "a chosen font must be used")
ItemRackSettings.CooldownFont = "NOT_A_FONT.TTF"
assert(ItemRack.GetCooldownFontPath() == "Fonts\\FRIZQT__.TTF", "an unknown font must fall back to the default")
`, 'cooldown-font-path');

const optSource = fs.readFileSync(optFile, 'utf8');
runLua(String.raw`
ItemRack = {}
ItemRackSettings = { CooldownFont = "FRIZQT__.TTF" }
ItemRack.CooldownFonts = { ${listMatch[1]} }
ItemRack.CooldownFontLabels = {${labelsMatch[1]}}
ItemRack.Reflected = 0
function ItemRack.ReflectCooldownFont() ItemRack.Reflected = ItemRack.Reflected + 1 end
ItemRackOptCooldownFontText = { SetText = function(self, t) self.text = t end }
ItemRackOpt = {}
${extractFunction(optFile, 'ItemRackOpt.UpdateCooldownFontButton')}
${extractFunction(optFile, 'ItemRackOpt.CycleCooldownFont')}

-- Cycling walks the list in order and wraps back to the first font.
ItemRackOpt.CycleCooldownFont()
assert(ItemRackSettings.CooldownFont == "ARIALN.TTF", "first click must move to Arial Narrow")
assert(ItemRackOptCooldownFontText.text == "Font: Arial Narrow", "the button label must show the chosen font")
ItemRackOpt.CycleCooldownFont()
ItemRackOpt.CycleCooldownFont()
ItemRackOpt.CycleCooldownFont()
assert(ItemRackSettings.CooldownFont == "FRIZQT__.TTF", "the fourth click must wrap back to Friz Quadrata")
assert(ItemRack.Reflected == 4, "every cycle must refresh the large-number font")
`, 'cooldown-font-cycle');

// Defaults and the migration for existing installs must include the new setting.
assert.ok(/CooldownFont = "FRIZQT__\.TTF", -- client font file/.test(core), 'default setting must be declared');
assert.ok(/ItemRackSettings\.CooldownFont = ItemRackSettings\.CooldownFont or "FRIZQT__\.TTF"/.test(core),
  'existing installs must receive the default font');
assert.ok(optSource.includes('opt.button == ItemRackOptCooldownFont'), 'the font button must be account-scoped in tooltips');

console.log('test_cooldown_font_lua: all checks passed');

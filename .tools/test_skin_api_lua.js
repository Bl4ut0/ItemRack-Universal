const fs = require('fs');
const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression: ItemRack's public skin hooks. Theme addons subscribe to menu frames and
// buttons; a listener that paints the backdrop disables ItemRack's built-in backdrop;
// a broken listener never stops the others; the EllesmereUI bridge only applies when
// Ellesmere's skin is registered.
const skinsSource = fs.readFileSync('ItemRack/ItemRackSkins.lua', 'utf8');
const applyBackdrop = extractFunction('ItemRack/ItemRack.lua', 'ItemRack.ApplyMenuFrameBackdrop');

runLua(String.raw`
local errors = {}
geterrorhandler = function() return function(msg) errors[#errors + 1] = msg end end

ItemRack = {}
-- No EllesmereUI for the first pass.
EllesmereUI = nil

${applyBackdrop}

-- Load the real skin API file, as the game does at startup.
do
${skinsSource}
end

-- 1. Notify delivers to every listener with the documented fields.
local seen = {}
ItemRack.Skins.RegisterListener(function(d) seen[#seen + 1] = d end, { name = "alpha" })
local frame = { name = "menu" }
ItemRack.Skins.Notify("MenuFrame", frame, "menu")
assert(#seen == 1 and seen[1].regionType == "MenuFrame" and seen[1].region == frame and seen[1].menu == "menu",
  "listeners must receive regionType, region and menu")
assert(ItemRack.Skins.OwnsBackdrop() == false, "a listener without replacesBackdrop must not take over the backdrop")

-- 2. A late registration is replayed for regions that already exist.
local late = {}
ItemRack.Skins.RegisterListener(function(d) late[#late + 1] = d.regionType end, { name = "late" })
assert(#late == 1 and late[1] == "MenuFrame", "late listeners must see menus that already exist")

-- 3. A throwing listener is reported and does not stop the others.
ItemRack.Skins.RegisterListener(function() error("boom") end, { name = "broken" })
local after = 0
ItemRack.Skins.RegisterListener(function() after = after + 1 end, { name = "after" })
ItemRack.Skins.Notify("MenuButton", { name = "button" }, "pinned")
assert(after >= 1, "a broken listener must not stop later listeners")
assert(#errors >= 1 and string.find(errors[1], "broken", 1, true), "the error must name the listener")

-- 4. The built-in backdrop still paints when no listener owns it.
local painted = 0
local plain = { SetBackdrop = function() painted = painted + 1 end,
  SetBackdropBorderColor = function() end, SetBackdropColor = function() end }
ItemRack.ApplyMenuFrameBackdrop(plain, false)
assert(painted == 1, "the built-in backdrop must apply when no listener owns it")

-- 5. A listener with replacesBackdrop takes ownership: the built-in backdrop stops.
ItemRack.Skins.RegisterListener(function() end, { name = "owner", replacesBackdrop = true })
assert(ItemRack.Skins.OwnsBackdrop() == true, "replacesBackdrop must mark the backdrop as owned")
painted = 0
ItemRack.ApplyMenuFrameBackdrop(plain, false)
assert(painted == 0, "the built-in backdrop must not paint once a listener owns it")

-- 6. Bad registrations are ignored rather than raised.
assert(ItemRack.Skins.RegisterListener("not a function") == nil, "non-function listeners must be ignored")
`, 'skin-api-listeners');

runLua(String.raw`
local calls = {}
local buttonKeep = nil
local S = {
  Panel = function(f) calls[#calls + 1] = "Panel" end,
  Button = function(f, keep) calls[#calls + 1] = "Button"; buttonKeep = keep end,
}
local registered = nil
EllesmereUI = { RegisterSkin = function(name, cb) registered = name; cb(S) end }

ItemRack = {}
${skinsSource}

assert(registered == "ItemRack", "the EllesmereUI bridge must register under ItemRack")
assert(ItemRack.Skins.OwnsBackdrop() == true, "the EllesmereUI bridge must take over the backdrop")
local menuIcon, barIcon = {}, {}
_G["ItemRackButton3Icon"] = menuIcon
_G["ItemRackButton3ItemRackIcon"] = barIcon
local function Btn(name) return { GetName = function() return name end } end
ItemRack.Skins.Notify("MenuFrame", {}, "menu")
ItemRack.Skins.Notify("MenuButton", Btn("ItemRackButton3"), "menu")
assert(calls[1] == "Panel" and calls[2] == "Button", "menus must be skinned with Panel and buttons with Button")
assert(buttonKeep[1] == "Icon" and buttonKeep[2] == "Count" and buttonKeep[3] == "HotKey",
  "menu buttons must keep their icon, count and hotkey")
local quick = Btn("ItemRackButton5")
ItemRack.Skins.Notify("QuickButton", quick, "bar")
assert(calls[3] == "Button", "quick buttons must be skinned with Button")
local quickIcon = {}
_G["ItemRackButton6ItemRackIcon"] = quickIcon
local quick6 = Btn("ItemRackButton6")
ItemRack.Skins.Notify("QuickButton", quick6, "bar")
assert(quick6.Icon == quickIcon, "quick buttons must map their ItemRackIcon so it survives the skin")
`, 'skin-api-ellesmere');

console.log('test_skin_api_lua: all checks passed');

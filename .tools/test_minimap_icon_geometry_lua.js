const { extractFunction, runLua } = require('./lib/lua_harness');

// Regression: the minimap split icon must stay inside the minimap button at any size,
// and a solid icon must restore the geometry that was there before the split.
// Covers the LibDBIcon default 31px button and a 21px button shrunk by EllesmereUI,
// which previously spilled past the edges because of hardcoded 17px/7,-6 values.
const file = 'ItemRack/ItemRack.lua';
const names = [
  'ItemRack.CaptureIconGeometry',
  'ItemRack.GetIconBox',
  'ItemRack.SetMinimapButtonVisual',
  'ItemRack.RestoreMinimapButtonVisual',
];
const functions = names.map((name) => extractFunction(file, name)).join('\n');

runLua(String.raw`
unpack = unpack or table.unpack
CUSTOM = "Custom"
ItemRack = {}
ItemRackUser = { Sets = { A = { icon = "Icon_A" }, B = { icon = "Icon_B" } } }
${functions}

local function NewTexture()
  local t = { points = {}, w = 0, h = 0, tc = { 0, 1, 0, 1 }, shown = false }
  function t:ClearAllPoints() self.points = {} end
  function t:SetPoint(p, rel, rp, x, y) self.points[#self.points + 1] = { p, rel, rp, x or 0, y or 0 } end
  function t:GetNumPoints() return #self.points end
  function t:GetPoint(i) local p = self.points[i]; if p then return p[1], p[2], p[3], p[4], p[5] end end
  function t:SetSize(w, h) self.w = w; self.h = h end
  function t:GetSize() return self.w, self.h end
  function t:SetWidth(w) self.w = w end
  function t:SetTexCoord(...) self.tc = { ... } end
  function t:GetTexCoord() return unpack(self.tc) end
  function t:SetTexture(v) self.tex = v end
  function t:SetVertexColor() end
  function t:Show() self.shown = true end
  function t:Hide() self.shown = false end
  return t
end

-- Builds the minimap button with the given button size and icon geometry, as LibDBIcon / Ellesmere would leave it.
local function Build(size, points, w, h)
  local button = { size = size }
  function button:GetWidth() return self.size end
  function button:GetHeight() return self.size end
  function button:CreateTexture() return NewTexture() end
  button.icon = NewTexture()
  button.icon.UpdateCoord = function(self) end
  for _, p in ipairs(points) do button.icon:SetPoint(p[1], button, p[2], p[3], p[4]) end
  -- points entries are { point, relativePoint, x, y }
  button.icon:SetSize(w, h)
  _G["LibDBIcon10_ItemRack"] = button
  return button
end

-- Returns every edge of a texture relative to the button's top-left, as left/top/right/bottom.
local function Bounds(tex)
  local p, rel, rp, x, y = tex:GetPoint(1)
  local w, h = tex:GetSize()
  return x, y, x + w, y - h
end

local function AssertInside(button, tex, label)
  local l, t, r, b = Bounds(tex)
  assert(l >= 0 and t <= 0 and r <= button.size and b >= -button.size,
    label .. " spills outside the " .. button.size .. "px minimap button: " .. l .. "," .. t .. " to " .. r .. "," .. b)
end

local function SameGeometry(tex, points, w, h, label)
  assert(tex:GetNumPoints() == #points, label .. " point count changed")
  for i, p in ipairs(points) do
    local pt, rel, rp, x, y = tex:GetPoint(i)
    assert(pt == p[1] and rel == p[2] and rp == p[3] and x == p[4] and y == p[5],
      label .. " anchor " .. i .. " was not restored")
  end
  local tw, th = tex:GetSize()
  assert(tw == w and th == h, label .. " size was not restored")
end

-- Ellesmere-shrunk 21px button: icon inset 3px on both sides, 15px square.
local shrunk = Build(21, { { "TOPLEFT", "TOPLEFT", 3, -3 }, { "BOTTOMRIGHT", "BOTTOMRIGHT", -3, 3 } }, 15, 15)
-- Copy of the original anchors, taken before the split.
local shrunkOriginal = {}
for i = 1, shrunk.icon:GetNumPoints() do shrunkOriginal[i] = { shrunk.icon:GetPoint(i) } end

ItemRack.SetMinimapButtonVisual("A", "B")
AssertInside(shrunk, shrunk.icon, "21px split left half")
AssertInside(shrunk, shrunk.SplitIcon, "21px split right half")
assert(shrunk.icon:GetNumPoints() == 1 and shrunk.SplitIcon:GetNumPoints() == 1,
  "split halves must each be anchored once")

ItemRack.SetMinimapButtonVisual("A", nil)
assert(shrunk.icon:GetNumPoints() == #shrunkOriginal, "21px solid restore must put back the original anchors")
for i, p in ipairs(shrunkOriginal) do
  local pt, rel, rp, x, y = shrunk.icon:GetPoint(i)
  assert(pt == p[1] and rel == p[2] and rp == p[3] and x == p[4] and y == p[5],
    "21px solid restore anchor " .. i .. " must match the anchor captured before the split")
end
assert(shrunk.SplitIcon.shown == false and shrunk.Divider.shown == false, "solid icon must hide split pieces")
assert(shrunk.icon.UpdateCoord ~= nil and shrunk.icon._ItemRackOrigUpdateCoord == nil, "solid icon must restore LibDBIcon UpdateCoord")

-- LibDBIcon default 31px button: 17px icon at 7,-6.
local native = Build(31, { { "TOPLEFT", "TOPLEFT", 7, -6 } }, 17, 17)
local nativeCopy = { { native.icon:GetPoint(1) } }

ItemRack.SetMinimapButtonVisual("A", "B")
AssertInside(native, native.icon, "31px split left half")
AssertInside(native, native.SplitIcon, "31px split right half")

ItemRack.SetMinimapButtonVisual("A", nil)
SameGeometry(native.icon, nativeCopy, 17, 17, "31px native icon")

-- A solid icon that was never split must not be moved at all.
local untouched = Build(21, { { "TOPLEFT", "TOPLEFT", 3, -3 } }, 15, 15)
ItemRack.SetMinimapButtonVisual("A", nil)
local pt, _, _, ux, uy = untouched.icon:GetPoint(1)
assert(untouched.icon:GetNumPoints() == 1 and pt == "TOPLEFT" and ux == 3 and uy == -3,
  "a never-split solid icon must keep its geometry")
`, 'minimap-icon-geometry');

// Source-level guard: no hardcoded LibDBIcon inset may be written back.
const source = require('fs').readFileSync(file, 'utf8');
const assert = require('assert');
assert.ok(!/SetPoint\("TOPLEFT", button, "TOPLEFT", 7, -6\)/.test(source), 'minimap icon must not hardcode the 7,-6 inset');
assert.ok(!/SetSize\(17, 17\)/.test(source.slice(source.indexOf('function ItemRack.SetMinimapButtonVisual'), source.indexOf('function ItemRack.UpdateCurrentSet'))), 'minimap icon must not hardcode a 17px size');
assert.ok(!/CircleMask/.test(source.slice(source.indexOf('function ItemRack.SetMinimapButtonVisual'), source.indexOf('function ItemRack.UpdateCurrentSet'))), 'minimap icon must not use a mask override');

console.log('test_minimap_icon_geometry_lua: all checks passed');

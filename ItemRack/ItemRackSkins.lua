-- Public skin hooks for ItemRack menus.
--
-- Theme addons subscribe with ItemRack.Skins.RegisterListener(fn, opts). Each listener
-- receives { regionType = "MenuFrame" | "MenuButton", region = frame, menu = "menu" | "pinned" }
-- when ItemRack builds or rebuilds a menu. Listeners already registered see every
-- region that exists at registration time, so a late registration still skins open menus.
--
-- Listeners must be idempotent: ItemRack notifies again on every menu rebuild.
-- A listener that paints the menu backdrop itself passes opts.replacesBackdrop = true;
-- ItemRack then leaves its built-in backdrop alone for every menu frame.

ItemRack = ItemRack or {}
ItemRack.Skins = ItemRack.Skins or { listeners = {}, known = {}, ownsBackdrop = false }
local Skins = ItemRack.Skins

local function Deliver(entry, details)
	local ok, err = pcall(entry.fn, details)
	if not ok and type(geterrorhandler) == "function" then
		geterrorhandler()("ItemRack skin listener '" .. entry.name .. "': " .. tostring(err))
	end
end

-- Registers a listener. opts.name identifies the theme in error reports.
function Skins.RegisterListener(fn, opts)
	if type(fn) ~= "function" then return nil end
	opts = opts or {}
	local entry = {
		fn = fn,
		name = opts.name or "unnamed",
		replacesBackdrop = opts.replacesBackdrop and true or false,
	}
	table.insert(Skins.listeners, entry)
	if entry.replacesBackdrop then Skins.ownsBackdrop = true end
	for _, details in pairs(Skins.known) do
		Deliver(entry, details)
	end
	return entry
end

-- True when a registered listener paints menu backdrops itself.
function Skins.OwnsBackdrop()
	return Skins.ownsBackdrop
end

-- Called by ItemRack when a menu frame or menu button is built or rebuilt.
function Skins.Notify(regionType, region, menu)
	if not region then return end
	local details = { regionType = regionType, region = region, menu = menu }
	Skins.known[region] = details
	for _, entry in ipairs(Skins.listeners) do
		Deliver(entry, details)
	end
end

-- Ellesmere's Button fades every region unless keepKeys names a field on the frame, and
-- ItemRack's icon, count and hotkey are global frames named after the button. Map them to
-- fields so the icon survives the skin.
local function SkinButton(S, button)
	local name = button:GetName() or ""
	if not button.Icon then button.Icon = _G[name .. "Icon"] or _G[name .. "ItemRackIcon"] end
	if not button.Count then button.Count = _G[name .. "Count"] end
	if not button.HotKey then button.HotKey = _G[name .. "HotKey"] end
	S.Button(button, { "Icon", "Count", "HotKey" })
end

-- EllesmereUI skins ItemRack only when the user has its third-party skinning on for ItemRack.
-- The callback runs at login (or at once if registered later), and when it does not run
-- ItemRack keeps its built-in look.
if EllesmereUI and EllesmereUI.RegisterSkin then
	EllesmereUI.RegisterSkin("ItemRack", function(S)
		Skins.RegisterListener(function(details)
			if details.regionType == "MenuFrame" then
				S.Panel(details.region)
			elseif details.regionType == "MenuButton" or details.regionType == "QuickButton" then
				SkinButton(S, details.region)
			end
		end, { name = "EllesmereUI", replacesBackdrop = true })
	end)
end

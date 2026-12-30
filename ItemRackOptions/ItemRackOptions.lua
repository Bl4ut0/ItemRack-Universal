local _

ItemRackOpt = {
	Icons = {}, -- list of all icons possible for a set
	Inv = {}, -- 0-19 currently chosen items per slot
	HoldInv = {}, -- 0-19 ItemRackOpt.Inv held when picking set
	SetList = {}, -- numerically-indexed list of set names
	selectedIcon = 0,
	selectedIconIndex = nil,
	prevFrame = nil, -- previous subframe a frame should return to (ItemRackOptSubFrame1-x)
	numSubFrames = 9, -- number of subframes
	slotOrder = {1,2,3,15,5,4,19,9,16,17,18,0,14,13,12,11,8,7,6,10,6,7,8,11,12,13,14,0,18,17,16,9,19,4,5,15,3,2},
	currentMarquee = 1,
	SpecDirty = false,
	SetModified = false,
}

ItemRackOpt.FallbackSetIcon = "Interface\\Icons\\INV_Misc_QuestionMark"

function ItemRackOpt.NormalizeSetIcon(texture)
	if type(texture) == "number" then
		return texture > 0 and texture or ItemRackOpt.FallbackSetIcon
	end
	if type(texture) == "string" and texture ~= "" then
		return texture
	end
	return ItemRackOpt.FallbackSetIcon
end

function ItemRackOpt.GetQualityColor(quality)
	quality = quality or 1
	local getter = type(GetItemQualityColor) == "function" and GetItemQualityColor
		or (C_Item and C_Item.GetItemQualityColor)
	if type(getter) == "function" then
		local r,g,b = getter(quality)
		if r ~= nil and g ~= nil and b ~= nil then return r,g,b end
	end
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if color and color.r ~= nil and color.g ~= nil and color.b ~= nil then
		return color.r,color.g,color.b
	end
	return 1,1,1
end

function ItemRackOpt.GetVersionBadge(version)
	return tostring(version or "Dev"):lower():find("beta",1,true) and "IRU-B" or "IRU"
end

function ItemRackOpt.UpdateTitle()
	ItemRackOptFrameTitle:SetText(ItemRackOpt.GetVersionBadge(ItemRack.Version))
end

function ItemRackOpt.VersionBadgeOnEnter(self)
	GameTooltip:SetOwner(self,"ANCHOR_TOP")
	GameTooltip:SetText(ItemRack.DisplayName or "ItemRack Universal",1,1,1)
	GameTooltip:AddLine("Version: "..tostring(ItemRack.Version or "Dev"),1,.82,0)
	GameTooltip:Show()
end

function ItemRackOpt.ResolveIconTexture(texture, prefixIconPath)
	local fileID = (type(texture) == "number" or type(texture) == "string") and tonumber(texture)
	if fileID then return fileID > 0 and fileID or nil end
	if type(texture) == "string" and texture ~= "" then
		if prefixIconPath and not texture:find("\\",1,true) and not texture:find("/",1,true) then
			return "Interface\\Icons\\"..texture
		end
		return texture
	end
end

function ItemRackOpt.AppendSetIcon(texture, prefixIconPath)
	local icon = ItemRackOpt.ResolveIconTexture(texture,prefixIconPath)
	if icon then table.insert(ItemRackOpt.Icons,icon) end
end

function ItemRackOpt.ShouldHighlightSetIcon(index, texture, alreadyMatched)
	if ItemRackOpt.selectedIconIndex then
		return ItemRackOpt.selectedIconIndex == index,alreadyMatched
	end
	if not alreadyMatched and texture == ItemRackOpt.selectedIcon then
		return true,true
	end
	return false,alreadyMatched
end

function ItemRackOpt.GetSpecName(group)
	local maxPoints, maxName = 0, "None"
	local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup()) or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup()) or 1
	
	for i=1,3 do
		local name, points
		if GetTalentTabInfo then
			local ok, arg1, arg2, arg3, arg4, arg5 = pcall(GetTalentTabInfo, i, false, false, group)
			if ok then
				if type(arg1) == "number" then
					name = arg2
					points = arg5
				else
					name = arg1
					points = arg3
				end
			end
			if (not points or points == 0) and (activeGroup and group == activeGroup) then
				local okFallback, f1, f2, f3, f4, f5 = pcall(GetTalentTabInfo, i)
				if okFallback then
					if type(f1) == "number" then
						name, points = f2, f5
					else
						name, points = f1, f3
					end
				end
			end
		elseif C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
			local ok, specId, specName, _, _, _, _, pointsSpent = pcall(C_SpecializationInfo.GetSpecializationInfo, i, false, false, nil, nil, group)
			if ok then
				name = specName
				points = pointsSpent
			end
		end

		local p = tonumber(points) or 0
		if p > maxPoints then
			maxPoints = p
			maxName = name
		end
	end
	if maxPoints == 0 then
		if C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
			local ok, _, specName = pcall(C_SpecializationInfo.GetSpecializationInfo, group or 1)
			if ok and specName then
				return specName
			end
		end
		return group == 1 and "Primary Spec" or "Secondary Spec"
	end
	return maxName
end

function ItemRackOpt.OnEvent(self, event, ...)
	if event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED" then
		if ItemRackOptFrame:IsVisible() then
			ItemRackOpt.ValidateSetButtons()
		end
	elseif event == "GET_ITEM_INFO_RECEIVED" and ItemRackOptFrame:IsVisible() then
		-- Diagnostic count: how many item-cache refreshes ran while the window was open.
		local timing = ItemRack.OptionsOpenTiming
		if timing then timing.itemInfoRefreshes = (timing.itemInfoRefreshes or 0) + 1 end
		-- GetItemInfo may initially return no texture. Rebuild only the icon
		-- choices when the cache completes; never disturb the set being edited.
		ItemRackOpt.PopulateInvIcons()
		ItemRackOpt.RefreshQueueIconPage()
	elseif event == "BAG_UPDATE" and ItemRackOptFrame:IsVisible() then
		if ItemRackOptSubFrame7 and ItemRackOptSubFrame7:IsVisible() then
			if C_Timer and C_Timer.After then
				if not ItemRackOpt.PendingBagQueueRefresh then
					ItemRackOpt.PendingBagQueueRefresh = true
					C_Timer.After(0, function()
						ItemRackOpt.PendingBagQueueRefresh = nil
						if ItemRackOptFrame and ItemRackOptFrame:IsVisible() then
							ItemRackOpt.RefreshQueueIconPage(true)
						end
					end)
				end
			else
				ItemRackOpt.RefreshQueueIconPage(true)
			end
		end
	elseif (event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" or event == "SPELLS_CHANGED") and ItemRackOptFrame:IsVisible() then
		ItemRackOpt.RefreshQueueIconPage(event ~= "SPELLS_CHANGED")
	end
end

ItemRack.CheckButtonLabels = {
	["ItemRackOptItemStatsPriorityText"] = "Priority",
	["ItemRackOptItemStatsKeepEquippedText"] = "Pause Queue",
	["ItemRackOptItemStatsSwapOnUseText"] = "Burn",
	["ItemRackOptItemStatsSwapInEnableText"] = "Swap in",
	["ItemRackOptItemStatsSwapInDelayTextText"] = "sec",
	["ItemRackOptQueueEnableText"] = "Auto Queue This Slot",
	["ItemRackOptSetsHideCheckButtonText"] = "Hide",
	["ItemRackOptShowHelmText"] = "Show Helm",
	["ItemRackOptShowCloakText"] = "Show Cloak",
	["ItemRackOptEventEditBuffAnyMountText"] = "Any mount",
	["ItemRackOptEventEditBuffUnequipText"] = "Unequip when buff fades",
	["ItemRackOptEventEditBuffOnMovementText"] = "On Movement",
	["ItemRackOptEventEditBuffOnMovementDelayText"] = "0.5s Stop Delay",
	["ItemRackOptEventEditBuffNotInPVPText"] = "Except in PVP instances",
	["ItemRackOptEventEditBuffNotInPVEText"] = "Except in PVE instances",
	["ItemRackOptEventEditStanceUnequipText"] = "Unequip on leaving stance",
	["ItemRackOptEventEditZoneUnequipText"] = "Unequip on leaving zone",
	["ItemRackOptEventEditStanceNotInPVPText"] = "Except in PVP instances",
	["ItemRackOptSpec1Text"] = "Primary Spec",
	["ItemRackOptSpec2Text"] = "Secondary Spec",
	["ItemRackOptEventEditSpec1Text"] = "Primary Spec",
	["ItemRackOptEventEditSpec2Text"] = "Secondary Spec",
	["ItemRackOptEventEditSpecializationUnequipText"] = "Unequip when leaving spec",

}

ItemRack.SetnameBlacklist = {
	[_G.CUSTOM] = true, -- used for minimap/panel button display
	["~CombatQueue"] = true, -- used for internal events
	["~Unequip"] = true, -- used for internal events
}

function ItemRackOpt.InvOnEnter(self)
	local id = self:GetID()
	if ItemRack.IsTimerActive("SlotMarquee") then
		_G["ItemRackOptInv"..id.."Icon"]:SetVertexColor(1,1,1,1)
		return
	end
	local menuDock,mainDock,menuOrient = "TOPRIGHT","TOPLEFT","HORIZONTAL"
	if id==0 or (id>=16 and id<=18) then
		menuDock,mainDock,menuOrient = "TOPLEFT","BOTTOMLEFT","VERTICAL"
	elseif id>=6 and id<=14 and id~=9 then
		menuDock,mainDock = "TOPLEFT","TOPRIGHT"
	end
	ItemRack.DockWindows(menuDock,_G["ItemRackOptInv"..id],mainDock,menuOrient)
	ItemRack.BuildMenu(id,ItemRackSettings.EquipOnSetPick=="OFF" and 1)
	ItemRack.IDTooltip(self,ItemRackOpt.Inv[id].id)
end

function ItemRackOpt.InvOnLeave(self)
	ItemRack.ClearTooltip()
	if ItemRack.IsTimerActive("SlotMarquee") then
		_G["ItemRackOptInv"..self:GetID().."Icon"]:SetVertexColor(.25,.25,.25,1)
	end
end

function ItemRackOpt.OnLoad(self)
	self:RegisterEvent("PLAYER_TALENT_UPDATE")
	self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
	pcall(self.RegisterEvent, self, "ACTIVE_COMBAT_CONFIG_CHANGED")
	self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	self:RegisterEvent("BAG_UPDATE")
	self:RegisterEvent("BANKFRAME_OPENED")
	self:RegisterEvent("BANKFRAME_CLOSED")
	self:RegisterEvent("SPELLS_CHANGED")
	self:SetScript("OnEvent", ItemRackOpt.OnEvent)

	self:SetClampedToScreen(true)
	table.insert(UISpecialFrames,"ItemRackOptFrame")
	Mixin(ItemRackOptFrame, BackdropTemplateMixin)
	ItemRackOptFrame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 16,
		edgeSize = 16,
		insets = {left = 4, right = 4, top = 4, bottom = 4},
	})
	ItemRackOptInv0:SetScale(.8)
	for i=0,19 do
		ItemRackOpt.Inv[i] = {}
		ItemRackOpt.HoldInv[i] = {}
	end
	ItemRackOpt.PopulateInitialIcons()
	ItemRackOpt.PopulateEventList()
	ItemRackOptSetsCurrentSet:EnableMouse(false)

	ItemRackOpt.UpdateTitle()

	-- OptInfo: this table drives the scrollable options. must be defined after xml defined (so buttons are non-nil)
	-- type = "label", "check", "number", "slider", "button" : what type of option element
	-- optset = ItemRackUser or ItemRackSettings : which table setting exists in
	-- variable = "Var" : index of the optset. ie, ItemRackUser.Locked is optset ItemRackUser, variable "Locked"
	-- depend = "Var" : option depends on optset["Var"]=="ON"
	-- label = "string" : text of option
	-- tooltip = "string" : tooltip shown on option
	-- button = frame : reference to the button shown on the option (editbox, slider or actual button)
	-- combatlock = 1/nil : whether option can be changed in combat (key bindings, hide when ooc, etc)
	ItemRackOpt.OptInfo = {
		{type="label",label="Quick-Access Buttons"},
		{type="check",optset=ItemRackUser,variable="Locked",label="Lock quick-access layout",tooltip="Prevent dragging this character's quick-access buttons and their breakouts; also locks the minimap icon. Does not disable gear swaps. Lock minimap button can keep just the minimap icon locked when this option is off."},
		{type="number",optset=ItemRackUser,variable="MainScale",button=ItemRackOptMainScale,label="Button scale",tooltip="Size of quick-access equipment-slot buttons (0.5-2x). Does not resize the separate current-set button or Options window. Menus use Menu scale relative to their owning button.",combatlock=1},
		{type="slider",button=ItemRackOptMainScaleSlider,variable="MainScale",label="Button scale",tooltip="Size of quick-access equipment-slot buttons (0.5-2x). Does not resize the separate current-set button or Options window. Menus use Menu scale relative to their owning button.", min=.5, max=2, step=.05, form="%.2f",combatlock=1},
		{type="number",optset=ItemRackUser,variable="Equip20Scale",button=ItemRackOptEquip20Scale,label="Set button scale",tooltip="Scale only the Equip 20 set button, independently of the equipment-slot buttons.",combatlock=1},
		{type="slider",button=ItemRackOptEquip20ScaleSlider,variable="Equip20Scale",label="Set button scale",tooltip="Scale only the Equip 20 set button, independently of the equipment-slot buttons.", min=.5, max=4, step=.05, form="%.2f",combatlock=1},
		{type="number",optset=ItemRackUser,variable="ButtonSpacing",button=ItemRackOptButtonSpacing,label="Button spacing",tooltip="Gap between docked quick-access buttons on this character (0-24 layout units). Does not change spacing inside item breakouts; use Breakout spacing.",combatlock=1},
		{type="slider",button=ItemRackOptButtonSpacingSlider,variable="ButtonSpacing",label="Button spacing",tooltip="Gap between docked quick-access buttons on this character (0-24 layout units). Does not change spacing inside item breakouts; use Breakout spacing.", min=0, max=24, step=1, form="%d",combatlock=1},
		{type="number",optset=ItemRackUser,variable="Alpha",button=ItemRackOptAlpha,label="Transparency",tooltip="Transparency (alpha) of the buttons and menu."},
		{type="slider",button=ItemRackOptAlphaSlider,variable="Alpha",label="Transparency",tooltip="Transparency (alpha) of the buttons and menu.", min=.1, max=1, step=.05, form="%.2f"},
		{type="check",optset=ItemRackSettings,variable="ShowHotKeys",label="Show key bindings",tooltip="Display key bindings on buttons"},
		{type="check",optset=ItemRackSettings,variable="RightClickUse",label="Use on Right-Click",tooltip="Right-clicking an item button uses the item instead of manually advancing its auto queue."},
		{type="check",optset=ItemRackSettings,variable="DisableAltClick",label="Disable Alt+Click",tooltip="Alt+Click on buttons dragged from the character sheet toggles auto queue for that slot.  Check this to disable that behavior. (ie to use Alt+click to self cast instead.)",combatlock=1},
		{type="check",optset=ItemRackSettings,variable="HideOOC",label="Hide out of combat",tooltip="Hide the buttons while out of combat.",combatlock=1},
		{type="check",optset=ItemRackSettings,variable="HidePetBattle",label="Hide during pet battles",tooltip="Hide the buttons during a pet battle."},
		{type="check",optset=ItemRackSettings,variable="HideArena",label="Hide in arenas",tooltip="Hide the docked quick access buttons and close their menu while inside arena instances.",combatlock=1},

		{type="label",label="Breakouts & Flyout Menus"},
		{type="button",button=ItemRackOptQuickAccessMenuSide,label="Quick-access breakout side",tooltip="For this character, choose which side of quick-access equipment-slot buttons item breakouts attach to (Saved, Top, Bottom, Left, or Right). Combine with Quick-access breakout direction and Quick-access/set menu wrap (e.g. Side: Top + Breakout: Right wraps upward away from the button). Choose Saved to use dragged positions.",combatlock=1},
		{type="button",button=ItemRackOptQuickAccessMenuDir,label="Quick-access breakout direction",tooltip="For this character, choose which direction item lists grow from quick-access equipment-slot buttons (Saved, Up, Down, Left, or Right). Combine with Quick-access breakout side to choose the attachment side. Does not change the set button, minimap set list, or character-sheet menus. Choose Saved to resume drag positioning.",combatlock=1},
		{type="number",optset=ItemRackUser,variable="MenuScale",button=ItemRackOptMenuScale,label="Menu scale",tooltip="Size of ItemRack item/set menus relative to the button or frame they are docked to (0.5-2x). Does not resize the owning button or Options window; inherited parent scale also affects the on-screen size."},
		{type="slider",button=ItemRackOptMenuScaleSlider,variable="MenuScale",label="Menu scale",tooltip="Size of ItemRack item/set menus relative to the button or frame they are docked to (0.5-2x). Does not resize the owning button or Options window; inherited parent scale also affects the on-screen size.", min=.5, max=2, step=.05, form="%.2f"},
		{type="number",optset=ItemRackUser,variable="BreakoutSpacing",button=ItemRackOptBreakoutSpacing,label="Breakout spacing",tooltip="Padding between item breakout buttons, independent of main button spacing.",combatlock=1},
		{type="slider",button=ItemRackOptBreakoutSpacingSlider,variable="BreakoutSpacing",label="Breakout spacing",tooltip="Padding between item breakout buttons, independent of main button spacing.",min=0,max=24,step=1,form="%d",combatlock=1},
		{type="check",optset=ItemRackUser,variable="SetMenuWrap",label="Quick-access/set menu wrap",tooltip="Use the following wrap count for quick-access breakouts, saved-set menus and Options item menus. Character-sheet slot menus use Char sheet wrap instead. Off chooses a count from the number of items; screen height may limit either mode."},
		{type="number",optset=ItemRackUser,variable="SetMenuWrapValue",depend="SetMenuWrap",button=ItemRackOptSetMenuWrapValue,label="When to wrap",tooltip="With Quick-access/set menu wrap enabled, items per column for left/right-opening menus or per row for up/down-opening menus. Character-sheet menus use their own wrap count."},
		{type="slider",optset=ItemRackUser,button=ItemRackOptSetMenuWrapValueSlider,depend="SetMenuWrap",variable="SetMenuWrapValue",label="When to wrap",tooltip="With Quick-access/set menu wrap enabled, items per column for left/right-opening menus or per row for up/down-opening menus. Character-sheet menus use their own wrap count.", min=1, max=30, step=1, form="%d"},
		{type="check",optset=ItemRackSettings,variable="MenuOnShift",label="Require Shift for breakouts",tooltip="Require Shift when opening item/set breakouts from quick-access buttons or item breakouts from character-sheet slots. Does not require Shift to open the minimap saved-set list."},
		{type="check",optset=ItemRackSettings,variable="MenuOnRight",label="Menu on right click",tooltip="Open item and set flyout menus by right clicking buttons.\nWhen unchecked, flyout menus open on hover; Alt+Right-Click opens configuration.",combatlock=1},
		{type="check",optset=ItemRackSettings,variable="TrinketMenuMode",label="TrinketMenu mode",tooltip="When mouseover of either trinket slot, open anchored to the top trinket.  Left click of a menu item will equip to the top trinket.  Right click will equip to the bottom trinket."},
		{type="check",optset=ItemRackSettings,variable="AnchorOther",depend="TrinketMenuMode",label="Anchor other trinket",tooltip="In TrinketMenu mode, trinket menus dock to the top trinket.  Check this to anchor them to the bottom trinket."},
		{type="check",optset=ItemRackSettings,variable="KeepMenuOpen",label="Shift+Click keeps breakout open",tooltip="Shift+Left-Click a quick-access item button (slots 0-19) to lock or unlock its breakout menu open (in combat too; links items when chat is open). Clicking items swaps or queues without closing the locked menu, while hovering other slots still opens and closes normal breakouts on top. Does not change character-sheet menus or the Set button."},
		{type="check",optset=ItemRackSettings,variable="AllowEmpty",label="Allow empty slots",tooltip="Add an empty slot to menus of equipped items."},
		{type="check",optset=ItemRackSettings,variable="AllowHidden",label="Allow hidden items",tooltip="Enable Alt+clicking of menu items to hide/show them in the menu.  Hold Alt as you enter a menu to show all."},
		{type="check",optset=ItemRackSettings,variable="HideTradables",label="Hide non-soulbound items",tooltip="Filter bag/bank item candidates from item breakouts unless they are soulbound. Does not delete items or remove them from saved sets."},
		{type="check",optset=ItemRackSettings,variable="HideEquipped",label="Hide equipped items",tooltip="Hide bag/bank items from item breakouts when an identical copy is already equipped in that slot."},
		{type="check",optset=ItemRackUser,variable="CustomMenuIcons",label="Custom icons in item flyouts",tooltip="Show queue item icons in quick-access and character-sheet item flyouts. Set editing keeps original icons."},

		{type="label",label="Character Sheet"},
		{type="check",optset=ItemRackSettings,variable="CharacterSheetMenus",label="Character sheet menus",tooltip="While this is checked, mouseover of slots on the character sheet will pop out a menu of items that can go in that slot."},
		{type="check",optset=ItemRackSettings,variable="LeftSlotsGoRight",depend="CharacterSheetMenus",label="Left slots: menu on right",tooltip="Make left-side character slot menus (Head, Neck, Shoulder, etc.) appear on the RIGHT instead of the left."},
		{type="check",optset=ItemRackSettings,variable="RightSlotsGoLeft",depend="CharacterSheetMenus",label="Right slots: menu on left",tooltip="Make right-side character slot menus (Hands, Legs, Trinkets, etc.) appear on the LEFT instead of the right."},
		{type="check",optset=ItemRackUser,variable="CharMenuWrap",label="Char sheet wrap",tooltip="Check this to set a fixed value when the character sheet slot menus wrap.  Uncheck to let ItemRack decide."},
		{type="number",optset=ItemRackUser,variable="CharMenuWrapValue",depend="CharMenuWrap",button=ItemRackOptCharMenuWrapValue,label="When to wrap",tooltip="When 'Char sheet wrap' checked, this is the number of menu items before wrapping to a new row/column."},
		{type="slider",optset=ItemRackUser,button=ItemRackOptCharMenuWrapValueSlider,depend="CharMenuWrap",variable="CharMenuWrapValue",label="When to wrap",tooltip="When 'Char sheet wrap' checked, this is the number of menu items before wrapping to a new row/column.", min=1, max=30, step=1, form="%d"},
		{type="check",optset=ItemRackUser,variable="CustomCharacterIcons",label="Custom icons on character sheet",tooltip="Show queue item icons on your character sheet. Original item links and tooltips are preserved."},

		{type="label",label="Sets, AutoQueue & Events"},
		{type="check",optset=ItemRackUser,variable="EnableEvents",label="Enable automatic events",tooltip="Allow enabled events on this character to equip and restore sets automatically. Does not disable manual set selection or AutoQueue."},
		{type="check",optset=ItemRackUser,variable="EnableQueues",label="Enable AutoQueue",tooltip="Allow this character's enabled slot queues to choose and equip items automatically. Does not disable manual swaps or event sets."},
		{type="check",optset=ItemRackSettings,variable="QueuePauseAllSets",label="Pause applies to all sets",tooltip="When on, /itemrack pause holds a slot in every set. When off, the pause only applies while the set it was used in is still active."},
		{type="check",optset=ItemRackUser,variable="EnablePerSetQueues",depend="EnableQueues",label="Use per-set queues",tooltip="Use queues saved with this character's active set instead of only global queues. Requires Enable AutoQueue. Does not create or enable a queue for every set automatically."},
		{type="check",optset=ItemRackUser,variable="EnableQueueContextCheck",label="Inherit previous set queues",tooltip="Let partial/event sets on this character inherit queue context from earlier active sets for slots they do not own. Explicit set slots and queue settings remain boundaries. Does not ignore item enchants or change manual equipment choices."},
		{type="check",optset=ItemRackSettings,variable="CombatSetWeapons",label="Full-set hotkeys swap weapons in combat",tooltip="Only saved-set keys assigned with Sets > Bind Key use this option. It does not affect flyout-menu clicks, /itemrack equip macros, events, or queues; those wait until combat ends. Weapon-only bound sets already swap immediately. When enabled, a bound full set equips slots 16-18 during combat and queues its remaining gear. Rune-specific and empty-slot weapon requests still wait until combat ends."},
		{type="check",optset=ItemRackSettings,variable="EquipToggle",label="Repeat set to restore gear",tooltip="Selecting an already-equipped set through a toggle-aware manual control restores its saved previous gear rather than equipping it again. This is not a cycle between items with different enchants. Secure combat hotkeys remain equip requests."},
		{type="check",optset=ItemRackSettings,variable="EquipOnSetPick",label="Equip in options",tooltip="Check this to equip sets and items when selecting items in options or from the dropdown in the Sets tab."},

		{type="label",label="Cooldowns & Notifications"},
		{type="check",optset=ItemRackSettings,variable="CooldownCount",label="Cooldown numbers",tooltip="Display the cooldown time as a number over items."},
		{type="check",optset=ItemRackSettings,variable="LargeNumbers",depend="CooldownCount",label="Large numbers",tooltip="Use a larger font for cooldown numbers."},
		{type="button",button=ItemRackOptCooldownFont,label="Large number font",tooltip="Font used for large cooldown numbers. Click to cycle through the available fonts."},
		{type="check",optset=ItemRackSettings,variable="Cooldown90",depend="CooldownCount",label="Countdown at 90",tooltip="Use seconds instead of minutes starting at 90 seconds remaining."},
		{type="check",optset=ItemRackSettings,variable="Notify",label="Notify when ready",tooltip="Announce when an item you used comes off cooldown."},
		{type="check",optset=ItemRackSettings,variable="NotifyThirty",label="Notify at 30 seconds",tooltip="Announce when a tracked used item's cooldown reaches 30 seconds remaining, not 30 seconds after use."},
		{type="check",optset=ItemRackSettings,variable="NotifyChatAlso",label="Notify chat also",tooltip="Send cooldown notifications to chat also."},

		{type="label",label="Tooltips"},
		{type="check",optset=ItemRackSettings,variable="ShowTooltips",label="Show tooltips",tooltip="Show tooltips like the one you're reading now."},
		{type="check",optset=ItemRackSettings,variable="TooltipFollow",depend="ShowTooltips",label="Tooltips beside buttons",tooltip="Anchor ItemRack tooltips beside the hovered button instead of WoW's default tooltip corner. Character-sheet breakouts use their own placement to avoid covering the item list. This does not make tooltips follow the mouse cursor."},
		{type="check",optset=ItemRackSettings,variable="AlwaysCompareBreakoutItems",depend="ShowTooltips",label="Always compare breakout items",tooltip="Show the currently equipped item beside ItemRack flyout item tooltips without requiring WoW's comparison modifier. Turn this off to follow the WoW client's comparison setting instead. Menu on Shift continues to suppress comparisons while opening a flyout to prevent overlapping tooltips."},
		{type="check",optset=ItemRackSettings,variable="ShowSetInTooltip",depend="ShowTooltips",label="Show set info in tooltips",tooltip="Show which set an item belongs to in the tooltip."},
		{type="check",optset=ItemRackSettings,variable="TooltipColorUnEquipped",depend="ShowTooltips",label="Highlight set mismatches",tooltip="Color saved-set tooltip entries orange when the requested item does not match the equipped item in that slot. This is an equipped-item mismatch indicator, not proof that the item is missing from your bags."},
		{type="check",optset=ItemRackSettings,variable="TinyTooltips",depend="ShowTooltips",label="Tiny Tooltips",tooltip="Shrink ALL ItemRack tooltips to display only name, cooldown and durability."},
		{type="check",optset=ItemRackSettings,variable="TinyTooltipsQuickAccess",depend="ShowTooltips",label="Tiny Tooltips on Quick Access Only",tooltip="Apply tiny tooltips only to quick access buttons and their menus (not character sheet popout menus)."},
		{type="check",optset=ItemRackSettings,variable="TinyTooltipsSubMenusOnly",depend="TinyTooltipsQuickAccess",label="  Quick Access Sub Menus Only",tooltip="Only apply tiny tooltips to the popup sub-menu items (e.g. the list of trinkets you can swap to), not the main slot button itself."},
		{type="check",optset=ItemRackSettings,variable="DisableTooltipsInCombat",depend="ShowTooltips",label="Disable tooltips in combat",tooltip="Hide item tooltips on ItemRack menus and buttons while you are in combat."},

		{type="label",label="Minimap & Options Window"},
		{type="check",optset=ItemRackSettings,variable="ShowMinimap",label="Show minimap button",tooltip="Show the minimap button to access options or change sets."},
		{type="check",optset=ItemRackSettings,variable="MinimapTooltip",depend="ShowMinimap",label="Show minimap tooltip",tooltip="If tooltips enabled, show what mouse clicks will do when clicking the minimap button."},
		{type="check",optset=ItemRackSettings,variable="LockMinimap",depend="ShowMinimap",label="Lock minimap button",tooltip="Prevent the minimap button from being moved."},
		{type="button",button=ItemRackOptMinimapMenuDir,label="Minimap set-menu direction",tooltip="Account-wide direction for the saved-set list opened from the minimap icon or broker. Auto chooses up/down from the cursor's screen height. Does not change quick-access item breakouts or character-sheet slot menus."},
		{type="check",optset=ItemRackUser,variable="OptSizeDefault",label="Default size",tooltip="Scale options page to 100% (default)."},
		{type="check",optset=ItemRackUser,variable="OptSizeBigger",label="Bigger",tooltip="Scale options page to 130%."},
		{type="check",optset=ItemRackUser,variable="OptSizeBiggest",label="Biggest",tooltip="Scale options page to 160%."},

		{type="label",label="Actions & Maintenance"},
		{type="button",button=ItemRackOptKeyBindings,label="Slot Key Bindings",tooltip="Set key bindings to use slots.",combatlock=1},
		{type="button",button=ItemRackOptSoundSettings,label="Sound Settings",tooltip="Open sound settings to control swap and action bar sounds per event."},
		{type="button",button=ItemRackOptResetBar,label="Reset Buttons",tooltip="Remove all buttons and restore to default alpha and scale.",combatlock=1},
		{type="button",button=ItemRackOptResetEvents,label="Reset Events",tooltip="Restore default events or wipe all events to default settings."},
		{type="button",button=ItemRackOptResetEverything,label="Reset Everything",tooltip="Wipe all settings, sets and events to restore mod to a default state.",combatlock=1},
	}
	if ItemRack.CanLinkEquipmentManager and ItemRack.CanLinkEquipmentManager() then
		for i, opt in ipairs(ItemRackOpt.OptInfo) do
			if opt.variable == "EnableEvents" then
				table.insert(ItemRackOpt.OptInfo, i, {
					type="check", optset=ItemRackUser, variable="AutoLinkEquipmentSets",
					label="Auto-link Equipment Manager sets",
					tooltip="Create a linked Blizzard set the first time you equip each saved ItemRack set. Existing Blizzard sets are kept. Use Sync in the Sets tab to manage a single set.",
				})
				break
			end
		end
	end
	if ItemRack.IsEngravingActive() then
		for i,opt in ipairs(ItemRackOpt.OptInfo) do
			if opt.variable == "CharacterSheetMenus" then
				table.insert(ItemRackOpt.OptInfo,i,{
					type="check",
					optset=ItemRack.RuneIconSettings,
					variable="ShowRuneIcons",
					label="Show SoD rune icons",
					tooltip="Use Blizzard's always-show setting to display engraved runes on native gear icons and as small markers on ItemRack item, menu, set-editor, and AutoQueue icons.",
				})
				break
			end
		end
	end

	ItemRackOpt.InitializeSliders()
	ItemRackOpt.UpdateMinimapMenuDir()
	ItemRackOpt.UpdateCooldownFontButton()
	ItemRackOpt.UpdateQuickAccessMenuSide()
	ItemRackOpt.UpdateQuickAccessMenuDir()
	ItemRackOpt.TabOnClick(self,1) -- start at tab 1 (config)

	ItemRackOptBindFrame:EnableMouseWheel(true)

	ItemRack.CreateTimer("SlotMarquee",ItemRackOpt.SlotMarquee,.1,1)

	for i in pairs(ItemRack.CheckButtonLabels) do
		if _G[i] then
			_G[i]:SetText(ItemRack.CheckButtonLabels[i])
			_G[i]:SetTextColor(1,1,1,1)
		end
	end

	ItemRackOpt.TriStateCheckSetState(ItemRackOptShowHelm,nil)
	ItemRackOpt.TriStateCheckSetState(ItemRackOptShowCloak,nil)
end

-- Flyout Menu direction dropdown (reuses the event editor's dropdown template)
ItemRackOpt.MinimapMenuDirs = { "Auto", "Up", "Down", "Left", "Right" }

function ItemRackOpt.UpdateMinimapMenuDir()
	local drop, text = ItemRackOptMinimapMenuDir, ItemRackOptMinimapMenuDirText
	if not drop.fitted then -- size the box to the longest label; point its arrow at our list
		local widest = 0
		for _,dir in ipairs(ItemRackOpt.MinimapMenuDirs) do
			text:SetText("Minimap: "..dir)
			widest = math.max(widest,text:GetStringWidth())
		end
		text:SetWidth(widest)
		drop:SetWidth(widest+18)
		ItemRackOptMinimapMenuDirButton:SetScript("OnClick",ItemRackOpt.ToggleMinimapMenuDirPick)
		drop.fitted = true
	end
	text:SetText("Minimap: "..(ItemRackSettings.MinimapMenuDir or "Auto"))
end

function ItemRackOpt.UpdateCooldownFontButton()
	local text = ItemRackOptCooldownFontText
	if text then
		text:SetText("Font: " .. (ItemRack.CooldownFontLabels[ItemRackSettings.CooldownFont] or "Friz Quadrata"))
	end
end

function ItemRackOpt.CycleCooldownFont()
	local fonts = ItemRack.CooldownFonts
	local current = 1
	for i,name in ipairs(fonts) do
		if name == ItemRackSettings.CooldownFont then current = i end
	end
	ItemRackSettings.CooldownFont = fonts[current % #fonts + 1]
	ItemRackOpt.UpdateCooldownFontButton()
	ItemRack.ReflectCooldownFont()
end

function ItemRackOpt.UpdateQuickAccessMenuSide()
	local drop = ItemRackOptQuickAccessMenuSide
	local text = ItemRackOptQuickAccessMenuSideText
	local choices = {"Saved","Top","Bottom","Left","Right"}
	local widest = 0
	for _,side in ipairs(choices) do
		text:SetText("Side: "..side)
		widest = math.max(widest,text:GetStringWidth())
	end
	text:SetWidth(widest)
	drop:SetWidth(widest+18)
	text:SetText("Side: "..(ItemRackUser.QuickAccessMenuSide or "Saved"))
	ItemRackOptQuickAccessMenuSideButton:SetScript("OnClick",ItemRackOpt.ToggleQuickAccessMenuSidePick)
end

function ItemRackOpt.ToggleQuickAccessMenuSidePick()
	local pick = ItemRackOptQuickAccessMenuSidePick
	local drop = ItemRackOptQuickAccessMenuSide
	if ItemRackOptQuickAccessMenuDirPick then ItemRackOptQuickAccessMenuDirPick:Hide() end
	if ItemRackOptMinimapMenuDirPick then ItemRackOptMinimapMenuDirPick:Hide() end
	if not pick then
		pick = CreateFrame("Frame","ItemRackOptQuickAccessMenuSidePick",drop,"BackdropTemplate")
		pick:SetFrameStrata("HIGH")
		pick:SetPoint("TOPLEFT",drop,"BOTTOMLEFT",-9,0)
		pick:SetSize(drop:GetWidth()+14,102)
		pick:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
		pick:SetBackdropColor(.1,.1,.1)
		for i,side in ipairs({"Saved","Top","Bottom","Left","Right"}) do
			local item = CreateFrame("Button","ItemRackOptQuickAccessMenuSidePick"..i,pick,"ItemRackOptEventEditPickTypeTemplate")
			item:SetPoint("TOPLEFT",7,-6-(i-1)*18)
			item:SetWidth(drop:GetWidth())
			item:SetText(side)
			item:SetScript("OnClick",function()
				if InCombatLockdown() then pick:Hide(); return end
				ItemRackUser.QuickAccessMenuSide = side
				pick:Hide()
				ItemRackOpt.UpdateQuickAccessMenuSide()
				if ItemRack and ItemRack.RefreshPinnedMenu then ItemRack.RefreshPinnedMenu() end
			end)
		end
		pick:Hide()
	end
	if pick:IsShown() then pick:Hide() else pick:Show() end
end

-- Reuse the minimap picker mechanics with independent character settings.
function ItemRackOpt.UpdateQuickAccessMenuDir()
	local drop = ItemRackOptQuickAccessMenuDir
	local text = ItemRackOptQuickAccessMenuDirText
	local choices = {"Saved","Up","Down","Left","Right"}
	local widest = 0
	for _,dir in ipairs(choices) do
		text:SetText("Breakout: "..dir)
		widest = math.max(widest,text:GetStringWidth())
	end
	text:SetWidth(widest)
	drop:SetWidth(widest+18)
	text:SetText("Breakout: "..(ItemRackUser.QuickAccessMenuDir or "Saved"))
	ItemRackOptQuickAccessMenuDirButton:SetScript("OnClick",ItemRackOpt.ToggleQuickAccessMenuDirPick)
end

function ItemRackOpt.ToggleQuickAccessMenuDirPick()
	local pick = ItemRackOptQuickAccessMenuDirPick
	local drop = ItemRackOptQuickAccessMenuDir
	if ItemRackOptQuickAccessMenuSidePick then ItemRackOptQuickAccessMenuSidePick:Hide() end
	if ItemRackOptMinimapMenuDirPick then ItemRackOptMinimapMenuDirPick:Hide() end
	if not pick then
		pick = CreateFrame("Frame","ItemRackOptQuickAccessMenuDirPick",drop,"BackdropTemplate")
		pick:SetFrameStrata("HIGH")
		pick:SetPoint("TOPLEFT",drop,"BOTTOMLEFT",-9,0)
		pick:SetSize(drop:GetWidth()+14,102)
		pick:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
		pick:SetBackdropColor(.1,.1,.1)
		for i,dir in ipairs({"Saved","Up","Down","Left","Right"}) do
			local item = CreateFrame("Button","ItemRackOptQuickAccessMenuDirPick"..i,pick,"ItemRackOptEventEditPickTypeTemplate")
			item:SetPoint("TOPLEFT",7,-6-(i-1)*18)
			item:SetWidth(drop:GetWidth())
			item:SetText(dir)
			item:SetScript("OnClick",function()
				if InCombatLockdown() then pick:Hide(); return end
				ItemRackUser.QuickAccessMenuDir = dir
				pick:Hide()
				ItemRackOpt.UpdateQuickAccessMenuDir()
				if ItemRack and ItemRack.RefreshPinnedMenu then ItemRack.RefreshPinnedMenu() end
			end)
		end
		pick:Hide()
	end
	if pick:IsShown() then pick:Hide() else pick:Show() end
end

function ItemRackOpt.ToggleMinimapMenuDirPick()
	local pick = ItemRackOptMinimapMenuDirPick
	if ItemRackOptQuickAccessMenuSidePick then ItemRackOptQuickAccessMenuSidePick:Hide() end
	if ItemRackOptQuickAccessMenuDirPick then ItemRackOptQuickAccessMenuDirPick:Hide() end
	if not pick then
		pick = CreateFrame("Frame","ItemRackOptMinimapMenuDirPick",ItemRackOptMinimapMenuDir,"BackdropTemplate")
		pick:SetFrameStrata("HIGH")
		pick:SetPoint("TOPLEFT",ItemRackOptMinimapMenuDir,"BOTTOMLEFT",-9,0)
		pick:SetSize(ItemRackOptMinimapMenuDir:GetWidth()+14,12+18*#ItemRackOpt.MinimapMenuDirs)
		pick:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
		pick:SetBackdropColor(.1,.1,.1)
		for i,dir in ipairs(ItemRackOpt.MinimapMenuDirs) do
			local item = CreateFrame("Button","ItemRackOptMinimapMenuDirPick"..i,pick,"ItemRackOptEventEditPickTypeTemplate")
			item:SetPoint("TOPLEFT",7,-6-(i-1)*18)
			item:SetWidth(ItemRackOptMinimapMenuDir:GetWidth())
			item:SetText(dir)
			item:SetScript("OnClick",function()
				ItemRackSettings.MinimapMenuDir = dir
				pick:Hide()
				ItemRackOpt.UpdateMinimapMenuDir()
			end)
		end
		pick:Hide()
	end
	if pick:IsShown() then pick:Hide() else pick:Show() end
end

function ItemRackOpt.InitializeSliders()
	local opt,button
	for i=1,#(ItemRackOpt.OptInfo) do
		opt = ItemRackOpt.OptInfo[i]
		if opt.type=="slider" then
			opt.button:SetMinMaxValues(opt.min,opt.max)
			opt.button:SetValueStep(opt.step)
			opt.button:SetValue(ItemRackUser[opt.variable])
			_G[opt.button:GetName().."Min"]:SetText(string.format(opt.form,opt.min))
			_G[opt.button:GetName().."Max"]:SetText(string.format(opt.form,opt.max))
			opt.button.form = opt.form
			opt.button.min = opt.min
			opt.button.max = opt.max
			ItemRackOpt.UpdateSlider(opt.variable)
		end
	end
end

function ItemRackOpt.HasUnsavedSetChanges()
	if not ItemRackOptSetsName then return false end
	local setname = ItemRackOptSetsName:GetText()
	if not setname or setname == "" then return false end
	if ItemRackOpt.SpecDirty or ItemRackOpt.SetModified then
		return true
	end
	local savedSet = ItemRackUser and ItemRackUser.Sets and ItemRackUser.Sets[setname]
	if not savedSet then
		local useHold = (ItemRack.IsTimerActive and ItemRack.IsTimerActive("SlotMarquee"))
			or (ItemRackOptSubFrame5 and ItemRackOptSubFrame5:IsVisible())
		local inv = (useHold and ItemRackOpt.HoldInv) or ItemRackOpt.Inv
		for i=0,19 do
			if inv[i] and inv[i].selected then
				return true
			end
		end
	end
	return false
end

function ItemRackOpt.OnShow(setname)
	ItemRackOpt.ReflectOptScale()
	local marqueeActive = ItemRack.IsTimerActive and ItemRack.IsTimerActive("SlotMarquee")
	for i=0,19 do
		ItemRackOpt.Inv[i].id = ItemRack.GetID(i)
		if ItemRackOpt.HoldInv and ItemRackOpt.HoldInv[i] then
			ItemRackOpt.HoldInv[i].id = ItemRackOpt.Inv[i].id
		end
	end
	if ItemRackUser.CurrentSet and ItemRackUser.Sets[ItemRackUser.CurrentSet] then
		ItemRackOptSetsName:SetText(ItemRackUser.CurrentSet)
		ItemRackOpt.selectedIcon = ItemRackOpt.NormalizeSetIcon(ItemRackUser.Sets[ItemRackUser.CurrentSet].icon)
		ItemRackOpt.selectedIconIndex = nil
		for i=0,19 do
			local slotSelected = ItemRackUser.Sets[ItemRackUser.CurrentSet].equip[i] and 1 or nil
			ItemRackOpt.Inv[i].selected = marqueeActive and nil or slotSelected
			if ItemRackOpt.HoldInv and ItemRackOpt.HoldInv[i] then
				ItemRackOpt.HoldInv[i].selected = slotSelected
			end
		end
	else
		ItemRackOptSetsName:SetText("")
		ItemRackOpt.selectedIcon = ItemRackOpt.Icons[math.random(#(ItemRackOpt.Icons)-20)+20]
		ItemRackOpt.selectedIconIndex = nil
	end
	ItemRackOpt.UpdateInv()
	ItemRackOpt.SpecDirty = false
	ItemRackOpt.SetModified = false
	ItemRackOptSubFrame5:Hide()
	ItemRackOpt.ListScrollFrameUpdate()
	if ItemRackOptSubFrame7 and ItemRackOptSubFrame7:IsVisible() and ItemRackOpt.SelectedSlot ~= nil then
		ItemRackOpt.SetupQueue(ItemRackOpt.SelectedSlot)
	end
end

function ItemRackOpt.ChangeEditingSet(targetSetName)
	local setname = targetSetName or ItemRackUser.CurrentSet
	if setname and ItemRackUser.Sets[setname] then
		local set = ItemRackUser.Sets[setname].equip
		local marqueeActive = ItemRack.IsTimerActive and ItemRack.IsTimerActive("SlotMarquee")
		for i=0,19 do
			local slotID = set[i] or ItemRack.GetID(i)
			local slotSelected = set[i] and 1 or nil
			ItemRackOpt.Inv[i].id = slotID
			ItemRackOpt.Inv[i].selected = marqueeActive and nil or slotSelected
			if ItemRackOpt.HoldInv and ItemRackOpt.HoldInv[i] then
				ItemRackOpt.HoldInv[i].id = slotID
				ItemRackOpt.HoldInv[i].selected = slotSelected
			end
		end
		if ItemRackOptSetsName and ItemRackOptSetsName.SetText then ItemRackOptSetsName:SetText(setname) end
		ItemRackOpt.SelectedSet = setname
		ItemRackOpt.QueueEditingSet = setname
		ItemRackOpt.selectedIcon = ItemRackOpt.NormalizeSetIcon(ItemRackUser.Sets[setname].icon)
		ItemRackOpt.selectedIconIndex = nil
		if ItemRackOpt.UpdateInv then ItemRackOpt.UpdateInv() end
		ItemRackOpt.SpecDirty = false
		ItemRackOpt.SetModified = false
		if ItemRackOptSubFrame5 then ItemRackOptSubFrame5:Hide() end
		if ItemRackOptSubFrame7 and ItemRackOptSubFrame7:IsVisible() and ItemRackOpt.SelectedSlot ~= nil and ItemRackOpt.SetupQueue then
			ItemRackOpt.SetupQueue(ItemRackOpt.SelectedSlot)
		end
	end
end
function ItemRackOpt.UpdateInv()
	if ItemRack.IsTimerActive("SlotMarquee") then return end
	local icon,texture,border,item
	for i=0,19 do
		icon = _G["ItemRackOptInv"..i.."Icon"]
		border = _G["ItemRackOptInv"..i.."Border"]
		border:Hide()
		if ItemRackOpt.Inv[i].id~=0 then
			_,texture = ItemRack.GetInfoByID(ItemRackOpt.Inv[i].id) --pass the button's ItemRack-style ID to a function that retrieves the texture for the item 
			if ItemRackOpt.Inv[i].selected and ItemRack.GetCountByID(ItemRackOpt.Inv[i].id)==0 then
				if ItemRack.FindInBank(ItemRackOpt.Inv[i].id) then
					border:SetVertexColor(.3,.5,1)
				else
					border:SetVertexColor(1,.1,.1)
				end
				_G["ItemRackOptInv"..i.."Border"]:Show()
			end
		else
			_,texture = GetInventorySlotInfo(ItemRack.SlotInfo[i].name)
		end
		icon:SetTexture(texture)
		item = _G["ItemRackOptInv"..i]
		ItemRack.SetRuneIconOverlay(item,ItemRackOpt.Inv[i].id)
		item:UnlockHighlight()
		if ItemRackOpt.Inv[i].selected then
			icon:SetVertexColor(1,1,1)
			if ItemRackOpt.Inv[i].id==0 then
				item:LockHighlight()
			end
		else
			icon:SetVertexColor(.25,.25,.25)
		end
	end
	ItemRackOpt.PopulateInvIcons()
	ItemRackOpt.ValidateSetButtons()
	ItemRackOptSetsCurrentSetIcon:SetTexture(ItemRackOpt.selectedIcon)
end

function ItemRackOpt.ToggleInvSelect(self)
	local id = self:GetID()
	self:SetChecked(false)
	if ItemRack.IsTimerActive("SlotMarquee") or ItemRackOptSubFrame4:IsVisible() then
		if ItemRackOptSubFrame6:IsVisible() then
			ItemRackOpt.BindSlot(id)
		else
			ItemRackOpt.SetupQueue(id)
		end
	elseif IsShiftKeyDown() then
		ItemRack.ChatLinkID(ItemRackOpt.Inv[id].id)
	else
		ItemRackOpt.Inv[id].selected = not ItemRackOpt.Inv[id].selected
		ItemRackOpt.SetModified = true
		ItemRackOpt.UpdateInv()
	end
end

-- central function for handling the buttons throughout options UI
function ItemRackOpt.ButtonOnClick(self)

	local button = self:GetName()

	if button=="ItemRackOptToggleInvAll" then
		local state = not ItemRackOpt.Inv[1].selected
		for i=0,19 do
			ItemRackOpt.Inv[i].selected = state
		end
		ItemRackOpt.SetModified = true
		ItemRackOpt.UpdateInv()
	elseif button=="ItemRackOptClose" then
		ItemRackOptFrame:Hide()
	elseif button=="ItemRackOptSetsSaveButton" then
		ItemRackOpt.SaveSet()
	elseif button=="ItemRackOptSetsDeleteButton" then
		ItemRackOpt.DeleteSet()
		ItemRackOpt.ValidateSetButtons()
	elseif button=="ItemRackOptSetsBindButton" then
		ItemRackOpt.BindSet()
	elseif button=="ItemRackOptSetsDropDownButton" then
		ItemRackOptSubFrame5:Show()
	elseif button=="ItemRackOptSetListClose" then
		ItemRackOptSubFrame5:Hide()
	elseif button=="ItemRackOptSlotBindCancel" then
		ItemRackOptSubFrame6:Hide()
	elseif button=="ItemRackOptBindCancel" then
		ItemRackOptBindFrame:Hide()
	elseif button=="ItemRackOptBindUnbind" then
		ItemRackOpt.UnbindKey()
		ItemRackOptBindFrame:Hide()
	elseif button=="ItemRackOptKeyBindings" then
		ItemRackOptSubFrame6:Show()
	elseif button=="ItemRackOptSortListClose" then
		ItemRackOptSubFrame7:Hide()
	elseif button=="ItemRackOptResetBar" then
		ItemRack.ResetButtons()
	elseif button=="ItemRackOptResetEverything" then
		ItemRack.ResetEverything()
	elseif button=="ItemRackOptEventEdit" then
		ItemRackOptSubFrame8:Show()
	elseif button=="ItemRackOptEventEditCancel" then
		ItemRackOptSubFrame8:Hide()
	elseif button=="ItemRackOptEventNew" then
		ItemRackOpt.EventSelected = nil
		ItemRackOpt.EventListScrollFrameUpdate()
		ItemRackOpt.ValidateEventListButtons()
		ItemRackOptSubFrame8:Show()
	elseif button=="ItemRackOptEventEditSave" then
		ItemRackOpt.EventEditSave()
	elseif button=="ItemRackOptEventDelete" then
		ItemRackOpt.EventEditDelete()
	elseif button=="ItemRackOptEventEditExpand" then
		ItemRackOpt.ToggleEventEditor()
	elseif button=="ItemRackFloatingEditorClose" then
		ItemRackFloatingEditor:Hide()
	elseif button=="ItemRackOptResetEvents" then
		ItemRack.ResetEvents()
	elseif button=="ItemRackFloatingEditorSave" then
		ItemRackFloatingEditor:Hide()
		ItemRackOpt.EventEditSave()
	elseif button=="ItemRackFloatingEditorTest" then
		RunScript(ItemRackFloatingEditorEditBox:GetText())
	elseif button=="ItemRackFloatingEditorUndo" then
		ItemRackFloatingEditorEditBox:SetText(ItemRackOptEventEditScriptEditBox:GetText())
	end
end

--[[ Icon choices ]]

function ItemRackOpt.PopulateInvIcons()
	local texture
	for i=0,19 do
		if ItemRackOpt.Inv[i].id and ItemRackOpt.Inv[i].id~=0 then
			_,texture = ItemRack.GetInfoByID(ItemRackOpt.Inv[i].id)
		else
			_,texture = GetInventorySlotInfo(ItemRack.SlotInfo[i].name)
		end
		-- Some clients return nil for unsupported slots (notably ammo/ranged),
		-- and uncached item data can temporarily have no texture. Keep this array
		-- dense so later spell icons cannot shift into or disappear through holes.
		ItemRackOpt.Icons[i+1] = ItemRackOpt.NormalizeSetIcon(texture)
	end
	if ItemRackOpt.selectedIconIndex and ItemRackOpt.selectedIconIndex <= 20 then
		ItemRackOpt.selectedIcon = ItemRackOpt.Icons[ItemRackOpt.selectedIconIndex]
		if ItemRackOptSetsCurrentSetIcon then
			ItemRackOptSetsCurrentSetIcon:SetTexture(ItemRackOpt.selectedIcon)
		end
	end
	ItemRackOpt.SetsIconScrollFrameUpdate()
end

function ItemRackOpt.PopulateInitialIcons()
	ItemRackOpt.Icons = {}
	for i=0,19 do
		table.insert(ItemRackOpt.Icons,ItemRackOpt.FallbackSetIcon)
	end
	ItemRackOpt.PopulateInvIcons()
	table.insert(ItemRackOpt.Icons,"Interface\\Icons\\INV_Banner_02")
	table.insert(ItemRackOpt.Icons,"Interface\\Icons\\INV_Banner_03")
	-- Read private icon lists rather than initializing Blizzard's shared icon
	-- provider: its state can propagate addon taint into the Forever options UI.
	if RefreshPlayerSpellIconInfo then pcall(RefreshPlayerSpellIconInfo) end
	for _,apiName in ipairs({"GetMacroIcons","GetLooseMacroIcons","GetMacroItemIcons","GetLooseMacroItemIcons"}) do
		local api = _G[apiName]
		if type(api) == "function" then
			local icons = {}
			local ok,result = pcall(api,icons)
			if ok then
				if #icons > 0 then
					for _,texture in ipairs(icons) do ItemRackOpt.AppendSetIcon(texture,true) end
				elseif type(result) == "table" and GetSpellorMacroIconInfo then
					-- Older clients return an index list instead of filling textures.
					for i=1,#result do
						local resolved,texture = pcall(GetSpellorMacroIconInfo,i)
						if resolved then ItemRackOpt.AppendSetIcon(texture,true) end
					end
				end
			end
		end
	end
end

function ItemRackOpt.SetsIconScrollFrameUpdate()

	local item, texture, idx, selected
	local selectedMatched = false
	local offset = FauxScrollFrame_GetOffset(ItemRackOptSetsIconScrollFrame)

	FauxScrollFrame_Update(ItemRackOptSetsIconScrollFrame, ceil((#ItemRackOpt.Icons+1)/5),5,28)
	
	for i=1,25 do
		item = _G["ItemRackOptSetsIcon"..i]
		idx = (offset*5) + i - 1
		if idx == 0 then
			_G["ItemRackOptSetsIcon"..i.."Icon"]:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
			item:SetScript("OnEnter",function(self) ItemRack.OnTooltip(self,"Search icons","Find a set icon by name or FileDataID.") end)
			item:SetScript("OnLeave",ItemRack.ClearTooltip)
			item:UnlockHighlight()
			item:Show()
		elseif idx<=#(ItemRackOpt.Icons) then
			if i == 1 then item:SetScript("OnEnter",nil); item:SetScript("OnLeave",nil) end
			texture = ItemRackOpt.NormalizeSetIcon(ItemRackOpt.Icons[idx])
			ItemRackOpt.Icons[idx] = texture
			_G["ItemRackOptSetsIcon"..i.."Icon"]:SetTexture(texture)
			item:Show()
			selected,selectedMatched = ItemRackOpt.ShouldHighlightSetIcon(idx,texture,selectedMatched)
			if selected then
				item:LockHighlight()
			else
				item:UnlockHighlight()
			end
		else
			item:Hide()
		end

	end
end

function ItemRackOpt.SetsIconOnClick(self)
	local idx = self:GetID() + FauxScrollFrame_GetOffset(ItemRackOptSetsIconScrollFrame)*5 - 1
	if idx == 0 then ItemRackOpt.OpenQueueIconPicker("set"); return end
	ItemRackOpt.selectedIcon = ItemRackOpt.NormalizeSetIcon(ItemRackOpt.Icons[idx])
	ItemRackOpt.selectedIconIndex = idx
	ItemRackOpt.SetModified = true
	ItemRackOptSetsCurrentSetIcon:SetTexture(ItemRackOpt.selectedIcon)
	ItemRackOpt.SetsIconScrollFrameUpdate()
end

function ItemRackOpt.ToggleSpec(self,specID)
	-- Only uncheck the other box if this one is being checked
	-- This allows both to be unchecked for spec-independent sets
	if self:GetChecked() then
		if specID==1 then
			ItemRackOptSpec2:SetChecked(false)
		else
			ItemRackOptSpec1:SetChecked(false)
		end
	end
	ItemRackOpt.SpecDirty = true
	ItemRackOpt.SetModified = true
	-- We don't call ValidateSetButtons() here because it would reset the checkboxes from the saved table
	ItemRackOptSetsSaveButton:Enable()
end

function ItemRackOpt.SaveSet()
	ItemRackOptSetsName:ClearFocus()
	local setname = ItemRackOptSetsName:GetText()
	ItemRackUser.Sets[setname] = ItemRackUser.Sets[setname] or {}
	local set = ItemRackUser.Sets[setname]
	set.icon = ItemRackOpt.NormalizeSetIcon(ItemRackOpt.selectedIcon)
	set.oldset = nil
	set.old = {}
	set.equip = {}
	for i=0,19 do
		if ItemRackOpt.Inv[i].selected then
			set.equip[i] = ItemRackOpt.Inv[i].id
		end
	end
	
	-- Snapshot currently active queues into the set if per-set queues are enabled
	if ItemRackUser.EnablePerSetQueues == "ON" then
		-- Read from the set being saved (not CurrentSet, which may have changed due to events)
		local activeQueuesEnabled = ItemRack.GetQueuesEnabled(setname)
		local activeQueues = ItemRack.GetQueues(setname)
		
		local newQueuesEnabled = {}
		for i=0,19 do
			if activeQueuesEnabled[i] then
				newQueuesEnabled[i] = true
			end
		end
		
		local newQueues = {}
		for i=0,19 do
			if activeQueues[i] then
				newQueues[i] = {}
				for j,v in ipairs(activeQueues[i]) do
					table.insert(newQueues[i], {
						id = v.id,
						keep = v.keep,
						priority = v.priority,
						delay = v.delay,
						swapOnUse = v.swapOnUse,
						swapInEnabled = v.swapInEnabled,
						customIcon = v.customIcon,
						swapIn = v.swapIn
					})
				end
			end
		end
		
		set.QueuesEnabled = newQueuesEnabled
		set.Queues = newQueues
	end
	
	-- Save Associated Spec and Sync with Events
	set.AssociatedSpec = nil
	local event1 = "Primary Spec"
	local event2 = "Secondary Spec"

	-- Clear legacy assignments for this set to avoid stale links/conflicts
	if ItemRackUser.Events.Set[event1] == setname then
		ItemRackUser.Events.Set[event1] = nil
	end
	if ItemRackUser.Events.Set[event2] == setname then
		ItemRackUser.Events.Set[event2] = nil
	end

	if ItemRackOptSpec1:GetChecked() then
		set.AssociatedSpec = 1
		ItemRackUser.Events.Set[event1] = setname
	elseif ItemRackOptSpec2:GetChecked() then
		set.AssociatedSpec = 2
		ItemRackUser.Events.Set[event2] = setname
	end
	
	if ItemRackUser.EnableEvents == "OFF" and set.AssociatedSpec then
		ItemRack.Print("Note: Events are currently disabled. You may need to enable them for auto-swaps to work.")
	end

	ItemRack.RegisterEvents()
	ItemRackOpt.PopulateEventList()

	ItemRackOpt.ReconcileSetBindings()
	ItemRackOpt.SpecDirty = false
	ItemRackOpt.SetModified = false
	ItemRackOpt.ValidateSetButtons()
	ItemRack.UpdateCurrentSet()
	ItemRack:FireItemRackEvent("ITEMRACK_SET_SAVED", setname)
end

function ItemRackOpt.UpdateEquipmentManagerButton()
	local button = ItemRackOptSetsEquipmentSync
	if not button then return end
	local available = ItemRack.CanLinkEquipmentManager and ItemRack.CanLinkEquipmentManager()
	button:SetShown(available and true or false)
	button:SetEnabled(available and true or false)
end

function ItemRackOpt.OpenEquipmentManagerSync()
	if not ItemRack.CanLinkEquipmentManager or not ItemRack.CanLinkEquipmentManager() then return end
	local frame = ItemRackOpt.EquipmentManagerWindow
	if frame then
		if frame.IsShown and frame:IsShown() then
			frame:Hide()
		else
			if ItemRackOptFrame then
				frame:ClearAllPoints()
				frame:SetPoint("TOPLEFT", ItemRackOptFrame, "TOPRIGHT", -2, 0)
			end
			frame:Show()
			frame:Refresh()
		end
		return
	end
	local parent = ItemRackOptFrame or UIParent
	frame = CreateFrame("Frame", "ItemRackEquipmentManagerWindow", parent, "BackdropTemplate")
	ItemRackOpt.EquipmentManagerWindow = frame
	frame:SetSize(268, 348)
	if ItemRackOptFrame then
		frame:SetPoint("TOPLEFT", ItemRackOptFrame, "TOPRIGHT", -2, 0)
	else
		frame:SetPoint("CENTER")
	end
	frame:SetFrameStrata(parent and parent.GetFrameStrata and parent:GetFrameStrata() or "DIALOG")
	frame:EnableMouse(true)
	frame:SetBackdrop({
		bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
		tile=true, tileEdge=true, tileSize=16, edgeSize=16,
		insets={ left=4, right=4, top=4, bottom=4 },
	})
	if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 1) end
	table.insert(UISpecialFrames, frame:GetName())

	local close = CreateFrame("Button", nil, frame)
	close:SetSize(16, 16)
	close:SetPoint("TOPRIGHT", -6, -6)
	if close.SetNormalTexture then
		close:SetNormalTexture("Interface\\AddOns\\ItemRack\\ItemRackButtons")
		local nt = close.GetNormalTexture and close:GetNormalTexture()
		if type(nt) == "table" and nt.SetTexCoord then nt:SetTexCoord(0.375, 0.5, 0.25, 0.375) end
	end
	if close.SetPushedTexture then
		close:SetPushedTexture("Interface\\AddOns\\ItemRack\\ItemRackButtons")
		local pt = close.GetPushedTexture and close:GetPushedTexture()
		if type(pt) == "table" and pt.SetTexCoord then pt:SetTexCoord(0.5, 0.625, 0.25, 0.375) end
	end
	if close.SetHighlightTexture then
		close:SetHighlightTexture("Interface\\AddOns\\ItemRack\\ItemRackButtons", "ADD")
		local ht = close.GetHighlightTexture and close:GetHighlightTexture()
		if type(ht) == "table" and ht.SetTexCoord then ht:SetTexCoord(0.25, 0.375, 0, 0.125) end
	end
	close:SetScript("OnClick", function() frame:Hide() end)

	local function label(value, x, y, font, container)
		local host = container or frame
		local text = host:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
		text:SetPoint("TOPLEFT", x, y)
		text:SetText(value)
		return text
	end
	local function greyButton(value, x, y, width, callback)
		local control = CreateFrame("Button", nil, frame, "UIPanelButtonGrayTemplate")
		control:SetSize(width, 20)
		control:SetPoint("TOPLEFT", x, y)
		if control.SetNormalFontObject then control:SetNormalFontObject("GameFontHighlightSmall") end
		if control.SetDisabledFontObject then control:SetDisabledFontObject("GameFontDisableSmall") end
		if control.SetHighlightFontObject then control:SetHighlightFontObject("GameFontHighlightSmall") end
		control:SetText(value)
		control:SetScript("OnClick", callback)
		return control
	end

	local title = label("Equipment Manager Sync", 10, -8, "GameFontHighlightSmall")
	if title.SetTextColor then title:SetTextColor(0.85, 0.85, 0.87, 1) end
	local autoTag = label("Auto", 224, -8, "GameFontDisableSmall")
	if autoTag.SetTextColor then autoTag:SetTextColor(0.55, 0.55, 0.58, 1) end

	local irHeader = label("ItemRack", 10, -25, "GameFontHighlightSmall")
	if irHeader.SetTextColor then irHeader:SetTextColor(0.8, 0.8, 0.82, 1) end
	local blzHeader = label("Blizzard", 138, -25, "GameFontHighlightSmall")
	if blzHeader.SetTextColor then blzHeader:SetTextColor(0.8, 0.8, 0.82, 1) end

	local statusBox = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	statusBox:SetSize(248, 52)
	statusBox:SetPoint("TOPLEFT", 10, -286)
	statusBox:SetBackdrop({
		bgFile="Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
		tile=true, tileEdge=true, tileSize=16, edgeSize=14,
		insets={ left=3, right=3, top=3, bottom=3 },
	})
	if statusBox.SetBackdropColor then statusBox:SetBackdropColor(0.06, 0.06, 0.07, 0.9) end
	if statusBox.SetBackdropBorderColor then statusBox:SetBackdropBorderColor(0.3, 0.3, 0.3, 1) end
	local status = label("Select a set on either side. Lists update automatically.", 7, -6, "GameFontHighlightSmall", statusBox)
	status:SetWidth(234)
	status:SetJustifyH("LEFT")
	local customStatus = nil
	function frame:SetStatus(msg)
		customStatus = msg
		status:SetText(msg or "")
	end

	local left = { isNative=false, selected={}, offset=0, rows={}, entries={}, chosen={} }
	local right = { isNative=true, selected={}, offset=0, rows={}, entries={}, chosen={} }
	left.other, right.other = right, left
	local running, cancelled = false, false
	frame:SetScript("OnHide", function() cancelled = true end)

	local function openEditor(key)
		if not key then return end
		if ItemRackOpt.SpecDirty or ItemRackOpt.SetModified or (ItemRackOpt.HasUnsavedSetChanges and ItemRackOpt.HasUnsavedSetChanges()) then
			frame:SetStatus("Save your ItemRack changes in Sets before switching sets.")
			return
		end
		if ItemRackOpt.ChangeEditingSet then
			ItemRackOpt.ChangeEditingSet(key)
			frame:SetStatus("Loaded " .. tostring(key) .. " in Sets editor.")
		end
	end

	local PAGE_SIZE = 10
	local rowWidgets = {}
	local function scrollSide(side, delta)
		local maxOffset = math.max(0, #(side.entries or {}) - PAGE_SIZE)
		side.offset = math.max(0, math.min(maxOffset, side.offset - (delta > 0 and 1 or -1)))
		frame:Refresh()
	end
	function frame:ScrollColumn(which, delta)
		scrollSide(which == "right" and right or left, delta)
	end

	local function applyRowGradient(tex, alphaScale)
		if type(tex) ~= "table" then return end
		if tex.SetGradient and CreateColor then
			pcall(tex.SetGradient, tex, "HORIZONTAL",
				CreateColor(0.75, 0.63, 0.10, 0.48 * alphaScale),
				CreateColor(0.75, 0.75, 0.75, 0.72 * alphaScale))
		elseif tex.SetGradientAlpha then
			pcall(tex.SetGradientAlpha, tex, "HORIZONTAL",
				0.75, 0.63, 0.10, 0.48 * alphaScale,
				0.75, 0.75, 0.75, 0.72 * alphaScale)
		elseif tex.SetColorTexture then
			tex:SetColorTexture(0.55, 0.48, 0.18, 0.42 * alphaScale)
		end
	end

	local function buildColumn(side, x)
		side.count = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		side.count:SetPoint("TOPRIGHT", frame, "TOPLEFT", x + 118, -25)
		side.count:SetJustifyH("RIGHT")

		local box = CreateFrame("Frame", nil, frame, "BackdropTemplate")
		box:SetSize(120, 210)
		box:SetPoint("TOPLEFT", x, -40)
		box:SetBackdrop({
			edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize=14,
			insets={ left=3, right=3, top=3, bottom=3 },
		})
		if box.SetBackdropBorderColor then box:SetBackdropBorderColor(0.3, 0.3, 0.3, 1) end
		local bgFill = box.CreateTexture and box:CreateTexture(nil, "BACKGROUND")
		if type(bgFill) == "table" then
			if bgFill.SetPoint then
				bgFill:SetPoint("TOPLEFT", 3, -3)
				bgFill:SetPoint("BOTTOMRIGHT", -3, 3)
			end
			if bgFill.SetTexture then bgFill:SetTexture("Interface\\ChatFrame\\ChatFrameBackground") end
			if bgFill.SetGradient and CreateColor then
				pcall(bgFill.SetGradient, bgFill, "VERTICAL", CreateColor(0.02, 0.02, 0.03, 0.95), CreateColor(0.24, 0.24, 0.25, 0.92))
			elseif bgFill.SetColorTexture then
				bgFill:SetColorTexture(0.09, 0.09, 0.10, 0.94)
			end
		end
		if box.EnableMouseWheel then box:EnableMouseWheel(true) end
		box:SetScript("OnMouseWheel", function(_, delta) scrollSide(side, delta) end)

		local thumb = box.CreateTexture and box:CreateTexture(nil, "OVERLAY")
		if type(thumb) == "table" then
			if thumb.SetSize then thumb:SetSize(3, 24) end
			if thumb.SetColorTexture then thumb:SetColorTexture(0.48, 0.48, 0.52, 0.85) end
			if thumb.Hide then thumb:Hide() end
			side.thumb = thumb
		end
		side.box = box

		for index = 1, PAGE_SIZE do
			local row = CreateFrame("Button", nil, box)
			row:SetSize(110, 20)
			row:SetPoint("TOPLEFT", 4, -5 - (index - 1) * 20)
			if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
			if row.EnableMouseWheel then row:EnableMouseWheel(true) end
			row:SetScript("OnMouseWheel", function(_, delta) scrollSide(side, delta) end)

			local selTex = row.CreateTexture and row:CreateTexture(nil, "BACKGROUND")
			if type(selTex) == "table" then
				if selTex.SetAllPoints then selTex:SetAllPoints(row) end
				if selTex.SetTexture then selTex:SetTexture("Interface\\ChatFrame\\ChatFrameBackground") end
				applyRowGradient(selTex, 1)
				if selTex.Hide then selTex:Hide() end
			end
			local hlTex = row.CreateTexture and row:CreateTexture(nil, "HIGHLIGHT")
			if type(hlTex) == "table" then
				if hlTex.SetAllPoints then hlTex:SetAllPoints(row) end
				if hlTex.SetTexture then hlTex:SetTexture("Interface\\ChatFrame\\ChatFrameBackground") end
				applyRowGradient(hlTex, 0.55)
			end
			local iconTex = row.CreateTexture and row:CreateTexture(nil, "ARTWORK")
			if type(iconTex) == "table" then
				if iconTex.SetSize then iconTex:SetSize(15, 15) end
				if iconTex.SetPoint then iconTex:SetPoint("LEFT", 2, 0) end
			end
			local badgeTex = row.CreateTexture and row:CreateTexture(nil, "ARTWORK")
			if type(badgeTex) == "table" then
				if badgeTex.SetSize then badgeTex:SetSize(11, 11) end
				if badgeTex.SetPoint then badgeTex:SetPoint("RIGHT", -2, 0) end
				if badgeTex.SetTexture then badgeTex:SetTexture("Interface\\Buttons\\UI-CheckBox-Check") end
				if badgeTex.SetVertexColor then badgeTex:SetVertexColor(0.62, 0.88, 0.68, 0.95) end
				if badgeTex.Hide then badgeTex:Hide() end
			end
			local nameFs = row.CreateFontString and row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
			if type(nameFs) == "table" then
				if nameFs.SetPoint then
					nameFs:SetPoint("LEFT", 20, 0)
					nameFs:SetPoint("RIGHT", -14, 0)
				end
				if nameFs.SetJustifyH then nameFs:SetJustifyH("LEFT") end
				if nameFs.SetWordWrap then nameFs:SetWordWrap(false) end
				if row.SetFontString then row:SetFontString(nameFs) end
			end
			rowWidgets[row] = { sel=selTex, icon=iconTex, badge=badgeTex, name=nameFs }

			row:SetScript("OnClick", function(self, mouseButton)
				if running or not self.setKey then return end
				customStatus = nil
				if mouseButton == "RightButton" then
					left.selected, right.selected = {}, {}
					frame:Refresh()
					return
				end
				if side.selected[self.setKey] then
					side.selected[self.setKey] = nil
				else
					local otherChosen = side.other.chosen or {}
					if #otherChosen > 0 then
						local keepPair = #otherChosen == 1 and next(side.selected) == nil and otherChosen[1].name == self.setName
						if not keepPair then
							side.other.selected = {}
						end
					end
					side.selected[self.setKey] = self.setName
				end
				frame:Refresh()
			end)
			if not side.isNative then
				row:SetScript("OnDoubleClick", function(self)
					if not running and self.setKey then openEditor(self.setKey) end
				end)
			end
			side.rows[index] = row
		end
	end
	buildColumn(left, 10)
	buildColumn(right, 138)

	local linkBtn, syncBtn, addBtn, removeBtn

	local function runBatch(command, entries, side, clearBoth)
		if running then return end
		if #entries == 0 then frame:SetStatus("Select a set first."); return end
		local editing = ItemRackOptSetsName and ItemRackOptSetsName:GetText()
		if command ~= "remove_native" then
			for _, entry in ipairs(entries) do
				if editing == entry.name and ItemRackOpt.HasUnsavedSetChanges and ItemRackOpt.HasUnsavedSetChanges() then
					frame:SetStatus("Save " .. editing .. " in Sets first, then retry.")
					return
				end
			end
		end
		running, cancelled = true, false
		frame:Refresh()
		local last
		local function progress(entry, message, success, index, waiting)
			last = message
			if success then
				side.selected[entry.key] = nil
				if clearBoth then
					left.selected[entry.name] = nil
					for id, name in pairs(right.selected) do
						if name == entry.name or (entry.link and entry.link.id == id) then right.selected[id] = nil end
					end
				end
			end
			if not waiting and #entries > 1 and not (command == "unlink" and success) then
				ItemRack.Print(entry.name .. ": " .. message)
			end
			frame:SetStatus(("%d/%d  %s"):format(index, #entries, message or ""))
		end
		ItemRack.RunEquipmentManagerBatch(command, entries, progress, function(count)
			running = false
			frame:SetStatus(#entries == 1 and (last or "Done.") or
				("%d/%d completed. Skipped sets stay selected."):format(count, #entries))
			frame:Refresh()
		end, function() return cancelled end)
	end

	linkBtn = greyButton("Link", 10, -258, 58, function()
		if running then return end
		frame:Refresh()
		if not frame.selectionMatches then return end
		local side = #left.chosen > 0 and left or right
		local isUnlink = frame.linkMode == "unlink"
		local entries = {}
		for _, entry in ipairs(side.chosen) do
			if isUnlink and entry.linked then
				table.insert(entries, entry.owner or entry)
			elseif not isUnlink and not entry.linked then
				table.insert(entries, entry)
			end
		end
		local cmd = isUnlink and "unlink" or (side == right and "importsync" or "mirror")
		runBatch(cmd, entries, side, true)
	end)

	syncBtn = greyButton("Sync", 73, -258, 58, function()
		if running then return end
		frame:Refresh()
		local side = #left.chosen > 0 and left or right
		local preferNative = (#left.chosen == 0 and #right.chosen > 0)
		local entries = {}
		for _, entry in ipairs(side.chosen) do
			local target = entry.linked and (entry.owner or entry)
			if target then
				table.insert(entries, {
					key=target.key, name=target.name, set=target.set, link=target.link,
					preferNative=preferNative,
				})
			end
		end
		runBatch("sync", entries, side, true)
	end)

	addBtn = greyButton("Add >", 136, -258, 58, function()
		if running then return end
		frame:Refresh()
		local both = #left.chosen > 0 and #right.chosen > 0
		if both then return end
		local side = #left.chosen > 0 and left or right
		local cmd = side == right and "import" or "export"
		runBatch(cmd, side.chosen, side, false)
	end)

	removeBtn = greyButton("Remove", 199, -258, 59, function()
		if running then return end
		frame:Refresh()
		local both = #left.chosen > 0 and #right.chosen > 0
		if both then return end
		local side = #left.chosen > 0 and left or right
		local cmd = side == right and "remove_native" or "remove_ir"
		runBatch(cmd, side.chosen, side, false)
	end)

	function frame:Refresh()
		local itemRackSets, linkedIDs = {}, {}
		for setName, set in pairs(ItemRackUser.Sets) do
			if setName:sub(1,1) ~= "~" and set.equip then
				local link = set.EquipmentManagerLink
				table.insert(itemRackSets, {
					key=setName, name=setName, linked=link ~= nil,
					icon=set.icon or 134400, set=set, link=link,
				})
				if link then linkedIDs[link.id] = itemRackSets[#itemRackSets] end
			end
		end
		table.sort(itemRackSets, function(a,b) return a.name < b.name end)
		local nativeSets = ItemRack.GetEquipmentManagerSets()
		for _, entry in ipairs(nativeSets) do
			entry.key, entry.owner = entry.id, linkedIDs[entry.id]
			entry.linked = entry.owner ~= nil
			entry.icon = entry.icon or (entry.owner and entry.owner.icon) or 134400
		end

		local function updateColumn(side, entries)
			local maxOffset = math.max(0, #entries - PAGE_SIZE)
			side.offset = math.max(0, math.min(side.offset, maxOffset))
			local kept = {}
			side.entries, side.chosen = entries, {}
			for _, entry in ipairs(entries) do
				if side.selected[entry.key] == entry.name then
					kept[entry.key] = entry.name
					table.insert(side.chosen, entry)
				end
			end
			side.selected = kept
			side.count:SetText(#side.chosen > 0 and ("%d/%d"):format(#side.chosen, #entries) or tostring(#entries))
			if side.thumb then
				if #entries > PAGE_SIZE then
					local track = 198
					local thumbH = math.max(18, math.floor(track * PAGE_SIZE / #entries))
					local travel = track - thumbH
					local yOff = -6 - (maxOffset > 0 and math.floor(travel * (side.offset / maxOffset)) or 0)
					if side.thumb.SetHeight then side.thumb:SetHeight(thumbH) end
					if side.thumb.ClearAllPoints then side.thumb:ClearAllPoints() end
					if side.thumb.SetPoint then side.thumb:SetPoint("TOPRIGHT", side.box, "TOPRIGHT", -4, yOff) end
					if side.thumb.Show then side.thumb:Show() end
				elseif side.thumb.Hide then
					side.thumb:Hide()
				end
			end
			for index, row in ipairs(side.rows) do
				local entry = entries[side.offset + index]
				row.setKey = entry and entry.key
				row.setName = entry and entry.name
				row.isLinked = entry and entry.linked or false
				row:SetEnabled(not running)
				row:SetShown(entry ~= nil)
				local rw = rowWidgets[row]
				if entry then
					local isSelected = side.selected[entry.key] ~= nil
					if rw then
						if rw.sel then rw.sel:SetShown(isSelected) end
						if rw.icon and rw.icon.SetTexture then rw.icon:SetTexture(entry.icon or 134400) end
						if rw.badge then rw.badge:SetShown(entry.linked) end
						if rw.name then rw.name:SetText(entry.name) end
					end
					row:SetText(entry.name)
				else
					if rw and rw.sel then rw.sel:Hide() end
					if rw and rw.badge then rw.badge:Hide() end
					if rw and rw.name then rw.name:SetText("") end
					row:SetText("")
				end
			end
		end
		updateColumn(left, itemRackSets)
		updateColumn(right, nativeSets)

		local both = #left.chosen > 0 and #right.chosen > 0
		local any = #left.chosen > 0 or #right.chosen > 0
		local matching = #left.chosen == #right.chosen
		local names = {}
		for _, entry in ipairs(right.chosen) do names[entry.name] = true end
		for _, entry in ipairs(left.chosen) do
			if not names[entry.name] then matching = false end
		end
		frame.selectionMatches = not both or matching

		local source = #left.chosen > 0 and left or right
		local hasLinked, hasUnlinked = false, false
		for _, entry in ipairs(source.chosen) do
			if entry.linked then hasLinked = true else hasUnlinked = true end
		end

		local unlinkMode = hasLinked and not hasUnlinked
		frame.linkMode = unlinkMode and "unlink" or "link"
		linkBtn:SetText(unlinkMode and "Unlink" or "Link")
		linkBtn:SetEnabled(not running and any and frame.selectionMatches and (unlinkMode or hasUnlinked))

		syncBtn:SetEnabled(not running and any and frame.selectionMatches and hasLinked)

		local isRightOnly = (#left.chosen == 0 and #right.chosen > 0)
		addBtn:SetText(isRightOnly and "< Add" or "Add >")
		addBtn:SetEnabled(not running and any and not both and hasUnlinked)

		removeBtn:SetEnabled(not running and any and not both)

		if not customStatus and not running then
			if both and not matching then
				status:SetText("Select matching names on both sides, or click a single set.")
			elseif not any then
				status:SetText("Select a set on either side. Double-click an ItemRack row to edit in Sets.")
			elseif unlinkMode then
				status:SetText("Sync reconciles changes; Unlink stops syncing and keeps both copies.")
			else
				status:SetText("Link syncs and creates a missing copy if needed. Add copies without linking.")
			end
		end
	end
	local elapsed = 0
	frame:SetScript("OnUpdate", function(self, delta)
		elapsed = elapsed + delta
		if elapsed < 0.5 then return end
		elapsed = 0
		self:Refresh()
	end)
	frame:Refresh()
	frame:Show()
end

function ItemRackOpt.ValidateSetButtons()
	local setname = ItemRackOptSetsName:GetText()
	if ItemRackOpt.UpdateEquipmentManagerButton then ItemRackOpt.UpdateEquipmentManagerButton(setname) end
	ItemRackOptSetsSaveButton:Disable()
	ItemRackOptSetsBindButton:Disable()
	ItemRackOptSetsDeleteButton:Disable()
	ItemRackOptSetsHideCheckButton:Disable()
	ItemRackOptSetsHideCheckButtonText:SetTextColor(.5,.5,.5,1)
	ItemRackOptSetsHideCheckButton:SetChecked(false)
	ItemRackOpt.TriStateCheckSetState(ItemRackOptShowHelm,nil)
	ItemRackOpt.TriStateCheckSetState(ItemRackOptShowCloak,nil)
	ItemRackOptShowHelm:Disable()
	ItemRackOptShowCloak:Disable()
	
	-- Validation for Spec Buttons
	ItemRackOptSpec1:Disable()
	ItemRackOptSpec2:Disable()
	ItemRackOptSpec1Text:SetTextColor(.5,.5,.5,1)
	ItemRackOptSpec2Text:SetTextColor(.5,.5,.5,1)
	ItemRackOptSpec1:SetChecked(false)
	ItemRackOptSpec2:SetChecked(false)
	ItemRackOptSpec1:Hide()
	ItemRackOptSpec2:Hide()
	
	-- Clear all points to prevent conflicting anchors
	ItemRackOptSetsHideCheckButton:ClearAllPoints()
	ItemRackOptSpec1:ClearAllPoints()
	ItemRackOptSpec2:ClearAllPoints()

	-- Re-anchor ShowCloak to ShowHelm
	ItemRackOptShowCloak:ClearAllPoints()
	
	-- Always show and update Spec 1
	ItemRackOptSpec1:Show()
	ItemRackOptSpec1Text:SetText(ItemRackOpt.GetSpecName(1))
	
	local numGroups = 0
	if GetNumTalentGroups then
		numGroups = GetNumTalentGroups() or 0
	end
	
	if numGroups > 1 then
		-- DUAL SPEC: Use overlapping "negative" spacing to fit 5 buttons
		ItemRackOptShowCloak:SetPoint("TOPLEFT",ItemRackOptShowHelm,"BOTTOMLEFT",0,4)
		ItemRackOptSpec1:SetPoint("TOPLEFT",ItemRackOptShowCloak,"BOTTOMLEFT",0,4)
		ItemRackOptSpec2:Show()
		ItemRackOptSpec2:SetPoint("TOPLEFT",ItemRackOptSpec1,"BOTTOMLEFT",0,4)
		ItemRackOptSpec2Text:SetText(ItemRackOpt.GetSpecName(2))
		ItemRackOptSetsHideCheckButton:SetPoint("TOPLEFT",ItemRackOptSpec2,"BOTTOMLEFT",0,4)
	else
		-- SINGLE SPEC: Keep the spacing that was "perfect" for 4 buttons
		ItemRackOptShowCloak:SetPoint("TOPLEFT",ItemRackOptShowHelm,"BOTTOMLEFT",0,-2)
		ItemRackOptSpec1:SetPoint("TOPLEFT",ItemRackOptShowCloak,"BOTTOMLEFT",0,-4)
		ItemRackOptSpec2:Hide()
		ItemRackOptSetsHideCheckButton:SetPoint("TOPLEFT",ItemRackOptSpec1,"BOTTOMLEFT",0,-4)
	end

	-- Enable if name entered
	if string.len(setname)>0 and not ItemRack.SetnameBlacklist[setname] then
		ItemRackOptSpec1:Enable()
		ItemRackOptSpec1:EnableMouse(true)
		ItemRackOptSpec1Text:SetTextColor(1,1,1,1)
		
		if numGroups > 1 then
			ItemRackOptSpec2:Enable()
			ItemRackOptSpec2:EnableMouse(true)
			ItemRackOptSpec2Text:SetTextColor(1,1,1,1)
		end
		
		for i=0,19 do
			if ItemRackOpt.Inv[i].selected then
				ItemRackOptSetsSaveButton:Enable()
				break
						end
		end
	end
	if ItemRackUser.Sets[setname] then
		ItemRackOptSetsDeleteButton:Enable()
		ItemRackOptSetsBindButton:Enable()
		ItemRackOptSetsHideCheckButton:Enable()
		ItemRackOptSetsHideCheckButtonText:SetTextColor(1,1,1,1)
		ItemRackOptSetsHideCheckButton:SetChecked(ItemRack.IsHidden(setname))

		ItemRackOpt.TriStateCheckSetState(ItemRackOptShowHelm,ItemRackUser.Sets[setname].ShowHelm)
		ItemRackOpt.TriStateCheckSetState(ItemRackOptShowCloak,ItemRackUser.Sets[setname].ShowCloak)
		ItemRackOptShowHelm:Enable()
		ItemRackOptShowCloak:Enable()

		ItemRackOptSetsCurrentSetIcon:SetTexture(ItemRackOpt.NormalizeSetIcon(ItemRackUser.Sets[setname].icon))
		
		-- Only load saved state if we aren't already editing (to prevent overriding clicks)
		if not ItemRackOpt.SpecDirty then
			local assocSpec = ItemRackUser.Sets[setname].AssociatedSpec
			ItemRackOptSpec1:SetChecked(assocSpec == 1)
			ItemRackOptSpec2:SetChecked(assocSpec == 2)
		end
	end
end

function ItemRackOpt.ShowCloakHelm()
	local setname = ItemRackUser.CurrentSet
	if setname ~= ItemRackUser.CurrentSet then
		return
	end

	if ItemRackUser.Sets[setname] == nil then
		return
	end

	if ItemRackUser.Sets[setname].ShowHelm ~= nil then
		if ItemRackUser.Sets[setname].ShowHelm == 1 then
			ShowHelm(true)
		else
			ShowHelm(false)
		end
	end

	if ItemRackUser.Sets[setname].ShowCloak ~= nil then
		if ItemRackUser.Sets[setname].ShowCloak == 1 then
			ShowCloak(true)
		else
			ShowCloak(false)
		end
	end
end



function ItemRackOpt.LoadSet()
	ItemRackOptSetsName:ClearFocus()
	local setname = ItemRackOptSetsName:GetText()
	if ItemRackUser.Sets[setname] then
		local set = ItemRackUser.Sets[setname].equip
		for i=0,19 do
			ItemRackOpt.Inv[i].selected = nil
			if set[i] then
				ItemRackOpt.Inv[i].id = set[i]
				ItemRackOpt.Inv[i].selected = 1
			end
		end
		ItemRackOpt.selectedIcon = ItemRackOpt.NormalizeSetIcon(ItemRackUser.Sets[setname].icon)
		ItemRackOpt.selectedIconIndex = nil
		ItemRackOpt.SpecDirty = false
		ItemRackOpt.SetModified = false
		ItemRackOpt.UpdateInv()
	end
end

function ItemRackOpt.DeleteSet(targetName)
	local setname = targetName or (ItemRackOptSetsName and ItemRackOptSetsName:GetText())
	if setname and ItemRackUser.Sets[setname] then
		if InCombatLockdown() then
			ItemRack.Print("Cannot delete sets while in combat.")
			return false
		end
		local buttonName = ItemRack.GetSetBindingButtonName(setname)
		local cleared = ItemRack.ClearBindingAction("CLICK "..buttonName..":LeftButton",true)
		if not cleared then
			ItemRack.Print("The set binding could not be removed, so the set was not deleted.")
			return false
		end
		local button = _G[buttonName]
		if button then
			ItemRack.NeutralizeSetBindingButton(button)
		end
		if ItemRack.PendingSetBindingRequest and ItemRack.PendingSetBindingRequest.setname == setname then
			ItemRack.PendingSetBindingRequest = nil
			if ItemRack.UpdateCombatQueue then ItemRack.UpdateCombatQueue() end
		end
		-- Clean up any QueueSync references pointing to this deleted set
		local followers = {}
		for otherName, otherSet in pairs(ItemRackUser.Sets) do
			if otherSet and otherSet.QueueSync and otherName ~= setname then
				for slot, target in pairs(otherSet.QueueSync) do
					if target == setname then
						followers[#followers+1] = { name=otherName,slot=slot,
							snapshot=ItemRack.QueuePolicy.SnapshotSetSlot(ItemRackUser,otherName,slot) }
					end
				end
			end
		end
		-- Resolve every follower before mutating any link (cycles are supported).
		for _,follower in ipairs(followers) do
			ItemRack.QueuePolicy.DetachSetSlot(ItemRackUser,follower.name,follower.slot,follower.snapshot)
		end
		ItemRackUser.Sets[setname] = nil
	end
	ItemRackOpt.PopulateSetList()
	ItemRack.CleanupEvents()
	ItemRackOpt.PopulateEventList()
	if ItemRackOpt.ValidateSetButtons then ItemRackOpt.ValidateSetButtons() end
	ItemRack.UpdateCurrentSet()
	ItemRack:FireItemRackEvent("ITEMRACK_SET_DELETED", setname)
	return true
end

function ItemRackOpt.HideSet()
	local setname = ItemRackOptSetsName:GetText()
	if setname and ItemRackUser.Sets[setname] then
		if ItemRackOptSetsHideCheckButton:GetChecked() then
			ItemRack.AddHidden(setname)
		else
			ItemRack.RemoveHidden(setname)
		end
	end
end

function ItemRackOpt.MakeEscable(frame,add)
	local found
	for i in pairs(UISpecialFrames) do
		if UISpecialFrames[i]==frame then
			found = i
		end
	end
	if not found and add=="add" then
		table.insert(UISpecialFrames,frame)
	elseif found and add=="remove" then
		table.remove(UISpecialFrames,found)
	end
end

function ItemRackOpt.SaveInv()
	for i=0,19 do
		ItemRackOpt.HoldInv[i].id = ItemRackOpt.Inv[i].id
		ItemRackOpt.HoldInv[i].selected = ItemRackOpt.Inv[i].selected
	end
end

function ItemRackOpt.RestoreInv()
	for i=0,19 do
		ItemRackOpt.Inv[i].id = ItemRackOpt.HoldInv[i].id
		ItemRackOpt.Inv[i].selected = ItemRackOpt.HoldInv[i].selected
	end
	ItemRackOpt.UpdateInv()
end

-- when set chooser dropdown shown
function ItemRackOpt.PickSetOnShow()
  -- remove ItemRack_SetsFrame from UISpecialFrames and add ItemRack_Sets_SetSelect
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame5","add")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","remove")
	ItemRackOpt.HideCurrentSubFrame(5)
	ItemRackOpt.SaveInv()
	if ItemRackOptSubFrame5 and ItemRackOptSubFrame5.EnableMouseWheel then
		ItemRackOptSubFrame5:EnableMouseWheel(true)
		ItemRackOptSubFrame5:SetScript("OnMouseWheel", function(self, delta)
			ItemRackOpt.SetListOnMouseWheel(self, delta)
		end)
	end
	ItemRackOpt.PopulateSetList()
end

-- when set chooser dropdown hidden
function ItemRackOpt.PickSetOnHide()
	-- remove ItemRack_Sets_SetSelect from UISpecialFrames and add ItemRack_SetsFrame
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame5","remove")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","add")
	ItemRackOpt.ShowPrevSubFrame()

	if ItemRackOpt.EventSelected and ItemRackOpt.prevFrame==ItemRackOptSubFrame3 then
		local event = ItemRackOpt.EventList[ItemRackOpt.EventSelected][1]
		-- if going back to events frame and selected event is enabled with no set, unenable it
		if not ItemRackUser.Events.Set[event] then
			ItemRackUser.Events.Enabled[event] = nil
			ItemRackOpt.PopulateEventList()
--			ItemRack.Print("That event can't be enabled without choosing a set.")
		end
	end

	ItemRackOpt.RestoreInv()
end

function ItemRackOpt.SetListOnEnter(self)
	_G[self:GetName().."Highlight"]:Show()
	local set = ItemRackUser.Sets[ItemRackOpt.SetList[self:GetID()+FauxScrollFrame_GetOffset(ItemRackOptSetListScrollFrame)]].equip
	for i=0,19 do
		if set[i] then
			ItemRackOpt.Inv[i].id = set[i]
			ItemRackOpt.Inv[i].selected = 1
		else
			ItemRackOpt.Inv[i].id = ItemRackOpt.HoldInv[i].id
			ItemRackOpt.Inv[i].selected = nil
		end
	end
	ItemRackOpt.UpdateInv()
end

function ItemRackOpt.SetListScrollFrameUpdate()

	local item, texture, idx
	local offset = FauxScrollFrame_GetOffset(ItemRackOptSetListScrollFrame)

	FauxScrollFrame_Update(ItemRackOptSetListScrollFrame, #(ItemRackOpt.SetList), 10, 24)
	
	for i=1,10 do
		item = _G["ItemRackOptSetList"..i]
		idx = offset + i
		if idx<=#(ItemRackOpt.SetList) then
			_G["ItemRackOptSetList"..i.."Name"]:SetText(ItemRackOpt.SetList[idx])
			_G["ItemRackOptSetList"..i.."Icon"]:SetTexture(ItemRackOpt.NormalizeSetIcon(ItemRackUser.Sets[ItemRackOpt.SetList[idx]].icon))
			_G["ItemRackOptSetList"..i.."Key"]:SetText(ItemRackUser.Sets[ItemRackOpt.SetList[idx]].key)
			if ItemRack.IsHidden(ItemRackOpt.SetList[idx]) then
				_G["ItemRackOptSetList"..i.."Name"]:SetTextColor(.7,.7,.7,1)
			else
				_G["ItemRackOptSetList"..i.."Name"]:SetTextColor(1,1,1,1)
			end
			item:Show()
		else
			item:Hide()
		end

	end
end

function ItemRackOpt.SetListOnMouseWheel(self, delta)
	local scrollBar = _G["ItemRackOptSetListScrollFrameScrollBar"]
	if scrollBar and scrollBar:IsVisible() then
		local minVal, maxVal = scrollBar:GetMinMaxValues()
		local curVal = scrollBar:GetValue()
		local step = 24
		scrollBar:SetValue(math.max(minVal, math.min(maxVal, curVal - delta * step)))
	end
end

function ItemRackOpt.PopulateSetList()
	for i in pairs(ItemRackOpt.SetList) do
		ItemRackOpt.SetList[i] = nil
	end
	for i in pairs(ItemRackUser.Sets) do
		if not string.match(i,"^~") then --do not list internal sets, prefixed with ~
			table.insert(ItemRackOpt.SetList,i)
		end
	end
	table.sort(ItemRackOpt.SetList)
	ItemRackOpt.SetListScrollFrameUpdate()
end

-- when a set is chosen in the set list
function ItemRackOpt.SelectSetList(self)
	local setname = ItemRackOpt.SetList[self:GetID()+FauxScrollFrame_GetOffset(ItemRackOptSetListScrollFrame)]
	for i=0,19 do
		ItemRackOpt.HoldInv[i].id = ItemRackOpt.Inv[i].id
		ItemRackOpt.HoldInv[i].selected = ItemRackOpt.Inv[i].selected
	end

	if ItemRackOpt.prevFrame==ItemRackOptSubFrame3 then
		-- fill out event info if picking an event's set
		local event = ItemRackOpt.EventList[ItemRackOpt.EventSelected][1]
		local eventData = ItemRackEvents and ItemRackEvents[event]
		if eventData and eventData.Type == "Script" and ItemRack.IsScriptEventApproved and not ItemRack.IsScriptEventApproved(event) then
			ItemRackOptSubFrame5:Hide()
			ItemRack.RequestScriptEventApproval(event, true)
			return
		end
		if not ItemRackUser.Events.Set[event] then
			ItemRackUser.Events.Enabled[event] = true
		end
		ItemRackUser.Events.Set[event] = setname
		ItemRackOpt.PopulateEventList()
		if ItemRack.SpinUpEvent then
			ItemRack.SpinUpEvent(event)
		end
	else
		-- fill out set build info if picking a set (ItemRackOptSubFrame2)
		local set = ItemRackUser.Sets[setname]
		ItemRackOpt.selectedIcon = ItemRackOpt.NormalizeSetIcon(set.icon)
		ItemRackOpt.selectedIconIndex = nil
		ItemRackOptSetsName:SetText(setname)
		
		-- Load the items from the set into the UI slots
		for i=0,19 do
			if set.equip[i] then
				ItemRackOpt.Inv[i].id = set.equip[i]
				ItemRackOpt.Inv[i].selected = 1
			else
				ItemRackOpt.Inv[i].selected = nil
				ItemRackOpt.Inv[i].id = ItemRack.GetID(i)
			end
			if ItemRackOpt.HoldInv and ItemRackOpt.HoldInv[i] then
				ItemRackOpt.HoldInv[i].id = ItemRackOpt.Inv[i].id
				ItemRackOpt.HoldInv[i].selected = ItemRackOpt.Inv[i].selected
			end
		end

		if ItemRackSettings.EquipOnSetPick=="ON" then
			ItemRack.EquipSet(setname)
		end
		ItemRackOpt.SpecDirty = false
		ItemRackOpt.SetModified = false
		ItemRackOpt.SelectedSet = setname
		ItemRackOpt.QueueEditingSet = setname
		if ItemRackOptSubFrame7 and ItemRackOptSubFrame7:IsVisible() and ItemRackOpt.SelectedSlot ~= nil and ItemRackOpt.SetupQueue then
			ItemRackOpt.SetupQueue(ItemRackOpt.SelectedSlot)
		end
	end

	ItemRackOptSubFrame5:Hide()
	ItemRackOpt.UpdateInv()
end	

--[[ Options list ]]

function ItemRackOpt.ListScrollFrameUpdate()
	if not ItemRackOpt.OptInfo then return end
	if ItemRackOptQuickAccessMenuSidePick then ItemRackOptQuickAccessMenuSidePick:Hide() end
	if ItemRackOptQuickAccessMenuDirPick then ItemRackOptQuickAccessMenuDirPick:Hide() end
	if ItemRackOptMinimapMenuDirPick then ItemRackOptMinimapMenuDirPick:Hide() end
	local offset = FauxScrollFrame_GetOffset(ItemRackOptListScrollFrame)
	FauxScrollFrame_Update(ItemRackOptListScrollFrame, #(ItemRackOpt.OptInfo),11,24)

	for i=1,#(ItemRackOpt.OptInfo) do
		if ItemRackOpt.OptInfo[i].button then
			ItemRackOpt.OptInfo[i].button:SetFrameLevel(ItemRackOptList1:GetFrameLevel()+1)
			ItemRackOpt.OptInfo[i].button:Hide()
		end
	end

	local item,idx,opt,button,lock
	for i=1,11 do
		button = _G["ItemRackOptList"..i]
		_G["ItemRackOptList"..i.."Label"]:Hide()
		_G["ItemRackOptList"..i.."CheckText"]:Hide()
		_G["ItemRackOptList"..i.."CheckButton"]:Hide()
		_G["ItemRackOptList"..i.."NumberLabel"]:Hide()
		_G["ItemRackOptList"..i.."Underline"]:Hide()
		idx = offset+i
		if idx<=#(ItemRackOpt.OptInfo) then
			opt = ItemRackOpt.OptInfo[idx]
			lock = ItemRack.inCombat and opt.combatlock
			button:SetAlpha(lock and .5 or 1)
			if opt.type=="label" then
				item = _G["ItemRackOptList"..i.."Label"]
				item:SetText(opt.label)
				item:Show()
				if string.len(opt.label)>1 then
					_G["ItemRackOptList"..i.."Underline"]:Show()
				end
			elseif opt.type=="check" then
				item = _G["ItemRackOptList"..i.."CheckText"]
				item:SetWidth(opt.depend and 116 or 128)
				item:SetText(opt.label)
				if opt.depend and opt.optset[opt.depend]=="OFF" then
					item:SetTextColor(.5,.5,.5,1)
				else
					item:SetTextColor(1,1,1,1)
				end
				item:Show()
				item = _G["ItemRackOptList"..i.."CheckButton"]
				item:SetChecked(opt.optset[opt.variable]=="ON")
				if lock or (opt.depend and opt.optset[opt.depend]=="OFF") then
					item:Disable()
				else
					item:Enable()
				end
				item:Show()
			elseif opt.type=="number" then
				item = _G["ItemRackOptList"..i.."NumberLabel"]
				item:SetText(opt.label)
				if opt.depend and opt.optset[opt.depend]=="OFF" then
					item:SetTextColor(.5,.5,.5,1)
					opt.button:EnableMouse(false)
					opt.button:SetAlpha(.5)
				else
					item:SetTextColor(1,1,1,1)
					opt.button:EnableMouse(lock and false or true)
					opt.button:SetAlpha(lock and .5 or 1)
				end
				item:Show()
				opt.button:SetPoint("LEFT",item,"RIGHT",16,-1)
				opt.button:Show()
			elseif opt.type=="slider" then
				opt.button:SetPoint("LEFT",button,"LEFT",32,4)
				if opt.depend and opt.optset[opt.depend]=="OFF" then
					opt.button:EnableMouse(false)
					opt.button:SetAlpha(.5)
				else
					opt.button:EnableMouse(lock and false or true)
					opt.button:SetAlpha(lock and .5 or 1)
				end
				opt.button:Show()
			elseif opt.type=="button" then
				opt.button:SetPoint("LEFT",button,"LEFT",16,0)
				opt.button:EnableMouse(lock and false or true)
				opt.button:SetAlpha(lock and .5 or 1)
				opt.button:Show()
			end
			button:Show()
		else
			button:Hide()
		end
	end

end

function ItemRackOpt.SliderValueChanged(self)
	local name = string.match(self:GetName(),"ItemRackOpt(.+)Slider")
	if ItemRackUser[name] and ItemRackOpt.OptInfo then
		ItemRackUser[name] = self:GetValue()
		ItemRackOpt.UpdateSlider(name)
	end
end

function ItemRackOpt.UpdateSlider(name)
	if ItemRackOpt.OptInfo then
		local slider = _G["ItemRackOpt"..name.."Slider"]
		local value = ItemRackUser[name]
		local number = _G["ItemRackOpt"..name]
		if slider and value and number then
			number:SetText(string.format(slider.form or "%s",value))
			if name=="ButtonSpacing" then
				ItemRack.ConstructLayout()
			elseif name=="BreakoutSpacing" then
				if ItemRackMenuFrame:IsVisible() then ItemRack.BuildMenu() end
				if ItemRack.RefreshPinnedMenu then ItemRack.RefreshPinnedMenu() end
			elseif name=="Alpha" then
				ItemRack.ReflectAlpha()
			elseif name=="MenuScale" then
				ItemRack.ReflectMenuScale()
			elseif name=="MainScale" then
				ItemRack.ReflectMainScale(1)
			elseif name=="Equip20Scale" then
				ItemRack.ReflectEquip20Scale(1)
			end
		end
	end
end

function ItemRackOpt.ReflectOptScale(scale)
	scale = scale or ItemRackUser.OptScale or 1
	ItemRackOptFrame:SetScale(scale)
	ItemRackOptFrame:SetClampedToScreen(false)
	ItemRackOptFrame:SetClampedToScreen(true)
end

function ItemRackOpt.NumberEditBoxOnEnter(self)
	self:ClearFocus()
	local name = string.match(self:GetName(),"ItemRackOpt(.+)")
	local newValue = tonumber(self:GetText())
	local slider = _G[self:GetName().."Slider"]
	if newValue and newValue>=slider.min and newValue<=slider.max then
		ItemRackUser[name] = newValue
		slider:SetValue(newValue)
	end
	ItemRackOpt.UpdateSlider(name)
end

function ItemRackOpt.NumberEditBoxOnEscape(self)
	self:ClearFocus()
	ItemRackOpt.UpdateSlider(string.match(self:GetName(),"ItemRackOpt(.+)"))
end

function ItemRackOpt.OptListCheckButtonOnClick(self,override)
	local button = override and override or self
	local check = button:GetChecked() and "ON" or "OFF"

	-- Sound List checkboxes: bypass OptInfo lookup (uses wrong scroll frame offset)
	local parentName = button:GetParent() and button:GetParent():GetName() or ""
	if string.find(parentName, "^ItemRackOptSoundList") or string.find(parentName, "^ItemRackOptSoundTestList") then
		if button.OnClickAction then
			button.OnClickAction(check) -- Pass the resolved check status ("ON" or "OFF") just in case
		end
		return
	end

	local idx = button:GetParent():GetID() + FauxScrollFrame_GetOffset(ItemRackOptListScrollFrame)
	local opt = ItemRackOpt.OptInfo and ItemRackOpt.OptInfo[idx]
	if not opt then
		-- Non-OptInfo context: use OnClickAction if set
		if button.OnClickAction then
			button.OnClickAction()
		end
		return
	end
	if opt.variable then
		opt.optset[opt.variable] = check
	end
	if opt.variable=="CombatSetWeapons" then
		ItemRack.SetSetBindings()
	elseif opt.variable=="MenuOnRight" then
		if check=="ON" then
			ItemRackSettings.MenuOnShift = "OFF"
		end
		ItemRack.ReflectMenuOnRight()
	elseif opt.variable=="CharacterSheetMenus" then
		if check=="OFF" and ItemRackMenuFrame and ItemRackMenuFrame:IsVisible() and ItemRack.menuDockedTo then
			ItemRackMenuFrame:Hide()
			ItemRack.menuDockedTo = nil
		end
	elseif opt.variable=="OptSizeDefault" then
		if check=="OFF" then
			ItemRackUser.OptSizeDefault = "ON"
		else
			ItemRackUser.OptSizeBigger = "OFF"
			ItemRackUser.OptSizeBiggest = "OFF"
			ItemRackUser.OptScale = 1.0
			ItemRackOpt.ReflectOptScale()
		end
		ItemRackOpt.ListScrollFrameUpdate()
	elseif opt.variable=="OptSizeBigger" then
		if check=="OFF" then
			ItemRackUser.OptSizeBigger = "ON"
		else
			ItemRackUser.OptSizeDefault = "OFF"
			ItemRackUser.OptSizeBiggest = "OFF"
			ItemRackUser.OptScale = 1.3
			ItemRackOpt.ReflectOptScale()
		end
		ItemRackOpt.ListScrollFrameUpdate()
	elseif opt.variable=="OptSizeBiggest" then
		if check=="OFF" then
			ItemRackUser.OptSizeBiggest = "ON"
		else
			ItemRackUser.OptSizeDefault = "OFF"
			ItemRackUser.OptSizeBigger = "OFF"
			ItemRackUser.OptScale = 1.6
			ItemRackOpt.ReflectOptScale()
		end
		ItemRackOpt.ListScrollFrameUpdate()
	elseif opt.variable=="MenuOnShift" then
		if check=="ON" and ItemRackSettings.MenuOnRight=="ON" then
			ItemRackSettings.MenuOnRight = "OFF"
			ItemRack.ReflectMenuOnRight()
		end
	elseif opt.variable=="RightClickUse" then
		ItemRack.ReflectRightClickUse()
	elseif opt.variable=="HideOOC" then
		ItemRack.ReflectHideOOC()
	elseif opt.variable=="HidePetBattle" then
		ItemRack.ReflectHidePetBattle()
	elseif opt.variable=="HideArena" then
		ItemRack.ReflectHideArena()
	elseif opt.variable=="CooldownCount" then
		for i in pairs(ItemRackUser.Buttons) do
			_G["ItemRackButton"..i.."Time"]:SetText("")
		end
		for i=1,#(ItemRack.Menu) do
			if _G["ItemRackMenu"..i] then
				_G["ItemRackMenu"..i.."Time"]:SetText("")
			end
		end
		for i=1,#(ItemRack.PinnedMenu or {}) do
			if _G["ItemRackPinnedMenu"..i] and _G["ItemRackPinnedMenu"..i.."Time"] then
				_G["ItemRackPinnedMenu"..i.."Time"]:SetText("")
			end
		end
		ItemRack.WriteButtonCooldowns()
		ItemRack.WriteMenuCooldowns()
	elseif opt.variable=="KeepMenuOpen" or opt.variable=="TrinketMenuMode" or opt.variable=="AnchorOther"
	or opt.variable=="AllowEmpty" or opt.variable=="AllowHidden" or opt.variable=="HideTradables" or opt.variable=="HideEquipped" or opt.variable=="SetMenuWrap" then
		if ItemRack.SyncPinnedMenu then ItemRack.SyncPinnedMenu() end
	elseif opt.variable=="LargeNumbers" then
		ItemRack.ReflectCooldownFont()
	elseif opt.variable=="ShowMinimap" then
		opt.optset["minimap"]["hide"] = check ~= "ON" and true or false
		ItemRack.ShowMinimap()
	elseif opt.variable=="Locked" or opt.variable=="LockMinimap" then
		ItemRack.ReflectLock()
	elseif opt.variable=="EnableQueues" or opt.variable=="EnablePerSetQueues" or opt.variable=="EnableQueueContextCheck" then
		ItemRack.UpdateCombatQueue()
		ItemRack.RefreshCustomItemIcons()
		if ItemRack.PeriodicQueueCheck then ItemRack.PeriodicQueueCheck() end
	elseif opt.variable=="CustomCharacterIcons" or opt.variable=="CustomMenuIcons" then
		ItemRack.RefreshCustomItemIcons()
		ItemRackMenuFrame:Hide()
		if ItemRack.RefreshPinnedMenu then ItemRack.RefreshPinnedMenu() end
	elseif opt.variable=="TinyTooltips" then
		if check=="ON" then
			ItemRackSettings.TinyTooltipsQuickAccess = "OFF"
			ItemRackSettings.TinyTooltipsSubMenusOnly = "OFF"
		end
	elseif opt.variable=="TinyTooltipsQuickAccess" then
		if check=="ON" then
			ItemRackSettings.TinyTooltips = "OFF"
		end
	elseif opt.variable=="ShowHotKeys" then
		ItemRack.KeyBindingsChanged()
	elseif opt.variable=="ShowRuneIcons" then
		ItemRack.SetRuneIconsEnabled(check)
	elseif opt.variable=="EnableEvents" then
		ItemRack.RegisterEvents()
	elseif opt.variable=="DisableAltClick" then
		ItemRack.UpdateDisableAltClick()
	end
	ItemRackOpt.ListScrollFrameUpdate()
end

function ItemRackOpt.GetOptionTooltip(opt)
	local scope = opt.optset
	if not scope and opt.type == "slider" then scope = ItemRackUser end
	if opt.button and (opt.button == ItemRackOptMinimapMenuDir or opt.button == ItemRackOptCooldownFont) then scope = ItemRackSettings end
	if opt.button and (opt.button == ItemRackOptQuickAccessMenuSide or opt.button == ItemRackOptQuickAccessMenuDir) then scope = ItemRackUser end
	local prefix = scope == ItemRackUser and "This character. " or scope == ItemRackSettings and "Account-wide. " or ""
	return prefix..(opt.tooltip or "")
end

function ItemRackOpt.OptListOnEnter(self,id)
	if id and type(id)=="number" then
		local idx = id + FauxScrollFrame_GetOffset(ItemRackOptListScrollFrame)
		if ItemRackOpt.OptInfo[idx].tooltip then
			ItemRack.OnTooltip(self,ItemRackOpt.OptInfo[idx].label,ItemRackOpt.GetOptionTooltip(ItemRackOpt.OptInfo[idx]))
		end
	else
		for i=1,#(ItemRackOpt.OptInfo) do
			if ItemRackOpt.OptInfo[i].button==id then
				ItemRack.OnTooltip(self,ItemRackOpt.OptInfo[i].label,ItemRackOpt.GetOptionTooltip(ItemRackOpt.OptInfo[i]))
				break
			end
		end
	end
end

function ItemRackOpt.OptListOnClick(self)
	local check = _G[self:GetName().."CheckButton"]
	if check and check:IsVisible() and check:IsEnabled() then
		check:SetChecked(not check:GetChecked())
		ItemRackOpt.OptListCheckButtonOnClick(self,check)
	end
end

--[[ Tabs ]]

function ItemRackOpt.TabOnClick(self,override)
	ItemRackOptBindFrame:Hide()
	for i=ItemRackOpt.numSubFrames,1,-1 do
		_G["ItemRackOptSubFrame"..i]:Hide()
	end
	local which = override or self:GetID()
	local tab,frame
	for i=1,4 do
		tab = _G["ItemRackOptTab"..i]
		if which==i then
			tab:Disable()
			tab:EnableMouse(false)
			_G["ItemRackOptSubFrame"..i]:Show()
		else
			tab:Enable()
			tab:EnableMouse(true)
		end
	end
end

--[[ Bindings frame ]]

-- hides currently shown subframes except one if passed (ie, ItemRackOpt.HideCurrentSubFrame(5) to hide all but set picker)
function ItemRackOpt.HideCurrentSubFrame(except)
	local frame,prev
	for i=ItemRackOpt.numSubFrames,1,-1 do
		if i~=except then
			frame = _G["ItemRackOptSubFrame"..i]
			if frame:IsVisible() then
				frame:Hide()
				prev = prev or frame
			end
		end
	end
	ItemRackOpt.prevFrame = prev
end

function ItemRackOpt.ShowPrevSubFrame()
	if ItemRackOpt.prevFrame then
		ItemRackOpt.prevFrame:Show()
	else
		ItemRackOptSubFrame1:Show()
	end
end

function ItemRackOpt.ToggleSoundSettings()
	if ItemRackOptSubFrame9:IsVisible() then
		ItemRackOptSubFrame9:Hide()
		ItemRackOptSubFrame1:Show()
	else
		ItemRackOpt.HideCurrentSubFrame()
		ItemRackOptSubFrame9:Show()
	end
end

function ItemRackOpt.BindSet()
	if InCombatLockdown() then
		ItemRack.Print("Sorry, you can't bind keys while in combat.")
		return
	end
	local setname = ItemRackOptSetsName:GetText()
	ItemRackOpt.Binding = { type="Set", name="Set \""..setname.."\"", buttonName=ItemRack.GetSetBindingButtonName(setname) }
	ItemRackOpt.Binding.button = _G[ItemRackOpt.Binding.buttonName] or CreateFrame("Button",ItemRackOpt.Binding.buttonName,nil,"SecureActionButtonTemplate")
	ItemRack.ConfigureSetBindingButton(ItemRackOpt.Binding.button,setname)
	
	ItemRackOptBindFrame:Show()	
end

function ItemRackOpt.BindFrameOnShow()
	if not ItemRackOpt.Binding then return end
	ItemRackOpt.HideCurrentSubFrame()
	
	-- Force hide SubFrame6 if it remains visible (stacking fix)
	if ItemRackOptSubFrame6 and ItemRackOptSubFrame6:IsVisible() then
		ItemRackOptSubFrame6:Hide()
	end

	ItemRackOpt.Binding.currentKey=GetBindingKey("CLICK "..ItemRackOpt.Binding.buttonName..":LeftButton") or "Not bound"
	ItemRackOptBindFrameBindee:SetText(ItemRackOpt.Binding.name)
	ItemRackOptBindFrameCurrently:SetText("Currently: "..ItemRackOpt.Binding.currentKey)
end

function ItemRackOpt.BindFrameOnHide()
	ItemRackOpt.ShowPrevSubFrame()
	ItemRackOpt.ReconcileSetBindings()
	ItemRackOpt.Binding = nil
end

function ItemRackOpt.BindFrameOnKeyDown(self,key)
	if key=="ESCAPE" then
		self:Hide()
		return
	end
	local button
	-- Convert the mouse button names
	if ( key == "LeftButton" ) then
		button = "BUTTON1"
	elseif ( key == "RightButton" ) then
		button = "BUTTON2"
	elseif ( key == "MiddleButton" ) then
		button = "BUTTON3"
	elseif ( key == "Button4" ) then
		button = "BUTTON4"
	elseif ( key == "Button5" ) then
		button = "BUTTON5"
	elseif string.match(key or "","^Button%d+$") then
		button = string.upper(key)
	end
	local keyPressed
	if ( button ) then
		if ( button == "BUTTON1" or button == "BUTTON2" ) then
			return;
		end
		keyPressed = button;
	else
		keyPressed = key;
	end
	if keyPressed=="UNKNOWN" or keyPressed=="LSHIFT" or keyPressed=="RSHIFT" or keyPressed=="LCTRL" or keyPressed=="RCTRL" or keyPressed=="LALT" or keyPressed=="RALT" then
		return
	end
	if ( IsShiftKeyDown() ) then
		keyPressed = "SHIFT-"..keyPressed
	end
	if ( IsControlKeyDown() ) then
		keyPressed = "CTRL-"..keyPressed
	end
	if ( IsAltKeyDown() ) then
		keyPressed = "ALT-"..keyPressed
	end
	if keyPressed then
		if GetBindingAction(keyPressed)=="SCREENSHOT" then
			Screenshot()
			return
		end
		ItemRackOpt.Binding.keyPressed = keyPressed
		local bindingAction = "CLICK "..ItemRackOpt.Binding.buttonName..":LeftButton"
		local oldAction = GetBindingAction(keyPressed)
		if oldAction~="" and oldAction~=bindingAction then
			local bindingName = GetBindingText(oldAction,"BINDING_NAME_")
			if not bindingName or bindingName == "" then bindingName = oldAction end
			local confirmationText = NORMAL_FONT_COLOR_CODE..ItemRackOpt.Binding.keyPressed..FONT_COLOR_CODE_CLOSE.." is currently bound to "..NORMAL_FONT_COLOR_CODE..bindingName..FONT_COLOR_CODE_CLOSE.."\n\nDo you want to bind "..NORMAL_FONT_COLOR_CODE..keyPressed..FONT_COLOR_CODE_CLOSE.." to "..NORMAL_FONT_COLOR_CODE..ItemRackOpt.Binding.name..FONT_COLOR_CODE_CLOSE.."?"
			StaticPopupDialogs["ItemRackCONFIRMBINDING"] = {
				text = "%s",
				button1 = "Yes",
				button2 = "No",
				timeout = 0,
				hideOnEscape = 1,
				OnAccept = ItemRackOpt.SetKeyBinding,
				OnCancel = ItemRackOpt.ResetBindFrame
			}
			local popup = StaticPopup_Show("ItemRackCONFIRMBINDING",confirmationText)
			if popup then
				ItemRackOptBindFrame:EnableKeyboard(false) -- turn off keyboard catching
				ItemRackOptBindFrame:EnableMouse(false) -- and mouse
				ItemRackOptBindCancel:Disable()
				ItemRackOptBindUnbind:Disable()
			else
				ItemRackOpt.ResetBindFrame()
			end
		else
			ItemRackOpt.SetKeyBinding()
		end
	end
end

function ItemRackOpt.SetKeyBinding()
	if not InCombatLockdown() and ItemRackOpt.Binding.keyPressed then
		local action = "CLICK "..ItemRackOpt.Binding.buttonName..":LeftButton"
		local oldKey1,oldKey2 = GetBindingKey(action)
		local cleared = ItemRack.ClearBindingAction(action,false)
		if cleared and SetBindingClick(ItemRackOpt.Binding.keyPressed,ItemRackOpt.Binding.buttonName) then
			ItemRack.SaveCurrentBindings()
		else
			-- Restore the prior assignment if Blizzard rejects the new key.
			if oldKey1 then SetBindingClick(oldKey1,ItemRackOpt.Binding.buttonName) end
			if oldKey2 then SetBindingClick(oldKey2,ItemRackOpt.Binding.buttonName) end
			ItemRack.Print("Sorry, that key binding could not be saved.")
		end
	else
		ItemRack.Print("Sorry, you can't bind keys while in combat.")
	end
	ItemRackOpt.ResetBindFrame()
	ItemRackOptBindFrame:Hide()
end

function ItemRackOpt.ResetBindFrame()
	ItemRackOptBindFrame:EnableKeyboard(true)
	ItemRackOptBindFrame:EnableMouse(true)
	ItemRackOptBindCancel:Enable()
	ItemRackOptBindUnbind:Enable()
end

function ItemRackOpt.UnbindKey(persist)
	if not InCombatLockdown() and ItemRackOpt.Binding.buttonName then
		local action = "CLICK "..ItemRackOpt.Binding.buttonName..":LeftButton"
		ItemRack.ClearBindingAction(action,persist~=false)
	end
	if ItemRackOpt.prevFrame==ItemRackOptSubFrame6 then
		ItemRackOpt.prevFrame = nil
	end
end

function ItemRackOpt.ReconcileSetBindings()
	local buttonName,key
	for i in pairs(ItemRackUser.Sets) do
		ItemRackUser.Sets[i].key = nil
		buttonName = ItemRack.GetSetBindingButtonName(i)
		key = GetBindingKey("CLICK "..buttonName..":LeftButton")
		if key and key~="" then
			ItemRackUser.Sets[i].key = key
		end
	end
	ItemRack.SetSetBindings()
end

--[[ Slot bindings ]]

function ItemRackOpt.SlotBindFrameOnShow()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame6","add")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","remove")
	ItemRackOpt.HideCurrentSubFrame(6)
	ItemRackOpt.StartMarquee()
end

function ItemRackOpt.SlotBindFrameOnHide()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame6","remove")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","add")
	if not ItemRackOptBindFrame:IsVisible() then
		ItemRackOpt.ShowPrevSubFrame()
	end
	ItemRackOpt.StopMarquee()
end

function ItemRackOpt.StartMarquee()
	ItemRackOpt.SaveInv()
	for i=0,19 do
		ItemRackOpt.Inv[i].selected = nil
	end
	ItemRackOptToggleInvAll:Hide()
	ItemRackOpt.UpdateInv()
	if not ItemRack.TimerPool or not ItemRack.TimerPool["SlotMarquee"] then
		ItemRack.CreateTimer("SlotMarquee",ItemRackOpt.SlotMarquee,.1,1)
	end
	ItemRack.StartTimer("SlotMarquee")
end

function ItemRackOpt.StopMarquee()
	ItemRack.StopTimer("SlotMarquee")
	_G["ItemRackOptInv"..ItemRackOpt.slotOrder[ItemRackOpt.currentMarquee+1]]:UnlockHighlight()
	ItemRackOpt.RestoreInv()
	if not ItemRackOptSubFrame7:IsVisible() then
		ItemRackOptToggleInvAll:Show()
	end
end

function ItemRackOpt.SlotMarquee()
	_G["ItemRackOptInv"..ItemRackOpt.slotOrder[ItemRackOpt.currentMarquee+1]]:UnlockHighlight()
	ItemRackOpt.currentMarquee = mod(ItemRackOpt.currentMarquee+1,#(ItemRackOpt.slotOrder))
	_G["ItemRackOptInv"..ItemRackOpt.slotOrder[ItemRackOpt.currentMarquee+1]]:LockHighlight()
end

function ItemRackOpt.BindSlot(slot)
	ItemRackOpt.Binding = { type="Slot", name=ItemRack.SlotInfo[slot].real, buttonName="ItemRackButton"..slot }
	ItemRackOpt.Binding.button = _G[ItemRackOpt.Binding.buttonName]
	ItemRackOptBindFrame:Show()	
end

--[[ Auto queues ]]

function ItemRackOpt.QueuesFrameOnShow()
	ItemRackOpt.StartMarquee()
end

function ItemRackOpt.QueuesFrameOnHide()
	ItemRackOpt.StopMarquee()
end

--[[ Master / Mirrored Set Queues ]]

function ItemRackOpt.GetQueueSlotSyncTarget(slot, setname)
	if ItemRackUser.EnablePerSetQueues ~= "ON" or type(slot) ~= "number" then return nil end
	local setName = setname or ItemRackOpt.QueueEditingSet or ItemRackUser.CurrentSet
	local set = setName and ItemRackUser.Sets and ItemRackUser.Sets[setName]
	if set and set.QueueSync and set.QueueSync[slot] then
		local master = set.QueueSync[slot]
		if master ~= setName and ItemRackUser.Sets and ItemRackUser.Sets[master] then
			return master
		end
	end
	return nil
end

function ItemRackOpt.IsQueueSlotSynced(slot, setname)
	return ItemRackOpt.GetQueueSlotSyncTarget(slot, setname) ~= nil
end

function ItemRackOpt.BuildQueueSyncSetList()
	local sets = {}
	local currentEditing = ItemRackOpt.QueueEditingSet
	for name, set in pairs(ItemRackUser.Sets or {}) do
		if name and set and name ~= currentEditing and not string.match(name, "^~") then
			table.insert(sets, name)
		end
	end
	table.sort(sets)
	return sets
end

function ItemRackOpt.SetQueueSlotSync(slot, editingSet, masterSet)
	if ItemRack.QueueSchemaUnsupported then return end
	if not slot or not editingSet or not ItemRackUser.Sets[editingSet] then return end
	if not masterSet or not ItemRackUser.Sets[masterSet] or masterSet == editingSet then return end
	local set = ItemRackUser.Sets[editingSet]
	local wasSynced = set.QueueSync and set.QueueSync[slot] ~= nil
	set.QueueSync = set.QueueSync or {}
	set.QueueSync[slot] = masterSet
	if not wasSynced and type(set.QueueSyncInitialized)=="table" then set.QueueSyncInitialized[slot] = nil end
	ItemRack.QueuePolicy.InitializeMirroredStates(ItemRackUser)
	ItemRackOpt.SetupQueue(slot)
end

function ItemRackOpt.ClearQueueSlotSync(slot, editingSet)
	if not slot or not editingSet or not ItemRackUser.Sets[editingSet] then return end
	ItemRack.QueuePolicy.DetachSetSlot(ItemRackUser,editingSet,slot)
	ItemRackOpt.SetupQueue(slot)
end

function ItemRackOpt.QueueSyncCheckOnClick(self)
	local slot = ItemRackOpt.SelectedSlot
	local editingSet = ItemRackOpt.QueueEditingSet
	if not slot or not editingSet or not ItemRackUser.Sets[editingSet] then return end
	if self:GetChecked() then
		local set = ItemRackUser.Sets[editingSet]
		local targetMaster = set.QueueSync and set.QueueSync[slot]
		if not targetMaster or not ItemRackUser.Sets[targetMaster] or targetMaster == editingSet then
			local sets = ItemRackOpt.BuildQueueSyncSetList()
			targetMaster = sets[1]
		end
		if targetMaster then
			ItemRackOpt.SetQueueSlotSync(slot, editingSet, targetMaster)
		else
			self:SetChecked(false)
			ItemRack.Print("No other equipment sets available to mirror.")
		end
	else
		ItemRackOpt.ClearQueueSlotSync(slot, editingSet)
	end
end

function ItemRackOpt.UpdateQueueSyncControls(slot)
	if not ItemRackOpt.QueueSyncCheck then return end
	local editingSet = ItemRackOpt.QueueEditingSet
	local isPerSet = ItemRackUser.EnablePerSetQueues == "ON" and editingSet and ItemRackUser.Sets[editingSet]
	if not isPerSet then
		ItemRackOpt.QueueSyncCheck:Hide()
		ItemRackOpt.QueueSyncLabel:Hide()
		ItemRackOpt.QueueSyncDrop:Hide()
		if ItemRackOptQueueSyncPicker then ItemRackOptQueueSyncPicker:Hide() end
		return
	end

	ItemRackOpt.QueueSyncCheck:Show()
	ItemRackOpt.QueueSyncLabel:Show()
	ItemRackOpt.QueueSyncDrop:Show()

	local master = ItemRackOpt.GetQueueSlotSyncTarget(slot, editingSet)
	local dropText = _G["ItemRackOptQueueSyncDropText"]
	if master then
		ItemRackOpt.QueueSyncCheck:SetChecked(true)
		if dropText then
			dropText:SetText(master)
			if dropText.SetTextColor then dropText:SetTextColor(1, 1, 1) end
		end
	else
		ItemRackOpt.QueueSyncCheck:SetChecked(false)
		if dropText then
			dropText:SetText("Select set...")
			if dropText.SetTextColor then dropText:SetTextColor(0.6, 0.6, 0.6) end
		end
	end
end

function ItemRackOpt.ToggleQueueSyncPicker()
	local pick = ItemRackOptQueueSyncPicker
	local drop = ItemRackOptQueueSyncDrop
	if not drop or not drop:IsVisible() then return end
	if pick and (pick.IsShown and pick:IsShown() or pick.IsVisible and pick:IsVisible()) then
		pick:Hide()
		return
	end

	local sets = ItemRackOpt.BuildQueueSyncSetList()
	if #sets == 0 then
		ItemRack.Print("No other equipment sets available to mirror.")
		return
	end

	if not pick then
		pick = CreateFrame("Frame","ItemRackOptQueueSyncPicker",drop,BackdropTemplateMixin and "BackdropTemplate" or nil)
		pick:SetFrameStrata("DIALOG")
		if pick.SetClampedToScreen then pick:SetClampedToScreen(true) end
		pick:SetPoint("TOPLEFT",drop,"BOTTOMLEFT",-6,-2)
		pick:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
		pick:SetBackdropColor(.08,.08,.08,.98)
		pick.buttons = {}
		ItemRackOptQueueSyncPicker = pick
	end

	local maxVisible = 8
	local numVisible = math.min(#sets, maxVisible)
	local rowHeight = 20
	local pickerWidth = ((drop.GetWidth and drop:GetWidth()) or 152) + 16
	pick:SetSize(pickerWidth, 12 + numVisible * rowHeight)
	pick.sets = sets
	pick.offset = pick.offset or 0
	if pick.offset > math.max(0, #sets - maxVisible) then
		pick.offset = math.max(0, #sets - maxVisible)
	end

	if #sets > maxVisible then
		if not pick.slider then
			local slider = CreateFrame("Slider", nil, pick)
			slider:SetOrientation("VERTICAL")
			slider:SetSize(12, numVisible * rowHeight - 8)
			slider:SetPoint("TOPRIGHT", pick, "TOPRIGHT", -6, -10)
			slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
			local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
			if thumb and thumb.SetSize then thumb:SetSize(14, 18) end
			local track = slider:CreateTexture(nil, "BACKGROUND")
			track:SetAllPoints()
			track:SetTexture("Interface\\Buttons\\WHITE8X8")
			track:SetVertexColor(.15, .15, .15, 0.8)
			slider:SetScript("OnValueChanged", function(self, val)
				local newOffset = math.floor(val + 0.5)
				if newOffset ~= pick.offset then
					pick.offset = newOffset
					ItemRackOpt.UpdateQueueSyncPickerRows()
				end
			end)
			pick.slider = slider
			pick:EnableMouseWheel(true)
			pick:SetScript("OnMouseWheel", function(self, delta)
				local minVal, maxVal = self.slider:GetMinMaxValues()
				local curVal = self.slider:GetValue()
				self.slider:SetValue(math.max(minVal, math.min(maxVal, curVal - delta)))
			end)
		else
			pick.slider:SetSize(12, numVisible * rowHeight - 8)
		end
		pick.slider:SetMinMaxValues(0, #sets - maxVisible)
		pick.slider:SetValueStep(1)
		pick.slider:SetValue(pick.offset)
		pick.slider:Show()
	elseif pick.slider then
		pick.slider:Hide()
		pick.offset = 0
	end

	ItemRackOpt.UpdateQueueSyncPickerRows()
	pick:Show()
end

function ItemRackOpt.UpdateQueueSyncPickerRows()
	local pick = ItemRackOptQueueSyncPicker
	local drop = ItemRackOptQueueSyncDrop
	if not pick or not pick.sets or not drop then return end
	local sets = pick.sets
	local maxVisible = 8
	local numVisible = math.min(#sets, maxVisible)
	local rowHeight = 20
	local pickerWidth = ((drop.GetWidth and drop:GetWidth()) or 152) + 16
	local hasSlider = #sets > maxVisible
	local btnWidth = hasSlider and (pickerWidth - 26) or (pickerWidth - 12)
	local offset = pick.offset or 0

	for i = 1, maxVisible do
		local idx = offset + i
		local btn = pick.buttons[i]
		if not btn then
			btn = CreateFrame("Button", "ItemRackOptQueueSyncPickerBtn" .. i, pick, "ItemRackOptEventEditPickTypeTemplate")
			btn:SetHeight(rowHeight)
			btn.icon = btn:CreateTexture(nil, "ARTWORK")
			if btn.icon and btn.icon.SetSize then btn.icon:SetSize(16, 16) end
			if btn.icon and btn.icon.SetPoint then btn.icon:SetPoint("LEFT", btn, "LEFT", 4, 0) end
			btn:SetPoint("TOPLEFT", pick, "TOPLEFT", 6, -6 - (i - 1) * rowHeight)
			btn:EnableMouseWheel(true)
			btn:SetScript("OnMouseWheel", function(self, delta)
				if pick.slider and pick.slider:IsShown() then
					local minVal, maxVal = pick.slider:GetMinMaxValues()
					local curVal = pick.slider:GetValue()
					pick.slider:SetValue(math.max(minVal, math.min(maxVal, curVal - delta)))
				end
			end)
			pick.buttons[i] = btn
		end
		btn:SetWidth(btnWidth)

		if idx <= #sets then
			local name = sets[idx]
			local set = ItemRackUser.Sets[name]
			local iconTexture = set and ItemRackOpt.NormalizeSetIcon(set.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
			if btn.icon and btn.icon.SetTexture then btn.icon:SetTexture(iconTexture) end
			btn:SetText("   " .. name)
			btn:SetScript("OnClick", function()
				pick:Hide()
				ItemRackOpt.SetQueueSlotSync(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet, name)
			end)
			btn:Show()
		else
			btn:Hide()
		end
	end
	for i = maxVisible + 1, #pick.buttons do
		pick.buttons[i]:Hide()
	end
end

function ItemRackOpt.BuildQueueSetList()
	local sets = {}
	for name in pairs(ItemRackUser.Sets or {}) do
		if name and not string.match(name, "^~") then
			table.insert(sets, name)
		end
	end
	table.sort(sets)
	return sets
end

function ItemRackOpt.ToggleQueueSetPicker()
	local drop = ItemRackOptQueueSetInfo
	if not drop or not drop:IsVisible() then return end
	if ItemRackUser.EnablePerSetQueues ~= "ON" then return end

	local pick = ItemRackOptQueueSetPicker
	if pick and pick:IsShown() then
		pick:Hide()
		return
	end

	local sets = ItemRackOpt.BuildQueueSetList()
	if #sets == 0 then
		ItemRack.Print("No equipment sets found.")
		return
	end

	if not pick then
		pick = CreateFrame("Frame", "ItemRackOptQueueSetPicker", ItemRackOptSubFrame7, BackdropTemplateMixin and "BackdropTemplate" or nil)
		pick:SetFrameStrata("DIALOG")
		if pick.SetClampedToScreen then pick:SetClampedToScreen(true) end
		pick:SetPoint("BOTTOMLEFT", drop, "TOPLEFT", 0, 4)
		pick:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 }
		})
		pick:SetBackdropColor(.08, .08, .08, .98)
		pick.buttons = {}
		ItemRackOptQueueSetPicker = pick
	end

	local maxVisible = 8
	local numVisible = math.min(#sets, maxVisible)
	local rowHeight = 20
	local pickerWidth = 196
	pick:SetSize(pickerWidth, 12 + numVisible * rowHeight)
	pick.sets = sets
	pick.offset = pick.offset or 0
	if pick.offset > math.max(0, #sets - maxVisible) then
		pick.offset = math.max(0, #sets - maxVisible)
	end

	if #sets > maxVisible then
		if not pick.slider then
			local slider = CreateFrame("Slider", nil, pick)
			slider:SetOrientation("VERTICAL")
			slider:SetSize(12, numVisible * rowHeight - 8)
			slider:SetPoint("TOPRIGHT", pick, "TOPRIGHT", -8, -10)
			slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
			local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
			if thumb and thumb.SetSize then thumb:SetSize(14, 18) end
			local track = slider:CreateTexture(nil, "BACKGROUND")
			track:SetAllPoints()
			track:SetTexture("Interface\\Buttons\\WHITE8X8")
			track:SetVertexColor(.15, .15, .15, 0.8)
			slider:SetScript("OnValueChanged", function(self, val)
				local newOffset = math.floor(val + 0.5)
				if newOffset ~= pick.offset then
					pick.offset = newOffset
					ItemRackOpt.UpdateQueueSetPickerRows()
				end
			end)
			pick.slider = slider
			pick:EnableMouseWheel(true)
			pick:SetScript("OnMouseWheel", function(self, delta)
				local minVal, maxVal = self.slider:GetMinMaxValues()
				local curVal = self.slider:GetValue()
				self.slider:SetValue(math.max(minVal, math.min(maxVal, curVal - delta)))
			end)
		else
			pick.slider:SetSize(12, numVisible * rowHeight - 8)
		end
		pick.slider:SetMinMaxValues(0, #sets - maxVisible)
		pick.slider:SetValueStep(1)
		pick.slider:SetValue(pick.offset)
		pick.slider:Show()
	elseif pick.slider then
		pick.slider:Hide()
		pick.offset = 0
	end

	ItemRackOpt.UpdateQueueSetPickerRows()
	pick:Show()
end

function ItemRackOpt.UpdateQueueSetPickerRows()
	local pick = ItemRackOptQueueSetPicker
	if not pick or not pick.sets then return end
	local sets = pick.sets
	local maxVisible = 8
	local rowHeight = 20
	local pickerWidth = 196
	local hasSlider = #sets > maxVisible
	local btnWidth = hasSlider and (pickerWidth - 28) or (pickerWidth - 12)
	local offset = pick.offset or 0
	local currentEditing = ItemRackOpt.QueueEditingSet or (ItemRackOptSetsName and ItemRackOptSetsName.GetText and ItemRackOptSetsName:GetText())

	for i = 1, maxVisible do
		local idx = offset + i
		local btn = pick.buttons[i]
		if not btn then
			btn = CreateFrame("Button", "ItemRackOptQueueSetPickerBtn" .. i, pick, "ItemRackOptEventEditPickTypeTemplate")
			btn:SetSize(btnWidth, rowHeight)
			btn.icon = btn:CreateTexture(nil, "ARTWORK")
			if btn.icon and btn.icon.SetSize then btn.icon:SetSize(16, 16) end
			if btn.icon and btn.icon.SetPoint then btn.icon:SetPoint("LEFT", btn, "LEFT", 4, 0) end
			btn:SetPoint("TOPLEFT", pick, "TOPLEFT", 6, -6 - (i - 1) * rowHeight)
			btn:EnableMouseWheel(true)
			btn:SetScript("OnMouseWheel", function(self, delta)
				if pick.slider and pick.slider:IsShown() then
					local minVal, maxVal = pick.slider:GetMinMaxValues()
					local curVal = pick.slider:GetValue()
					pick.slider:SetValue(math.max(minVal, math.min(maxVal, curVal - delta)))
				end
			end)
			pick.buttons[i] = btn
		else
			btn:SetSize(btnWidth, rowHeight)
		end

		if idx <= #sets then
			local name = sets[idx]
			local set = ItemRackUser.Sets[name]
			local iconTexture = set and ItemRackOpt.NormalizeSetIcon(set.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
			if btn.icon and btn.icon.SetTexture then btn.icon:SetTexture(iconTexture) end
			btn:SetText("   " .. name)
			local fs = btn.GetFontString and btn:GetFontString()
			if name == currentEditing then
				if fs and fs.SetTextColor then fs:SetTextColor(1, 0.82, 0, 1) elseif btn.SetTextColor then btn:SetTextColor(1, 0.82, 0, 1) end
			else
				if fs and fs.SetTextColor then fs:SetTextColor(1, 1, 1, 1) elseif btn.SetTextColor then btn:SetTextColor(1, 1, 1, 1) end
			end
			btn:SetScript("OnClick", function()
				pick:Hide()
				ItemRackOpt.ChangeEditingSet(name)
			end)
			btn:Show()
		else
			btn:Hide()
		end
	end
	for i = maxVisible + 1, #pick.buttons do
		pick.buttons[i]:Hide()
	end
end

function ItemRackOpt.QueueSetInfoOnClick(self, button)
	if ItemRackUser.EnablePerSetQueues == "ON" then
		ItemRackOpt.ToggleQueueSetPicker()
	end
end

function ItemRackOpt.QueueSetInfoOnEnter(self)
	if ItemRackUser.EnablePerSetQueues == "ON" then
		local editingSet = ItemRackOpt.QueueEditingSet or (ItemRackOptSetsName and ItemRackOptSetsName:GetText()) or ItemRackUser.CurrentSet
		ItemRack.OnTooltip(self, "Active Queue Set: " .. tostring(editingSet or "None"), "Click to choose a different set to view or configure its auto queue.")
	else
		ItemRack.OnTooltip(self, "Global Queues", "Per-set queues are disabled. All sets share the global queue. Enable 'Use per-set queues' in Config to configure separate queues per set.")
	end
end

-- Keep editing controls outside the list and its scope footer. Reuse the XML
-- controls so their existing callbacks still edit the same selected entry.
-- Raised in line with the main options window (height 348, y offset 21 relative to SubFrame7).
function ItemRackOpt.LayoutQueueControls()
	if ItemRackOpt.QueueControls then return end
	local panel = CreateFrame("Frame",nil,ItemRackOptSubFrame7,BackdropTemplateMixin and "BackdropTemplate" or nil)
	panel:SetSize(176,348)
	panel:SetPoint("TOPLEFT",ItemRackOptSubFrame7,"TOPRIGHT",12,21)
	panel:SetBackdrop({bgFile="Interface\\ChatFrame\\ChatFrameBackground",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
	panel:SetBackdropColor(.08,.08,.08,.95)
	ItemRackOpt.QueueControls = panel
	local function place(frame,parent,x,y)
		frame:SetParent(parent)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
	end
	place(ItemRackOptQueueEnable,panel,8,-8)
	local moves = {ItemRackOptSortMoveTop,ItemRackOptSortMoveUp,ItemRackOptSortMoveDown,ItemRackOptSortMoveBottom}
	for i,button in ipairs(moves) do place(button,panel,10+(i-1)*38,-40) end
	place(ItemRackOptSortMoveDelete,panel,10,-74)
	local addStop = CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
	addStop:SetSize(156,22); addStop:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-112)
	addStop:SetText("Add stop marker")
	addStop:SetScript("OnClick",ItemRackOpt.AddQueueStopMarker)
	addStop:SetScript("OnEnter",function(self)
		ItemRack.OnTooltip(self,"Add stop marker","Add 'stop queue here' to the end of this queue, then use the arrows to move it. Only one stop marker is needed.")
	end)
	addStop:SetScript("OnLeave",ItemRack.ClearTooltip)
	ItemRackOpt.QueueStopButton = addStop
	place(ItemRackOptItemStatsFrame,panel,10,-140)
	ItemRackOptItemStatsFrame:SetSize(156,126)
	place(ItemRackOptItemStatsDelay,ItemRackOptItemStatsFrame,52,-4)
	place(ItemRackOptItemStatsPriority,ItemRackOptItemStatsFrame,0,-28)
	place(ItemRackOptItemStatsKeepEquipped,ItemRackOptItemStatsFrame,0,-52)
	place(ItemRackOptItemStatsSwapOnUse,ItemRackOptItemStatsFrame,0,-76)
	place(ItemRackOptItemStatsSwapInEnable,ItemRackOptItemStatsFrame,0,-100)
	place(ItemRackOptItemStatsSwapInDelay,ItemRackOptItemStatsFrame,76,-102)

	local syncCheck = CreateFrame("CheckButton","ItemRackOptQueueSyncCheck",panel,"ItemRackOptSimpleCheckButton")
	syncCheck:SetSize(20,20)
	syncCheck:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-272)
	syncCheck:SetScript("OnClick",ItemRackOpt.QueueSyncCheckOnClick)
	syncCheck:SetScript("OnEnter",function(self)
		ItemRack.OnTooltip(self,"Sync Queue With Set","Requires Use per-set queues. Mirror this slot's item order and item settings from another set. Copy its current Auto Queue ON/OFF once when first linked; afterward save ON/OFF independently for the set you are editing. Changing the master while linked preserves your choice.")
	end)
	syncCheck:SetScript("OnLeave",ItemRack.ClearTooltip)
	ItemRackOpt.QueueSyncCheck = syncCheck

	local syncLabel = panel:CreateFontString("ItemRackOptQueueSyncLabel","ARTWORK","GameFontHighlightSmall")
	syncLabel:SetPoint("LEFT",syncCheck,"RIGHT",4,0)
	syncLabel:SetText("Sync with set")
	ItemRackOpt.QueueSyncLabel = syncLabel

	local syncDrop = CreateFrame("Button","ItemRackOptQueueSyncDrop",panel,"ItemRackOptCompactDropDownTemplate")
	syncDrop:SetPoint("TOPLEFT",panel,"TOPLEFT",12,-298)
	syncDrop:SetSize(152,22)
	syncDrop:SetScript("OnClick",ItemRackOpt.ToggleQueueSyncPicker)
	syncDrop:SetScript("OnEnter",function(self)
		ItemRack.OnTooltip(self,"Master Queue Set","Choose the equipment set whose cooldown queue will be mirrored for this slot.")
	end)
	syncDrop:SetScript("OnLeave",ItemRack.ClearTooltip)
	local dropBtn = _G["ItemRackOptQueueSyncDropButton"]
	if dropBtn then
		dropBtn:SetScript("OnClick",ItemRackOpt.ToggleQueueSyncPicker)
	end
	local dropText = _G["ItemRackOptQueueSyncDropText"] or syncDrop:CreateFontString("ItemRackOptQueueSyncDropText","ARTWORK","GameFontHighlightSmall")
	if dropText and dropText.SetWidth then
		dropText:SetWidth(126)
	end
	ItemRackOpt.QueueSyncDrop = syncDrop

	ItemRackOptQueueListFrame:ClearAllPoints()
	ItemRackOptQueueListFrame:SetSize(260,256)
	ItemRackOptQueueListFrame:SetPoint("TOPLEFT",ItemRackOptSubFrame7,"TOPLEFT",8,-36)
	for i=1,10 do _G["ItemRackOptSortList"..i]:SetWidth(224) end
end

function ItemRackOpt.SlotQueueFrameOnShow()
	ItemRackOpt.LayoutQueueControls()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame7","add")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","remove")
	ItemRackOpt.HideCurrentSubFrame(7)
	for i=0,19 do
		_G["ItemRackOptInv"..i]:Hide()
	end
	ItemRackOptToggleInvAll:Hide()
end

function ItemRackOpt.SlotQueueFrameOnHide()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame7","remove")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","add")
	ItemRackOpt.ShowPrevSubFrame()
	for i=0,19 do
		_G["ItemRackOptInv"..i]:Show()
	end
	ItemRackOptToggleInvAll:Show()
	if ItemRackOptQueueSetPicker then ItemRackOptQueueSetPicker:Hide() end
	if ItemRackOptQueueSyncPicker then ItemRackOptQueueSyncPicker:Hide() end
	ItemRack.UpdateCombatQueue()
end

function ItemRackOpt.SetupQueue(id, targetSetName)
	ItemRackOpt.LayoutQueueControls()
	-- Always ensure the global queue table exists for this slot
	if not ItemRackUser.Queues[id] then
		ItemRackUser.Queues[id] = {}
	end
	
	-- Determine the set being edited in the options UI. Explicit targets
	-- (such as quick-access Alt-clicks during an active event set) must win
	-- over a stale name left in ItemRackOptSetsName from an earlier tab view.
	local uiSetName = ItemRackOptSetsName and ItemRackOptSetsName:GetText()
	local explicitSetName = (targetSetName and targetSetName ~= "" and ItemRackUser.Sets[targetSetName]) and targetSetName or nil
	local currentSetName = ItemRackUser and ItemRackUser.CurrentSet
	local editingSet = explicitSetName
		or ((uiSetName and uiSetName ~= "" and ItemRackUser.Sets[uiSetName]) and uiSetName)
		or ((currentSetName and ItemRackUser.Sets[currentSetName]) and currentSetName)
		or currentSetName
	if explicitSetName then
		if ItemRackOptSetsName and ItemRackOptSetsName.SetText
		and not (ItemRackOptSubFrame2 and ItemRackOptSubFrame2:IsVisible() and ItemRackOpt.HasUnsavedSetChanges and ItemRackOpt.HasUnsavedSetChanges()) then
			ItemRackOptSetsName:SetText(explicitSetName)
		end
		ItemRackOpt.SelectedSet = explicitSetName
	end
	
	-- If per-set queues are on, only initialize the currently edited set's queue (not all sets)
	if ItemRackUser.EnablePerSetQueues == "ON" then
		local currentSet = editingSet and ItemRackUser.Sets[editingSet]
		if currentSet then
			if not currentSet.Queues then
				currentSet.Queues = {}
			end
			if not currentSet.Queues[id] then
				currentSet.Queues[id] = {}
			end
		end
	end
	
	ItemRackOpt.SelectedSlot = id
	ItemRackOpt.SortSelected = nil
	ItemRackOpt.QueueEditingSet = editingSet
	ItemRackOptSlotQueueName:SetText(ItemRack.SlotInfo[id].real)
	ItemRackOpt.PopulateSortList(id)
	ItemRackOpt.ValidateSortButtons()
	if ItemRackOpt.UpdateQueueSyncControls then ItemRackOpt.UpdateQueueSyncControls(id) end
	
	-- Populate set info at the bottom of the queue frame
	if ItemRackUser.EnablePerSetQueues == "ON" and editingSet and ItemRackUser.Sets[editingSet] then
		local set = ItemRackUser.Sets[editingSet]
		ItemRackOptQueueSetIcon:SetTexture(ItemRackOpt.NormalizeSetIcon(set.icon))
		ItemRackOptQueueSetName:SetText(editingSet)
		if ItemRackOptQueueSetArrow then ItemRackOptQueueSetArrow:Show() end
		ItemRackOptQueueSetInfo:Show()
	elseif ItemRackUser.EnablePerSetQueues == "ON" then
		ItemRackOptQueueSetIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		ItemRackOptQueueSetName:SetText("No Set Selected")
		if ItemRackOptQueueSetArrow then ItemRackOptQueueSetArrow:Show() end
		ItemRackOptQueueSetInfo:Show()
	else
		ItemRackOptQueueSetIcon:SetTexture("Interface\\AddOns\\ItemRack\\ItemRackGear")
		ItemRackOptQueueSetName:SetText("Global Queues")
		if ItemRackOptQueueSetArrow then ItemRackOptQueueSetArrow:Hide() end
		ItemRackOptQueueSetInfo:Show()
	end
	
	ItemRackOptSubFrame7:Show()
end

function ItemRackOpt.PopulateSortList(slot)
	local sortList = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[slot]
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(slot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(slot, ItemRackOpt.QueueEditingSet))
	
	-- First, clean up any existing duplicates in the saved queue
	-- (scan backwards to safely remove while iterating)
	if sortList and not isSynced then
		local seen = {}
		local stopMarkerSeen = false
		local i = 1
		while i <= #sortList do
			local entry = sortList[i]
			if entry.id == 0 then
				-- The "stop queue here" marker
				if stopMarkerSeen then
					-- Duplicate stop marker, remove it
					table.remove(sortList, i)
				else
					stopMarkerSeen = true
					i = i + 1
				end
			else
				local duplicateKey
				if ItemRack.IsBareItemID(entry.id) then
					duplicateKey = "base:"..tostring(ItemRack.GetIRString(entry.id,true))
				else
					local itemFields = tostring(entry.id):match(ItemRack.iSPatternItemFieldsFromIR) or tostring(entry.id)
					duplicateKey = "exact:"..ItemRack.NormalizeItemFields(itemFields)..":"..tostring(ItemRack.GetRuneID(entry.id) or "")
				end
				if seen[duplicateKey] then
					-- Duplicate item found, remove it
					table.remove(sortList, i)
				else
					seen[duplicateKey] = true
					i = i + 1
				end
			end
		end
	end
	
	if not isSynced then
		ItemRack.DockWindows("TOPLEFT",ItemRackOptInv1,"TOPRIGHT")
		ItemRack.BuildMenu(slot,1) -- make a dummy menu to fetch all wearable items for that slot
		ItemRackMenuFrame:Hide()
		for i=1,#(ItemRack.Menu) do
			ItemRackOpt.AddToSortList(sortList,ItemRack.Menu[i]) -- insert new items from menu (in bags/inventory)
		end
	end
	ItemRackOptSortListScrollFrameScrollBar:SetValue(0)
	ItemRackOpt.SortListScrollFrameUpdate()
end

-- Exact carried availability, without fallback to a different enchant/rune or
-- a stale bank-cache location. Missing entries remain saved for future use.
function ItemRackOpt.GetQueueItemLocation(id)
	for slot=0,19 do
		local current = ItemRack.GetID(slot)
		if ItemRack.MatchesStoredItemFields(id,current)
		or (ItemRack.IsBareItemID(id) and ItemRack.SameID(id,current)) then return "carried" end
	end
	local getSlots = C_Container and C_Container.GetContainerNumSlots
	if type(getSlots) ~= "function" then getSlots = GetContainerNumSlots end
	if type(getSlots) ~= "function" then return "unknown" end
	for bag=0,4 do
		for slot=1,(getSlots(bag) or 0) do
			local current = ItemRack.GetID(bag,slot)
			if ItemRack.MatchesStoredItemFields(id,current)
			or (ItemRack.IsBareItemID(id) and ItemRack.SameID(id,current)) then return "carried" end
		end
	end
	if ItemRack.BankOpen then
		for _,bag in pairs(ItemRack.BankSlots or {}) do
			for slot=1,(getSlots(bag) or 0) do
				local current = ItemRack.GetID(bag,slot)
				if ItemRack.MatchesStoredItemFields(id,current)
				or (ItemRack.IsBareItemID(id) and ItemRack.SameID(id,current)) then return "bank" end
			end
		end
	end
	return "missing"
end

function ItemRackOpt.IsQueueItemCarried(id)
	return ItemRackOpt.GetQueueItemLocation(id) == "carried"
end

function ItemRackOpt.RefreshQueueIconPage(skipCatalog)
	if ItemRackOptSubFrame7 and ItemRackOptSubFrame7:IsVisible() then
		ItemRackOpt.SortListScrollFrameUpdate()
		local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
		ItemRackOpt.UpdateQueueIconButton(list and list[ItemRackOpt.SortSelected or 0])
		local picker = ItemRackOpt.QueueIconPicker
		if picker and picker.context and not skipCatalog then
			picker.catalog = ItemRackOpt.BuildQueueIconCatalog()
			ItemRackOpt.FilterQueueIcons()
		end
	end
end

function ItemRackOpt.UpdateQueueIconButton(entry)
	local button = ItemRackOpt.QueueIconButton
	if not button then
		button = CreateFrame("Button",nil,ItemRackOpt.QueueControls or ItemRackOptSubFrame7)
		button:SetSize(32,32)
		button:SetPoint("TOPLEFT",ItemRackOptSortMoveDelete,"TOPRIGHT",14,0)
		button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
		button:SetScript("OnClick",ItemRackOpt.OpenQueueIconPicker)
		button:SetScript("OnEnter",function(self)
			ItemRack.OnTooltip(self,"Change item icon","Select a queue item, then choose its display icon. Reset is inside the picker.")
		end)
		button:SetScript("OnLeave",ItemRack.ClearTooltip)
		local label = button:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
		label:SetPoint("LEFT",button,"RIGHT",6,0)
		label:SetText("Icon")
		ItemRackOpt.QueueIconButton = button
		ItemRackOptSubFrame7:HookScript("OnHide",function()
			if ItemRackOpt.QueueIconPicker then ItemRackOpt.QueueIconPicker:Hide() end
		end)
	end
	local picker = ItemRackOpt.QueueIconPicker
	if picker and picker.context and picker.context.entry ~= entry then picker:Hide() end
	if entry and entry.id ~= 0 then
		local _,original = ItemRack.GetInfoByID(entry.id)
		button:SetNormalTexture(ItemRackOpt.NormalizeSetIcon(entry.customIcon or original))
		button:Enable()
		button:SetAlpha(1)
	else
		button:SetNormalTexture(ItemRackOpt.FallbackSetIcon)
		button:Disable()
		button:SetAlpha(.4)
	end
end

function ItemRackOpt.ApplyQueueItemIcon(icon)
	local picker = ItemRackOpt.QueueIconPicker
	local context = picker and picker.context
	if not context or not ItemRackOptSubFrame7:IsVisible()
		or context.perSet ~= ItemRackUser.EnablePerSetQueues
		or context.setname ~= ItemRackOpt.QueueEditingSet
		or context.slot ~= ItemRackOpt.SelectedSlot
		or (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(context.slot, context.setname))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(context.slot, context.setname)) then return false end
	local list = ItemRack.GetQueues(context.setname)[context.slot]
	if list ~= context.list or list[ItemRackOpt.SortSelected or 0] ~= context.entry
		or context.entry.id == 0 or (icon ~= nil and not ItemRack.IsValidItemIcon(icon)) then return false end
	context.entry.customIcon = icon -- nil restores the original, without a cached texture.
	picker:Hide()
	ItemRackOpt.SortListScrollFrameUpdate()
	ItemRackOpt.ValidateSortButtons()
	ItemRack.RefreshCustomItemIcons()
	ItemRackMenuFrame:Hide()
	return true
end

function ItemRackOpt.QueueIconPickerUpdate(target)
	local picker = target or ItemRackOpt.QueueIconPicker
	if not picker or not picker.context then return end
	local offset = math.floor(picker.scroll:GetValue())*5
	local matched = false
	for i,button in ipairs(picker.buttons) do
		local choice = picker.filteredIcons and picker.filteredIcons[offset+i]
		if choice then
			button.iconValue = choice.icon
			button.iconLabel = choice.label
			_G[button:GetName().."Icon"]:SetTexture(button.iconValue)
			if not matched and picker.context.entry.customIcon == button.iconValue then
				button:LockHighlight(); matched = true
			else button:UnlockHighlight() end
			button:Show()
		else
			button.iconValue = nil; button.iconLabel = nil
			button:UnlockHighlight(); button:Hide()
		end
	end
end

function ItemRackOpt.GetSearchSpellIcon(query)
	if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
		local ok,info = pcall(C_Spell.GetSpellInfo,tonumber(query) or query)
		if ok and type(info) == "table" and type(info.name) == "string" and ItemRack.IsValidItemIcon(info.iconID) then
			return info.name,info.iconID
		end
	end
	if type(GetSpellInfo) == "function" then
		local ok,name,_,icon = pcall(GetSpellInfo,tonumber(query) or query)
		if ok then return name,icon end
	end
end

function ItemRackOpt.NormalizeIconSearch(text)
	return tostring(text or ""):lower():gsub("[%s_]","")
end

function ItemRackOpt.BuildQueueIconCatalog()
	local catalog,byIcon = {},{}
	local function add(icon,name,keepDuplicate)
		if not ItemRack.IsValidItemIcon(icon) then return end
		local key = tostring(icon):lower()
		local choice = byIcon[key]
		if not choice then
			local label = tostring(icon):match("([^\\/]+)$") or tostring(icon)
			choice = {icon=icon,label=label,search=ItemRackOpt.NormalizeIconSearch(label),names={}}
			byIcon[key] = choice
			table.insert(catalog,choice)
		elseif keepDuplicate then table.insert(catalog,choice) end
		if type(name) == "string" and name ~= "" and not choice.names[name] then
			if not next(choice.names) then choice.label=name
			elseif #choice.label+#name < 80 then choice.label=choice.label..", "..name end
			choice.names[name] = true
			choice.search = choice.search.."|"..ItemRackOpt.NormalizeIconSearch(name)
		end
	end
	for _,icon in ipairs(ItemRackOpt.Icons) do add(ItemRackOpt.ResolveIconTexture(icon,false),nil,true) end
	-- Read fresh private arrays: some clients expose macro textures only after
	-- Options loads, and numeric file IDs may be returned as strings.
	for _,apiName in ipairs({"GetMacroIcons","GetLooseMacroIcons","GetMacroItemIcons","GetLooseMacroItemIcons"}) do
		local api = _G[apiName]
		if type(api) == "function" then
			local icons = {}
			local ok,result = pcall(api,icons)
			if ok then
				if #icons == 0 and type(result) == "table" then
					if type(GetSpellorMacroIconInfo) == "function" then
						for i=1,#result do
							local resolved,icon = pcall(GetSpellorMacroIconInfo,i)
							if resolved then add(ItemRackOpt.ResolveIconTexture(icon,true)) end
						end
					else icons=result end
				end
				for _,icon in ipairs(icons) do add(ItemRackOpt.ResolveIconTexture(icon,true)) end
			end
		end
	end
	for i=0,19 do
		local id = ItemRackOpt.Inv[i] and ItemRackOpt.Inv[i].id
		if id and id ~= 0 then
			local name,icon = ItemRack.GetInfoByID(id)
			if byIcon[tostring(icon):lower()] then add(icon,name) end
		end
	end
	local function call(api,...)
		if type(api) ~= "function" then return end
		local ok,a,b,c,d = pcall(api,...)
		if ok then return a,b,c,d end
	end
	-- Localized spellbook names use the client's own API, without initializing
	-- Blizzard's shared macro icon provider. Both Classic and modern APIs are
	-- supported; see Blizzard_Deprecated/11_0_0_SpellBookAPITransitionGuide.lua.
	local modern = C_SpellBook and Enum and Enum.SpellBookSpellBank
		and Enum.SpellBookSpellBank.Player ~= nil
		and type(C_SpellBook.GetNumSpellBookSkillLines) == "function"
		and type(C_SpellBook.GetSpellBookSkillLineInfo) == "function"
		and type(C_SpellBook.GetSpellBookItemName) == "function"
		and type(C_SpellBook.GetSpellBookItemTexture) == "function"
	local count = modern and call(C_SpellBook.GetNumSpellBookSkillLines)
	if type(count) ~= "number" then modern=nil; count=call(GetNumSpellTabs) end
	if type(count) == "number" and count >= 0 and count <= 100 then
		for tab=1,count do
			local offset,total
			if modern then
				local info = call(C_SpellBook.GetSpellBookSkillLineInfo,tab)
				if type(info) == "table" then offset,total=info.itemIndexOffset,info.numSpellBookItems end
			else
				local _,_,start,length = call(GetSpellTabInfo,tab)
				offset,total=start,length
			end
			if type(offset) == "number" and type(total) == "number" and offset >= 0 and total >= 0 and offset+total <= 10000 then
				for index=offset+1,offset+total do
					if modern then
						local bank = Enum.SpellBookSpellBank.Player
						local icon = call(C_SpellBook.GetSpellBookItemTexture,index,bank)
						local name = call(C_SpellBook.GetSpellBookItemName,index,bank)
						add(icon,name)
					else
						-- New Classic wrappers use "player"; older clients use "spell".
						for _,bank in ipairs({BOOKTYPE_SPELL or "spell","player"}) do
							local name = call(GetSpellBookItemName or GetSpellName,index,bank)
							local icon = call(GetSpellBookItemTexture or GetSpellTexture,index,bank)
							if type(name) == "string" and ItemRack.IsValidItemIcon(icon) then add(icon,name); break end
						end
					end
				end
			end
		end
	end
	-- Include the matching client's player/profession artwork even when macro
	-- icon enumeration is missing or only supplies the character's own icons.
	local version = call(GetBuildInfo)
	local flavor = type(version) == "string" and (version:match("^2%.") and "tbc"
		or (version:match("^1%.60%.") or version:match("^1%.16%.")) and "forever"
		or version:match("^1%.1[345]%.") and "era")
	local clientIcons = ItemRackOpt.SpellIconClients and ItemRackOpt.SpellIconClients[flavor]
	for _,icon in ipairs(clientIcons or {}) do add(icon) end
	-- English game-data aliases make available spell artwork searchable even
	-- when it belongs to another class. Live localized names remain searchable.
	for _,choice in ipairs(catalog) do
		local aliases = ItemRackOpt.SpellIconNames and ItemRackOpt.SpellIconNames[tonumber(choice.icon)]
		for _,name in ipairs(aliases or {}) do add(choice.icon,name) end
	end
	return catalog
end

function ItemRackOpt.FilterQueueIcons(target)
	local picker = target or ItemRackOpt.QueueIconPicker
	if not picker or not picker.context then return end
	local query = picker.search:GetText() or ""
	local normalized = ItemRackOpt.NormalizeIconSearch(query)
	local filtered,seen = {},{}
	local function include(choice)
		local key = tostring(choice.icon):lower()
		if not seen[key] then table.insert(filtered,choice); seen[key]=true end
	end
	if normalized == "" then
		for _,choice in ipairs(picker.catalog) do table.insert(filtered,choice) end
	else
		local id = picker.setMode and tonumber(query:match("^%s*(%d+)%s*$") or "")
		if id and id > 0 and id <= 4294967295 then
			include({icon=id,label="Icon ID "..id})
		end
		if picker.setMode and not id and GetFileIDFromPath then
			local path = ItemRackOpt.ResolveIconTexture(query:match("^%s*(.-)%s*$"),true)
			local ok, fileID = pcall(GetFileIDFromPath,path)
			if ok and type(fileID) == "number" and fileID > 0 then
				include({icon=fileID,label=query.." ("..fileID..")"})
			end
		end
		for _,choice in ipairs(picker.catalog) do
			if choice.search:find(normalized,1,true) then
				local label = choice.label
				for name in pairs(choice.names) do
					if ItemRackOpt.NormalizeIconSearch(name):find(normalized,1,true)
						and (not ItemRackOpt.NormalizeIconSearch(label):find(normalized,1,true) or #name < #label) then label=name end
				end
				include({icon=choice.icon,label=label})
			end
		end
		local name,icon = ItemRackOpt.GetSearchSpellIcon(query:match("^%s*(.-)%s*$"))
		if type(name) == "string" and ItemRack.IsValidItemIcon(icon) then include({icon=icon,label=name}) end
	end
	picker.filteredIcons = filtered
	picker.empty:SetText(#filtered == 0 and "No matching icons" or "")
	picker.scroll:SetMinMaxValues(0,math.max(0,math.ceil(#filtered/5)-5))
	picker.scroll:SetValue(0)
	ItemRackOpt.QueueIconPickerUpdate(picker)
end

function ItemRackOpt.OpenQueueIconPicker(mode)
	local setMode = mode == "set"
	local list = not setMode and ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	local entry = list and list[ItemRackOpt.SortSelected or 0]
	if setMode then entry = {customIcon=ItemRackOpt.selectedIcon}
	elseif not entry or entry.id == 0 then return end
	local key = setMode and "SetIconPicker" or "QueueIconPicker"
	local picker = ItemRackOpt[key]
	if not picker then
		local parent = setMode and ItemRackOptSubFrame2 or ItemRackOptSubFrame7
		picker = CreateFrame("Frame",nil,parent,BackdropTemplateMixin and "BackdropTemplate" or nil)
		picker.setMode = setMode
		picker:SetSize(202,252)
		picker:SetPoint("TOPLEFT",setMode and parent or ItemRackOpt.QueueControls or parent,"TOPRIGHT",6,-20)
		if setMode then
			picker:SetClampedToScreen(true)
			parent:HookScript("OnHide",function() picker:Hide() end)
		end
		picker:SetFrameStrata("DIALOG")
		picker:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
		picker:SetBackdropColor(0,0,0,1)
		picker:SetScript("OnHide",function(self) self.context=nil; self.search:ClearFocus() end)
		local title = picker:CreateFontString(nil,"OVERLAY","GameFontNormal")
		title:SetPoint("TOPLEFT",12,-12); title:SetText(setMode and "Set icon: name or ID" or "Item icon")
		local close = CreateFrame("Button",nil,picker,"UIPanelCloseButton")
		close:SetPoint("TOPRIGHT",0,0)
		close:SetScript("OnClick",function() picker:Hide() end)
		local searchLabel = picker:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
		searchLabel:SetPoint("TOPLEFT",12,-36); searchLabel:SetText("Search")
		picker.search = CreateFrame("EditBox",nil,picker,"InputBoxTemplate")
		picker.search:SetSize(132,20); picker.search:SetPoint("TOPLEFT",58,-30)
		picker.search:SetAutoFocus(false); picker.search:SetMaxLetters(80)
		picker.search:SetScript("OnTextChanged",function() ItemRackOpt.FilterQueueIcons(picker) end)
		picker.search:SetScript("OnEscapePressed",function(self) self:ClearFocus(); picker:Hide() end)
		picker.search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
		picker.search:SetScript("OnEnter",function(self)
			ItemRack.OnTooltip(self,"Search icons","Search spell names from any class, item names, or icon texture names. You can also enter a full spell name or spell ID. Names from other classes also have English search aliases.")
		end)
		picker.search:SetScript("OnLeave",ItemRack.ClearTooltip)
		picker.empty = picker:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
		picker.empty:SetPoint("TOP",0,-116)
		local reset = CreateFrame("Button",nil,picker,"UIPanelButtonTemplate")
		reset:SetSize(170,24); reset:SetPoint("BOTTOM",0,12); reset:SetText("Reset to original")
		if setMode then
			reset:SetText("Cancel")
			reset:SetScript("OnClick",function() picker:Hide() end)
		else
			reset:SetScript("OnClick",function() ItemRackOpt.ApplyQueueItemIcon(nil) end)
		end
		picker.buttons = {}
		for i=1,25 do
			local button = CreateFrame("Button",(setMode and "ItemRackOptSearchIcon" or "ItemRackOptQueueIcon")..i,picker,"ItemRackOptIconTemplate")
			button:SetPoint("TOPLEFT",12+((i-1)%5)*28,-68-math.floor((i-1)/5)*28)
			button:SetScript("OnClick",function(self)
				if not self.iconValue or not picker.context then return end
				if not setMode then ItemRackOpt.ApplyQueueItemIcon(self.iconValue); return end
				if picker.context.setname == ItemRackOptSetsName:GetText() then
					ItemRackOpt.selectedIcon, ItemRackOpt.selectedIconIndex = self.iconValue, nil
					ItemRackOpt.SetModified = true
					ItemRackOptSetsCurrentSetIcon:SetTexture(self.iconValue)
					ItemRackOpt.SetsIconScrollFrameUpdate()
				end
				picker:Hide()
			end)
			button:SetScript("OnEnter",function(self)
				if setMode and type(self.iconValue) == "number" then
					ItemRack.OnTooltip(self,self.iconLabel or "Set icon","FileDataID: "..self.iconValue)
				else
					ItemRack.OnTooltip(self,self.iconLabel or "Item icon")
				end
			end)
			button:SetScript("OnLeave",ItemRack.ClearTooltip)
			picker.buttons[i] = button
		end
		picker.scroll = CreateFrame("Slider",nil,picker)
		picker.scroll:SetOrientation("VERTICAL"); picker.scroll:SetSize(16,140)
		picker.scroll:SetPoint("TOPRIGHT",-15,-68); picker.scroll:SetValueStep(1)
		picker.scroll:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
		local track = picker.scroll:CreateTexture(nil,"BACKGROUND")
		track:SetAllPoints(); track:SetTexture("Interface\\Buttons\\WHITE8X8")
		track:SetVertexColor(.15,.15,.15,1)
		picker.scroll:SetScript("OnValueChanged",function() ItemRackOpt.QueueIconPickerUpdate(picker) end)
		picker:EnableMouseWheel(true)
		picker:SetScript("OnMouseWheel",function(self,delta)
			local _,maximum = self.scroll:GetMinMaxValues()
			self.scroll:SetValue(math.max(0,math.min(maximum,self.scroll:GetValue()-delta)))
		end)
		ItemRackOpt[key] = picker
	end
	picker.context = {entry=entry,list=list,slot=ItemRackOpt.SelectedSlot,
		setname=setMode and ItemRackOptSetsName:GetText() or ItemRackOpt.QueueEditingSet,perSet=ItemRackUser.EnablePerSetQueues}
	picker.catalog = ItemRackOpt.BuildQueueIconCatalog()
	picker.search:SetText("")
	picker:Show()
	ItemRackOpt.FilterQueueIcons(picker)
	if setMode then picker.search:SetFocus() end
end

function ItemRackOpt.AddToSortList(sortList,id)
	local found
	-- Full saved identities are duplicates only when their item fields and rune
	-- match. Only deliberately bare defaults retain base-ID de-duplication.
	for i=1,#(sortList) do
		if sortList[i].id == 0 and id == 0 then
			found = true
			
			break
		elseif sortList[i].id ~= 0 and id ~= 0 then
			local bothBare = ItemRack.IsBareItemID(sortList[i].id) and ItemRack.IsBareItemID(id)
			if ItemRack.MatchesStoredItemFields(sortList[i].id,id)
			or (bothBare and ItemRack.SameID(sortList[i].id,id)) then
				found = true
				break
			end
		end
	end
	
	if not found then
		local item = {
		id = id,
		
		-- these are default items with non-standard behavior
		-- keep = 1/nil whether to suspend auto queue while equipped
		-- priority = 1/nil whether to equip as it comes off cooldown even if equipped is off cooldown waiting to be used
		-- delay = time(seconds) after use before swapping out
		keep = 
			id == "11122" or -- carrot on a stick
			id == "13209" or -- seal of the dawn
			id == "19812" or -- rune of the dawn
			id == "12846" or -- argent dawn commission 
			id == "25653", -- riding crop
		priority = false,
		delay = "0"}
	
		table.insert(sortList,item)
	end
end

function ItemRackOpt.SoundListScrollFrameUpdate()
	local offset = FauxScrollFrame_GetOffset(ItemRackOptSoundListScrollFrame)
	local activeEvents = {}
	
	-- Gather all enabled events
	for eventName, eventData in pairs(ItemRackUser.Events.Enabled) do
		if ItemRackEvents[eventName] then
			table.insert(activeEvents, eventName)
		end
	end
	table.sort(activeEvents)
	
	-- One global swap-sound option plus the dynamically enabled events.
	-- ItemRack never toggles the client's global SFX CVar for presentation work.
	local totalItems = 1 + #activeEvents
	
	-- We reduced the display from 10 items to 9 to make room for the two-line Active Framework text
	FauxScrollFrame_Update(ItemRackOptSoundListScrollFrame, totalItems, 9, 24)
	
	local button, checkText
	for i = 1, 9 do
		local idx = offset + i
		button = _G["ItemRackOptSoundList"..i]
		if idx <= totalItems then
			-- Hide unused elements from the template
			_G["ItemRackOptSoundList"..i.."Label"]:Hide()
			_G["ItemRackOptSoundList"..i.."NumberLabel"]:Hide()
			_G["ItemRackOptSoundList"..i.."Underline"]:Hide()
			
			checkText = _G["ItemRackOptSoundList"..i.."CheckText"]
			local thisCheck = _G["ItemRackOptSoundList"..i.."CheckButton"]
			
			-- Position checkbox on the left, text to the right
			thisCheck:ClearAllPoints()
			thisCheck:SetPoint("LEFT", button, "LEFT", 2, 0)
			checkText:ClearAllPoints()
			checkText:SetPoint("LEFT", thisCheck, "RIGHT", 2, 0)
			checkText:SetWidth(120)
			
			button:Show()
			thisCheck:Show()
			checkText:Show()
			if idx == 1 then
				checkText:SetText("Disable Swap Sounds")
				checkText:SetTextColor(1, 0.82, 0) -- Gold for global
				thisCheck:SetChecked(ItemRackSettings.DisableSwapSound == "ON")
				thisCheck.OnClickAction = function(check)
					ItemRackSettings.DisableSwapSound = check
					if ItemRackSettings.DisableSwapSound == "ON" and not ItemRackSettings.LSIWarningSeen and not ItemRack.GetSwapSoundLibrary() then
						StaticPopup_Show("ITEMRACK_MISSING_LSI")
					end
				end
			elseif idx <= 1 + #activeEvents then
				local evName = activeEvents[idx - 1]
				checkText:SetText(evName)
				checkText:SetTextColor(1, 1, 1)
				thisCheck:SetChecked(ItemRackEvents[evName].DisableSound)
				thisCheck.OnClickAction = function(check)
					ItemRackEvents[evName].DisableSound = check == "ON"
				end
			end
		else
			button:Hide()
		end
	end
end

function ItemRackOpt.SoundListOnShow()
	local lsi = LibStub and LibStub("LibSoundIndex-1.0", true)
	if ItemRack.GetSwapSoundLibrary() then
		ItemRackOptSoundActiveFramework:SetText("Swap Sound Muting:\nItem files via LibSoundIndex")
		ItemRackOptSoundActiveFramework:SetTextColor(0.2, 1.0, 0.2)
		ItemRackOptSoundTestButton:SetText("Test")
		ItemRackOptSoundTestButton:Show()
	else
		ItemRackOptSoundActiveFramework:SetText(lsi and "Swap Sound Muting:\nUpdate LibSoundIndex" or "Swap Sound Muting:\nLibSoundIndex Required")
		ItemRackOptSoundActiveFramework:SetTextColor(1.0, 0.5, 0.0)
		ItemRackOptSoundTestButton:SetText("Get Addon")
		ItemRackOptSoundTestButton:Show()
	end
	ItemRackOpt.SoundListScrollFrameUpdate()
end

StaticPopupDialogs["ITEMRACK_GET_LSI"] = {
	text = "LibSoundIndex enhances ItemRack's sound muting.\nCopy the CurseForge link below to install it.",
	button1 = "Close",
	hasEditBox = 1,
	editBoxWidth = 275,
	OnShow = function(self)
		self:GetEditBox():SetText("https://www.curseforge.com/wow/addons/libsoundindex")
		self:GetEditBox():HighlightText()
		self:GetEditBox():SetFocus()
	end,
	EditBoxOnEscapePressed = function(self)
		self:GetParent():Hide()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function ItemRackOpt.ToggleSoundTestSettings()
	local lsi = LibStub and LibStub("LibSoundIndex-1.0", true)
	if not lsi then
		StaticPopup_Show("ITEMRACK_GET_LSI")
		return
	end
	if ItemRackOptSubFrame10:IsVisible() then
		ItemRackOptSubFrame10:Hide()
		ItemRackOptSubFrame9:Show()
	else
		ItemRackOptSubFrame9:Hide()
		ItemRackOptSubFrame10:Show()
	end
end

function ItemRackOpt.SoundTestScrollFrameUpdate()
	local offset = FauxScrollFrame_GetOffset(ItemRackOptSoundTestScrollFrame)
	local lsi = LibStub and LibStub("LibSoundIndex-1.0", true)
	local testOptions = lsi and { "Test: ALL_EQUIP", "Test: BAGS", "Test: INTERFACE_GENERAL", "Test: JEWELRY (M3)", "Test: PUT_DOWN_GEMS" } or {}
	
	local totalItems = #testOptions
	FauxScrollFrame_Update(ItemRackOptSoundTestScrollFrame, totalItems, 9, 24)
	
	local button, checkText
	for i = 1, 9 do
		local idx = offset + i
		button = _G["ItemRackOptSoundTestList"..i]
		if idx <= totalItems then
			_G["ItemRackOptSoundTestList"..i.."Label"]:Hide()
			_G["ItemRackOptSoundTestList"..i.."NumberLabel"]:Hide()
			_G["ItemRackOptSoundTestList"..i.."Underline"]:Hide()
			
			checkText = _G["ItemRackOptSoundTestList"..i.."CheckText"]
			local thisCheck = _G["ItemRackOptSoundTestList"..i.."CheckButton"]
			
			thisCheck:ClearAllPoints()
			thisCheck:SetPoint("LEFT", button, "LEFT", 2, 0)
			checkText:ClearAllPoints()
			checkText:SetPoint("LEFT", thisCheck, "RIGHT", 2, 0)
			checkText:SetWidth(120)
			
			button:Show()
			thisCheck:Show()
			checkText:Show()
			
			local testName = testOptions[idx]
			checkText:SetText(testName)
			checkText:SetTextColor(0.5, 0.8, 1) -- Light blue for test options
			
			-- Ensure ItemRackSettings.TestMutes exists
			ItemRackSettings.TestMutes = ItemRackSettings.TestMutes or {}
			thisCheck:SetChecked(ItemRackSettings.TestMutes[testName])
			
			thisCheck.OnClickAction = function(check)
				ItemRackSettings.TestMutes[testName] = (check == "ON")
				
				if lsi then
					local isMuted = ItemRackSettings.TestMutes[testName]
					if testName == "Test: ALL_EQUIP" then
						if isMuted then lsi:MuteEquipCategory("ALL_EQUIP") else lsi:UnmuteEquipCategory("ALL_EQUIP") end
					elseif testName == "Test: BAGS" then
						if isMuted then lsi:MuteCategory("BAGS") else lsi:UnmuteCategory("BAGS") end
					elseif testName == "Test: INTERFACE_GENERAL" then
						if isMuted then lsi:MuteCategory("INTERFACE_GENERAL") else lsi:UnmuteCategory("INTERFACE_GENERAL") end
					elseif testName == "Test: JEWELRY (M3)" then
						if isMuted then lsi:MuteMaterial("JEWELRY_EQUIP") else lsi:UnmuteMaterial("JEWELRY_EQUIP") end
					elseif testName == "Test: PUT_DOWN_GEMS" then
						if isMuted then lsi:MuteSoundKit("PUT_DOWN_GEMS") else lsi:UnmuteSoundKit("PUT_DOWN_GEMS") end
					end
				end
			end
		else
			button:Hide()
		end
	end
end

function ItemRackOpt.SoundTestOnShow()
	ItemRackOpt.SoundTestScrollFrameUpdate()
end

function ItemRackOpt.SortListScrollFrameUpdate()

	local item, name, texture, quality, idx
	local slot = ItemRackOpt.SelectedSlot
	local sortList = slot and ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[slot]
	local offset = FauxScrollFrame_GetOffset(ItemRackOptSortListScrollFrame)

	FauxScrollFrame_Update(ItemRackOptSortListScrollFrame, sortList and #(sortList) or 0, 10, 24)
	
	for i=1,10 do
		item = _G["ItemRackOptSortList"..i]
		idx = offset + i
		if sortList and idx<=#(sortList) then
			if sortList[idx].id==0 then
				name,texture,quality = "-- stop queue here --","Interface\\Buttons\\UI-GroupLoot-Pass-Up",1
			else
				name,texture,_,quality = ItemRack.GetInfoByID(sortList[idx].id)
				name = name or ("Item "..tostring(ItemRack.GetIRString(sortList[idx].id,true)))
				local location = ItemRackOpt.GetQueueItemLocation(sortList[idx].id)
				if location == "bank" then name = name.." (in bank)"
				elseif location == "missing" then name = name.." (not carried)"
				elseif location == "unknown" then name = name.." (availability unknown)" end
				if ItemRack.IsValidItemIcon(sortList[idx].customIcon) then texture = sortList[idx].customIcon end
				texture = ItemRackOpt.NormalizeSetIcon(texture)
			end
			
			_G["ItemRackOptSortList"..i.."Name"]:SetText(name)
			_G["ItemRackOptSortList"..i.."Icon"]:SetTexture(texture)
			ItemRack.SetRuneIconOverlay(item,sortList[idx].id,_G["ItemRackOptSortList"..i.."Icon"],11)
			local r,g,b = ItemRackOpt.GetQualityColor(quality)
			_G["ItemRackOptSortList"..i.."Name"]:SetTextColor(r,g,b,1)
			item:Show()
			if idx==ItemRackOpt.SortSelected then
				ItemRackOpt.LockHighlight(item)
			else
				ItemRackOpt.UnlockHighlight(item)
			end
		else
			ItemRack.SetRuneIconOverlay(item,nil,_G["ItemRackOptSortList"..i.."Icon"],11)
			item:Hide()
		end

	end
end

function ItemRackOpt.LockHighlight(frame)
	if type(frame)=="string" then frame = _G[frame] end
	if not frame then return end
	frame.lockedHighlight = true
	_G[frame:GetName().."Highlight"]:Show()
end

function ItemRackOpt.UnlockHighlight(frame)
	if type(frame)=="string" then frame = _G[frame] end
	if not frame then return end
	frame.lockedHighlight = false
	_G[frame:GetName().."Highlight"]:Hide()
end

function ItemRackOpt.SortListOnClick(self)
	local idx = FauxScrollFrame_GetOffset(ItemRackOptSortListScrollFrame) + self:GetID()
	if ItemRackOpt.SortSelected == idx then
		ItemRackOpt.SortSelected = nil
	else
		ItemRackOpt.SortSelected = idx
	end
	ItemRackOpt.SortListScrollFrameUpdate()
	ItemRackOpt.ValidateSortButtons()
end

function ItemRackOpt.GetEditableQueueList()
	if ItemRack.QueueSchemaUnsupported or type(ItemRackOpt.SelectedSlot) ~= "number" then return end
	if ItemRackUser.EnablePerSetQueues == "ON"
		and not (ItemRackOpt.QueueEditingSet and ItemRackUser.Sets[ItemRackOpt.QueueEditingSet]) then return end
	if (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet)) then return end
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if type(list) == "table" then return list end
end

function ItemRackOpt.AddQueueStopMarker()
	if not ItemRackOptSubFrame7:IsVisible() then return false end
	local list = ItemRackOpt.GetEditableQueueList()
	if not list then return false end
	for _,entry in ipairs(list) do if entry.id == 0 then return false end end
	table.insert(list,{id=0})
	ItemRackOpt.SortSelected = #list
	ItemRackOpt.SortListScrollFrameUpdate()
	ItemRackOpt.ValidateSortButtons()
	return true
end

function ItemRackOpt.ValidateSortButtons()
	local selected = ItemRackOpt.SortSelected
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	local editableList = ItemRackOpt.GetEditableQueueList()
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
	local masterSet = isSynced and ((ItemRackOpt.GetQueueSlotSyncTarget and ItemRackOpt.GetQueueSlotSyncTarget(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.GetQueueSlotSyncTarget and ItemRack.GetQueueSlotSyncTarget(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet)))

	if masterSet then
		ItemRackOptSlotQueueName:SetText(ItemRack.SlotInfo[ItemRackOpt.SelectedSlot].real .. " (Mirrored from " .. masterSet .. ")")
	elseif ItemRackOpt.SelectedSlot and ItemRack.SlotInfo[ItemRackOpt.SelectedSlot] then
		ItemRackOptSlotQueueName:SetText(ItemRack.SlotInfo[ItemRackOpt.SelectedSlot].real)
	end

	local hasStop = false
	for _,entry in ipairs(editableList or {}) do if entry.id == 0 then hasStop=true; break end end
	if editableList and not hasStop then ItemRackOpt.QueueStopButton:Enable()
	else ItemRackOpt.QueueStopButton:Disable() end
	ItemRackOptSortMoveTop:Enable()
	ItemRackOptSortMoveUp:Enable()
	ItemRackOptSortMoveDown:Enable()
	ItemRackOptSortMoveBottom:Enable()
	if not selected or not list or #(list)<2 or isSynced then -- none selected or synced, disable all
		ItemRackOptSortMoveTop:Disable()
		ItemRackOptSortMoveUp:Disable()
		ItemRackOptSortMoveDown:Disable()
		ItemRackOptSortMoveBottom:Disable()
	elseif selected==1 then
		ItemRackOptSortMoveTop:Disable()
		ItemRackOptSortMoveUp:Disable()
	elseif selected == #(list) then
		ItemRackOptSortMoveDown:Disable()
		ItemRackOptSortMoveBottom:Disable()
	end
	local idx = FauxScrollFrame_GetOffset(ItemRackOptSortListScrollFrame)
	local selectedEntry = selected and list and list[selected]
	ItemRackOpt.UpdateQueueIconButton(selectedEntry)
	if isSynced and ItemRackOpt.QueueIconButton then ItemRackOpt.QueueIconButton:Disable() end
	ItemRackOptSlotQueueName:Show()
	ItemRackOptQueueEnable:Show()
	if selectedEntry then
		if isSynced then
			ItemRackOptSortMoveDelete:Disable()
		else
			ItemRackOptSortMoveDelete:Enable()
		end
		if selectedEntry.id ~= 0 then
			-- display delay/priority/etc for item entries only
			ItemRackOptItemStatsFrame:Show()
			ItemRackOptItemStatsPriority:SetChecked(selectedEntry.priority or false)
			ItemRackOptItemStatsKeepEquipped:SetChecked(selectedEntry.keep or false)
			ItemRackOptItemStatsSwapOnUse:SetChecked(selectedEntry.swapOnUse or false)
			ItemRackOptItemStatsSwapInEnable:SetChecked(selectedEntry.swapInEnabled or false)
			ItemRackOptItemStatsSwapInDelay:SetText(selectedEntry.swapIn or "30")
			ItemRackOptItemStatsDelay:SetText(selectedEntry.delay or "0")
			if isSynced then
				ItemRackOptItemStatsPriority:Disable()
				ItemRackOptItemStatsKeepEquipped:Disable()
				ItemRackOptItemStatsSwapOnUse:Disable()
				ItemRackOptItemStatsSwapInEnable:Disable()
				if ItemRackOptItemStatsDelay.EnableMouse then ItemRackOptItemStatsDelay:EnableMouse(false) end
				if ItemRackOptItemStatsSwapInDelay.EnableMouse then ItemRackOptItemStatsSwapInDelay:EnableMouse(false) end
			else
				ItemRackOptItemStatsPriority:Enable()
				ItemRackOptItemStatsKeepEquipped:Enable()
				ItemRackOptItemStatsSwapOnUse:Enable()
				ItemRackOptItemStatsSwapInEnable:Enable()
				if ItemRackOptItemStatsDelay.EnableMouse then ItemRackOptItemStatsDelay:EnableMouse(true) end
				if ItemRackOptItemStatsSwapInDelay.EnableMouse then ItemRackOptItemStatsSwapInDelay:EnableMouse(true) end
			end
		else
			-- The stop marker can be deleted or moved, but has no item settings.
			ItemRackOptItemStatsFrame:Hide()
			ItemRackOptSlotQueueName:Show()
			ItemRackOptQueueEnable:Show()
		end
	else
		ItemRackOptSortMoveDelete:Disable()
		ItemRackOptItemStatsFrame:Hide()
		ItemRackOptSlotQueueName:Show()
		ItemRackOptQueueEnable:Show()
	end
	if not IsShiftKeyDown() and selected then -- keep selected visible on list, moving thumb as needed, unless shift is down
		local parent = ItemRackOptSortListScrollFrameScrollBar
		local offset
		if selected <= idx then
			offset = (selected==1) and 0 or (parent:GetValue() - (parent:GetHeight() / 2))
			parent:SetValue(offset)
			PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		elseif selected >= (idx+10) then
			offset = (selected==#(list)) and ItemRackOptSortListScrollFrame:GetVerticalScrollRange() or (parent:GetValue() + (parent:GetHeight() / 2))
			parent:SetValue(offset)
			PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON);
		end
	end
	ItemRackOptQueueEnable:SetChecked(ItemRack.GetQueuesEnabled(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot])
	if not ItemRack.QueueSchemaUnsupported then
		ItemRackOptQueueEnable:Enable()
	else
		ItemRackOptQueueEnable:Disable()
	end
end

function ItemRackOpt.SortMove(self)
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
	if isSynced then return end
	local dir = ((self==ItemRackOptSortMoveUp) and -1) or ((self==ItemRackOptSortMoveTop) and "top") or ((self==ItemRackOptSortMoveDown) and 1) or ((self==ItemRackOptSortMoveBottom) and "bottom")
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if not list then return end
	local idx1 = ItemRackOpt.SortSelected
	if dir then
		local idx2 = ((dir=="top") and 1) or ((dir=="bottom") and #(list)) or idx1+dir
		local temp = list[idx1]
		if tonumber(dir) then
			list[idx1] = list[idx2]
			list[idx2] = temp
		elseif dir=="top" then
			table.remove(list,idx1)
			table.insert(list,1,temp)
		elseif dir=="bottom" then
			table.remove(list,idx1)
			table.insert(list,temp)
		end
		ItemRackOpt.SortSelected = idx2
	elseif self==ItemRackOptSortMoveDelete then
		table.remove(list,idx1)
		ItemRackOpt.SortSelected = nil
	end
	ItemRackOpt.ValidateSortButtons()
	ItemRackOpt.SortListScrollFrameUpdate()
end

function ItemRackOpt.SortListOnEnter(self)
	_G[self:GetName().."Highlight"]:Show()
	local idx = FauxScrollFrame_GetOffset(ItemRackOptSortListScrollFrame) + self:GetID()
	local list = ItemRackOpt.SelectedSlot and ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if list and list[idx] then
		if list[idx].id==0 then
			ItemRack.OnTooltip(self,"Stop Queue Here","Move this to mark an explicit end to an order. ie, if you have a clickable trinket with a passive effect, and would like to use the passive effect if no better trinkets are off cooldown.")
		else
			ItemRack.IDTooltip(self,list[idx].id,true)
			local location = ItemRackOpt.GetQueueItemLocation(list[idx].id)
			if ItemRackSettings.ShowTooltips == "ON" and location ~= "carried" then
				local status = location == "bank" and "In bank; saved in this queue."
					or (location == "unknown" and "Item availability cannot be checked on this client; saved in this queue.")
					or "Not carried; saved in this queue. Bank contents are checked while open."
				GameTooltip:AddLine(status,1,.82,0,true)
				GameTooltip:Show()
			end
		end
	end
end

function ItemRackOpt.SortListOnLeave(self)
	GameTooltip:Hide()
	if not self.lockedHighlight then
		_G[self:GetName().."Highlight"]:Hide()
	end
end

function ItemRackOpt.ItemStatsDelayOnTextChanged(self)
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
	if isSynced then return end
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if not list or not ItemRackOpt.SortSelected then return end
	local value = tonumber(self:GetText() or "") or 0

	list[ItemRackOpt.SortSelected].delay = value
end

function ItemRackOpt.ItemStatsCheckOnClick(self)
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
	if isSynced then return end
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if not list or not ItemRackOpt.SortSelected then return end
	local value = self:GetChecked()
	
	if self == ItemRackOptItemStatsPriority then
		list[ItemRackOpt.SortSelected].priority = value
	elseif self == ItemRackOptItemStatsKeepEquipped then
		list[ItemRackOpt.SortSelected].keep = value
	elseif self == ItemRackOptItemStatsSwapOnUse then
		list[ItemRackOpt.SortSelected].swapOnUse = value
	elseif self == ItemRackOptItemStatsSwapInEnable then
		list[ItemRackOpt.SortSelected].swapInEnabled = value
	end
end

function ItemRackOpt.ItemStatsSwapInDelayOnTextChanged(self)
	local isSynced = (ItemRackOpt.IsQueueSlotSynced and ItemRackOpt.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
		or (ItemRack.IsQueueSlotSynced and ItemRack.IsQueueSlotSynced(ItemRackOpt.SelectedSlot, ItemRackOpt.QueueEditingSet))
	if isSynced then return end
	local list = ItemRack.GetQueues(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot]
	if not list or not ItemRackOpt.SortSelected then return end
	local value = tonumber(self:GetText() or "") or 0
	list[ItemRackOpt.SortSelected].swapIn = value
end

-- Refreshes the "Auto Queue This Slot" checkbox to reflect current state.
-- Called from ButtonPreClick/MenuOnClick when Alt-click toggles auto-queue
-- while the Queue Options panel is already open for the same slot.
function ItemRackOpt.UpdateQueueEnable()
	if ItemRackOpt.SelectedSlot then
		ItemRackOptQueueEnable:SetChecked(ItemRack.GetQueuesEnabled(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot])
	end
end

function ItemRackOpt.QueueEnableSlotOnClick(self)
	if ItemRack.QueueSchemaUnsupported then
		ItemRackOpt.UpdateQueueEnable()
		return
	end
	-- Ensure per-set table exists before writing (GetQueuesEnabled no longer creates it lazily)
	if ItemRackUser.EnablePerSetQueues == "ON" then
		local currentSet = ItemRackOpt.QueueEditingSet and ItemRackUser.Sets[ItemRackOpt.QueueEditingSet]
		if currentSet and not currentSet.QueuesEnabled then
			currentSet.QueuesEnabled = {}
		end
	end
	ItemRack.GetQueuesEnabled(ItemRackOpt.QueueEditingSet)[ItemRackOpt.SelectedSlot] = self:GetChecked()
	ItemRack.UpdateCombatQueue()
end

--[[ Show/Hide/Ignore Helm/Cloak tristate checkbuttons ]]

-- sets the state of a checkbutton to nil, 0 or 1
function ItemRackOpt.TriStateCheckSetState(button,value)
	local label = _G[button:GetName().."Text"]
	button.tristate = value
	if not value then
		button:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Up")
		button:SetChecked(false)
		label:SetTextColor(.5,.5,.5)
	elseif value==0 then
		button:SetCheckedTexture("Interface\\RAIDFRAME\\ReadyCheck-NotReady")
		button:SetChecked(true)
		label:SetTextColor(1,1,1)
	elseif value==1 then
		button:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
		button:SetChecked(true)
		label:SetTextColor(1,1,1)
	end
end

-- rotates a checkbutton from indeterminate->unchecked->checked (for show helm/cloak)
function ItemRackOpt.TriStateCheckOnClick(self)
	local newstate
	if not self.tristate then
		newstate = 1 -- nil->1 (show)
	elseif self.tristate==0 then
		newstate = nil -- 0->nil (ignore)
	elseif self.tristate==1 then
		newstate = 0 -- 1->0 (hide)
	end
	ItemRackOpt.TriStateCheckSetState(self,newstate)
	local setname = ItemRackOptSetsName:GetText()
	if setname and ItemRackUser.Sets[setname] then
		local which = self==ItemRackOptShowHelm and "ShowHelm" or "ShowCloak"
		ItemRackUser.Sets[setname][which] = newstate
	end
	ItemRackOpt.TriStateCheckTooltip(self)
end

function ItemRackOpt.TriStateCheckTooltip(self)
	local tristate_names = { ["nil"] = "Ignore", ["0"] = "Hide", ["1"] = "Show" }
	local which = self==ItemRackOptShowHelm and "Helm" or "Cloak"
	ItemRack.OnTooltip(self,which..": "..tristate_names[tostring(self.tristate)],"This determines if the "..string.lower(which).." is shown or hidden when equipped.\n\124TInterface\\Buttons\\UI-CheckBox-Up:22\124t = Ignore\n\124TInterface\\Buttons\\UI-CheckBox-Check:22\124t = Show\n\124TInterface\\RAIDFRAME\\ReadyCheck-NotReady:22\124t = Hide")
end

--[[ Events ]]

ItemRackOpt.EventList = {}

function ItemRackOpt.PopulateEventList()
	local list = ItemRackOpt.EventList
	if not ItemRackEvents or not ItemRackUser or not ItemRackUser.Events then
		if ItemRack and ItemRack.LoadEvents then
			ItemRack.LoadEvents()
		end
	end
	local events = ItemRackEvents or {}
	local user = ItemRackUser and ItemRackUser.Events or { Enabled = {}, Set = {} }
	user.Enabled = user.Enabled or {}
	user.Set = user.Set or {}

	-- if an event is selected, save it as oldevent
	local oldevent = ItemRackOpt.EventSelected and list[ItemRackOpt.EventSelected] and list[ItemRackOpt.EventSelected][1] or nil
	ItemRackOpt.EventSelected = nil

	for i in pairs(list) do
		list[i] = nil
	end
	local setname
	for i in pairs(events) do
		if user.Set[i] then
			setname = user.Set[i]
		elseif events[i] and events[i].Type=="Script" and user.Enabled[i] then
			setname = "zzz" -- give it a fake set name for sorting purposes
		else
			setname = nil
		end
		table.insert(list,{i,events[i] and events[i].Type,user.Enabled[i],setname})
	end

	local function sortbyset(e1,e2)
		if e1 and e2 and e1[4] and not e2[4] then
			return true -- sort by set defined
		elseif e1 and e2 and e1[4] and e2[4] and e1[1]<e2[1] then
			return true -- sort set-defined by alpha
		elseif e1 and e2 and not e1[4] and not e2[4] and e1[1]<e2[1] then
			return true -- sort set-undefined by alpha
		else
			return false
		end
	end
	table.sort(ItemRackOpt.EventList,sortbyset)

	-- find oldevent if it existed
	if oldevent then
		for i=1,#(list) do
			if list[i][1]==oldevent then
				ItemRackOpt.EventSelected = i
				break
			end
		end
	end
	ItemRackOpt.EventListScrollFrameUpdate()
	ItemRackOpt.ValidateEventListButtons()

	-- Always re-register after event list changes. Individual event processors
	-- safely ignore enabled events that do not yet have a valid assigned set.
	ItemRack.RegisterEvents()
end

function ItemRackOpt.EventListScrollFrameUpdate()

	local item, icon, texture, idx
	local offset = FauxScrollFrame_GetOffset(ItemRackOptEventListScrollFrame)
	local list = ItemRackOpt.EventList

	FauxScrollFrame_Update(ItemRackOptEventListScrollFrame, #(list), 9, 24)

	for i=1,9 do
		item = _G["ItemRackOptEventList"..i]
		idx = offset + i
		if idx<=#(list) then
			local eventName = list[idx][1]
			local eventType = list[idx][2]
			local displayText = eventName
			if eventType=="Specialization" then
				local specIndex = ItemRackEvents[eventName] and ItemRackEvents[eventName].Spec
				if specIndex then
					displayText = ItemRackOpt.GetSpecName(specIndex)
				end
			end
			_G["ItemRackOptEventList"..i.."Name"]:SetText(displayText)
			icon = _G["ItemRackOptEventList"..i.."Icon"]
			local userEvents = ItemRackUser and ItemRackUser.Events
			local canPickSet = ItemRack.CanUseSetPickerForEvent and ItemRack.CanUseSetPickerForEvent(eventName) or (eventType ~= "Script")
			local assignedSet = userEvents and userEvents.Set and userEvents.Set[eventName]
			if (not assignedSet or assignedSet == "") and canPickSet and ItemRack.ResolveSwimmingSetName then
				assignedSet = ItemRack.ResolveSwimmingSetName(eventName)
			end
			if eventType=="Script" and not canPickSet then
				texture = "Interface\\AddOns\\ItemRackOptions\\ItemRackScriptIcon"
			elseif assignedSet and ItemRackUser.Sets and ItemRackUser.Sets[assignedSet] and ItemRackUser.Sets[assignedSet].icon then
				texture = ItemRackUser.Sets[assignedSet].icon
			else
				texture = "Interface\\Icons\\INV_Misc_QuestionMark"
			end
			icon:SetNormalTexture(texture)
			icon:SetPushedTexture(texture)
			local isEnabled = userEvents and userEvents.Enabled and userEvents.Enabled[eventName]
			_G["ItemRackOptEventList"..i.."Enabled"]:SetChecked(isEnabled)
			if idx==ItemRackOpt.EventSelected then
				ItemRackOpt.LockHighlight(item)
			else
				ItemRackOpt.UnlockHighlight(item)
			end
			item:Show()
		else
			item:Hide()
		end
	end
end

function ItemRackOpt.EventListOnClick(self)
	local idx = FauxScrollFrame_GetOffset(ItemRackOptEventListScrollFrame) + self:GetID()
	if ItemRackOpt.EventSelected == idx then
		ItemRackOpt.EventSelected = nil
	else
		ItemRackOpt.EventSelected = idx
	end
	ItemRackOpt.EventListScrollFrameUpdate()
	ItemRackOpt.ValidateEventListButtons()
end

function ItemRackOpt.EventListOnDoubleClick(self)
	ItemRackOpt.EventSelected = nil
	ItemRackOpt.EventListOnClick(self)
	ItemRackOptSubFrame8:Show()
end

function ItemRackOpt.EventListOnEnter(self,child)
	local idx = FauxScrollFrame_GetOffset(ItemRackOptEventListScrollFrame) + (child and self:GetParent():GetID() or self:GetID())
	local eventName = ItemRackOpt.EventList[idx][1]
	local eventType = ItemRackOpt.EventList[idx][2]
	local event = ItemRackEvents[eventName]
	local desc = "|cFFBBBBBBEquips a set when "
	if eventType=="Buff" then
		if event.Anymount then
			desc = desc.."riding any mount."
		else
			desc = desc.."gaining the buff "..event.Buff
		end
		if event.OnMovement then
			desc = desc.."\n|cFF888888Unequip on movement."
		end
	elseif eventType=="Stance" then
		if event.Stance == 0 then
			desc = desc.."leaving forms."
		else
			desc = desc.."entering stance:"..event.Stance.."."
		end
	elseif eventType=="Zone" then
		desc = desc.."entering one of the following zones:"
		for i in pairs(event.Zones) do
			desc = desc.."\n"..i
		end
	elseif eventType=="Specialization" then
		desc = desc.."activating "..(ItemRackOpt.GetSpecName(event.Spec))
	else
		desc = "|cFFBBBBBBScript event triggered on "..tostring(event.Trigger or "<invalid>")
		local comment = type(event.Script)=="string" and string.match(event.Script,"--%[%[(.+)%]%]")
		if comment then
			desc = desc.."\n"..comment
		end
		local resolvedSet = ItemRack.ResolveSwimmingSetName and ItemRack.ResolveSwimmingSetName(eventName)
		if resolvedSet then
			desc = desc.."\n|cFFCCCC88Set: "..resolvedSet
		end
		if ItemRack.IsScriptEventApproved then
			local approved,reason = ItemRack.IsScriptEventApproved(eventName)
			if approved then
				desc = desc.."\n|cFF55DD55Approved for this exact trigger and code."
			else
				desc = desc.."\n|cFFFF5555Blocked: "..tostring(reason).."."
			end
		end
	end
	if event.NotInPVP then
		desc = desc.."\n|cFF888888Except in PVP instances."
	end
	if event.Unequip then
		desc = desc.."\n|cFF888888Unequips when condition ends."
	end
	ItemRack.OnTooltip(self,eventName,desc)	
	_G[(child and self:GetParent():GetName() or self:GetName()).."Highlight"]:Show()
end

function ItemRackOpt.EventListOnLeave(self,child)
	GameTooltip:Hide()
	if child and not self:GetParent().lockedHighlight then
		_G[self:GetParent():GetName().."Highlight"]:Hide()
	elseif not child and not self.lockedHighlight then
		_G[self:GetName().."Highlight"]:Hide()
	end
end

function ItemRackOpt.ValidateEventListButtons()
	if ItemRackOpt.EventSelected then
		ItemRackOptEventEdit:Enable()
		ItemRackOptEventDelete:Enable()
	else
		ItemRackOptEventEdit:Disable()
		ItemRackOptEventDelete:Disable()
	end
end

function ItemRackOpt.EventListIconOnClick(self)
	local idx = FauxScrollFrame_GetOffset(ItemRackOptEventListScrollFrame) + self:GetParent():GetID()
	ItemRackOpt.EventSelected = idx
	ItemRackOpt.EventListScrollFrameUpdate()
	ItemRackOpt.ValidateEventListButtons()
	local eventName = ItemRackOpt.EventList[ItemRackOpt.EventSelected][1]
	local eventType = ItemRackOpt.EventList[ItemRackOpt.EventSelected][2]
	local canPickSet = ItemRack.CanUseSetPickerForEvent and ItemRack.CanUseSetPickerForEvent(eventName) or (eventType~="Script")
	if canPickSet then
		ItemRackOptSubFrame5:Show() -- Buff, Stance, Zone, Spec, or canonical Swimming event, go pick a set
	else
		ItemRackOptSubFrame8:Show() -- Script event, go straight to editing it
	end
end

function ItemRackOpt.EventListEnabledOnClick(self)
	local idx = FauxScrollFrame_GetOffset(ItemRackOptEventListScrollFrame) + self:GetParent():GetID()
	ItemRackOpt.EventSelected = idx
	local checked = self:GetChecked()
	local eventName = ItemRackOpt.EventList[idx][1]
	local eventType = ItemRackOpt.EventList[idx][2]
	if checked and eventType=="Script" and ItemRack.IsScriptEventApproved then
		local approved = ItemRack.IsScriptEventApproved(eventName)
		if not approved then
			ItemRackUser.Events.Enabled[eventName] = nil
			self:SetChecked(false)
			ItemRackOpt.PopulateEventList()
			ItemRack.RequestScriptEventApproval(eventName,true)
			return
		end
	end
	ItemRackUser.Events.Enabled[eventName] = checked
	if checked then
		ItemRackUser.EnableEvents = "ON"
		ItemRack.ReflectEventsRunning()
		if ItemRack.SpinUpEvent then
			ItemRack.SpinUpEvent(eventName)
		end
	else
		ItemRackOpt.EventSelected = nil
		ItemRackUser.Events.Enabled[eventName] = nil
		if ItemRack.SpinDownEvent then
			ItemRack.SpinDownEvent(eventName)
		end
	end
	local canPickSet = ItemRack.CanUseSetPickerForEvent and ItemRack.CanUseSetPickerForEvent(eventName) or (eventType~="Script")
	local resolvedSet = ItemRack.GetEventSet and ItemRack.GetEventSet(eventName) or ItemRackUser.Events.Set[eventName]
	local validSet = resolvedSet and ItemRackUser.Sets and ItemRackUser.Sets[resolvedSet]
	if checked and canPickSet and not validSet then
		-- if an event without a set is being checked, choose a set
		ItemRackOpt.EventListIconOnClick(self)
	end
	ItemRackOpt.PopulateEventList()
end

function ItemRackOpt.EventEditOnShow()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame8","add")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","remove")
	ItemRackOpt.HideCurrentSubFrame(8)
	ItemRackOpt.EventEditPopulateFrame()
end

function ItemRackOpt.EventEditOnHide()
	ItemRackFloatingEditor:Hide()
	ItemRackOpt.MakeEscable("ItemRackOptSubFrame8","remove")
	ItemRackOpt.MakeEscable("ItemRackOptFrame","add")
	ItemRackOptEventEditPickTypeFrame:Hide()
	ItemRackOpt.ShowPrevSubFrame()
end

function ItemRackOpt.EventEditUpdateMovementDelay()
	if ItemRackOptEventEditBuffOnMovement:GetChecked() then
		ItemRackOptEventEditBuffOnMovementDelay:Enable()
	else
		ItemRackOptEventEditBuffOnMovementDelay:Disable()
	end
end

function ItemRackOpt.EventEditClearFrame()
	ItemRackOptEventEditNameEdit:SetText("")
	ItemRackOptEventEditTypeDropText:SetText("Pick one")
	ItemRackOptEventEditBuffName:SetText("")
	ItemRackOptEventEditBuffAnyMount:SetChecked(false)
	ItemRackOptEventEditBuffOnMovement:SetChecked(false)
	ItemRackOptEventEditBuffOnMovementDelay:SetChecked(false)
	ItemRackOptEventEditBuffOnMovementDelay:Disable()
	ItemRackOptEventEditBuffUnequip:SetChecked(false)

	ItemRackOptEventEditBuffNotInPVP:SetChecked(false)
	ItemRackOptEventEditBuffNotInPVE:SetChecked(false)
	ItemRackOptEventEditStanceName:SetText("")
	ItemRackOptEventEditStanceUnequip:SetChecked(false)

	ItemRackOptEventEditStanceNotInPVP:SetChecked(false)
	ItemRackOptEventEditZoneEditBox:SetText("")
	ItemRackOptEventEditZoneUnequip:SetChecked(false)

	ItemRackOptEventEditScriptTrigger:SetText("")
	ItemRackOptEventEditScriptEditBox:SetText("")
	ItemRackOptEventEditSpec1:SetChecked(false)
	ItemRackOptEventEditSpec2:SetChecked(false)
	ItemRackOptEventEditSpecializationUnequip:SetChecked(false)

end

function ItemRackOpt.EventEditPopulateFrame()
	local idx = ItemRackOpt.EventSelected
	local eventName = idx and ItemRackOpt.EventList[idx][1] or ""
	local event = ItemRackEvents[eventName]
	ItemRackOpt.EventEditClearFrame()
	if idx and event then
		ItemRackOptEventEditNameEdit:SetText(eventName)
		ItemRackOptEventEditNameEdit:SetCursorPosition(0)
		ItemRackOptEventEditTypeDropText:SetText(event.Type)
		if event.Anymount then
			ItemRackOptEventEditBuffAnyMount:SetChecked(true)
			ItemRackOptEventEditBuffName:SetText("")
		else
			ItemRackOptEventEditBuffName:SetText(event.Buff or "")
		end
		ItemRackOptEventEditBuffOnMovement:SetChecked(event.OnMovement)
		ItemRackOptEventEditBuffOnMovementDelay:SetChecked(event.OnMovementDelay ~= false)
		ItemRackOpt.EventEditUpdateMovementDelay()
		ItemRackOptEventEditBuffUnequip:SetChecked(event.Unequip)

		ItemRackOptEventEditBuffNotInPVP:SetChecked(event.NotInPVP)
		ItemRackOptEventEditBuffNotInPVE:SetChecked(event.NotInPVE)
		ItemRackOptEventEditStanceName:SetText(event.Stance or "")
		ItemRackOptEventEditStanceUnequip:SetChecked(event.Unequip)

		ItemRackOptEventEditStanceNotInPVP:SetChecked(event.NotInPVP)
		ItemRackOptEventEditZoneEditBox:SetText(ItemRackOpt.ConvertZoneTableToList(event.Zones))
		ItemRackOptEventEditZoneEditBox:SetCursorPosition(0)
		ItemRackOptEventEditZoneUnequip:SetChecked(event.Unequip)

		ItemRackOptEventEditScriptTrigger:SetText(event.Trigger or "")
		ItemRackOptEventEditScriptTrigger:SetCursorPosition(0)
		ItemRackOptEventEditScriptEditBox:SetText(event.Script or "")
		ItemRackOptEventEditScriptEditBox:SetCursorPosition(0)
		if event.Spec then
			if event.Spec == 1 then ItemRackOptEventEditSpec1:SetChecked(true) end
			if event.Spec == 2 then ItemRackOptEventEditSpec2:SetChecked(true) end
		end
		ItemRackOptEventEditSpecializationUnequip:SetChecked(event.Unequip)

	else
		ItemRackOptEventEditNameEdit:SetFocus()
	end
	ItemRackOpt.EventEditAnyMountChanged()
	ItemRackOpt.EventEditDisplayType()
end

function ItemRackOpt.EventEditDisplayType()
	local eventType = ItemRackOptEventEditTypeDropText:GetText() or ""
	ItemRackOptEventEditBuffFrame:Hide()
	ItemRackOptEventEditStanceFrame:Hide()
	ItemRackOptEventEditStanceFrame:Hide()
	ItemRackOptEventEditZoneFrame:Hide()
	ItemRackOptEventEditScriptFrame:Hide()
	ItemRackOptEventEditSpecializationFrame:Hide()
	local eventFrame = _G["ItemRackOptEventEdit"..eventType.."Frame"]
	if eventFrame then
		eventFrame:Show()
	end
	
	if eventType == "Specialization" then
		_G["ItemRackOptEventEditSpec1Text"]:SetText(ItemRackOpt.GetSpecName(1))
		_G["ItemRackOptEventEditSpec2Text"]:SetText(ItemRackOpt.GetSpecName(2))

		if GetNumTalentGroups and GetNumTalentGroups() > 1 then
			ItemRackOptEventEditSpec2:Show()
		else
			ItemRackOptEventEditSpec2:Hide()
		end
	end

	ItemRackOpt.EventEditValidateButtons()
end

function ItemRackOpt.ConvertZoneTableToList(t)
	local list = ""
	if t then
		for i in pairs(t) do
			list = list..i.."\n"
		end
	end
	return list
end
function ItemRackOpt.ConvertZoneListToTable(list,t)
	list=list.."\n"
	for line in string.gmatch(list,"(.-)\n") do
		if strlen(line)>0 then
			t[line] = 1
		end
	end
end

function ItemRackOpt.CreateBiomeEvent(eventName, biomes, options)
	if type(eventName) ~= "string" or eventName == "" or type(biomes) ~= "table" then
		return false
	end
	local biomeMap = {}
	for k, v in pairs(biomes) do
		if type(k) == "string" and v then
			biomeMap[k] = true
		elseif type(v) == "string" then
			biomeMap[v] = true
		end
	end
	ItemRackEvents[eventName] = {
		Type = "Biome",
		Biomes = biomeMap,
		Unequip = 1,
		NotInPVP = options and options.NotInPVP or nil,
		NotInPVE = options and options.NotInPVE or nil,
		OutOfCombatOnly = options and options.OutOfCombatOnly or nil,
	}
	if ItemRackOpt.PopulateEventList then ItemRackOpt.PopulateEventList() end
	return true
end

function ItemRackOpt.CreateDualStateEvent(eventName, requiresAll, options)
	if type(eventName) ~= "string" or eventName == "" or type(requiresAll) ~= "table" or #requiresAll < 2 then
		return false
	end
	ItemRackEvents[eventName] = {
		Type = "DualState",
		RequiresAll = { requiresAll[1], requiresAll[2] },
		Unequip = 1,
		OutOfCombatOnly = options and options.OutOfCombatOnly or nil,
	}
	if ItemRackOpt.PopulateEventList then ItemRackOpt.PopulateEventList() end
	return true
end

function ItemRackOpt.EventEditTypeDropDownOnClick()
	local pickFrame = ItemRackOptEventEditPickTypeFrame
	if pickFrame:IsVisible() then
		ItemRackOptEventEditPickTypeFrame:Hide()
	else
		ItemRackOptEventEditPickTypeFrame:Show()
	end
end

function ItemRackOpt.EventEditPickTypeOnClick(self)
	ItemRackOptEventEditPickTypeFrame:Hide()
	ItemRackOptEventEditTypeDropText:SetText(self:GetText())
	ItemRackOpt.EventEditDisplayType()
end

function ItemRackOpt.EventEditAnyMountChanged()
	local item = ItemRackOptEventEditBuffName
	if ItemRackOptEventEditBuffAnyMount:GetChecked() then
		item:EnableMouse(false)
		item:SetTextColor(.5,.5,.5)
		item:ClearFocus()
	else
		item:EnableMouse(true)
		item:SetTextColor(1,1,1)
	end
	ItemRackOpt.EventEditValidateButtons()
end

function ItemRackOpt.EventEditValidateButtons()
	local safe = 1 -- default to assume event edit form is filled out ok
	local test
	if strlen(ItemRackOptEventEditNameEdit:GetText())<1 then
		safe = nil
	end
	test = ItemRackOptEventEditTypeDropText:GetText()
	if test~="Buff" and test~="Stance" and test~="Zone" and test~="Script" and test~="Specialization" then
		safe = nil
	end
	local eventType = ItemRackOptEventEditTypeDropText:GetText()
	if eventType=="Buff" then
		if ItemRackOptEventEditBuffAnyMount:GetChecked() then
			safe = 1
		else
			test = ItemRackOptEventEditBuffName:GetText()
			if test=="Any mount" or strlen(test)<1 then
				safe = nil
			end
		end
	elseif eventType=="Stance" then
		if strlen(ItemRackOptEventEditStanceName:GetText())<1 then
			safe = nil
		end
	elseif eventType=="Zone" then
		if strlen(ItemRackOptEventEditZoneEditBox:GetText())<1 then
			safe = nil
		end
	elseif eventType=="Script" then
		test = ItemRackFloatingEditor:IsVisible() and ItemRackFloatingEditorEditBox:GetText() or ItemRackOptEventEditScriptEditBox:GetText()
		if strlen(ItemRackOptEventEditScriptTrigger:GetText())<1 then
			safe = nil
		elseif strlen(test)<1 then
			safe = nil
		end
	elseif eventType=="Specialization" then
		if not ItemRackOptEventEditSpec1:GetChecked() and not ItemRackOptEventEditSpec2:GetChecked() then
			safe = nil
		end
	end
	if safe then
		ItemRackOptEventEditSave:Enable()
	else
		ItemRackOptEventEditSave:Disable()
	end
	return safe
end

function ItemRackOpt.EventEditSave(override)
	if ItemRackFloatingEditor:IsVisible() then
		ItemRackFloatingEditor:Hide()
	end
	local eventNameEdit = ItemRackOptEventEditNameEdit
	eventNameEdit:SetFocus() -- grab focus from whatever had it
	eventNameEdit:ClearFocus() -- and clear it (so ESC works with static popups)
	local eventName = eventNameEdit:GetText()
	if not override then -- if override is set, this was run via a static popup
		local oldName = ItemRackOpt.EventSelected and ItemRackOpt.EventList[ItemRackOpt.EventSelected][1] or ""
		if (not ItemRackOpt.EventSelected and ItemRackEvents[eventName]) or (ItemRackEvents[eventName] and oldName~=eventName) then
			StaticPopupDialogs["ItemRackConfirmEventOverwrite"] = {
				text = "An event with that name already exists.\nDo you want to overwrite it?",
				button1 = "Yes", button2 = "No", timeout = 0, hideOnEscape = 1, whileDead = 1,
				OnAccept = function() StaticPopupDialogs["ItemRackConfirmEventOverwrite"].OnCancel() ItemRackOpt.EventEditSave(1) end,
				OnCancel = function() ItemRackOptEventEditSave:Enable() ItemRackOptEventEditCancel:Enable() end
			}
			ItemRackOptEventEditSave:Disable()
			ItemRackOptEventEditCancel:Disable()
			StaticPopup_Show("ItemRackConfirmEventOverwrite")
			return
		end
	end
	local prevEvent = ItemRackEvents[eventName]
	local prevScriptSet = prevEvent and ItemRack.ExtractSwimmingScriptSetName and ItemRack.ExtractSwimmingScriptSetName(prevEvent.Script)
	ItemRackEvents[eventName] = {}
	local event=ItemRackEvents[eventName]
	event.Type = ItemRackOptEventEditTypeDropText:GetText()
	if event.Type=="Buff" then
		if ItemRackOptEventEditBuffName:GetText() ~= "" and not ItemRackOptEventEditBuffAnyMount:GetChecked() then
			event.Buff = ItemRackOptEventEditBuffName:GetText()
		end
		event.Anymount = ItemRackOptEventEditBuffAnyMount:GetChecked()
		event.OnMovement = ItemRackOptEventEditBuffOnMovement:GetChecked() and true or false
		event.OnMovementDelay = ItemRackOptEventEditBuffOnMovementDelay:GetChecked() and true or false
		event.Unequip = ItemRackOptEventEditBuffUnequip:GetChecked()

		event.NotInPVP = ItemRackOptEventEditBuffNotInPVP:GetChecked()
		event.NotInPVE = ItemRackOptEventEditBuffNotInPVE:GetChecked()
	elseif event.Type=="Stance" then
		event.Stance = ItemRackOptEventEditStanceName:GetText()
		if tonumber(event.Stance) then
			event.Stance = tonumber(event.Stance)
		end
		event.Unequip = ItemRackOptEventEditStanceUnequip:GetChecked()

		event.NotInPVP = ItemRackOptEventEditStanceNotInPVP:GetChecked()
	elseif event.Type=="Zone" then
		event.Unequip = ItemRackOptEventEditZoneUnequip:GetChecked()

		event.Zones = {}
		ItemRackOpt.ConvertZoneListToTable(ItemRackOptEventEditZoneEditBox:GetText(),event.Zones)
	elseif event.Type=="Specialization" then
		event.Unequip = ItemRackOptEventEditSpecializationUnequip:GetChecked()

		if ItemRackOptEventEditSpec1:GetChecked() then event.Spec = 1
		elseif ItemRackOptEventEditSpec2:GetChecked() then event.Spec = 2
		end
	elseif event.Type=="Script" then
		event.Trigger = ItemRackOptEventEditScriptTrigger:GetText()
		event.Script = ItemRackOptEventEditScriptEditBox:GetText()
	end
	if event.Type=="Script" then
		local approved,reason = ItemRack.ApproveScriptEventFromInterface(eventName)
		if not approved then
			ItemRack.Print("Event \""..eventName.."\" was not saved: "..tostring(reason)..".")
			return
		end
		if ItemRack.ExtractSwimmingScriptSetName then
			local newScriptSet = ItemRack.ExtractSwimmingScriptSetName(event.Script)
			if newScriptSet and newScriptSet ~= "" and newScriptSet ~= "Name of set" and newScriptSet ~= prevScriptSet then
				ItemRackUser.Events.Set[eventName] = newScriptSet
			end
		end
		ItemRack.Print("Event \""..eventName.."\" saved and approved through the ItemRack editor.")
	else
		if ItemRack.ForgetScriptEventApproval then ItemRack.ForgetScriptEventApproval(eventName) end
		ItemRack.Print("Event \""..eventName.."\" saved.")
	end
	ItemRackOptSubFrame8:Hide()     
	ItemRackOpt.PopulateEventList()
	-- select this new event in the event list
	for i=1,#(ItemRackOpt.EventList) do
		if ItemRackOpt.EventList[i][1]==eventName then
			ItemRackOpt.EventSelected = i
			break
		end
	end
	ItemRackOpt.EventListScrollFrameUpdate()
	ItemRackOpt.ValidateEventListButtons()
end

function ItemRackOpt.EventEditDelete(override)
	local eventName = ItemRackOpt.EventList[ItemRackOpt.EventSelected][1]
	if ItemRackUser.Events.Set[eventName] or ItemRackUser.Events.Enabled[eventName] then
		if ItemRack.SpinDownEvent then
			ItemRack.SpinDownEvent(eventName)
		end
		ItemRackUser.Events.Set[eventName] = nil
		ItemRackUser.Events.Enabled[eventName] = nil
		ItemRackOpt.EventSelected = nil
		ItemRackOpt.PopulateEventList()
		return
	end
	if not override then
		local confirmationText = "Are you sure you want to delete the event \""..eventName.."\"?"
		StaticPopupDialogs["ItemRackConfirmEventDelete"] = {
			text = "%s",
			button1 = "Yes", button2 = "No", timeout = 0, hideOnEscape = 1, whileDead = 1,
			OnAccept = function() StaticPopupDialogs["ItemRackConfirmEventDelete"].OnCancel() ItemRackOpt.EventEditDelete(1) end,
			OnCancel = function() ItemRackOptEventNew:Enable() ItemRackOpt.ValidateEventListButtons() end
		}
		ItemRackOptEventEdit:Disable()
		ItemRackOptEventDelete:Disable()
		ItemRackOptEventNew:Disable()
		StaticPopup_Show("ItemRackConfirmEventDelete",confirmationText)
		return
	end
	if ItemRack.DefaultEvents[eventName] then
		ItemRack.CopyDefaultEvent(eventName)
	else
		ItemRackEvents[eventName] = nil
	end
	if ItemRack.ForgetScriptEventApproval then ItemRack.ForgetScriptEventApproval(eventName) end
	ItemRackOpt.EventSelected = nil
	ItemRack.CleanupEvents()
	ItemRackOpt.PopulateEventList()
	ItemRack.Print("Event \""..eventName.."\" deleted.")
end

function ItemRackOpt.ToggleEventEditor()
	if not ItemRackFloatingEditor:IsVisible() then
		ItemRackFloatingEditorEditBox:SetWidth(ItemRackFloatingEditor:GetWidth()-50)
		ItemRackFloatingEditorEditBox:SetText(ItemRackOptEventEditScriptEditBox:GetText())
		ItemRackOpt.MakeEscable("ItemRackFloatingEditor","add")
		ItemRackOpt.MakeEscable("ItemRackOptSubFrame8","remove")
		ItemRackOptEventEditScriptEditBox:HighlightText()
		ItemRackOptEventEditScriptEditLabel:Hide()
		ItemRackOptEventEditScriptEditBackdrop:Hide()
		ItemRackOptEventEditScriptEditScrollFrame:Hide()
		ItemRackFloatingEditor:Show()
	else
		ItemRackFloatingEditor:Hide()
	end
end

function ItemRackOpt.FloatingEditorOnHide()
	ItemRackOpt.MakeEscable("ItemRackFloatingEditor","remove")
	if ItemRackOptEventEditScriptFrame:IsVisible() then
		ItemRackOpt.MakeEscable("ItemRackOptSubFrame8","add")
	end
	ItemRackOptEventEditScriptEditBox:SetText(ItemRackFloatingEditorEditBox:GetText())
	ItemRackOptEventEditScriptEditLabel:Show()
	ItemRackOptEventEditScriptEditBackdrop:Show()
	ItemRackOptEventEditScriptEditScrollFrame:Show()
end


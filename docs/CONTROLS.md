# ItemRack Complete Control Scheme Reference

A comprehensive guide to all mouse, keyboard, and command controls available in ItemRack.

---

## 📌 Character Sheet Controls

| Action | Effect |
|--------|--------|
| **Alt+Click** any equipment slot | Creates an on-screen "Quick Access" button for that slot |
| **Alt+Click** the Character Model | Creates a "Set Button" (slot 20) for gear set management |
| **Hover** over an equipment slot | Opens the item selection flyout menu (if enabled) |
| **Shift+Hover** over slot | Opens the flyout menu when "Menu on Shift" option is enabled |

---

## 🎮 Quick Access Slot Button Controls

| Action | Effect |
|--------|--------|
| **Left-Click** | Uses the item (activates on-use trinkets, equippables, etc.) |
| **Right-Click** | Opens the flyout when **Menu on Right-Click** is enabled; otherwise uses the equipped item when **Use on Right-Click** is enabled; otherwise advances to the next valid queue item with temporary protection that ends on verified use, in or out of combat |
| **Hover** | Opens the item selection flyout menu (immediate without hover delay) |
| **Shift+Left-Click** | Links the equipped item to chat (if chat edit box is open); otherwise, if **Shift+Click keeps breakout open** is enabled, locks/unlocks that slot's breakout open (in combat too) |
| **Alt+Left-Click** | Toggles Auto-Queue ON/OFF for that slot |
| **Alt+Right-Click** | Opens the Queue Menu (Configuration Panel) for that slot |
| **Drag (Left or Right)** | Moves the button (if unlocked); Shift+Drag moves just that button, otherwise the entire docked group moves |

With **Use per-set queues** enabled, synced slots mirror item order and item
settings, while Alt-click toggles the active set's own ON/OFF state. First
linking copies the chosen master's current switch once; subsequent choices are
saved independently. The Queue checkbox edits the displayed set, including an
inactive set. Changing the master while linked retains that choice; unsyncing
and linking again seeds anew. With per-set queues disabled, the global queue
and its switch remain normally editable and saved mirror links are inactive.
Normal toggles are silent by default; `/itemrack debug chat` enables their
ON/OFF diagnostic messages. Turning AutoQueue off does
not cancel an existing pending request. If another frame may cover the button,
hover it and run `/itemrack debug mouse`, try the click, then collect a dump.

---

## 🔘 Set Button (Slot 20) Controls

| Action | Effect |
|--------|--------|
| **Left-Click** | Equips the current set (or toggles if "Equip Toggle" is ON). If in a **Hybrid Set State** (split-icon), officially switches the queue to the detected matching gear set. |
| **Right-Click** | Opens the gear-set list when **Menu on right click** is enabled; otherwise opens ItemRack Options |
| **Shift+Left-Click** | Unequips the current gear set |
| **Alt+Left-Click** | Toggles ItemRack Events ON/OFF |
| **Alt+Right-Click** | Opens the Sets tab in Options |

---

## 📋 Flyout Menu (Item Selection) Controls

On supported clients (including Forever/Camelot), use your normal ping key over
a trinket in a normal/pinned flyout or an equipped-trinket button. Blizzard pings
the hovered item's status; no extra keybind, setting or equipment swap is needed.

### Standard Mode
| Action | Effect |
|--------|--------|
| **Left-Click** item | Equips item as a **Manual Swap** (protected while ready; verified use ends temporary protection in or out of combat, with buffs, Pause Queue and delays still respected) |
| **Right-Click** item | Equips item with a **Persistent Hold** (locks the slot against AutoQueue until manually unheld or set switched) |
| **Shift+Click** item | Links the item to chat (if chat edit box is open) |
| **Alt+Click** item | Toggles the item as "Hidden" from the breakout list (if "Allow hidden items" is enabled in Options) |

### TrinketMenu Mode (`TrinketMenuMode == "ON"`)
| Action | Effect |
|--------|--------|
| **Left-Click** item | Equips item to **Slot 13** (Upper Trinket) |
| **Right-Click** item | Equips item to **Slot 14** (Lower Trinket) |
| **Ctrl+Click** item | Equips item to Slot 13 (or Slot 14 on Right-Click) and sets a **Persistent Hold** |
| **Alt+Click** item | Toggles the item as "Hidden" from the breakout list (if "Allow hidden items" is enabled in Options) |

### General Flyout Controls
| Action | Effect |
|--------|--------|
| **Left-Click** while bank is open | Pulls item from bank to bags, or pushes to bank if already owned |
| **Shift+Left-Click** while bank is open | Equips the item directly from the bank instead of depositing/pulling it |
| **Right-Click** menu frame border | Toggles menu orientation (Vertical ↔ Horizontal) |
| **Drag** menu frame border | Re-docks the menu to a different corner of the button |

---

## 🌐 Minimap / Data Broker Button Controls

| Action | Effect |
|--------|--------|
| **Left-Click** | Opens the gear set selection menu |
| **Right-Click** | Opens the ItemRack Options window |
| **Shift+Click** | Unequips the current gear set |
| **Alt+Left-Click** | Shows hidden sets in the menu |
| **Alt+Right-Click** | Toggles ItemRack Events ON/OFF |

---

## ⌨️ Keybinds

All 20 ItemRack equipment slots can be bound directly via the native WoW interface without needing slash commands or macros.
1. Open the game window and press **Escape** -> **Key Bindings**
2. Scroll to the **AddOns** category and find the **ItemRack** section
3. Bind keys directly to specific slots (e.g., "Trinket 1", "Main Hand")

---

## 💻 Slash Commands

| Command | Effect |
|---------|--------|
| `/itemrack opt` or `/itemrack options` | Opens the Options window |
| `/itemrack debug` | Toggles the diagnostic logging framework (Silent mode by default) |
| `/itemrack debug breakouts` | Probes quick-access breakout gates, visibility, scale, alpha, mouse focus, and snapshots |
| `/itemrack debug mouse` | Captures public mouse-focus details without changing any frame's mouse handling |
| `/itemrack debug specialitems` | Independently starts/stops the same silent 120-second special-item capture included by `/itemrack debug`; starts a fresh window after expiry |
| `/itemrack special status` | Shows selected client rules and pending/recovered special-item use |
| `/itemrack special reset <itemID>` | Discards that item's special receipt; preserves equipment and manual holds, then uses normal cooldown checks |
| `/itemrack debug chat` | Toggles printing the diagnostic traces to the main chat window |
| `/itemrack dump` | Retrieves the session Event logs & active SV data into a copyable UI |
| `/itemrack equip <set name>` | Equips the specified set |
| `/itemrack smartequip <set name>` | Uses the normal set-menu action. At an open bank, withdraws the set if a needed item is banked or deposits the set otherwise. Away from the bank, honors Equip Toggle. |
| `/itemrack toggle <set name>` | Toggles the specified set on/off |
| `/itemrack toggle <set1>, <set2>` | Toggles between two sets |
| Sets → Magnifying glass | Search by item, spell or texture name or enter a texture FileDataID. Hover a numeric result to see its ID. Pick a result and click Save. |
| Custom scripts → `ItemRack.SetIcon("Standard", 135940)` | Change the saved ItemRack icon immediately, without equipping the set. Use a texture FileDataID. Item IDs and spell IDs use different numbering. Returns true on success or false and a reason for a missing set or invalid number. A valid number does not guarantee artwork exists in your client. Unsaved editor changes stay open. |
| Sets → Sync (Forever) | Click rows to toggle selections across pages. Select All covers the entire column. Clear resets that column. |
| Sync → New Set / Edit Set | Open the ItemRack editor to create a set or adjust one selected set. Save edits before transferring. |
| Sync → Import to ItemRack / Import to Blizzard | Select only the source column to create independent copies. Transfers to Blizzard may equip gear and leave the last outfit worn. Closing stops queued transfers after the current one. |
| Sync → Link | Select either side or matching names on both sides. Link creates missing copies and starts sync. Existing copies must match in name and gear. Conflicts stay selected. |
| Sync → Unlink / Review Changes | Unlink selected sets while keeping both copies, or review incoming edits for one linked set. |
| Options → Auto-link Equipment Manager sets (Forever) | Opt in once to create mirrors as you save or equip sets with their saved gear worn. Turning it off stops creating new mirrors. |
| `/itemrack integration list` | Lists Blizzard Equipment Manager set IDs and equipped status |
| `/itemrack integration preview <ID>` | Previews an import with the number of included and unavailable slots |
| `/itemrack integration import <ID>` | Copies the native set into ItemRack using base item IDs |
| `/itemrack integration export <ItemRack set>` | Creates a Blizzard set from a saved ItemRack set you are wearing |
| `/itemrack integration outfit` | Shows the active Blizzard transmog outfit |
| `/itemrack integration mirror <ItemRack set>` | Forever only. Create and link a Blizzard copy of a worn ItemRack set. Saving the linked ItemRack set updates that copy when the saved gear is worn. |
| `/itemrack integration review <ItemRack set>` | Review an incoming native edit when the original prompt was dismissed |
| `/itemrack integration unlink <ItemRack set>` | Stop sync and keep both copies |
| `/itemrack integration trace on/off` | Toggles chat reports of active outfit changes for this session |
| `/itemrack hold <slot 0-19> [itemID]` | Sets a persistent manual queue hold for a slot (locks against AutoQueue) |
| `/itemrack unhold <slot 0-19>` | Clears any manual queue hold for a slot, resuming normal AutoQueue |
| `/itemrack lock` | Locks all buttons in place |
| `/itemrack unlock` | Unlocks buttons for repositioning |
| `/itemrack reset` | Resets all buttons and positions |
| `/itemrack reset everything` | Wipes all ItemRack data and reloads UI |

---

## 🔧 Button Movement & Docking

| Action | Effect |
|--------|--------|
| **Drag** a button | Moves the entire docked button group |
| **Shift+Drag** | Moves only that individual button (breaks from dock chain) |
| Buttons near each other automatically **snap/dock** together when dropped |

---

## ⚙️ Relevant Options

| Option | Effect |
|--------|--------|
| **Disable Alt+Click** | Disables Alt+Click toggling Auto-Queue (useful for self-cast macros) |
| **Menu on Shift** | Requires holding Shift to open flyout menus (Mutually exclusive with Menu on Right-Click) |
| **Menu on Right-Click** | Opens menus on right-click instead of hover (Mutually exclusive with Menu on Shift) |
| **Use on Right-Click** | When Menu on Right-Click is off, uses the equipped item instead of advancing its queue |
| **Allow Hidden** | Enables hiding items from menus via Alt+Click |
| **Lock** | Prevents all button movement |

---

## 🔄 Auto-Queue System

The Auto-Queue system automatically swaps items based on cooldown availability:

1. **Enable Queue**: Alt+Left-Click a docked slot button, or use the Queue tab in Options
2. **Configure Priority**: In the Queue tab, rank items from highest to lowest priority
3. **Automatic Rotation**: When an equipped item goes on cooldown, ItemRack swaps to the next ready item in the queue
4. **Manual Swap Protection ("Protect Until Used")**: If you manually equip an item via Left-Click in the breakout, TrinketMenu, an `/equipslot` macro, or dragging from your bags, AutoQueue protects it while it is ready. Verified use ends temporary protection both in and out of combat. Active buffs, Pause Queue and delays still apply; afterward a ready Priority candidate may replace it even inside the used item's Swap In window. Swap In controls cooldown eligibility, independently of whether a manual choice has been used. Explicit persistent holds remain active after use, and restricted equipment swaps wait until combat ends.
5. **Persistent Hold**: Right-Clicking an item in the breakout (or Ctrl+Click in TrinketMenu mode, or `/itemrack hold`) permanently locks the slot so AutoQueue will not swap it out even on cooldown, until manually unheld.
6. **Pause Queue**: Check "Pause Queue" on items in Options to prevent them from being swapped out during use
7. **Per-Set Queues**: Gear Sets automatically save and recall which slot queues are currently enabled when you equip them

---

## ⚡ Combat Queue

If you try to swap items while in combat, ItemRack will:
1. Queue the swap for when combat ends
2. Show a small overlay icon on the slot button indicating what's queued
3. Automatically perform the swap when you leave combat

Weapon-only saved-set keybindings equip immediately through a secure action.
Enable **Full-set hotkeys swap weapons in combat** under Global Settings to give
full-set keybindings the same immediate weapon action; the remaining gear
finishes after combat. This applies only to saved-set keys assigned with the
Sets-tab **Bind Key** button. Flyout-menu selections, `/itemrack equip` macros,
events, and queue requests use the deferred planner. Combat key presses equip
rather than toggle. Rune-specific or empty-slot weapon requests also defer.
Changes to the option during combat apply when combat ends. Character-sheet and
quick-access slot overlays show each still-unmet item from a bound set request;
an overlay clears when that exact item is observed equipped or the request ends.

---

## 📝 Notes

- Most actions that modify buttons or swap gear are **blocked during combat** due to Blizzard's secure action restrictions
- The "Set Button" (slot 20) appears when you Alt+Click the character model frame
- Hidden items can still be seen by holding Alt while hovering over menus (if AllowHidden is enabled)
- TrinketMenuMode combines both trinket slots into a single menu for easier management

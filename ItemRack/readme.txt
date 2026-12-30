ItemRack Universal
==================

ItemRack is an equipment-set, quick-access, event, and cooldown-queue addon for
World of Warcraft Classic clients. One release supports:

* Classic Era, Hardcore, and Season of Discovery
* Burning Crusade Classic Anniversary
* WoW Forever/Camelot

The release archive contains two folders that must remain side by side:

* ItemRack - the always-loaded runtime
* ItemRackOptions - the load-on-demand configuration interface

Both folders belong to the same addon distribution. Do not rename either folder.


QUICK START
-----------

1. Type /itemrack opt or right-click the minimap button.
2. Open Sets, choose the slots to include, enter a name, choose an icon,select your associated spec, and
   save the set.
3. Equip a set from the minimap menu, a set button, its assigned key, or
   /itemrack equip <set name>.
4. Open Events and explicitly enable only the automatic behaviors you want.
5. Open Queue to configure cooldown-item order and per-item policies.

ItemRack can save full or partial sets. It distinguishes copies of the same
base item when their enchants, gems, suffixes, or runes differ. When an exact
saved copy is unavailable, compatibility fallbacks are used only where the
saved identity permits them.


MINIMAP AND DATA-BROKER CONTROLS
-------------------------------

* Left-click: open the saved-set menu.
* Right-click: open ItemRack Options.
* Shift-click: unequip the current set.
* Alt-left-click: show hidden sets in the menu.
* Alt-right-click: toggle all ItemRack events on or off.

Global Settings can lock the minimap button and set its menu direction to Auto,
Up, Down, Left, or Right.


QUICK-ACCESS BUTTONS
--------------------

* Alt-click an equipment slot on the character sheet to create or remove its
  quick-access button.
* Alt-click the character model to create or remove the set button (slot 20).
* Left-click an equipment-slot button to use its equipped item.
* Alt-left-click an equipment-slot button to toggle its Auto Queue.
  A mirrored slot toggles ON/OFF for the active set; its item order and settings
  still follow its master. Routine ON/OFF messages are silent by default; /itemrack debug chat
  enables them for troubleshooting. Turning Auto Queue off does not cancel a swap
  already pending for that slot.
* Alt-right-click an equipment-slot button to open its Queue configuration.
* Shift-left-click an equipment-slot button while chat input is open to link
  the equipped item.
* Drag an unlocked button to move its docked group. Shift-drag moves only that
  button and breaks it away from the group.

Right-click behavior for equipment-slot buttons follows Global Settings:

* Menu on Right-Click opens the flyout.
* Otherwise, Use on Right-Click uses the equipped item.
* With both settings off, right-click advances to the next valid queue item.

Set button controls:

* Left-click equips the current set, or toggles it when Equip Toggle is enabled.
  In a hybrid state, left-click instead selects the detected gear set and its
  queues (see HYBRID SET STATE below).
* Right-click opens the set flyout when Menu on Right-Click is enabled;
  otherwise it opens Options.
* Shift-left-click unequips the current set.
* Alt-left-click toggles ItemRack events.
* Alt-right-click opens the Sets tab.

Button size, scale, alpha, spacing, breakout spacing, docking, visibility, and
tooltip behavior are configurable in Options.


FLYOUT MENUS AND BANKS
----------------------

* Click an item or set to select/equip it.
  In standard mode, left-click makes a temporary manual choice; right-click
  equips with a persistent queue hold. With TrinketMenu Mode on and both trinket
  buttons present, left/right-click chooses slot 13/14; Ctrl-click adds a hold.
* Shift-click an item while chat input is open to link it.
* Alt-click an item to hide or unhide it when Allow Hidden is enabled.
* Hold Alt while opening a menu to include hidden entries.
* Right-click the menu frame to switch between vertical and horizontal layouts.
* Drag the menu border to dock it to another side of its button.

While the bank is open, banked entries receive a distinct border. A normal
click transfers an item or set between bank and bags according to where it is
currently stored. Shift-click requests direct equipping instead. Transfers
stop with a message when the destination has no free space.


AUTO QUEUE
----------

Auto Queue replaces equipped items as cooldown availability changes.

1. Enable a slot with Alt-left-click or from the Queue tab.
2. Arrange items from highest to lowest preference.
3. Configure item policies such as Priority, Pause Queue, Burn on Use, and
   timing delays.
4. Use the stop marker when lower entries should remain outside automatic
   selection. If it was removed, use Add stop marker to restore it.

Queues may be global or saved per set. Owner, item order, enabled state,
policies, and custom icons are resolved together so a set or event transition
does not combine unrelated queue state. The icon picker can search item names,
texture names, spell names, and spell IDs, including supported cross-class
spell artwork for the running client family.

Queue matching is exact-item aware. Different enchants, gems, suffixes, and
runes do not incorrectly burn or replace one another. Saved unavailable items
remain editable and the open bank is recognized without treating bank-only
items as carried queue candidates.

Master / mirrored queues [Character-specific; per-set queues required]:

* In the Queue panel, select the set and slot to edit, enable Sync with set,
  and choose the master set. That slot mirrors the master's item order, stop
  marker, policies and icons. Chains resolve to the final master; cycles fall
  back to the local queue rather than looping.
* First linking copies the chosen master's current Auto Queue ON/OFF state
  once. Afterward Alt-click and Auto Queue This Slot save ON/OFF independently
  for the follower. Master state changes and choosing a different master while
  linked preserve that choice. Unsyncing and linking again initializes anew.
  Existing mirrors initialize once from their previously effective state on
  upgrade, then retain the local choice across reloads and set saves.
* Mirrored item order, policies and icons are read-only; edit the master to
  update followers. Turning sync off copies the effective queue and retains
  the follower's switch; deleting a provider preserves its followers' effective
  settings. Editing queues does not itself equip the edited set.
* With Use per-set queues OFF, all sets use the normal editable global queues
  and global ON/OFF state. Saved per-set links and switches are inactive until
  per-set queues are enabled again. Enable AutoQueue also needs to be ON for
  automatic selection to run.

Manual choices and holds:

* Manual swaps from ItemRack, macros, bags or TrinketMenu are protected while
  ready, including the equip cooldown. A verified item use ends temporary manual
  protection both in and out of combat. Active buffs, Pause Queue and delays
  still keep the item equipped as configured. Once those restrictions end, a
  ready Priority replacement can take over even if the used item's cooldown
  falls inside its own Swap In window. Swap In controls cooldown eligibility;
  larger values allow an item to become eligible earlier, rather than extending
  temporary protection after use. Restricted swaps wait until combat ends.
* A persistent hold also blocks replacement while the item is on cooldown.
  Clear it with /itemrack unhold <slot>, a normal manual item selection, or a
  set change affecting that slot. Replacing the item externally starts a new
  temporary choice instead of inheriting the old persistent hold.
* Holds are runtime choices, not saved policies; they do not survive /reload.
  Pause Queue is the separately saved per-item policy.

Special item usage:

  * ItemRack loads the item-rule table for the detected game version. Rules are
    built-in item/slot data, not another per-character checkbox. Only actual
    exceptions have entries: four on Era/Hardcore/SoD, two on TBC and two on
    Forever (five distinct item IDs across clients). Ordinary on-use items use
    normal cooldown/effect handling; research and bag-only lists are not loaded.
  * For the three Dragonlings on Era and Arcanite Dragonling on Forever, a
    matching successful summon after an observed use attempt can end temporary
    protection before the native cooldown starts. The used item stays ineligible
    for automatic reselection while its cooldown is pending. Actual buffs,
    Pause/Delay, persistent holds and combat restrictions still apply. TBC uses
    its normal native cooldown path.
  * A shared game cooldown is a lockout, not proof that every affected item
    was used. Different item IDs keep separate full cooldowns and confirmed-use
    receipts. A rejected Dragonling attempt during another guardian's short
    lockout does not release protection or burn it. The game lockout still
    affects readiness. Explicit dependency proxies keep their intended behavior.
  * Equipment-use hooks accept numeric slot text as well as numbers. Dump
    diagnostics include manual choice/persistent holds and spell event types.
  * Confirmed special-item use is saved per character and restored after normal
    reload/relog before queues resume, even if the item is now in a bag. Recovery
    does not repeat swaps, clear new manual holds, burn again or add notifications.
    A real cooldown observation reconciles pending use; a confirmed arena reset
    clears it. ItemRack does not invent readiness from the summon's duration.
  * /itemrack special status shows pending/recovered use. If evidence remains
    unresolved, /itemrack special reset <itemID> discards only that item's special
    receipt; normal cooldown checks then apply. It does not force a swap or clear
    your manual holds. The review timer alone never makes an item ready.
  * /itemrack debug includes special-item capture when enabling all debugging;
    /itemrack debug specialitems can toggle that capture independently. Both
    start the same silent 120-second window; run the dedicated command again
    after expiry to start a fresh window. Other debug layers remain enabled
    until toggled off. /itemrack debug status shows the actual capture window.
  * The capture records relevant player events, use hooks and cooldown
    observations. Collect /itemrack dump
    after the problem; capture a dump before and after reload when testing that
    boundary. Routine chat stays quiet unless debug chat is explicitly enabled.
    The addon contains no fake items or in-game test harness.
  * Ordinary player effects stay protected through the shared aura checks;
    casting/channeling blocks automatic selection through shared casting state.
    Boots, Mortar and other normal on-use items need no special rule.
    Mind Control Cap (10726) checks charm 13181 on the controlled pet, never
    merely the existence of any pet. TBC Serpent-Coil Braid (30720) uses its
    mana-gem cooldown/buff dependency. Manual swaps remain deliberate.
    Charges, random outcomes and cosmetic companions do not by themselves
    require special handling or create an indefinite hold.


HYBRID SET STATE
----------------

When both AutoQueue and "Use per-set queues" are enabled, the selected set
remains the queue authority if manual gear changes match another saved set
(displaying Active Queue Set on the left | Detected Gear Set on the right) or
leave gear unmatched (Custom Hybrid Split: Active Queue Set | Custom icon with
"Custom" text). Tooltips identify both the active queue and equipped state;
Left-click slot 20 to switch cleanly to the detected set or re-equip the active
queue set from Custom. Returning to the selected set's gear clears the hybrid
indicator. When "Use per-set queues" or AutoQueue is disabled (Global Queues),
hybrid splitting is off: matching another saved set adopts it cleanly and
unmatched gear shows the standard solid "Custom" icon.


COMBAT, CASTING, AND DEFERRED SWAPS
----------------------------------

Ordinary swaps that the client does not permit during combat, casting, loading,
or item locks remain queued and reconcile when the restriction ends. ItemRack
uses observed equipment transactions and rolls back incomplete multi-step set
changes instead of assuming submitted pickup calls succeeded.

Weapon-only saved-set keybindings can equip through secure actions during
combat. Enable Full-set hotkeys swap weapons in combat in Global Settings if
full-set keybindings should equip their weapon portion immediately; the
remaining gear finishes after combat. This works only for a saved-set key assigned with Sets > Bind Key.
Flyout-menu selections, /itemrack equip macros,
events, and queues are ordinary requests and wait until combat ends. Combat key
presses equip rather than toggle. Character-sheet slots and created quick-access
buttons show the requested item while any part of that bound set remains pending.
An icon clears when its exact item is observed equipped or the request ends.

Rune-specific weapons, empty weapon slots, ordinary menu requests, and ordinary
Queue requests wait for the normal deferred planner. Newer manual choices and
explicit toggle-off actions replace stale pending automatic work.

On Forever, ItemRack snapshots every configured quick-access equipment breakout
while item data is public. Entering combat reuses that last successful list so
restricted live bag data cannot replace usable rows with only Empty Slot. A
combat flyout choice still waits in the normal deferred queue until combat ends.


EVENTS
------

ItemRack supports Buff, Stance, Zone, Specialization, and Script events.
Packaged examples include mounting, movement, drinking, class forms/stances,
specializations, PvP/raid zones, and script demonstrations.

Assign a saved set to an event and explicitly enable that event in the Events
tab. Linking a set to a specialization does not silently enable automatic
specialization swaps. Buff/mount events can be limited to movement and can use
the stop-delay and PvP-instance options exposed by the editor.

Automatic events use ordered, per-slot ownership. Overlapping events and sets
can restore the correct lower-priority or manually selected gear without the
old requirement to design non-overlapping sets. Manual equipment choices
release conflicting automatic ownership.


SCRIPT-EVENT SAFETY
-------------------

Script events execute Lua with addon privileges. A valid script saved through
ItemRack's editor receives approval for its exact name, trigger, and source.
A script inserted or changed outside that interface remains disabled until the
player gives explicit approval in ItemRack. Changing approved source invalidates
the approval, and rejected or invalid additions are not persisted as enabled.

Inside a Script event, use:

  EquipEventSet("set name")
  UnequipEventSet()

The event-local EquipSet/UnequipSet compatibility functions are routed through
the same ownership system for ordinary use. Calling ItemRack.EquipSet or
ItemRack.UnequipSet directly is the low-level path and is not automatically
owned by the Script event.

WoW addons share a Lua environment, so no addon can completely sandbox a
hostile addon or WeakAura. Remove untrusted code that introduced a malicious
script.


SLASH COMMANDS
--------------

/itemrack
  Show the common commands.

/itemrack opt
/itemrack options
  Open ItemRack Options.

/itemrack equip <set name>
  Equip a saved set.

/itemrack smartequip <set name>
  Use the normal set-menu action. At an open bank, withdraw banked gear
  if the set needs it or deposit the set otherwise. Away from the bank,
  honor Equip Toggle.

/itemrack toggle <set name>
  Equip or unequip a saved set.

/itemrack toggle <set one>, <set two>
  Switch between two saved sets.

/itemrack hold <slot 0-19> [itemID]
  Persistently hold the currently worn or specified item against Auto Queue.
  This records a hold; it does not equip the specified item.

/itemrack unhold <slot 0-19>
  Clear that slot's manual hold so normal Auto Queue evaluation can resume.

/itemrack lock
/itemrack unlock
  Lock or unlock quick-access buttons.

/itemrack reset
  Reset quick-access buttons and positions.

/itemrack reset everything
  Erase ItemRack settings, sets, queues, and events, then reload the UI.

/itemrack debug
  Toggle all diagnostic categories in silent mode.

/itemrack debug chat
  Toggle live diagnostic output in chat.

/itemrack debug status
/itemrack debug clear
/itemrack debug breakouts
/itemrack debug audit
/itemrack debug help
  Inspect diagnostics, clear recorded data, probe quick-access breakout
  render blockers, audit SavedVariables, or list diagnostic commands.

/itemrack debug <tag>
  Toggle one of: events, equip, queue, combatqueue, api, ui, combat, breakouts, or specialitems.

/itemrack dump
  Open a copyable support report containing version/build information, client
  state, event ownership, equipment transactions, queue state, locks, and
  recent diagnostics: exactly the latest 500 activity lines and up to 256
  special-item trace entries, alongside the state sections. Review before
  sharing because reports can include set names and item information.

/itemrack dump tooltips
  Export only the current tooltip anchor capture, including all retained
  samples. Each sample is one row; caller IDs refer to unique stacks printed
  once below the rows. No bag, saved-set or unrelated log tables are included.
  Safe Previous/Next pages appear only if needed. Export does not clear or
  restart the capture. Use /itemrack debug tooltips before reproducing a
  comparison-position problem, then dump before reload/relog.

/itemrack dump full
  Export every retained activity line (up to 5,000), queue-recorder entry and
  special-item trace entry with the same state sections. Full reports have
  Previous/Next buttons and a page counter. Copy each page in order into the
  same text file; each page is selected for CTRL+C. Pagination keeps one large
  report from becoming one oversized EditBox. Normal dump remains one view.

  Special capture retains up to 2,048 detailed entries for its usual 120-second
  window. Normal dumps include only the latest 256; full dumps include all
  retained entries. Omitted/exported/retained and overwritten counts explain
  any gaps. Full means all currently retained data, not discarded older data.
  Run the capture before reproducing the issue and dump before reload/relog.
  Closing the report releases its page snapshot without clearing diagnostics.

  Breakout discovery is recorded automatically, even with debug off. For a
  combat-only empty menu, hover the same button before and during combat, then
  run /itemrack dump before reloading or relogging. The report keeps per-slot
  discovery/filter results and sampled public tooltip rejection text, cache
  changes, rendering stages, client build, custom-icon switches and loaded
  addon names. Secret/inaccessible values are marked rather than printed.
  /itemrack debug clear intentionally clears this evidence for a fresh test.

For a possibly covered or unresponsive quick-access button, leave the mouse
over it and run /itemrack debug mouse. Try Alt-left-click, then run /itemrack
dump before reloading. BUTTON INPUT DIAGNOSTICS records received clicks and
bounded focus snapshots (frame names, parents, opacity and queue state), even
with debug off. No frame scripts or mouse settings are changed. A focus frame
name is not proof of addon ownership; a missing click receipt needs comparison
with /fstack or a separate addon-isolation test. Debug clear erases this evidence.


MACRO FUNCTIONS
---------------

EquipSet("set name")
UnequipSet("set name")
ToggleSet("set name")
IsSetEquipped("set name")

The ItemRack.EquipSet, ItemRack.UnequipSet, ItemRack.ToggleSet, and
ItemRack.IsSetEquipped forms are also available. The short global names are
assigned at login for macro compatibility.


COMPLETE SETTINGS REFERENCE
---------------------------

Scope terms used below:

* Character-specific settings are stored separately for each character.
* Account-wide settings are shared by characters using the same WoW account.
* Fresh-profile default is the value used before an existing saved setting or
  Blizzard setting overrides it.

Quick-Access Buttons:

* Lock quick-access layout [Character-specific; Fresh-profile default: OFF] Prevents
  quick-access buttons, menus, and the minimap button from being moved.
* Button scale [Character-specific; Fresh-profile default: 1.00; range:
  0.50-2.00] Scales dockable equipment-slot buttons. It is combat locked.
* Set button scale [Character-specific; Fresh-profile default: 1.00; range:
  0.50-4.00] Independently scales only the Equip 20 set button. Existing
  profiles initially inherit their current Button scale. It is combat locked.
* Button spacing [Character-specific; Fresh-profile default: 4; range: 0-24]
  Sets padding between docked quick-access buttons. It is combat locked.
* Transparency [Character-specific; Fresh-profile default: 1.00; range:
  0.10-1.00] Sets quick-access button and menu opacity.
* Show key bindings [Account-wide; Fresh-profile default: OFF] Draws assigned
  keys on ItemRack quick-access buttons.
* Use on Right-Click [Account-wide; Fresh-profile default: OFF] Uses the equipped
  item when an equipment button is right-clicked instead of advancing its queue.
* Disable Alt+Click [Account-wide; Fresh-profile default: OFF] Stops Alt-click on
  quick-access equipment buttons from toggling their Auto Queue, allowing that
  key combination to be used for actions such as self-cast. It is combat locked.
* Hide out of combat [Account-wide; Fresh-profile default: OFF] Hides docked
  quick-access buttons when the character is not in combat. It is combat locked.
* Hide during pet battles [Account-wide; Fresh-profile default: ON] Hides
  quick-access buttons during pet battles.
* Hide in arenas [Account-wide; Fresh-profile default: OFF] Hides docked buttons
  and closes their flyout in arena instances. It is combat locked.

Breakouts & Flyout Menus:

* Quick-access breakout side [Character-specific; Fresh-profile default:
  Saved] Saved retains each button group's dragged side. Top, Bottom, Left,
  or Right chooses which edge of quick-access equipment buttons item lists
  attach to, combining with Quick-access breakout direction and menu wrapping
  so wrapped rows or columns advance outward away from the button. It is combat
  locked.
* Quick-access breakout direction [Character-specific; Fresh-profile default:
  Saved] Saved retains each button group's dragged direction. Up, Down, Left,
  or Right overrides which direction item lists grow from quick-access equipment
  buttons. It does not affect the set button, minimap list, or character-sheet
  menus and is combat locked.
* Menu scale [Character-specific; Fresh-profile default: 0.85; range:
  0.50-2.00] Scales flyouts relative to their owner button.
* Breakout spacing [Character-specific; Fresh-profile default: 4; range: 0-24]
  Sets padding between flyout entries independently of Button spacing. It is
  combat locked.
* Quick-access/set menu wrap [Character-specific; Fresh-profile default: OFF] Uses a fixed
  row or column length for quick-access and saved-set flyouts instead of the
  automatic screen-aware layout.
* When to wrap [Character-specific; Fresh-profile default: 3; range: 1-30]
  Supplies the fixed item count for Quick-access/set menu wrap or Char sheet
  wrap control beside it.
* Require Shift for breakouts [Account-wide; Fresh-profile default: OFF] Opens flyouts only
  while Shift is held.
* Menu on right click [Account-wide; Fresh-profile default: OFF] Opens item and
  set flyouts with right-click rather than hover. Enabling it disables Menu on
  Shift; Alt-right-click remains the configuration action.
* TrinketMenu mode [Account-wide; Fresh-profile default: OFF] Combines both
  trinket flyouts: left-click equips the upper slot and right-click the lower.
* Anchor other trinket [Account-wide; Fresh-profile default: OFF; requires
  TrinketMenu mode] Anchors that combined flyout to the lower trinket instead.
* Shift+Click keeps breakout open [Account-wide; Fresh-profile default: OFF]
  Lets Shift+Left-Click on quick-access item buttons (slots 0-19) lock or
  unlock that slot's breakout menu open (including in combat; links items when
  chat is open) while hovering other slots still opens normal flyouts on top.
* Allow empty slots [Account-wide; Fresh-profile default: ON] Adds an unequip
  choice to applicable item flyouts.
* Allow hidden items [Account-wide; Fresh-profile default: ON] Allows Alt-click
  to hide or reveal flyout entries; holding Alt while opening includes hidden
  entries.
* Hide non-soulbound items [Account-wide; Fresh-profile default: OFF] Omits currently
  tradable gear from equipment flyouts.
* Hide equipped items [Account-wide; Fresh-profile default: OFF] Omits bag and bank
  items from a slot's breakout menu when an identical copy is already equipped in
  that slot.
* Custom icons in item flyouts [Character-specific; Fresh-profile default: OFF]
  Shows queue custom icons in quick-access and character-sheet flyouts; set
  editing continues to show the real item artwork.

Character Sheet:

* Character sheet menus [Account-wide; Fresh-profile default: ON] Opens ItemRack
  item flyouts while hovering character equipment slots.
* Left slots: menu on right [Account-wide; Fresh-profile default: ON; requires
  Character sheet menus] Opens left-column character-slot flyouts inward on the
  right side.
* Right slots: menu on left [Account-wide; Fresh-profile default: OFF; requires
  Character sheet menus] Opens right-column character-slot flyouts inward on the
  left side.
* Char sheet wrap [Character-specific; Fresh-profile default: OFF] Uses a fixed
  row or column length for character-sheet slot flyouts.
* Custom icons on character sheet [Character-specific; Fresh-profile default:
  OFF] Replaces ItemRack-managed character-slot artwork with the active queue
  item's custom icon without changing item identity or tooltips.

Sets, AutoQueue & Events:

* Auto-link Equipment Manager sets [Forever; Character-specific; Fresh-profile
  default: OFF] Creates a linked Blizzard copy when you save or equip an ItemRack
  set with its saved gear worn. Existing Blizzard sets with the same name are
  kept. Turning this option off stops creating new links.
* Enable automatic events [Character-specific; Fresh-profile default: ON] Enables the
  character's configured automatic gear events. Individual events must also be
  enabled.
* Enable AutoQueue [Character-specific; Fresh-profile default: ON] Allows
  enabled cooldown queues to select replacement items.
* Use per-set queues [Character-specific; Fresh-profile default: OFF;
  requires Enable AutoQueue] Stores queue order, policies, icons, and enabled
  state with each saved set instead of using only Global Queues.
* Pause applies to all sets [Account-wide; Fresh-profile default: ON] When on,
  /itemrack pause holds a slot in every set. When off, the pause only applies while
  the set it was used in is still active.
* Inherit previous set queues [Character-specific; Fresh-profile default: ON]
  Lets partial sets inherit queue context for untouched slots from the prior
  active set.
* Full-set hotkeys swap weapons in combat [Account-wide; Fresh-profile default:
  OFF] Applies only to saved-set keys assigned with Sets > Bind Key. Weapon-only
  bound sets already use a secure combat action. When enabled, a bound full set
  equips slots 16-18 immediately and queues its other gear. Flyout clicks,
  /itemrack equip macros, events, and queues still wait until combat ends.
  Rune-specific and empty-slot weapon requests also wait.
* Repeat set to restore gear [Account-wide; Fresh-profile default: OFF] Makes an
  already-equipped set request restore its remembered prior gear. Secure combat
  hotkey presses always retain equip intent.
* Equip in options [Account-wide; Fresh-profile default: OFF] Equips items and
  sets when they are selected in the Sets editor.

Cooldowns & Notifications:

* Cooldown numbers [Account-wide; Fresh-profile default: OFF] Draws remaining
  cooldown time over ItemRack item buttons.
* Large numbers [Account-wide; Fresh-profile default: OFF; requires Cooldown
  numbers] Uses the larger countdown font.
* Large number font [Account-wide; Fresh-profile default: Friz Quadrata; requires
  Large numbers] Chooses the font for large cooldown numbers: Friz Quadrata, Arial
  Narrow, Morpheus or Skurri. Click the button to cycle through them.
* Countdown at 90 [Account-wide; Fresh-profile default: OFF; requires Cooldown
  numbers] Changes the display from minutes to seconds at 90 seconds rather than
  at 60 seconds.
* Notify when ready [Account-wide; Fresh-profile default: ON] Announces when an
  ItemRack-tracked used item becomes ready.
* Notify at 30 seconds [Account-wide; Fresh-profile default: OFF] Announces when a
  tracked cooldown reaches 30 seconds.
* Notify chat also [Account-wide; Fresh-profile default: OFF] Copies enabled
  cooldown notices to chat in addition to floating combat text when available.

Tooltips:

* Show tooltips [Account-wide; Fresh-profile default: ON] Enables ItemRack-owned
  tooltips.
* Tooltips beside buttons [Account-wide; Fresh-profile default: OFF; requires Show
  tooltips] Anchors ItemRack tooltips beside the hovered button; it does not
  follow the mouse cursor. Leave this OFF to use WoW's default placement or let
  a tooltip addon such as TipTac control positioning, including Mouse Anchor.
  Same-owner item refreshes preserve that placement. Character-sheet breakouts
  retain their separate placement rules to avoid covering the item list.
  For comparison-position problems, /itemrack debug tooltips records anchor
  writers and rendered position/size changes for up to ten seconds or 128
  changes. Hover the affected item, then use /itemrack dump tooltips to copy
  every retained entry without unrelated state tables. Normal dump includes
  the latest 16; dump full includes the full trace and all other diagnostics.
  Stop early with
  /itemrack debug tooltips stop. This capture only reads ItemRack tooltip
  context; it does not reposition frames or change TipTac settings/files.
* Always compare breakout items [Account-wide; Fresh-profile default: OFF;
  requires Show tooltips] Requests the equipped-item comparison beside ItemRack
  flyout rows even when the WoW client normally requires its comparison
  modifier. Turning it off follows the client's comparison CVar and modifier.
  When the client already supplies a comparison during the current item
  refresh, ItemRack preserves it rather than requesting a duplicate rebuild.
  Menu on Shift still suppresses comparisons while opening a flyout to avoid
  overlapping tooltips.
* Show set info in tooltips [Account-wide; Fresh-profile default: OFF; requires
  Show tooltips] Lists public saved sets containing the hovered exact item.
* Highlight set mismatches [Account-wide; Fresh-profile default: OFF;
  requires Show tooltips] Colors set members orange when they are carried but
  not equipped.
* Tiny Tooltips [Account-wide; Fresh-profile default: OFF; requires Show
  tooltips] Condenses all ItemRack item tooltips to key name, cooldown, and
  durability information.
* Tiny Tooltips on Quick Access Only [Account-wide; Fresh-profile default: OFF;
  requires Show tooltips] Limits condensed tooltips to quick-access controls and
  leaves character-sheet flyouts full size. It is mutually exclusive with Tiny
  Tooltips.
* Quick Access Sub Menus Only [Account-wide; Fresh-profile default: OFF;
  requires Tiny Tooltips on Quick Access Only] Limits condensation to flyout
  rows rather than the owning slot button.
* Disable tooltips in combat [Account-wide; Fresh-profile default: OFF; requires
  Show tooltips] Suppresses ItemRack button and flyout tooltips during combat.

Minimap & Options Window:

* Show minimap button [Account-wide; Fresh-profile default: ON] Shows the
  LibDataBroker minimap launcher.
* Show minimap tooltip [Account-wide; Fresh-profile default: ON; requires Show
  minimap button] Displays launcher mouse-control help.
* Lock minimap button [Account-wide; Fresh-profile default: OFF; requires Show
  minimap button] Prevents the launcher from being dragged independently.
* Minimap set-menu direction [Account-wide; Fresh-profile default: Auto]
  Chooses Auto, Up, Down, Left, or Right for the minimap or broker saved-set
  list. Auto chooses up or down from the cursor's screen height and does not
  affect item breakouts or character-sheet menus.
* Default size [Character-specific; Fresh-profile default: ON] Uses 100 percent
  Options-window scale. Default size, Bigger, and Biggest are mutually
  exclusive.
* Bigger [Character-specific; Fresh-profile default: OFF] Uses 130 percent
  Options-window scale.
* Biggest [Character-specific; Fresh-profile default: OFF] Uses 160 percent
  Options-window scale.

Actions & Maintenance:

* Slot Key Bindings [Character-specific action] Opens the equipment-slot binding
  picker. Saved-set bindings instead use the Sets-tab Bind Key button.
* Sound Settings [Account-wide] Opens the event sound editor. Disable Swap Sounds
  uses LibSoundIndex to briefly suppress known sound files for the items involved
  in each move. Unrelated files remain audible. Per-event sound applies the same
  suppression to one event. Swaps work with normal audio without the library or
  a matching item entry.
* Reset Buttons [Character-specific destructive action] Removes quick-access
  buttons and restores their layout, opacity, and scale defaults; it does not
  delete saved sets.
* Reset Events [Account-wide destructive action] Offers restoration or reset of
  event definitions and character event assignments.
* Reset Everything [Character and account destructive action] Erases ItemRack
  settings, sets, queues, and events and reloads the UI.

Set editor:

* Show SoD rune icons [Blizzard client setting; Fresh-profile ItemRack display:
  OFF] Controls Blizzard's always-show rune setting and ItemRack rune markers on
  supported Season of Discovery clients.
* Show Helm and Show Cloak [Character appearance controls] Save the current
  visibility choices with a set.
* Primary Spec and Secondary Spec [Character-specific set association] Link one
  saved set to a specialization event. Saving an association does not silently
  enable the global event system.
* Hide Set [Character-specific set property; Fresh-profile default: OFF] Omits
  the set from normal flyouts; hold Alt to include hidden sets.
* Sync [Forever] Opens the docked Equipment Manager Sync side breakout beside
  the Sets tab with auto-updating, mouse-wheel scrollable ItemRack and Blizzard
  set lists. Use Link/Unlink to connect or disconnect sets (unlinking keeps both
  copies and opts out of automatic linking), Sync to push/reconcile changes,
  Add (> / <) to copy without linking, and Remove to delete a set. Double-click
  an ItemRack row to load it into the Sets editor; right-click to clear selection.
* Icon search [Set editor icon grid] Click the magnifying-glass button in the
  first cell of the set icon grid to search icons by name or texture FileDataID.
  Custom scripts can also update a saved set's icon directly with
  ItemRack.SetIcon(setName, fileDataID).
* Bind Key [Character-specific binding] Assigns the secure saved-set action used
  by combat-capable weapon hotkeys. A chat macro containing /itemrack equip is not the same action
  and cannot perform protected equipment changes in combat.

Queue editor:

The compact row labels are Priority, Pause Queue, Burn, Swap in, and sec. The
slot and set controls use Auto Queue This Slot and Hide respectively.

* Auto Queue This Slot [Character-specific or per-set; Fresh-profile default:
  OFF per slot] Enables automatic selection for the set being edited, or the
  global queue when Use per-set queues is OFF. A newly mirrored slot starts
  with its chosen master's current switch, then saves its own choice.
* Item delay [Queue-item policy; Fresh-profile default: 0 seconds] Delays when a
  candidate becomes eligible after its cooldown state permits it.
* Priority [Queue-item policy; Fresh-profile default: OFF] Prefers the entry when
  it is otherwise eligible.
* Pause Queue [Queue-item policy; Fresh-profile default: OFF] Keeps the entry
  equipped rather than immediately advancing below it.
* Burn on Use [Queue-item policy; Fresh-profile default: OFF; UI label: Burn]
  Advances after ItemRack observes use of that exact item copy.
* Custom Swap In [Queue-item policy; Fresh-profile default: OFF; UI label: Swap
  in] Uses the adjacent seconds field for a custom eligibility delay.
* Add stop marker [Queue structure action] Restores one deleted stop marker at
  the end of the current queue; move it with the arrows to exclude entries below
  it from automatic selection.

Event editor:

* Name of event and Type of event identify an account-wide event definition.
  Renaming or changing type can change which character assignment it owns.
* Any mount matches any recognized mount aura instead of a named buff.
* Unequip when buff fades, Unequip on leaving stance, Unequip on leaving zone,
  and Unequip when leaving spec restore the event stack when that condition
  stops.
* On Movement requires movement before a matching mount/buff event equips.
* 0.5s Stop Delay waits briefly after movement stops before restoring gear.
* Except in PVP instances and Except in PVE instances suppress eligible event
  types in those instance categories.
* Event Trigger names the WoW event delivered to an advanced Script event.
* Event Script contains privileged Lua. Test immediately executes the current
  editor source after confirmation; saving approves that exact name, trigger,
  and source. Later external changes invalidate approval.

Set, Queue, and event assignments refer to the current character's ItemRack sets
even when their reusable event definitions or global settings are account-wide.


SUPPORT
-------

When reporting a problem, include:

* Client family and client build
* ItemRack version
* Exact reproduction steps
* Expected and actual set names
* Relevant item links, enchants, gems, suffixes, or runes
* Full Lua error text
* Reviewed /itemrack dump output

Project and releases:
https://github.com/Bl4ut0/ItemRack-Universal

CurseForge:
https://www.curseforge.com/wow/addons/itemrack-universal

Original ItemRack author: Gello
Classic maintainers: Rottenbeer and Roadblock
Anniversary and Universal maintenance: Bl4ut0

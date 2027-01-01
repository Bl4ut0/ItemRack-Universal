# Automated Testing

## Native trinket pings

The existing `.tools/test_forever_combat_menu_lua.js` suite runs two cases:
- `reported-flyout-ping-click-through`: receivers register with public `C_Ping`
  available and secure-only `C_PingSecure` absent. This reproduces the original
  setup failure and guards against pings falling through to the world.
- `native-trinket-flyout-pings`: production button creation and item resolution
  cover equipped buttons, independent hover/pinned flyouts, refreshed/reused
  rows, invalid/empty/set rows, missing APIs and read-only combat lookups.

The capability check must use public `C_Ping.SendMacroPing`; the actual sending
is handled by Blizzard through its native ping key, with no ItemRack binding.
The user reported the preceding build working on Forever/Camelot. After this
native-only cleanup, retest the normal ping key on ready/on-cooldown carried
trinkets, equipped buttons and pinned flyouts, including in combat and after
swaps. Native hit testing, messages and item eligibility are client-only checks.

Run the complete release gate from the repository root:

```powershell
npm test
```

Run only the deterministic many-set workloads:

```powershell
node tests/test_large_profiles_lua.js
```

Run the focused Queue editor validation group with:

```powershell
npm run test:queue-editor
```

This executes the existing picker, item-identity and queue-migration suites;
all three also run in `npm test`. Named icon cases cover global edit/reset,
editing and saving an inactive set, rejecting a picker opened before a queue
snapshot was replaced, partial final pages, and unchanged final equipment and
queue scopes. `queue-icon-legacy-migration` checks both scopes and independent
recovery backups; `queue-icon-savedvariables-load` loads a representative saved
Lua chunk in a fresh environment and checks migration idempotence. The saved
chunk models persisted values; it does not exercise WoW's SavedVariables writer
or replace the reload/relog acceptance checks in `BETA_TEST_CHECKLIST.md`.

The focused script-event trust test can be run independently with:

```powershell
node .tools/test_script_event_approval_lua.js
```

It executes the production event dispatcher and verifies interface approval,
exact prompted approval, first-use blocking, mutation rollback,
time-of-check/time-of-use rejection, logout persistence cleanup,
packaged-script matching, and malformed or oversized input removal.

The many-set suite executes the production Lua reducers and transaction engine
through Fengari. It does not replace the focused regression files under
`.tools`; it adds long-lived profile shapes and operation sequences that are
hard to reproduce manually on a character with only a few saved sets.

## User-report regression workflow

January 1, 2027. In `.tools/test_script_event_approval_lua.js`, both
`legacy-alt-first` and `alt-declines-shared-script` reproduced deletion before
their fixes. The first models a 4.60 account without retention records and
checks that later injections are discarded. The second declines the real
prompt on an alt and checks source, approval and enablement after switching
back. In WoW, verify an alt-first upgrade on a backed-up profile, decline on
the alt, restart and confirm the main's event still runs and the alt's does not.

December 30, 2026 Darren mount-set stuck report (WoW Forever, On Movement + Any mount): after mounting and moving, the mount set could remain equipped while dismounted, stopped, and fighting. A later mount/move/stop cycle then kept the mount set because the restore snapshot had recorded the already-worn mount items. Named permanent regression `reported-mount-set-stuck-automation` in `.tools/test_mount_movement_lua.js` failed on upstream `dev` 73e4c45 for missed `PLAYER_STOPPED_MOVING` with readable speed, dropped stop events during automatic-swap holds and unreadied bags, late lockdown after `PLAYER_REGEN_ENABLED`, orphaned mount-set items while dismounted, remount/move/stop after that stuck state, and reload while dismounted in the mount set. The same suite covers the happy-path mount/move/stop/dismount cycle, secret-speed movement events, combat deferral, and a manual primary-set hotkey. Offline Fengari models production `ProcessBuffEvent`, `CheckForMountedEvents`, `PushEvent`/`PopEvent`, `TryReconcileEventFrames`, `EquipSet`, `OnLeavingCombatOrDeath`, and `DelayedCombatQueue`; it does not prove live Forever event ordering. Client acceptance: on Forever 1.60.x with Any mount + On Movement, mount and move, stop, dismount, take a fight that forces a dismount, `/reload` while wearing the mount set dismounted, and confirm the pre-mount set returns without the primary-set hotkey.

December 30, 2026 Forever Biome `OutOfCombatOnly` combat refresh: `ProcessBiomeEvent` already treated combat as an exclusion, but production never called it on `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED`. `.tools/test_biome_events_lua.js` now drives `OnEnteringCombat` and `RunAllEvents("OnLeavingCombatOrDeath")` and failed before those hooks existed. Live Forever acceptance: stand in a city with an Out of Combat Only social biome set, enter combat, leave combat, and confirm the social set drops and returns without zoning.

December 30, 2026 Forever secret channel names: `OnCastingStop` compared `UnitChannelInfo("player")` to the stored channel spell. `.tools/test_event_integration_lua.js` case `forever-secret-channel-name` fails if that comparison runs on a secret value, and passes when the secret is ignored and the casting hold still clears. Live Forever acceptance: channel a spell and confirm no secret-value Lua error when the channel ends.

December 29, 2026 Quest 3321 (`"Did you lose this?"` / Glimmering Mithril
Insignia) `invalid capture index` report: the user reported
`ItemRack.lua:4325: invalid capture index` from `RefreshQuickAccessMenuSnapshots`
(called by `InitButtons` on login/reload and on bag/bank updates) after turning
in Quest 3321. In `v4.60`, line 4325 is
`string.match(txt, ItemRack.MIN_SKILL_PATTERN)` inside `PlayerCanWear`. Locales
that use positional printf tokens in Blizzard `GlobalStrings` (such as `deDE`
`ITEM_MIN_SKILL = "Benötigt %1$s (%2$d)"` and
`ITEM_REQ_REPUTATION = "Benötigt %1$s - %2$s"`) left `%1` / `%2` unreplaced in
the derived Lua patterns, causing Lua's pattern matcher to fail with
`invalid capture index` whenever a scanned trinket/equipment tooltip had a red
line at index 5+. The named case
`quest-3321-positional-locale-tooltip-patterns` in
`.tools/test_forever_combat_menu_lua.js` executes production
`FormatStringToPattern`, `InitTooltipPatterns`, `PlayerCanWear`, and
`RefreshQuickAccessMenuSnapshots` against positional skill, reputation,
specialty, charges, and compact non-spaced durability templates; the production
pattern initializer reproduced `invalid capture index %1` before the fix and
passes after. Missing evidence: the reporter's exact client locale, profession
rank, and any third-party tooltip addon adding red lines on line 5+ were not
attached. Client-only acceptance: verify login, `/reload`, bag/bank moves, and
flyout wearability filtering on a non-English (`deDE`/`frFR`) Forever client
with Glimmering Mithril Insignia (item 10418) in bags.

December 26, 2026 #57 beta1 follow-up: eusi reported that Titan Panel
retained its initial label while broker text changed. The named case
`titan-launcher-label-57` in `.tools/test_event_processors_lua.js` models a
label-driven launcher using production initialization and set recognition:
login, changed gear, unresolved inventory, hybrid/custom and no active set.
It failed before the label update. The reporter confirmed the label approach
in game; native Titan rendering still needs acceptance on the integrated fix.
The gloves disable/save/re-enable icon workaround does not establish why the
set was not recognized; no gear-matching change is included.

December 26, 2026. In `.tools/test_event_processors_lua.js`, `forever-secret-speed-56`
counts attempted comparisons even inside pcall in both movement readers and
the movement handler. `titan-broker-57` models the reported HEAL set with events
enabled, a subsequent broker change and repeated event indicator updates.
Both failed before their fixes. In Forever check the taint log while starting
and stopping movement. In Titan Panel verify login, manual and spec swaps,
mount gear, event toggles and custom icons. Live rendering and native secret
values are outside the harness.

`falling-script-main-relog-alt-logout` in `.tools/test_script_event_approval_lua.js`
models editor approval, main relog, alt logout and return with shared account
data and separate character approvals. It runs the reported movement script
with production timers, simulated falling and mocked gear calls. It failed
before the fix at alt logout. The alt-first regression above covers upgrades
without requiring the approving character to log in first. In WoW, verify
editor save, full restart, alt switch, unchanged source and enabled state on
main, no automatic alt execution, movement delivery and actual gear restoration.
The reporter's build and SavedVariables are unavailable.

December 9, 2026 CurseForge report (lord_blackadder):
`curseforge-missing-set-during-swap-resume` in `.tools/test_transactions_lua.js`
resumes a paused swap after its target is removed and exercises the production
resume, iteration, and failure cleanup functions. It verifies that pending work
and the watchdog are cleared, the missing set is not recreated, and the abort
is reported once without submitting new equipment moves. The reporter’s actual
sequence and behavior in the live WoW client are not verified.
The transaction engine suite also enters through the automatic resume timer and
verifies that a reentrant completion retires an event plan without a false
missing-set failure. Native lock timing still needs client acceptance.
Equipment Manager integration is covered in `.tools/test_equipment_integrations_lua.js`
through the production slash handler. The cases cover import slot semantics and
repeat safety, export collision and combat safeguards, exact worn item checks,
ignored slot cleanup after failure, the outfit event with no payload, Forever-only
initialization, linked outbound saves, and confirmed native edits and equips
with the saved queues retained. It also drives the Sets tab link dialog and the
set completion callback to check opt-in, partial swaps, later synchronization,
and per-set exclusions.
Use the [live integration matrix](EQUIPMENT_INTEGRATION_PLAN.md#live-client-checks)
for Blizzard's native behavior.

November 26, 2026 #42 Forever combat-boundary frame spikes (`Zwyk`, Forever
`1.60.1.71037` / `4.59` report with `ItemRack-snapshot-skip.txt`, plus Forever
`1.60.1.71139` user diagnostic dump): `OnEnteringCombat`, `OnLeavingCombatOrDeath`,
and `FlushInventoryRefresh` invoked `RefreshQuickAccessMenuSnapshots`, walking all
5 bags `2 * |slots|` times (14-28 passes of 82 slots per combat cycle) and calling
`ItemRackTooltip:SetBagItem` repeatedly per matching item, triggering third-party
`TooltipDataProcessor` addons (`DisenchantBuddy`, `Auctionator`, `Baganator`, etc.)
and ItemRack's own `OnTooltipItemData` / `ListSetsHavingItem` hooks even when no
inventory inputs changed. Fixed via single-pass `RefreshMenuSnapshotsBatch`,
`MenuSnapshotInputs` / `SameMenuSnapshotInputs` skip guards across
`combat_entry_refresh`, `combat_exit_refresh`, and `inventory_refresh` (including
600s max-age refresh, `onlySlot` invalidation, and clearing cached inputs when
`StoreMenuSnapshot` preserves a combat snapshot), `ItemRackTooltip` exclusion in
set-tooltip hooks, and `IsSoulbound` `GetContainerItemInfo().isBound` fast path.
Accompanied by a codebase-wide performance audit fixing idle `ItemRackFrame`
`OnUpdate` (`C_Timer.NewTicker` for `CooldownUpdate` and gated
`CheckForMountedEvents`), runaway `SpecChangeTimer` (`rep=1` -> one-shot),
`ItemRack.OnUpdate` reverse removal, `"player"` `RegisterUnitEvent` scoping for
`UNIT_AURA` / `UNIT_SPELLCAST_*` / `UNIT_INVENTORY_CHANGED`, `ProcessScriptTriggers`
`loadstring` caching, `PeriodicQueueCheck` idle skip, `AnythingLocked`
`ItemLocation` reuse, `SameItemFields` base-ID fast rejection, `QueueFieldProxy`
per-set caching, `BuildMenu` set sort placement, and gated off-by-default debug
allocations. Named permanent regressions
`issue-42-forever-snapshot-refresh-and-tooltip-isolation`
(`.tools/test_forever_combat_menu_lua.js`, 89 checks) and
`performance-audit-timers-events-and-proxies`
(`.tools/test_event_processors_lua.js`, 19 checks) run in `npm.cmd test`.
Offline Fengari tests model bag/tooltip/event call counts and state equivalence;
they cannot measure native WoW client frame times or third-party addon hook
latency. Live Forever `1.60.1` acceptance is still required: verify entering and
leaving combat with tooltip-heavy addons (`DisenchantBuddy` / `Baganator` /
`TipTac`) shows no frame hitch, combat quick-access and character-sheet breakouts
still populate worn + bagged gear after looting or swapping items, and
`/itemrack dump` reports `snapshotRefresh.skipped` incrementing on unchanged
combat transitions.

November 24, 2026 #38 beta18 follow-up (comment 7070611147): reporter completed
Naxxramas with no unwanted post-combat swap, but attached a persistent Drakes
Hybrid capture. At 23:57:40 Tank [0/9 T3] Other fails slot 4 (saved 2579, worn
14617); inferred Drakes passes solely because worn cloak 23045 is entry 2 of its
queue, although its explicit saved cloak is 15138. This is not proof that either
the banked cloak equipped or that a transaction was rejected. Why the shirt was
not equipped is not established by the capture; an unavailable saved item must
not be silently treated as a confirmed engine bug.
`issue-38-beta18-queue-only-hybrid` uses those reporter IDs with production
IsSetEquipped/UpdateCurrentSet and fails before the change. An optional
physicalOnly match is used only for inferred candidates; normal active-set
queue substitution still passes. The test also verifies that actually wearing
the saved Drakes cloak can still recognize that partial set, preserving Tank
queue authority. It models the supplied configuration, not native inventory
timing; live recognition acceptance is pending. #39 has no new diagnostic dump;
do not claim its remaining click/AutoQueue reports verified. #37 reporter has
explicitly confirmed the ammo correction works (7016640193).
Validation: clean-dependency full `npm.cmd test` passed for this correction;
`git diff --check` passed. Native reporter acceptance is still separate.

Swap audio: `item-scoped swap audio and accepted/rejected destination observation`
in `.tools/test_transaction_engine_lua.js` checks that a locked move leaves
audio alone until submission, then passes the two exact item identities before
pickup. An audio error must leave equipment rejection and cursor recovery
intact. Live acceptance on Era, TBC Anniversary, and Forever should exercise a
trinket switch, a multi-slot set, and a weapon binding with ambience and bag
sounds enabled. Verify the same items are audible again after the mute window.

Druid shared-gear hypothesis review (2026-11-18): named standard-gate case
`reported-druid-cat-bear-shared-gear-review` executes ProcessStanceEvent,
event-frame reduction, and production preflight/EquipSet/EndSetSwap paths.
Cat -> Bear -> Cat with a shared set and distinct overlapping already-worn sets
creates no equipment plan. Repeated form observations create no new plan;
combat does not submit work. A retained target already satisfied at submission
exercises real empty-plan completion without equipment moves. Source sets have
visibility/spec settings and test API sentinels reject attempts to call them:
internal event plans copy item targets only. This corrects the earlier suggestion
that standard stance events necessarily run those saved-set completion settings.
It does not reproduce native taint or the reporter's configuration. Custom
scripts calling ItemRack.EquipSet directly and actual intermediate humanoid
notifications are outside this fixture. No runtime patch or accepted beta change
is made for this hypothesis; the original blocked-action report remains open.

November 18, 2026 resolved development regressions (pending live client acceptance; no beta tag or CurseForge submission):
1. Forever combat breakout empty menu (Discord `1.60.1.70959` dump / `4.58` and CurseForge `ginsengz` & `user_gn29nqf7pua9704t`): Supplied diagnostic dump showed `OnEnteringCombat` running `combat_entry_refresh` with `InCombatLockdown=false`, `UnitAffectingCombat=true` (`phase=transition`), and Forever's tooltip API emitting red `"Cannot change equip status while in combat"` on bag items (line 8-10 on long items, line 4 on <= 4-line items), causing `PlayerCanWear` (`wearRejected=6`) and `StoreMenuSnapshot` to overwrite the 6-trinket OOC snapshot with `{0}`. Fixed by adding `ItemRack.IsCombatEquipRestrictionText` (`PlayerCanWear` ignores temporary combat-lock red text across all lines while preserving red header proficiency and lines 5+ requirement checks), guarding `StoreMenuSnapshot` against overwriting populated snapshots with 0-item scans during combat/transition, restoring `ItemRack.Menu` safely on errors in `RefreshQuickAccessMenuSnapshots`, and refreshing OOC snapshots on `BANKFRAME_CLOSED`. Named permanent regression `reported-forever-combat-lock-tooltip` (`.tools/test_forever_combat_menu_lua.js`) failed pre-fix at the 4-line combat-lock items (`items=4, wearRejected=2`) and passes across 6-trinket transition refresh, un-cached combat discovery, combat-queue clicks, genuine level/proficiency rejection alongside combat lock, transition snapshot preservation, OOC bank-deposit empty updates, and `OnBankClose`. Client acceptance: test trinket/weapon/short-tooltip quick-access and character-sheet breakouts on Forever `1.60.1` entering combat with and without pre-hover, queuing in combat, and verifying post-combat equip.
2. GitHub #38 (`neferens` `v4.59-beta16` dump `ItemRack Set Swap v4.59-beta16.txt`): Beta16 `set_detection_transition` evidence captured `PvE Tank Dungeon Other` -> `PeriodicQueueCheck` starting Slot 13 (`22954` Kiss of the Spider) while Slot 17 (`19019` Thunderfury) deferred to `CombatQueue[17]`, then `UpdateCurrentSet()` firing after Transaction 19 before `CombatQueue[17]` drained and matching the 1-slot `PvE Any (Drakes)` set (`15138` banked cloak + fallback cloak `23045` worn). Fixed by draining eligible out-of-combat `CombatQueue` entries in `OnEquipmentTransactionFinalized`, deferring `UpdateCurrentSet()` as `inventory_settling` while out-of-combat living `CombatQueue` entries remain pending (leaving combat/dead detection unaffected), and clearing `ManualQueueChoice`/`BurntQueueItems` across `QueueSync` slots on `EquipSet`. Extended `hybrid-unresolved-state` (`.tools/test_identity_matching_lua.js`) and added `issue-38-chained-autoqueue-no-drakes-hybrid-flash` (`.tools/test_inventory_refresh_lua.js`); both failed pre-fix (matching `PvE Any (Drakes)`) and pass across immediate chained and lock-delayed `CombatQueue[17]` draining. Reporter client acceptance on live raid/dungeon swaps remains required.
3. GitHub #39 (`cryptonoobevo` external TrinketMenu swap button icon sync): Clicking a trinket in external `TrinketMenu` could leave `ItemRackButton13` / `14` showing the previous icon if `UNIT_INVENTORY_CHANGED` fired before client texture/item identity settled (`ManualQueueChoice` integration was added in `4.59-beta4`, while `PLAYER_EQUIPMENT_CHANGED` was unregistered and `LocksChanged` skipped button refresh). Added `ReconcileInventoryState`, `OnPlayerEquipmentChanged` (safely registered via `pcall` in `InitButtons`), and `UpdateButtonLocks` unlock propagation into `LocksChanged` -> `RequestInventoryRefresh("locks_changed")`. Named permanent regression `issue-39-external-swap-button-icon-sync` (`.tools/test_inventory_refresh_lua.js`) exercises delayed `PLAYER_EQUIPMENT_CHANGED`, `ITEM_LOCK_CHANGED` unlock settlement, `ManualQueueChoice` retention against AutoQueue revert, and no-op behavior on bag-only locks. Live client acceptance with TrinketMenu remains required; the separate "Keep Menu Open" request is implemented on dev as Shift+Left-Click to pin a quick-access breakout. The pinned-breakout suite exercises it, and live acceptance remains open.
4. Remaining CurseForge reports without full live-client verification: `MisaKGO` (WoW:F 19/11/26 Secondary Spec vs Druid Cat/Bear stance override) received Blizzard-source-verified Forever (`Camelot`) spec compatibility updates (`_G.GetNumSpecGroups` fallback for `GetNumTalentGroups`, `ItemRack.IsForever()`, and `PLAYER_TALENT_UPDATE` / `ACTIVE_COMBAT_CONFIG_CHANGED` handling in `ProcessingFrameOnEvent` covered by `forever-num-spec-groups-shim` & `forever-camelot-dual-spec` in `.tools/test_event_processors_lua.js`); live level 40+ Forever verification (`/etrace` + `/itemrack debug` + `/itemrack dump`) and checking Druid `Stance` event overlap remain required before marking `MisaKGO`'s report verified. `user_y1pi2j55nyv3bgrn` (`cat > bear > cat` blocked action) still awaits `/itemrack debug` + `/itemrack dump` on `beta16` / `beta17`.
5. Quick-access Shift+Click anchored breakouts (#39 Part 1) & `/itemrack debug breakouts`: Implemented dedicated `ItemRackPinnedMenuFrame` (`MEDIUM` strata below `HIGH` hover `ItemRackMenuFrame`), `KeepMenuOpen` setting, `Shift+Left-Click` lock/unlock for slots `0..19` only, `/itemrack debug breakouts` live probe, and `gateEvents` blocker capture. Verified in `.tools/test_forever_combat_menu_lua.js` (`issue-39-pinned-breakout-and-debug`, 27 checks); live WoW client acceptance testing hover layering, frame dragging, TrinketMenu Left/Right swaps, and reload persistence remains required.

November 19, 2026 resolved development regressions (pending live client acceptance; no beta tag or CurseForge submission):
1. Spec event unroll hijack (`Primary Spec -> manual Shadow -> Mounted -> Stop`): TBC `4.59-beta17` log showed an overridden `Specialization` frame (`Primary Spec` -> `Bis`) left on `EventStack` after manually equipping `Shadow`, causing `Mounted` (`ZoomZoom`) -> stop to unroll onto `Primary Spec` and switch `CurrentSet` back to `Bis` (producing a false `Bis / Shadow` Hybrid). Fixed in `ItemRack/ItemRackEventState.lua` (`HasAnyOwnedSlots`, `TopOwnedFrame`, `PruneEmptySpecializationFrames`, `Activate` `baseSetName` capture, `Pop` owned-slot restore check) and `ItemRack/ItemRackEvents.lua` (`EnsureEventFrameState` pruning, `GetTopOwnedEventFrame`, `ReleaseEventSlotsForManualChange` clearing pruned `Active` flags). Permanent regression `spec-manual-shadow-mount-unroll` (`.tools/test_event_processors_lua.js`) exercises `Primary Spec` (`Bis`) -> `EquipSet("Shadow")` -> unchanged `ProcessSpecializationEvent()` -> `Mounted` (`ZoomZoom`) -> stop -> `Shadow` restoration -> `Secondary Spec` -> `Primary Spec` re-activation.
2. `~EventFrame` exit AutoQueue reconciliation: Exiting temporary event overlays now checks ready higher-priority AutoQueue replacements via `ResolveRestoredQueueSlotTarget` / `TryReconcileEventFrames` and `AutoQueueItemToEquip` optional `assumedExactID`, plus runs `PeriodicQueueCheck` once `EventFramePlanFinished` / `EndSetSwap` updates `CurrentSet`. Covered by the permanent `~EventFrame` AutoQueue reconciliation regression in `.tools/test_event_processors_lua.js`.
3. `Shift+Click` chat editbox focus guard: Replaced bare `ChatFrame1EditBox:IsVisible()` checks in `ItemRack/ItemRackButtons.lua` (`ButtonPostClick`) and `ItemRack/ItemRack.lua` (`MenuOnClick`) with `ItemRack.GetActiveChatEditBox()` (`ChatFrameUtil.GetActiveWindow` / `ChatEdit_GetActiveWindow`, focused `GetCurrentKeyBoardFocus`, or focused `ChatFrame1EditBox`). Permanent regressions in `.tools/test_forever_combat_menu_lua.js` verify resting visible General-tab `ChatFrame1EditBox` does not intercept `Shift+Left-Click` pin toggles or `MenuOnClick`, while focused `ChatFrame1EditBox` and custom `ChattynatorEditBox` receive links cleanly.
4. Custom icon & Per-Set-only Hybrid splits: Restricted Hybrid split mode in `ItemRack/ItemRack.lua` (`UpdateCurrentSet`, `SetButton20Visual`, `SetMinimapButtonVisual`, `SetTooltip`, `MinimapOnEnter`) to `EnablePerSetQueues == "ON" and EnableQueues == "ON"`, added `ItemRack.CustomHybridOwner` (`Queue Set | Custom` split icon under Per-Set Queues ON), and restored clean set adoption + classic solid `ItemRackIcon` (`Custom`) under Global Queues (`EnablePerSetQueues == "OFF"`). Covered in `.tools/test_queue_runtime_lua.js` (Hybrid Scenario B, Custom Hybrid Scenario B2, Global Queue Scenario B3, Scenario C/D) and `.tools/test_identity_matching_lua.js` (`issue-38-missing-hybrid-transition`).
5. Per-set AutoQueue editing during active event sets (`Zoomies`): Deferred `EndSetSwap` Options sync on `~EventFrame` plans so `EventFramePlanFinished` / `QueueEventFrameTargets` invoke `ItemRack.SyncOptionsEditingSet()` after `ItemRackUser.CurrentSet` settles, and added explicit `targetSetName` support to `ItemRackOpt.SetupQueue(id, targetSetName)` (used by `ButtonPreClick` `Alt+Left-Click`, `ButtonPostClick` `Alt+Right-Click`, `ButtonMenuOnClick`, and `SetQueue`) so active event-set queue initialization and edits never hit a stale `ItemRackOptSetsName` and persist on the event set after unrolling. Covered in `.tools/test_queue_runtime_lua.js` (`event-set-queue-editing-persistence`, 11 checks).
6. Swimming event detection, exit restoration, and Set Picker UX (2026-11-20 user report): `ItemRack.PushEvent` defaulted `restoreOnExit = false` on `Type == "Script"` events lacking `.Unequip`, leaving swim gear equipped on `UnequipEventSet()`, while `MIRROR_TIMER_START` omitted surface swimming, water-breathing dives, and `IsSubmerged()` seabed walking (`IsSwimming()` is `false` on the ocean floor), and Options forced raw Lua editing (`SubFrame8`) instead of Set Picker (`SubFrame5`). Fixed `PushEvent` `restoreOnExit` (`eventData.Type == "Script" and eventData.Unequip ~= false`), removed duplicate pre-`Activate` `Pop` in `PushEvent` while preserving `state.baseSetName` across coalesced single-transition `EventFrames.Activate` replacements, added `ItemRack.ProcessSwimmingEvent()` driven by `IsSwimming() or IsSubmerged()` across `MIRROR_TIMER_START`, `RegisterEvents`, `RunAllEvents`, and the 0.5s `CheckForMountedEvents` timer (matching canonical `StackedSwimmingScript`/`LegacySwimmingScript` templates modulo `local set = "..."` without modifying user scripts or bypassing `IsScriptEventApproved`), and added Set Picker (`SubFrame5`) + icon preview support in `ItemRackOptions/ItemRackOptions.lua` via `CanUseSetPickerForEvent` / `ResolveSwimmingSetName` / `ExtractSwimmingScriptSetName`. Covered by `swimming-regression` in `.tools/test_event_processors_lua.js` (script `restoreOnExit`, surface swim without `MIRROR_TIMER_START`, seabed `IsSubmerged`, exit restore, manual override persistence, legacy `local set = "CustomSwim"` preservation + live `Events.Set` override without mutating script strings, tampered-script blocking, and custom non-canonical `Script` fallback) alongside `.tools/test_script_event_approval_lua.js`.
7. ItemRack Universal #47 (WoW Forever 1.60.1 build 71309): `issue47-swim-after-dismount` in `.tools/test_event_processors_lua.js` models the reported swap order: a dismount restore is submitted while the riding trinket remains visible, then Swimming activates before that restore finishes. It verifies that leaving the water restores the original trinket and logical set. On a live Forever client, repeat normal gear → Riding → Swimming → shore with no gear set assigned to a specialization; verify both trinkets and the current set. Astral Recall, taxi and death are not covered by this change.
- Client-only live acceptance checks still required on TBC / Forever: (a) `Primary Spec` (`Bis`) -> manual `Shadow` -> Mount -> Stop restoring `Shadow` with no `Bis/Shadow` Hybrid; (b) Per-Set Queues ON manual gear swap displaying `Queue Set | Custom` split + tooltip vs Per-Set Queues OFF displaying solid `ItemRackIcon` (`Custom`) and direct set adoption; (c) `Shift+Left-Click` quick-access buttons/menus with unfocused General tab vs focused Blizzard or Chattynator chat editboxes; (d) `~EventFrame` dismount immediately equipping a ready higher-priority AutoQueue trinket; (e) mounting/moving into a movement set (`Zoomies`), toggling/editing AutoQueue on its replaced trinket slot via `Alt+Left-Click` / `Alt+Right-Click` / Queue tab, dismounting back to the base set, and verifying the updated state remains saved on the movement set; (f) `Swimming` event live water transitions: surface swimming (no breath timer), diving with water-breathing buff, walking on the seabed, climbing onto land (verifying prior gear + `CurrentSet` restore), picking a Swim set via clicking the Swimming icon (`SubFrame5`), updating `local set = "..."` seamlessly for an existing user profile, and verifying a manual gear swap while swimming holds until exiting water.

Development follow-up: `issue-38-owner-aware-cancel-and-manual-unequip` executes
named cancellation and manual unequip with production ownership/completion
helpers. It covers independent same-item requests, changed definitions, lock
waits, obsolete completion generations and event/deferred bypasses.
`hybrid-unresolved-state` checks pending transactions/sets, unresolved slots and
profile startup retain stable recognition; ready observations still clear a
match deliberately. Review found that the matcher can discover unresolved gear
after the entry guard. `hybrid-mid-probe-readiness` and
`hybrid-candidate-readiness` assertions now check both probes abandon detection
before changing Hybrid state; the first failed before the correction. The
ownership case also covers multiple removed slots, an empty-slot request,
another source owner and independent AutoQueue preservation.
Review validation: full `npm.cmd test` passed after the probe-boundary correction,
including the updated static detection guard, and the additional production-helper
batch/dual-spec replay passed. `git diff --check` passed. No client copy or release
was made during this review.
These do not establish the tentative Drakes report as
resolved. Additional production-helper batch/dual-spec replay passed. Accepted
beta15 is unchanged; original gameplay and local acceptance remain pending.

CurseForge druid cat -> bear -> cat blocked-action report lacks the blocked API,
client/build and combat state. Do not infer a stale item or protected call as
its cause. Development captures ADDON_ACTION_BLOCKED/FORBIDDEN under existing
master/Queue debug: attributed addon/function, set, swap, transaction and combat
context. `reported-druid-blocked-action-diagnostics` exercises the production
dispatcher/handler, disabled capture, both events, other-addon attribution and
secret arguments. ShowHelm in the fixture is an illustrative payload, not a
reproduction. Native taint propagation remains unverified. Needed evidence:
enable `/itemrack debug` BEFORE the form sequence, reproduce, then ordinary
`/itemrack dump` immediately; supply version/build and assigned form events.

The CurseForge ammo report cross-links GitHub #37. The reporter's working
delayed/stack-merging correction is incorporated from beta7 onward, with
transaction-engine regressions; later packaged-build acceptance is not recorded.
The Sets-tab icon report concerns its grid (`SetsIconOnClick`), not Button20 or
the minimap. Current source selects immediately and persists on Save. Clarify
grid click versus preview click and any Lua error before claiming reproduction.

Issue #38 beta15 follow-up (6933058602): reporter supplies Dungeon -> Boss ->
manual trinket change -> Dungeon and a brief tentative Drakes Hybrid match.
The attachment logs steady state after tracking_enabled, final Dungeon and
Hybrid nil. It does not establish the transient match or an equipped banked
cloak. UpdateCurrentSet previously emitted no Hybrid transition records under
any debug category; a different dump command could not recover those events.
Development now logs set_detection_transition and, on entering a Hybrid match,
hybrid_match_slot for each explicit candidate slot: saved/worn IDs, explicit
identity match and queue owner/enabled/membership. This is opt-in through the
existing Queue/master debug category and deduplicated by state transitions.
Normal behavior and queue authority are unchanged. The named standard identity
case issue-38-missing-hybrid-transition tests enter/exit evidence, differing
physical versus queued IDs, unchanged-state suppression and disabled read
avoidance. Its modeled matcher does not reproduce the reporter's actual set
configuration; original gameplay resolution remains pending. Requested evidence
is the manual equip method, candidate cloak queue configuration, Dungeon/Boss
slot-13 queues and a short capture begun BEFORE the four actions. No new debug
command or dump full is required. Published beta15 remains unchanged.

Issue #38 local candidate: the pending broad history deletion was removed.
Deferred slots now retain explicit source-set ownership; anonymous/manual and
mixed non-auto batches cannot infer a set owner from stale CombatSet. A new
manual set request retires older set-owned deferred slots and advances a manual
generation. A settling ~CombatQueue batch cannot restore its set authority after
that generation changes. Independent manual item requests remain queued.
`issue-38-deferred-authority-and-restore` extends the standard queue-policy
suite with production processor, completion and cancellation functions, covering
manual/set/mixed batches, metadata consumption, newer manual precedence, stale
completion and live Base -> A -> B restoration ancestry. Modeled completion
does not establish the reporter's exact original input sequence or native item
timing. Local general-use and community acceptance remain required. Passive
queue ranking and physical transaction serialization retain their existing
behavior; batching is not claimed as a resolved cooldown defect. TipTac visual
acceptance remains separate. No beta publication is authorized until the owner
accepts this local general-use candidate.
Validation: full `npm.cmd test` passed for this source, including the new
ownership/restore/cancellation/late-completion case and existing tooltip cases.
Installed ItemRack and ItemRackOptions to Forever only with the existing scoped
installer. Both directory mirrors passed and the other clients' core/options
Lua and TOC hashes are unchanged. Installed core SHA256:
`244981159942f386f455d97ba83b73be861c5150d3ff04943c8adca2f71684fa`;
equip SHA256:
`fb029f793ecef2642857d84f45ad9689de8a5d2fd784a408cb344e429ec7dcc4`.
This is Dev, not a published release. Owner must reload and check general use,
set/partial-set restores and combat-deferred selections. Actual resolution of
the reporter's incident and TipTac movement still requires client acceptance.
No beta/tag/publication or CurseForge submission occurred.

November 14 owner report / Forever beta14 local test: native SetLootItem for
Copper Ore (2770) reaches OnTooltipItemData and fails at the first tooltip line
with "attempt to index local 'text' (a secret string value...)". The supplied
stack identifies `text:find` in the duplicate-set-marker scan; the same read
exists in ListSetsHavingItem. This is a separate concrete failure from the
reporter's comparison-tooltip movement. Owner's CVar screenshot returns
alwaysCompareItems = "1" and shows comparisons rendered; it does not establish
TipTac Mouse Anchor settings or reproduce the oscillation.

Named permanent regression `reported-forever-secret-loot-tooltip-text` extends
`.tools/test_identity_matching_lua.js` in the standard gate. It invokes the
actually registered TooltipDataProcessor item post-call with the reported loot
payload, then production hyperlink parsing and set-list scanning. Marked real
Lua strings reject method lookup, modeling the exact forbidden operation. The
case fails before the fix at that lookup and passes with explicit secret guards;
it also covers readable public identity beside an unreadable title, modern and
legacy deduplication, direct secret-link rejection, disabled/forbidden tooltips
and clients without secret-value APIs. Fengari does not implement native WoW
secrets/taint: client acceptance remains re-hovering loot/bag/equipped items with
Show set info in tooltips enabled and checking for no new error. The change is
on dev; beta14's immutable tag remains unchanged. TipTac comparison lifecycle
and global/native tooltip placement are not changed by this correction.
Validation: the full `npm.cmd test` gate passed. Installed this tested development
tree into `_forever_` only with the existing installer's manifest/path/mirror
checks and a single-client scope; its TOCs now read Dev. TipTac was unchanged by
that installation. Owner must `/reload` and re-hover loot to accept the native
secret-string fix. No new beta or tag was created.

November 13 CurseForge / prokn4h: **TipTac Forever floating-button blinking;
candidate mitigation shipped in GitHub-only beta14; main-tooltip reporter
acceptance received, comparison movement unresolved.** The report names
TipTac Forever, not TacoTip: hovering an Alt-click-created floating ItemRack
button blinks heavily with Frame Tip Type = Mouse Anchor / Bottom Left.
Source: https://www.curseforge.com/wow/addons/itemrack-universal/comments ;
reporter settings: https://imgur.com/a/m12lPwj . Exact ItemRack version,
TooltipFollow/Tiny Tooltips settings and a TipTac-specific capture are missing;
the earlier GearQuest dump is not proof for this separate report.

Reviewed the actual latest archive, TipTac_Forever_1112.zip, November 12,
file 9580401: https://www.curseforge.com/wow/addons/tiptac-forever/files/9580401 .
SHA256: `ae113c687aba128658dbf56aba136010d8b62b89c735df480e3011517ba014c0`.
Its ttCore.lua SetDefaultAnchorHook (4121), AnchorTipToMouse (3890),
ResetCurrentDisplayParamsForAnchoring (4194) and SetOwner hook (4247) show
default-owner resets and per-frame mouse placement. TipTacTalents/ttTalents.lua
GearScore output (392) reads a unit inspect cache after a unit GUID check;
this is not evidence that scoring causes the item-tooltip report.
ItemRack's default TooltipUpdate path previously invoked the default-anchor
hook on every refresh. A local, unshipped research check executing those three
actual TipTac methods with production ItemRack functions and modeled native
APIs observed 11 owner resets for 11 updates before, one after; cursor tracking
and item refresh remained functional in both. This establishes redundant
resets, not a reproduction of the reported visible blinking. The licensed
upstream archive is not packaged or required by the standard test gate.

Named permanent case `reported-tiptac-mouse-anchor-floating-button` in
`.tools/test_identity_matching_lua.js` executes InventoryTooltip, AnchorTooltip,
TooltipUpdate, ClearTooltip and OnTooltip with modeled default-anchor hooks.
It fails against the unchanged pre-patch production functions on repeated
same-owner reset, and passes with the narrow default-refresh guard. It covers
external placement, repeated button callbacks/cooldown refresh, changed queued
text/bag contents, owner change, foreign owner, hide/reenter, TooltipFollow
ON/OFF transitions, fresh options tooltips and native placement without addons.
Existing character/comparison cases remain in the gate. No addon-name detection
or global hook override is added; explicit ItemRack positioning still wins when
selected. Client acceptance: repeat the reporter's floating-button hover with
TipTac 11.12 Mouse Anchor and actual ItemRack settings, with/without cooldown,
move the cursor, switch buttons/leave/reenter, check comparison tips and verify
character-sheet breakouts. If it still blinks, capture exact versions/settings
and mouse-focus/enter/leave behavior before broadening the patch. A modeled
anchor test does not establish a client rendering or mouse-focus fix.
Validation: focused identity/tooltip suite and complete `npm.cmd test` passed.
Accepted beta13, published releases and local client installations are unchanged.

November 14 delivery: published `v4.59-beta14` from
`4f3b265b6e3462ba0de6917ba6a192ca92ba3c40`, implementation
`24f5b04fad30bf4fb44e88da4ad5c1d2bfbcebcb`:
https://github.com/Bl4ut0/ItemRack-Universal/releases/tag/v4.59-beta14 .
The 351,608-byte ZIP carries 50 verified addon files; SHA256
`dda1721b090dab2012c5a15aed975ca80edd435ae5ac4d5354e23a8e31f96f0a`
matches GitHub's asset digest. Both development and prepared-beta full
`npm.cmd test` gates passed. The named regression also checks that the default
anchor hook runs before ItemRack's first explicit Show; native rendering still
requires reporter acceptance. The release notes include all preceding 4.59 beta
sections and the new full diagnostic export. GitHub run 43560138140 succeeded:
release-policy passed, verify-and-deploy skipped. No CurseForge submission or
local client replacement occurred; stable Latest remains v4.58. Replied as
Bl4ut0 to prokn4h's TipTac report with the release link, installation steps,
Mouse Anchor ON / Tooltips beside buttons OFF, cooldown/leave/reenter checks
and debug/dump instructions. CurseForge displayed "Your reply was posted."
Development TOCs were restored after publication; the beta tag is immutable.

November 14 follow-up: after explicit owner authorization, read the reporter's
diagnostic conversation and downloaded the new dump and screenshot. Raw private
evidence and its source manifest remain local and ignored under
`.versions/ReporterEvidence/prokn4h-2026-11-14/`; do not publish the attachments.
The reporter confirms the main tooltip stays steady; equipped-item comparison
tooltips oscillate vertically when hovering a potential replacement in the
quick-access breakout, with TipTac active. The still screenshot establishes the
item/tooltip context, not the motion or its frame timing.

Dump confirms beta14, Forever 1.60.1 build 70938, TipTac modules 11.12.26,
TooltipFollow OFF, all Tiny Tooltips OFF, MenuScale 0.85 and
AlwaysCompareBreakoutItems OFF. It is out of combat; slot-13 discovery found
three items plus the empty row. The menu is closed at dump time. Native
alwaysCompareItems, the modifier at the failing hover, comparison-frame
geometry/ownership and callback timing are not captured. An OFF ItemRack
comparison option does not imply comparisons are disabled: the shared predicate
also honors the game's CVar and comparison modifier.

Source lead: MenuTooltip's native UpdateTooltip callback rebuilds bag content
and invokes ShowBreakoutComparison; TipTac also hooks native comparison layout,
post-styling and mouse updates to refresh ShoppingTooltip1/2 placement and size.
An ignored offline probe of production MenuTooltip/TooltipUpdate/predicate/
comparison functions models 11 unchanged-row callbacks. With the game CVar ON,
it observes one default-anchor initialization but 11 content rebuilds and 11
explicit comparison requests. With CVar OFF and no modifier, it observes zero
comparison requests and repeated hides. These are modeled call counts, not
observed reporter timings or a reproduction of vertical oscillation.

Next correction should investigate comparison lifecycle and re-layout ownership,
preserving the accepted main-tooltip anchor fix. Any refresh coalescing must
invalidate on hovered-item/owner/equipment/modifier changes, hidden tips, async
item data and cooldown content; blindly skipping compare calls can leave stale
tips. Do not overwrite global anchors or TipTac methods. Extend the existing
identity/tooltip suite with a permanent reported-comparison regression only
when the failure is reproduced. Actual native layout still needs acceptance.
For a targeted existing-client capture, TipTac 11.12 provides `/ttcount` (five
seconds; up to 30 counter rows). Pair its hover output with
`/dump GetCVar("alwaysCompareItems")`; a short video or frame-position trace is
needed to establish the exact competing placement/timing. No new patch or
release is claimed from this review; beta14 remains immutable.

Owner's subsequent local-test request: installed the exact beta14 staged tag
and the reviewed TipTac Forever 11.12.26 archive into `_forever_` only, including
ItemRackOptions and all four TipTac modules. The existing installer was scoped
to its single `_forever_` client entry for this invocation, retaining release
manifest and full byte-mirror verification. TipTac's 257 files were mirrored
against the complete archive extraction and `/ttcount` registration was verified
on disk. Ten ItemRack/Options TOC hashes across the other five clients were
unchanged. Full `npm.cmd test` passed before deployment. No addon settings or
SavedVariables were edited. Restart the client to detect the new TipTac folders;
set Frame Tip Type = Mouse Anchor / Bottom Left and Tooltips beside buttons OFF
for the reporter's scenario. `/ttcount` prints its five-second counters to chat,
separately from ItemRack's dump. Live loading and diagnostic output are still
owner acceptance checks.

Owner subsequently reproduced comparison movement with Mouse Anchor enabled;
provided screenshots show both aligned tops and a roughly 10-pixel vertical
gap. The supplied `/ttcount` capture records 5/s SetBagItem, 10/s comparison
requests, 20/s comparison SetOwner and 39/s full TipTac layout passes. These
counts establish repeated layout work, not an ItemRack source for every call.

A more specific source lead supersedes assuming refresh coalescing alone is
the remedy: the current exported Blizzard TooltipComparisonManager layout uses
Y=0 for each comparison's TOP point, while TipTac 11.12's bundled library uses
Y=-10 in all three corresponding calls. The external reference is
https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipComparisonManager.lua
(download SHA256 5734a4f0270f47b5d8c858d6f9d355d2850fc258687d75a372631369f3420727).
This is a reference export, not a verified dump of Forever build 70938.
An ignored offline source probe executes both actual layout methods against
modeled geometry, showing 0/-10/0 alternation before correction and agreement
at 0 after, for left/right placement and one/two comparison panels. It does not
establish native rendering or callback ordering by itself.

Applied a local diagnostic patch only to the four installed TipTac library
copies: replace those three -10 offsets with 0 in each copy. All four on-disk
original hashes matched the reviewed archive before replacement; all patched
hashes match staged candidates. The four copies are the only installed
LibFroznFunctions providers and share minor 72. No TipTac source is added to the
repository or ItemRack package, no global hooks are overridden, and no comparison
coalescing change is added to ItemRack from this lead. Exact original files are
retained in the reviewed vendor archive/staging for restoration if ineffective.
Local patch manifest: `.versions/LocalInstall/TipTac-Forever-comparison-offset-zero/PATCH_MANIFEST.json`.
Client acceptance is pending: `/reload`, repeat the same hover with automatic
comparisons and mouse anchoring, then test one/two equipped comparisons, modifier
changes and screen edges. If ineffective, restore those four original files;
the separate regression-backed ItemRack secret guard remains applicable.

Owner subsequently required an ItemRack adapter with unmodified TipTac, local
testing before beta publication and reporter follow-up. Restored all four
TipTac library copies to their exact reviewed vendor hashes; the spacing-patch
trial above is retired. No beta15 or reporter message is authorized before this
local adapter test is accepted.

**Rejected local handoff trial (removed):** `FinishTipTacComparisonLayout` post-hooked the modern manager after
a default ItemRack hover discovers TipTac's anchoring method. It synchronously
invokes TipTac's own SetAnchorToTip for the active, exactly owned ItemRack item
tooltip. Its internal enabled/default-anchor/exclusion checks still decide
placement. There are no ItemRack spacing constants or replacement TipTac methods.
Explicit/character-sheet placement, foreign owners, forbidden/secret endpoints,
missing modern APIs and inactive tooltips are excluded. Reentry is suppressed;
a failed handler is disabled until replaced/reload. Public counters in breakout
diagnostics report installation, handoffs and errors; a handoff count does not
prove TipTac chose to move a disabled/excluded tooltip.

The removed modeled case `reported-tiptac-comparison-layout-handoff` extended the
identity/tooltip suite. With the original AnchorTooltip integration it failed
because native layout returns before any handoff; wiring the lazy registrar
makes it pass. The production registrar/callback/AnchorTooltip execute with
modeled native/controller endpoints. Cases include repeated same-callback final
placement, one/two comparison panels, unrelated owners, explicit ItemRack mode,
missing default context, forbidden/secret visibility, controller settings and
exclusions, recursive layout, one-time error fallback/recovery, optional addon
absence and late/replaced modern managers. Existing anchor and secret-text cases
remain active.

The local ignored interop probe additionally executes actual unmodified TipTac
SetAnchorToTip, its internal/mouse methods, RefreshAnchorShoppingTooltips and its
real geometry/point cache with the exported native layout and production adapter.
Twenty native layouts finish consistently at TipTac's own placement; real
disabled-anchor/default-exclusion settings keep native placement. Cache checks
and cache-state writes are asserted to succeed, avoiding a silent error fallback
in the model. Native rendering, taint and the exact Forever callback ordering
remain owner acceptance. Test after `/reload` with original TipTac, compare the
same hovering/mouse motion, check both equipped comparisons, modifier changes,
edges and other addons' tooltips. `/dump ItemRack.TipTacComparisonAdapter` or the
normal dump should show installed=true, increasing handoffs and errors=0.
Validation/deployment: focused regression and complete `npm.cmd test` passed.
Installed this exact development tree to `_forever_` only; installed core SHA256
`d50f3b57508edf9f5085e832585fc4848f4009b4b4c4507cc76a06936682e511`.
Full directory/file/hash comparison verifies all 257 TipTac files match the
unmodified official 11.12.26 extraction. Ten other-client ItemRack/Options TOC
hashes remain unchanged. No beta15 metadata/tag/release or reporter follow-up
was created. Owner acceptance of this restored-TipTac + ItemRack-adapter build
is required before resuming that publication request.

**Owner rejected the handoff build:** screenshots and an in-client dump show
installed=true, handoffs=132, errors=0 while the comparison still oscillates.
The installed core hash equals the tested workspace hash above. This disproves
the synchronous-manager-handoff correction, not the owner's deployment. Removed
that runtime adapter and its successful-but-incomplete modeled contract case,
per the owner's requirement to undo ineffective changes. TipTac remains the
original vendor build; secret-text guards and beta14's accepted main-tooltip
refresh correction remain. No beta15 or reporter reply may proceed yet.

Added an opt-in, read-only `/itemrack debug tooltips` capture to identify the
actual point writer or size change after that attempted handoff. Existing
GameTooltip/ShoppingTooltip endpoints are observed through secure SetPoint
post-hooks and OnUpdate/OnSizeChanged samples; no controller or positioning
method is invoked by collection. Only the active exactly owned ItemRack tooltip
context is captured. Samples deduplicate unchanged geometry, expire at ten
seconds, stop at 128 entries and bound stacks to 640 characters. Normal dumps
include 16 recent samples; full dumps include all retained samples in paged
output. Explicit stop and existing debug clear retain/clear evidence as named.
Hook components are registered once even when another component is unavailable.
Secret values are redacted before inspection or serialization.

Named permanent case `reported-tiptac-comparison-anchor-trace` executes the actual
SlashHandler/recorder/report functions. It captures native 0, controller -10 and
a later 0 write, its caller, rendered geometry and size changes, while asserting
no extra SetPoint/controller calls. It also checks unchanged-frame deduplication,
foreign/forbidden contexts, redaction, stack/capacity limits, normal/full tails,
rearm hook idempotence, expiry, stop and clear. This verifies diagnostics, not a
fix for the live oscillation. The next native acceptance step is a capture of
the real bouncing hover; do not infer the last writer from the old model.
Validation: complete `npm.cmd test` passed after the removal/capture changes.
Installed both addon folders to Forever only; installed core SHA256
`d562a0890586934f7216fcde7165b24883ddfe2eecb4ad41eaa954f3159fe9b3`.
Installer mirrors verify the failed handoff is absent, capture is present and
all 257 TipTac files still match the vendor package. Other-client metadata was
unchanged. Owner must reload to discard the old in-memory secure hooks, run
`/itemrack debug tooltips`, hold over the bouncing row for ten seconds and export
the capture (normal dump tail or full dump with pages copied in order). Beta15
and the reporter reply remain deferred; no comparison correction is claimed.

November 14 owner capture/export follow-up: the owner reports fourteen pages
for the ten-second capture, then supplies the first four pages of a ten-page
report. Those pages contain trace entries 1 through 68 (status limit, retained
128), spanning uptime 301568.487 through 301568.947. They are sufficient to
identify repeated native comparison TOP y=0 writes from
TooltipComparisonManager.lua:136 and TipTac TOP y=-10 writes from
LibFroznFunctions-1.0.lua:3172. The main tooltip repeatedly changes height from
232.248 to 148.248, 176.248 and back to 232.248; the comparison height stays
190.248 in this sequence. Size stacks identify TipTac's RecalculateSizeOfGameTooltip,
TipTacItemRef and SetScaleToTip paths. These are observed calls and geometry,
not proof of a rendering fix or evidence that offset alone explains the bounce.
Remaining capture pages are not needed to establish that repeated sequence.

Added `/itemrack dump tooltips` so a targeted capture does not require copying
the entire unrelated support report. Compact ordered rows preserve every retained
sample and reference unique caller stacks printed once; existing safe byte/line
pagination remains available for many distinct long stacks. Existing normal/full
exports are unchanged. The named `reported-tooltip-trace-export-size` assertions
extend the standard gate's `dump-full-retained-diagnostics` production-SlashHandler
case. They export 128 samples while activity/special buffers remain full, reject
unrelated diagnostic collection, check caller deduplication/completeness and
evidence preservation, fit a representative capture in one page, and exercise
safe pagination for 128 distinct long stacks and the empty-capture state.
Native copy-window acceptance remains required. No tooltip correction, beta
publication or reporter reply is claimed by this export improvement.
Validation: complete `npm.cmd test` passed with the focused command and updated
capture instructions. Installed both addon folders to Forever only using the
existing scoped installer; core SHA256
`25447deb6056ff1eb87bc7771ea5831730d1739bb2513fb2599d3cf6661ab28c`.
Both folder mirrors passed, all 257 TipTac vendor files remain unchanged, and
the other five clients' core/options Lua and TOC hashes are unchanged. No further
capture is required to establish the repeated sequence already supplied; the
focused command becomes available on the owner's next normal reload.

November 14 focused follow-up capture: owner supplied both pages, including all
128 samples and caller IDs 1-29, and confirms the pointer was held over one item.
Capture started at uptime 302851.467; samples span only 302858.560-302858.970
before hitting capacity. Do not describe this as ten seconds of observed motion
or assume the owner switched items. The main tooltip's final sampled height
changes (188.248 then 162.248) accompany repeated intermediate sizing and
native y=0 / TipTac y=-10 writes. Sampled comparison OnUpdate rows 90 and 120
both retain y=-10. This does not establish native y=0 as the final rendered
writer; another last-writer handoff is unsupported by this evidence.

Production MenuTooltip/TooltipUpdate and IDTooltip render native item content,
then unconditionally request comparison again. A candidate correction observes
the modern manager's public CompareItem method through a secure post-hook and
records its revision before rendering. Only a newer revision from that render
plus a visible, non-secret, non-forbidden comparison owned by GameTooltip can
suppress the redundant explicit request. A previously visible comparison alone
never qualifies. No positioning or TipTac methods are invoked by the observer.
Forced/manual comparisons, hidden/foreign/secret results, absent managers and
failed hooks retain the explicit fallback; failed registration is not retried
every refresh. This coalesces requests, not content updates or equipment data.

Named permanent `reported-tiptac-native-comparison-duplicate` in the standard
identity suite executes production MenuTooltip, TooltipUpdate, IDTooltip,
predicate, observer and comparison helper with modeled native endpoints. Eleven
identical renders must produce eleven native comparisons and zero extra explicit
requests; item changes still render immediately. It covers previous-item stale
results, forced/disabled policy, hidden/foreign/secret ownership, replacement
managers, legacy fallback and failed registration. The unchanged old comparison
helper fails this same test at the redundant-request assertion. Native rendering
and TipTac's full lifecycle are not implemented by Fengari: this test verifies
the redundant-call correction and must not be described as proving the visible
bounce fixed. Acceptance remains a local Forever hover with untouched vendor
TipTac, comparison modifiers/Always Compare on and off, changing items/equipment,
and legacy behavior before release. Keep beta15 and the reporter reply on hold.
The focused export labels `comparisonPolicy=native-per-render-v1` and includes
observed comparison/duplicate-skip counters to establish whether the candidate
path actually ran, independently of visual acceptance. Validation: final full
`npm.cmd test` passed; the local baseline replay fails the named assertion with
the unchanged old comparison helper. Installed both addon folders into Forever
only; core SHA256
`8a8cbd2fe76771d977e587d4b72075ab3f83391ba386983cc016cd5850210c90`.
Both addon mirrors passed, all 257 TipTac files remain original, and other-client
core/options Lua and TOC hashes are unchanged. Owner must reload and test the
same hover; if ineffective, remove this candidate rather than layering another
positioning workaround on top. No visible resolution is claimed yet.

November 13 owner request: optional `/itemrack dump full`, preserving the normal
size after previous oversized-copy-window problems. Existing focused suite
`.tools/test_queue_runtime_lua.js` adds `dump-full-retained-diagnostics`: actual
SlashHandler, serializer, special capture reader and native-widget callbacks
with modeled UI endpoints. Named assertions cover exact normal 500-line export,
all 5,000 retained lines in full mode, 2,048 retained / 256 normal special entries,
overwrite/omission metadata, ordered page navigation, bounded 400-newline/24,000-
byte pages, UTF-8 and long-line reconstruction, empty buffers, full-to-normal
switch, non-destructive snapshot, close cleanup and existing combat focus guard.
The capture still expires at 120 seconds. Historical captures with 256 retained
entries are unchanged. Live scrolling/wrapping, CTRL+C and reconstructing a full
file in Era/TBC/Forever remain acceptance; modeled widgets cannot establish
native rendering behavior. Accepted beta13 is unchanged; this is dev work.
Validation: full `npm.cmd test` passed, including 113 new full-export assertions.

Latest #33 feedback (6863125913 / 6863214814 / 6864333843): **fixed at
code level; shipped in GitHub-only beta13; community acceptance pending.** Revised hold attachment
34822084 retains the numeric-snapshot/text-quarantine evidence. The dedicated
exception capture 34822062 confirms Era 1.15.9 / build 70576 actually emits
`UNIT_SPELLCAST_SUCCEEDED` 23074 at uptime 6414.828, 52 ms after the Arcanite
hook; Chicken 23133 succeeded immediately before it. The original historical
alias uncertainty is now resolved for Arcanite on that client.

Named permanent cases in `.tools/test_queue_runtime_lua.js`:
- `issue-33-text-slot-use-receipt`: production equipped-state/readiness,
  reconciliation, retry and verified use with numeric/text hooks, real numeric
  snapshot keys, stale string quarantines, invalid slots, global/per-set/mirrored
  queues and OOC/combat. Original beta12 readiness/use/retry functions fail this
  case; current functions pass without weakening numeric quarantine checks.
- `issue-33-era-wrapper-success`: the captured Era wrapper success confirms its
  bounded item intent, releases temporary choice and queues restricted gear.
  Restoring the pre-fix Era success maps fails it; current maps pass.
- `issue-33-shared-guardian-not-own-use`: Chicken own cooldown plus Dragonling
  60-second shared lockout, with both hooks invoked. The rejected Dragonling
  attempt cannot mark it used/burnt/confirmed, but game lockout still affects
  readiness. Removing the new guard fails this case; current code passes.
- `issue-33-distinct-special-receipts`: separate Dragonling intents and native
  publication; one item's success/full cooldown must not confirm/reconcile
  another's. Failure/interruption and late success retain protection. History
  preserves the outcome event across independent-global reload checks.

Full `npm.cmd test` passed, including 798 ordinary-use scenarios and 151 special
recovery checks. These tests execute production functions with modeled game APIs
and equipment endpoints, supported by the actual event capture. They do not
constitute community confirmation of the patched build, nor establish every
client's emitted summon event or lifetime. No in-game tester is packaged.
Beta12 and local clients are unchanged. See `SPECIAL_ITEM_TEST_DEPLOY_PLAN.md`.

November 13, 2026, owner correction to #33's item list: ordinary cooldown,
charges, player effects and channels were incorrectly registered as exceptions
in beta12. `ordinary-on-use-not-special` rejects those tables;
`curated-exception-source` checks the five retained IDs and default exclusions
against all five pinned exports / six Interfaces. `ordinary-on-use-default-flow`
executes actual use hooks, cooldown proof, aura lookup, both queue entry points
and combat drain with source-backed Mortar, Boots, Skull, Pouch, Fetish and
Pendant IDs/spells/slots. Its 798 scenarios cover global/per-set/mirrored queues,
OOC/combat and legacy/modern exact/name/indexed APIs, including helpful/harmful
self-effect variants. These are modeled API responses, not assertions of a live
client's aura-filter choice. Name-only event lookups remain helpful-only;
errors/secrets/unrelated effects cannot invent a match. Normal channels and an
unlisted spell exercise real casting start/stop, selection and recognition.
Live effect timing, backfires and server-specific behavior remain community
acceptance in `BETA_TEST_CHECKLIST.md`. No in-game harness is added. Beta12 is
immutable; this cleanup is on dev for a future candidate.
Fail-before checks substituted beta12's actual production files without editing
the tag: original catalogs fail `ordinary-on-use-not-special`; its generic aura
reader fails the ordinary active-effect check with legacy globals absent; its
queue functions fail ordinary channel protection after removing the override.
Current production files pass all three and the complete `npm.cmd test` gate.

November 13, 2026: owner requested the collective reviewed catalog and reported
that `/itemrack debug` did not include beta11's 120-second special capture.
`core-debug-starts-special-capture` executes the production `SlashHandler`,
debug logger and special-item module. It fails against beta11's actual core
source and passes with master/dedicated/chat capture wiring, immediate rearm
after expiry, accurate status, quiet collection and non-destructive log clear.
At beta12 publication the suite also checked `collective-catalog-source` (now superseded by `curated-exception-source`): every
applicable item/slot/spell/cooldown/category against all five pinned Wago build
exports, seasonal isolation, and bag-only exclusion. It executes actual
channel/aura lookups for the enabled rows (modern exact/indexed APIs and legacy globals, including failures/secrets) and production use/queue/combat flow
for all three Era Dragonlings, plus real catalog channel guards in both queue
entry points. No test harness is packaged in the addon. These are source/code
checks, not a claim that a community client capture has occurred. Beta11 is
unchanged; the next authorized deployment is GitHub-only beta12.

November 12 GitHub #33 / neferens, comment 6841005114: Arcanite Dragonling
reportedly delays its cooldown by roughly its summon lifetime, so the ordinary
fresh-cooldown verifier misses successful use. Exact client build, emitted
spell IDs, event order and persistence after unequip were not supplied. The
research and source hashes are in `SPECIAL_ITEM_USAGE_RESEARCH.md` and
`research/`. Static data differs across clients; it is not live acceptance.
`special-client-data-isolation` and the named `issue-33-dragonling-delayed-cooldown`
assertion in `.tools/test_queue_runtime_lua.js` extend the existing standard-gate
suite. The latter fails with beta10's production item-use/event functions and
passes with the framework. It executes real use hooks, instant-cast dispatch,
manual-choice/proxy functions, cooldown authority, queue selection and combat
drain against modeled APIs/equipment endpoints. Checks cover all supported
Interfaces plus an unsupported client, conditional SoD allocation, independent
slot maps, native TBC behavior, disabled/malformed entries, absent native CD,
short shared CD, later real CD and expiration, closed menus, notification
tracking, global/per-set/mirrored ownership, persistent holds, new manual
choices, generation/identity changes, ambiguity, failures, late/unrelated/recipe
spells, bounded diagnostics and reusable channel/aura mechanics. Standalone
success events are deliberately not reused by a later item hook.
Community acceptance for the GitHub-only candidate: capture the actual player summon spell
and hook ordering on each enabled client; success must follow a compatible
pending use, and spell 19830 (crafting) or an unrelated dummy success is not
accepted. Repeat early guardian death, unequip, full lifetime, failed use,
paired trinkets, data loading, queues, locks/cursor/combat and tooltips. Pending
usage receipts now persist through normal reload/relog. The existing focused
suite adds `special-use-reload-before-native-cooldown`: independent Lua globals
execute the actual addon modules and `TryInitializeQueueState` with serialized
production receipts and different uptimes. Its 139 recovery checks cover startup
order, new holds/no replay, delayed native publication, offline expiry, invalid/
future schemas, wrong client/ruleset/revision/identity, uncertain clocks, fresh
use after uncertainty, explicit receipt reset, stale/confirmed arena reset,
bounded silent unexpected-event capture and late seasonal allocation. These
extend 132 catalog and 279 use/queue runtime checks. No in-game fake items or
simulator is added. The maintainer need not own the items or perform these live
community checks before candidate publication. Local clients are not installed
for the GitHub-only candidate.

GitHub-only beta publication uses an immutable TOC distribution field, tested
by `github-only-candidate` in `.tools/check_release_flow.js`. A real tagged ZIP
fixture is refused by the CurseForge verifier before preflight/network, even
when its editable release notes are changed. The workflow policy gates both
published and manual jobs before secret access; ordinary beta/stable fixtures
still follow the normal upload route.

November 12 GitHub #33 / neferens, comment 6840015661: manually equipped
Slayer's Crest below Priority Kiss of the Spider remains equipped after use
and its 20-second buff when custom Swap In overlaps the remaining cooldown.
Reported values are 120/119/100/99 seconds, plus early buff removal around the
115-second threshold at five seconds. Exact installed addon/client versions,
saved item identities and full profile were not supplied in this follow-up.
`issue-33-swap-in-temporary-hold` extends `.tools/test_queue_runtime_lua.js`
in the standard gate. Before correction it fails after real use verification,
showing no Priority replacement after the buff ends. After correction it runs
the production secure-use callback, settled retry, ReflectItemUse, cooldown
authority, manual-choice functions, ProcessAutoQueue and combat-queue drain.
Synthetic item identities with the reported 120-second cooldown and 20-second
buff exercise all thresholds in global/per-set/mirrored scopes and combat/OOC,
including terminal gear, pending-request cleanup, unchanged queue policy/set,
early buff removal, active buff, Pause/Delay, persistent holds, candidate
eligibility, owner/item mismatch, duplicate/new choices, replaced-item retries,
equip-penalty, stale/no-cooldown and shared-follower rejection. Client APIs,
timers, aura state and equipment endpoints are modeled; this does not verify
the reporter's exact client, protected actions or real aura/event ordering.
Live acceptance for beta10: repeat the supplied Kiss/Crest procedure and early
buff removal across each threshold both OOC and in combat; confirm the buff
and configured Pause/Delay still hold, the ready Priority replacement equips
when permitted, and persistent holds need explicit clearing. Verify failed
uses and paired /use 13 + /use 14 do not release the unused follower's hold.
Capture `/itemrack dump`, the installed version and client build if it differs.

November 12 beta9 mirrored-queue clarification: **Use per-set queues** is the
feature gate. With it OFF, global list editing and enablement remain unchanged.
With it ON, the selected/event set owns enablement and runtime context while
explicit mirroring supplies the live master's list and item policies.
`mirrored-local-enablement` in `.tools/test_queue_policy_lua.js` failed against
the previous master-owned switch behavior. It now checks one-time master-state
initialization, independent follower switches, chain resolution, retargeting,
unsync/relink, event inheritance, global fallback and rehydrated saved chunks.
`mirrored-runtime-isolation` uses production manual-choice and combat-queue
functions to reject holds/stale automatic requests from another follower with
the same list, while retaining explicit manual pending swaps.
`mirrored-state-login-migration` in `.tools/test_queue_migration_lua.js` runs the
real core migration entry point: legacy chains initialize once, later local OFF
survives reruns, missing/cyclic links retain fallbacks and future schemas remain
untouched. `.tools/test_set_icon_picker_lua.js` adds `mirrored-local-checkbox`
with actual Options handlers and SaveSet: edit an inactive follower, retain
item-policy/icon edit restrictions, save OFF without reseeding, and edit normal
global queues while links are dormant. These model APIs and saved chunks; they
do not execute WoW's SavedVariables writer or protected gear actions.
Live acceptance: upgrade an existing mirrored profile, link new followers to
ON and OFF masters, toggle each through Alt-click and Options, switch sets,
reload/relog, and confirm choices persist while master order/policy/icon edits
propagate. Retarget without losing the choice; unsync/relink should seed again.
Toggle per-set queues OFF, edit global order/state, then ON and verify the
saved follower choices return. Confirm stale automatic swaps clear and pending
manual swaps remain. The reporter's suspected external mouse obstruction and
other pending client-only checks remain separate; beta9 does not establish
their resolution.

November 12 beta8 chat-noise follow-up: the supplied screenshot shows routine
`AutoQueue for slot 16: ON/OFF` messages at 16:08:18/19. Client build and profile
were not supplied. Named `reported-autoqueue-toggle-debug-only` assertions in
`.tools/test_queue_policy_lua.js` execute production ButtonPreClick and Debug.
They fail against beta8's unconditional Print, and require silent default
toggles, log-only Queue debug, explicit debug-chat output, silence when the tag
is disabled again, unchanged queue state/pending requests and independently
editable mirrored switches. Input capture remains automatic. Live acceptance: toggle a
normal slot with debugging off, with Queue-only silent debugging, and after
`/itemrack debug chat`; verify no routine chat by default and no change to
equipping or pending icons. Published beta8 is immutable; this is a dev change
for the next candidate, not a retag or an update to installed beta8.

November 12, 2026 local remediation after the 4.59-beta7 review:

- SoD report at 14:22:44: stack overflow on CharacterLegsSlot, alternating
  ItemRack.lua:6524 and PaperDollFrame.xml:33_OnEnter. Exact client build, addon
  version, installed addons and profile were not supplied; lines match the
  current dispatch path. `reported-sod-character-onenter-recursion` in
  `.tools/test_identity_matching_lua.js` models that exact XML-to-global
  forwarding shape, fails before correction and passes once native dispatch
  runs once. It also covers direct native dispatch, early/late addon hooks,
  disabled menus, repeated registration and guard cleanup after a hook error.
- `issue-33-synced-alt-click` in `.tools/test_queue_policy_lua.js` runs actual
  ButtonPreClick with the real resolver and read/write proxy. Pre-fix clicks
  silently write ineffective follower state; beta8 identified the master. Beta9
  supersedes that refusal with independent follower ON/OFF and debug-only
  feedback, without canceling a pending manual item. The reporter's newer character-specific
  obstruction is a separate suspected external-frame problem, not verified as
  this mirrored-slot bug or attributed to any addon.
- `chained-mirror-detach` in that suite fails pre-fix on stale intermediate
  data; production detach and DeleteSet now retain terminal order, stop marker,
  false enablement and independent nested/unknown entry metadata. Empty masters
  retain an empty local boundary rather than inheriting unrelated global work.
- `internal-autoqueue-provenance` in `.tools/test_inventory_refresh_lua.js`
  combines real EquipItemByID, transaction completion, snapshot reconciliation
  and manual-choice functions. It fails pre-fix when a completed automatic
  swap gets labeled manual. It also preserves explicit persistent holds,
  recognizes unrelated external slot changes and clears stale persistent hold
  flags on external replacements. Inventory/timer APIs are modeled.
- `issue-32-aura-caller-containment` in `.tools/test_queue_runtime_lua.js`
  fails pre-fix through the real queue caller, not just the safe helper. It
  checks one failing native call, absent/present legacy auras and no shim loop.
  Event processor tests also load the production safe helper.
- Strengthened issue #37's existing asynchronous regression: both ammo
  endpoints report unlocked and unchanged through 120ms, before a 180ms server
  ACK; displaced bullets merge into another same-item stack. Removing the
  ammo early-rejection exemption now fails `issue-37-unlocked-ammo-ack-window`.
  This mutation survived the old fixture. No further ammo runtime fix is
  claimed; live beta7 reporter acceptance remains pending.
- `button-input-focus-evidence` models a transparent mouse-enabled focus frame,
  received Alt-click state changes, forbidden/secret frame redaction, bounded
  history and optional-provider failures. `/itemrack debug mouse` stores focus
  without opening another window; dump includes BUTTON INPUT DIAGNOSTICS.
  This records observations, not a forced click-through or proof of ownership.

Before/after: pre-fix production functions from 9348b76 fail the Alt-click,
mirror-detach, provenance and aura-caller cases above; corrected functions pass.
The SoD case was first executed before editing the dispatch and failed on
repeated XML re-entry. All cases remain in the normal npm test gate.
Client acceptance before publication: on SoD hover Legs and other character
slots with menus ON/OFF and with GearQuest/other tooltip addons; verify native
tooltip contents, one breakout, no overflow, flicker or taint. On working and
affected characters test ordinary/synced Alt-click with Alt held through mouse
release, pending icons, global/per-set queues, manual temporary/persistent holds,
set changes and external TrinketMenu/macro swaps. For suspected obstructions,
hover the affected button, run `/itemrack debug mouse`, try one Alt-click and
collect `/itemrack dump` before reload; compare focus and click receipts with
`/fstack` and a separate addon-isolation test. Do not alter another addon's frame
or mark the reporter's obstruction resolved from these modeled tests. Check
mirror detach/delete/reload persistence, ammo swaps and real Edit Mode too.

November 12, 2026 Ranged Weapon + Ammo Set Switch Rejection Report (GitHub Issue #37):
"Ranged weapon + Ammo not switching properly [BUG] ... destination_rejected ... Ammo was in bag slot 0,1 while ranged weapon is in bag slot 0,2 ... set 1 is cross bow + arrows ... set 2 is gun + bullets"
Reported by Rummelboxer99 with diagnostic dumps (Itemrack debug dump.txt and Itemrack debug dump2.txt). When switching between sets requiring cross-type ranged weapon and ammunition (e.g. Gun + Bullets to Crossbow + Arrows), the set switch failed with destination_rejected, leaving the new ammunition equipped in slot 0, but aborting the transaction before the dependent ranged weapon (slot 18) could be equipped. A second click on the set succeeded because ammunition was already equipped.
Root cause:
1. Classic Engine Lack of Inventory Locks on Slot 0: In Blizzard's Classic engine, IsInventoryItemLocked(0) (INVSLOT_AMMO) never returns true during item pickup or equip, unlike normal equipment slots.
2. Premature Timeout on Network Latency: Because slot 0 does not report locked state, ItemRackTransaction.lua fell through to the 50ms unchanged destination heuristic (ItemRack.TransactionSettleDelay = 0.05). Over live network connections with >50ms round-trip latency, the 50ms timer fired before the server's acknowledgement packet arrived, misclassifying in-flight ammo swaps as destination_rejected and aborting before Frame 2 could dispatch slot 18.
3. Bag Stack Merging / Splitting: Ammunition items are stackable; returning displaced ammunition to bags can merge with existing stacks or change stack counts, causing the bag source endpoint to not match step.expectedSourceState.
Unified Hardened Solution:
- IsAmmoStep(step) inspects both step.to == 0 and step.from == 0 to safeguard ammo equips, unequips, and transaction rollbacks.
- Instant Rejection Detection: SubmitStep queries GetCursorInfo() immediately after PickupLocation(step.to). If the cursor still retains the source item, submitError = "destination_rejected" is flagged synchronously (0ms) rather than waiting 5 seconds.
- Destination-Authoritative Matching: In ReconcileEquipmentTransaction, slot 0 moves require only destinationMatches (verifying inventory[0] matches the expected ammo ID), with a 2-sample stability check to guard against transient UI ticks before advancing to dependent slot 18.
- Anti-Premature Timeout: Unchanged ammo steps wait for server acknowledgement or request.deadline rather than aborting at 50ms.
Coverage: .tools/test_transaction_engine_lua.js test case 35 (asynchronous server latency and stack merging on slot 0 allows clean single-click ranged set swap (Rummelboxer99 Issue 37 hardened regression)) executes asynchronous server latency with Fengari timers and pending ACK queues, simulating missing slot 0 locks, bag stack merging, and dependent slot 18 dispatch.
Acceptance: With cross-type ranged weapons and ammunition (e.g., Bow + Arrows and Gun + Bullets) in bags, equip Set 1, then single-click Set 2 under live network latency. Verify both slot 0 (ammo) and slot 18 (ranged weapon) equip cleanly on the first click without destination_rejected errors.

October 31, 2026 Set Dropdown Scrolling Report:
"both of the dropdown lists should be scrollable incase the users have a bunch of sets"
Reported need for complete scrollability across all set dropdown menus (Sets tab chooser, Queues tab active set selector, and Queues breakout sync dropdown) when players have more sets than can fit vertically in the popup dialogs.
Root cause:
1. `ItemRackOptSubFrame5` (Sets tab chooser): `ItemRackOptSetListTemplate` row buttons intercepted mouse events without an `OnMouseWheel` script, and `ItemRackOptSetListScrollFrame` was mis-anchored to row 2 instead of row 1, preventing mouse-wheel scrolling over list items.
2. `ItemRackOptQueueSetPicker` (Queue tab active set dropdown): Individual row buttons lacked `OnMouseWheel` event propagation, causing mouse-wheel events to be swallowed when hovering items.
3. `ItemRackOptQueueSyncPicker` (Queue breakout sync dropdown): Rendered all sets as unscrollable buttons that extended beyond the dialog boundary with no slider, no mouse wheel, and no row pagination.
Coverage: `.tools/test_set_icon_picker_lua.js` (`queue-item-icons`) verifies:
- `ItemRackOpt.SetListOnMouseWheel` updates the scrollbar offset by 24 per tick.
- `ItemRackOptQueueSetPicker` displays a vertical slider when more than 8 sets exist, and mouse-wheel events on row buttons increment/decrement the offset.
- `ItemRackOptQueueSyncPicker` displays a vertical slider when more than 8 sets exist, caps visible rows to 8, and mouse-wheel events on row buttons increment/decrement the offset.
Acceptance: Open the Sets tab, click the set chooser dropdown, and scroll the mouse wheel while hovering set buttons. Open the Queues tab with per-set queues enabled, click the active set dropdown at the bottom, and scroll with mouse wheel and drag the slider. Open the breakout panel, click the Sync Queue dropdown, and scroll with mouse wheel and drag the slider.

October 31, 2026 TBC Anniversary / Baganator tooltip report:
"still no sets showing up in trooltips when toggled on in ssetting please verify its ability to read and track sets and items on all release candidates"
Attached screenshot showed character Blauto (Nightslayer, TBC Anniversary) hovering Flashfire Girdle (itemID 32276, stored in Bis set) in Baganator with ShowSetInTooltip enabled, but no "ItemRack Set:" line appeared on the tooltip.
Root cause: `ItemRack.RegisterSetTooltipHooks()` used mutually exclusive `if TooltipDataProcessor ... else ...` branching. In modern Classic engines (TBC Anniversary 2.5.5, Classic Era 1.15), `TooltipDataProcessor` exists in the global environment, causing ItemRack to take the modern branch and completely skip registering `SetBagItem`, `SetInventoryItem`, `SetHyperlink`, and `OnTooltipSetItem`. In Classic, live container item buttons (including Baganator's mixins) dispatch tooltips through Blizzard's classic `ContainerFrameItemButton_OnEnter` -> `GameTooltip:SetBagItem(bag, slot)` and `OnTooltipSetItem` script, rather than through `TooltipDataProcessor`. Furthermore, clicked chat hyperlinks on `ItemRefTooltip` and comparison tooltips had no `OnTooltipSetItem` or `SetHyperlink` hooks, and `OnTooltipItemData` returned prematurely when container data lagged behind tooltip layout.
The `modern-tooltip-bag-and-hyperlink-data` suite in `.tools/test_identity_matching_lua.js` executes production tooltip hook registration, `OnTooltipSetItem` script dispatch on `GameTooltip` and `ItemRefTooltip`, and Baganator button item link extraction. It asserts dual registration of both `TooltipDataProcessor` and classic `SetBagItem`/`SetInventoryItem`/`SetHyperlink` hooks, `GameTooltip:Layout()` execution, and line deduplication.
Live acceptance: on TBC Anniversary, Classic Era, and Retail clients with both `ShowTooltips` and `ShowSetInTooltip` toggled ON, hover items in native bags, Baganator, bank slots, the character sheet, and click item links in chat. Confirm that `ItemRack Set: <name>` appears exactly once on each tooltip for items belonging to saved sets, with no Lua errors, no duplicate lines, and no action bar taint.

October 16 combat-breakout diagnostic follow-up: the original support dump had
the correct slot but only `Menu={0}`, without evidence identifying which
discovery check failed. The `breakout-diagnostics-*` cases in the existing
`.tools/test_forever_combat_menu_lua.js` execute production discovery and the
actual PlayerCanWear tooltip filter. They distinguish normal discovery,
unresolved links on occupied slots versus empty bag space, nil equipment data,
slot mismatches, red-tooltip rejection, hidden/soulbound policies, snapshot
replacement/restoration, unit-combat/lockdown transition differences, provider
exceptions and populated models interrupted during cooldown rendering.
They also check bounded history, retained combat evidence after OOC activity,
exact client and custom-icon fields, loaded addon names, and redaction without
stringifying secret values. Substituting HEAD's pre-instrumentation discovery
function fails `breakout-diagnostics-success`; current production passes.
This verifies the new evidence, not the still-unidentified live failure.
Acceptance: on a working and an affected Forever client, hover a configured
breakout before combat, enter combat, hover the same button, then run
`/itemrack dump` before reload/relog. Check the BREAKOUT DISCOVERY DIAGNOSTICS
section contains both states, distinguishes real items from Empty Slot, and
captures the rejection/unfinished stage. Repeat with debug OFF and after combat
exit; confirm recording does not change menus, item selection, swaps or errors.
`/itemrack debug clear` intentionally discards these records for a fresh capture.

October 16 settings-clarity request: old Flyout Menu direction label did not
identify the minimap source, and quick-access breakouts lacked a direction control.
`settings-direction-and-clarity` in `.tools/test_button_scales_lua.js` fails with
the old production minimap label/width code and passes compact source-specific
label sizing, independent saved selection, combat-locked selection and explicit
character/account tooltip scope. Font widths are modeled, not live pixels.
`quick-access-breakout-direction` in `.tools/test_batch_and_dualspec_lua.js`
executes production docking for four directions, Saved/nil/unknown legacy
fallback, trinket anchor selection, set-button exclusion and unchanged minimap
and saved docking. Existing geometry tests cover both wrap orientations.
Acceptance: scroll Options at 100/130/160 percent and check label/arrow/list fit,
hover row/control tooltips, select every direction on quick-access item buttons,
reload to check persistence, return to Saved to resume prior dragged directions,
and confirm minimap, broker, set-button and character-sheet menus stay independent.
Check scaled screen edges and entering combat with a picker already open.

October 16, 2026 Forever build 1.60.1.70338 / ItemRack 4.54 report:
Status correction after the owner retested 4.56/4.56.1: this report remains
unresolved for some Forever clients. The regression below models empty bag
enumeration; that cause was not measured on the original client. It stubs the
wearability filter and renderer, and therefore does not verify the original
failure. See the Retail ItemRack comparison and evidence requirements in
`TECHNICAL_CHANGES.md` before claiming another fix.

every quick-access equipment breakout lost its usable rows during combat. The
supplied runtime dump captured slot 13 with the menu visible and correctly
parented, but `ItemRack.Menu` contained only entry `0` (Empty Slot); debug logs
showed live combat rebuilds for slots 6, 8, 13 and 14 without a selection ever
reaching `CombatQueue`. Named `forever-combat-quick-access-menu-context` in
`.tools/test_forever_combat_menu_lua.js` executes production menu construction
and click routing. It caches successful out-of-combat exact IDs, makes live bag
enumeration empty during lockdown, and requires both ordinary armor and paired
trinket rows to survive. A preserved trinket click must retain its exact ID and
reach the existing deferred queue path. In-game acceptance: open several armor,
weapon and trinket quick-access breakouts out of combat; enter combat and verify
all rows remain, left/right trinket routing queues slots 13/14, pending overlays
appear, and combat exit equips once without stale rows, Lua errors or taint.

October 13 local report: 25x SetButtonScale line 886 anchor-family error while
Equip20 scale=oldscale=4; saved Left=223.500122 and Top=61.5. The permanent
`reported-set-scale-anchor-family` assertions in `.tools/test_button_scales_lua.js`
fail before correction because old anchors are retained during absolute SetPoint.
The stricter frame mock checks anchor replacement, repeated reported coordinates,
4x position preservation, unchanged equipment scales, retained docking metadata
and combat deferral. Native anchor-family behavior is not emulated. Exact client
build and live anchor graph were not supplied. Acceptance: move the slider
repeatedly through 0.5-4x with Equip20 undocked, docked and owning docked children;
verify position/docking, reload persistence and no SetPoint or protected errors.

The character-specific `Set button scale` feature is covered by
`.tools/test_button_scales_lua.js`. The production-Lua test keeps slots 0-19 on
the shared Button scale while Equip 20 follows its independent value, preserves
the set button's physical screen position, and defers both protected scale paths
during combat. Live acceptance: dock and undock Equip 20, test 0.50, 1.00 and
2.00 at several UI scales, reload, enter combat while moving the slider, and
confirm equipment buttons, flyouts, click targets, text and cooldown artwork do
not change size or position unexpectedly.

Every reproducible user-reported bug must leave a permanent regression in the
standard suite before its fix is considered complete:

1. Record the report URL or reporter, affected addon/client version, exact item
   identities, relevant settings and profile shape, action sequence, and expected
   result. Use a sanitized diagnostic fixture when needed; do not commit private
   player data or the entire diagnostic dump unnecessarily.
2. Reproduce the smallest failure against production Lua with modeled WoW API
   responses. Give the case a descriptive name and reference the report in a
   comment. Prefer extending the owning focused suite rather than creating one
   suite per issue.
3. Demonstrate that the new case fails against the pre-fix implementation and
   passes with the correction. Assert the final equipment, logical set/queue
   context, persistence, and cleanup relevant to the report, not just submitted
   API calls. Add neighboring compatibility cases when the correction changes
   shared behavior.
4. Add any new test file to `package.json` so `npm test` runs it automatically.
   Ensure it is tracked by Git even when `.tools` is otherwise ignored. A manual
   one-off test is not permanent regression coverage.
5. Run the focused suite and the complete `npm test` gate. Keep the case after
   the issue closes and include the report-to-test mapping in the fix summary.
6. For behavior outside the modeled API boundary, retain an explicit in-game
   reproduction/acceptance checklist. Request missing evidence when a report
   cannot be reproduced; do not invent a passing fixture or call the original
   client behavior verified solely because the automated suite is green.

### Report coverage in the standard gate

November 12, 2026 user report (Zackk / WoW Forever 1.60.1 / Client 70888):
1) Character sheet breakout menus not opening when GearQuestForever is loaded:
- Root cause: In World of Warcraft, addons without explicit dependencies load in alphabetical order (`GearQuestForever` loads before `ItemRack`). On startup (`GearQuestForever/PaperDoll.lua:203`), GearQuest calls `button:HookScript("OnEnter", ...)`, wrapping each character slot's native script in a private closure. When ItemRack initialized, `ItemRack.RegisterCharacterSlotOnEnterHandlers()` strictly evaluated `button:GetScript("OnEnter") == ItemRack.oldPaperDollItemSlotButton_OnEnter`. Because GearQuest had already wrapped `OnEnter`, this strict equality check evaluated to false for every single slot (`registered == 0`), causing ItemRack to skip attaching `PaperDollItemSlotButton_OnEnter` to the buttons. When mousing over character sheet items, the buttons called the captured native Blizzard function directly, completely bypassing ItemRack's breakout menu docking and building logic.
- Fix:
  - Updated `ItemRack.RegisterCharacterSlotOnEnterHandlers()` to wrap any existing `OnEnter` script that is not already `PaperDollItemSlotButton_OnEnter`, capturing the previous handler in `button._ItemRackOriginalOnEnter`.
  - Updated `PaperDollItemSlotButton_OnEnter(self)` to chain `self._ItemRackOriginalOnEnter(self)` (falling back to `ItemRack.oldPaperDollItemSlotButton_OnEnter(self)`), ensuring all third-party hooks and native handlers execute safely while ItemRack builds the breakout menu and anchors tooltips.
  - Added LibDBIcon `icon.UpdateCoord` protection during hybrid state in `SetMinimapButtonVisual`, preventing click/drag events from resetting half-split texture coordinates.
- Extended `.tools/test_identity_matching_lua.js` with pre-hooked third-party character slot registration and execution regression tests, and updated `.tools/check_regressions.js`.
- In-game acceptance: with `GearQuestForever` loaded, open the character panel, hover over gear slots (head, chest, weapons, trinkets), verify breakout menus open immediately with all eligible bag items, and verify right-clicking a slot still opens GearQuest's upgrade popup without errors.

November 6, 2026 user reports (BuffFrame secret number value & PartyMemberFrame taint crashes in modern WoW / leveling guide interaction):
1) Blizzard_BuffFrame and Blizzard_UnitFrame/Shared/PartyMemberFrame taint and secret number value crashes:
- Root cause: In modern WoW clients (Patch 11.0+ / The War Within and 12.0 Midnight), Blizzard implemented strict anti-automation security on unit aura data. If an execution path is tainted by an addon, sensitive aura attributes (duration, count, expirationTime) and protected frame tables become opaque 'secret values'. ItemRack previously contained a compatibility shim that wrote AuraUtil.FindAuraByName directly to _G.AuraUtil if FindAuraByName was not present on the global table. In modern clients, writing fields into Blizzard's global _G.AuraUtil table tainted the entire AuraUtil library. When Blizzard's BuffFrame.lua or PartyMemberFrame.lua (ParseAllAuras) called AuraUtil, execution became tainted by ItemRack, causing aura values to return as secret numbers and hard-crashing BuffFrame.lua:70 (GetAuraWarningAlphaForDuration) and BuffFrame.lua:1394 on arithmetic/comparison, as well as PartyMemberFrame.lua:128 during EnterEditMode. When players used leveling guides (such as RestedXP / RXPGuides) that continuously poll waypoints and track player buffs, this taint was swept into high-frequency frame updates, producing hundreds of errors.
- Fix:
  - Removed the global _G.AuraUtil monkey-patching: ItemRack now provides its own self-contained, isolated ItemRack.FindAuraByName and never mutates or injects fields into Blizzard's _G.AuraUtil table when it already exists.
  - Added secret value guards in ItemRack.FindPlayerAura: safely handles opaque issecretvalue returns from C_UnitAuras and UnitBuff without triggering unauthorized Lua comparisons.
  - Updated character sheet button hooks in ItemRackButtons.lua: switched CharacterAmmoSlot and CharacterModelScene to HookScript when available rather than destructive SetScript replacements.
- Extended .tools/test_queue_runtime_lua.js with 6 checks verifying secret value handling, aura isolation, and AuraUtil table immutability.
- In-game acceptance: Load on modern client with active buffs; open Edit Mode and hover buffs with and without leveling guide addons (RXPGuides/Zygor); verify zero secret value or taint crashes in BugSack.

November 5, 2026 user reports (Manual Toggle Handler & Automatic Swap Queue Coordination):
1) Legacy Toggle Functionality inside and alongside Automatic Queues: Root causes: In legacy ItemRack, manual ToggleSet had absolute authority: in combat, AddToCombatQueue toggled on first click and cancelled on second click (if CombatQueue[slot] == id then CombatQueue[slot] = nil); out of combat, manual swaps were never evicted by AutoQueue. In ItemRack Universal's modernized architecture, AddToCombatQueue became idempotent (preventing second-click cancel), AutoQueue evicted worn items if not on top of the queue or on cooldown, and ScriptEventPrelude lacked a ToggleSet wrapper (causing event stack desyncs if called from event scripts). Fixed by:
  - Implementing ItemRack.IsSetPendingInCombatQueue and ItemRack.CancelCombatQueueSet, restoring the classic behavior where toggling a pending set a second time in combat cleanly cancels its combat queue request and clears pending overlays.
  - Adding ItemRack.ManualToggledSet and ItemRack.IsSlotProtectedByManualToggle in ItemRackQueue.lua, preventing AutoQueue from swapping away explicitly toggled set items until toggled off.
  - Adding ItemRack.ScriptEventToggle and providing ToggleEventSet / ToggleSet inside scriptEventPrelude, allowing user event scripts to participate cleanly in the hierarchical EventStack.
  - Adding ItemRack.PurgeAutomaticSetsWaiting to ensure manual set toggles supersede background automatic sets waiting behind locks.
Extended .tools/test_queue_runtime_lua.js with 10 checks and .tools/test_event_integration_lua.js with 2 checks. In-game acceptance:
  a) In combat, toggle a set once: confirm items enter CombatQueue; toggle the same set again: confirm items are cancelled from CombatQueue and overlays clear.
  b) Out of combat with AutoQueue active, toggle a utility set (e.g. Diamond Flask): confirm AutoQueue does not evict it; toggle off: confirm previous gear restores and AutoQueue resumes.
  c) Create an event script calling ToggleSet("MySet"): confirm it pushes when inactive and pops when active without stack desyncs.

November 4, 2026 user reports (CurseForge comments by Rummelboxer99 and user_dhivdljvzbi65oe8; user Lua crash reports in StartTimer and PopulateEventList):
1) Options initialization & SlotMarquee timer crash: Root causes: PopulateEventList called pairs(events) before ItemRack.LoadEvents() or SavedVariables were initialized, throwing bad argument #1 to 'pairs' (table expected, got nil) at line 3527; this aborted ItemRackOpt.OnLoad() at line 238 before CreateTimer('SlotMarquee') was registered at line 365. When opening the Queues tab, QueuesFrameOnShow -> StartMarquee -> StartTimer('SlotMarquee') crashed attempting to index nil TimerPool['SlotMarquee']. In addition, OnPlayerLogin called AuditSavedVariables after InitBroker/InitCore. Fixed by moving AuditSavedVariables to run immediately on PLAYER_LOGIN before subsystems, ensuring Sets exists in InitCore, adding fallback and LoadEvents call in PopulateEventList, guarding StartTimer/StopTimer against missing timers, ensuring StartMarquee creates the timer if not yet pooled, and nil-guarding EventListScrollFrameUpdate. Extended .tools/test_set_icon_picker_lua.js with options-init test suite. In-game acceptance: load with fresh or missing SavedVariables, open Options, switch tabs including Events and Queues, verify no Lua errors.
2) Ammo destination_rejected when swapping ranged weapon families (Rummelboxer99 CurseForge report & GitHub Issue #37): Root cause: In WoW Classic, slot 18 (Ranged Weapon) and slot 0 (Ammo) are co-dependent equipment endpoints. While slot 0 accepts valid projectiles regardless of equipped weapon, slot 18 rejects equipping a weapon if equipped ammo is incompatible (e.g. Crossbow with Bullets in slot 0, or Gun with Arrows in slot 0). Submitting both slot 18 and slot 0 in the same synchronous frame causes the engine to evaluate weapon compatibility against the in-flight unsettled state of slot 0, rejecting the weapon and rolling back transactions with destination_rejected. In addition, ItemRackTransaction.lua contained an erroneous legacy rewrite in NormalizeLocation that redirected ammo moves (INVSLOT_AMMO = 0) to INVSLOT_RANGED (18). Fixed by ordering slot 0 (Ammo) before slot 18 (Ranged) in ItemRack.GetSwapOrder() and IterateSwapList, adding a co-dependency guard in ItemRackTransaction.lua (SubmitCurrentStep) ensuring moves touching slot 18 and slot 0 are never submitted synchronously within the same execution frame when either is in-flight (the dependent weapon move remains planned and automatically submits and settles cleanly in the subsequent transaction frame once slot 0 has confirmed), and removing the invalid bag = INVSLOT_RANGED rewrite in NormalizeLocation. Extended .tools/test_transactions_lua.js with ammo-before-ranged swap order regression and .tools/test_transaction_engine_lua.js with ranged weapon and ammo engine co-dependency prevents destination_rejected across transaction frames (Issue 37 regression). In-game acceptance: equip Bow + Arrows, save Set 1; equip Gun + Bullets, save Set 2; switch back and forth between Set 1 and Set 2, verify single-click smooth equip with zero destination_rejected errors.
3) /itemrack toggle Flask set second click restore (user_dhivdljvzbi65oe8 CurseForge report): Root cause: When an explicit item was configured in a set (such as Diamond Flask in slot 13) and equipped, but the player had a global AutoQueue active on slot 13 with an item ready to equip, IsSetEquipped falsely flipped match to false because the equipped item was not the active queue candidate. Because IsSetEquipped returned false, ItemRack.ToggleSet repeatedly attempted to equip the set instead of unequipping it to restore set.old. Fixed by preserving match for explicit set items in IsSetEquipped even when a background queue is active, and adding defensive unequip checks in ToggleSet when CurrentSet matches and old gear is saved. Extended .tools/test_queue_runtime_lua.js with the Flask toggle regression. In-game acceptance: equip a set with Diamond Flask on a character with an active trinket AutoQueue, toggle it with /itemrack toggle SetName, activate the flask, click /itemrack toggle SetName again, verify previous trinket is properly restored.
4) HookTooltipSetItem bad argument #2 error on modern tooltips: Root cause: Modern WoW clients (e.g. 1.15+, 2.5.5+, Retail) with SharedTooltipTemplates do not have the native OnTooltipSetItem frame script on GameTooltip, ItemRefTooltip, ShoppingTooltip1/2. Calling tip:HookScript('OnTooltipSetItem', ...) threw bad argument #2 to '?' (Usage: local success = self:HookScript(scriptTypeName, script [, bindingType])). Fixed by checking if tip.HasScript and not tip:HasScript('OnTooltipSetItem') then return end, and wrapping the hook call in pcall(tip.HookScript, tip, 'OnTooltipSetItem', ...). Modern clients continue to receive set information via TooltipDataProcessor post-calls. Extended .tools/test_identity_matching_lua.js with modern GameTooltip without OnTooltipSetItem. In-game acceptance: load on client with modern GameTooltip layout; verify zero Lua errors thrown during startup / RegisterSetTooltipHooks.

October 30, 2026 user reports (GitHub #33 follow-up by neferens; Retail comparison parity):
1) Breakout tooltip comparisons on hover without Shift: Root cause: ShowBreakoutComparison unconditionally called GameTooltip_ShowCompareItem whenever AlwaysCompareBreakoutItems was "ON", which defaulted to "ON", cluttering the screen and causing dual-tooltip overlaps without holding Shift. Fixed by introducing ShouldCompareBreakoutItems, evaluating IsShiftKeyDown(), alwaysCompareItems CVar, and AlwaysCompareBreakoutItems, defaulting the option to "OFF", and hiding ShoppingTooltip1/2/3 when Shift is released or comparison is suppressed. Extended forever-breakout-comparison-default in .tools/test_identity_matching_lua.js. In-game acceptance: hover breakout rows with Shift held and released; verify comparisons appear and disappear cleanly; toggle /console alwaysCompareItems 1/0 and verify matching behavior.
2) Trinket eviction on set switch: When swapping to a set with an AutoQueue slot, wearing an active trinket not in the queue (e.g. Ultrasafe Transporter: Gadgetzan) blocked the queue swap because canSwap saw isEquippedActive = true and ready = true. Fixed by gating active-item protection to items that are actually present in the queue (isEquippedInQueue), allowing unqueued active items to yield immediately to the set's queue candidate while keeping hold protection for queued active items. Extended .tools/test_queue_runtime_lua.js. In-game acceptance: equip Gadgetzan Transporter, switch to a set whose queue has Mark of the Champion; verify Gadgetzan is evicted and Mark of the Champion is equipped.

October 26, 2026 user reports (GitHub #34 follow-up by Spiritshroud08 / Zackk, YouTube https://youtu.be/7praxNQzg8w; GitHub #33 follow-up by neferens):
1) Tooltip disappearing, flickering, and third-party addon collisions (TipTac Reborn, Syndicator, RatingBuster Classic, TacoTip, TSM, Leatrix Plus): Root causes: a) ItemRack.ApplyTooltipAnchor set GameTooltip:SetAnchorType("ANCHOR_NONE"), which caused Blizzard's GameTooltip_ShowCompareItem screen-edge horizontal slide (self:SetAnchorType(self:GetAnchorType(), offsetX, 0)) to clear all SetPoint anchors and make GameTooltip + ShoppingTooltip1/2 vanish whenever comparison tooltips reached the screen edge (especially 3-wide Ring/Weapon comparisons or wider TipTac/RatingBuster tooltips); b) PaperDollItemSlotButton_OnEnter forced right-side character slots to ANCHOR_LEFT over the Character Panel, while RegisterCharacterSlotOnEnterHandlers updated OnEnter but left button.UpdateTooltip pointing to Blizzard's captured oldPaperDollItemSlotButton_OnEnter, causing a 0.2s GameTooltip_OnUpdate hop between left and right (or locking over the Character Panel when Syndicator invoked GameTooltip:Show()); c) ShowBreakoutComparison did not exclude Options menuInclude pickers, Set menus, empty slots, already-equipped items, or TinyTooltips. Fixed by removing ANCHOR_NONE, anchoring breakout buttons natively to ItemRackMenuFrame (ANCHOR_RIGHT / ANCHOR_LEFT), chaining right-side character slot tooltips to the right of ItemRackMenuFrame, updating button.UpdateTooltip in RegisterCharacterSlotOnEnterHandlers, and guarding ShowBreakoutComparison and ShrinkTooltip. Extended reported-character-tooltip-anchor-hop and forever-breakout-comparison-default in .tools/test_identity_matching_lua.js. In-game acceptance: test character sheet slots and multi-column breakout menus (gloves, legs, rings, weapons) with and without TipTac Reborn, RatingBuster Classic, Syndicator, TacoTip, TSM, and Leatrix Plus.
2) Per-set queue order switching (neferens): Because ItemRackOpt.PopulateSortList adds all carried wearable items for a slot into every queue with priority = false, two sets with reversed passive trinket orders both have matchedCurrent = true (with the old set's trinket at index 2 of the new set's queue). Updated AutoQueueItemToEquip so passive equipped items (not isEquippedActive) yield to higher-ranked queue candidates (i < currentMatchIndex) even when matchedCurrent is true, while stopping at i == currentMatchIndex; updated EquipSet and EndSetSwap to clear queue state for set.Queues slots and run PeriodicQueueCheck() immediately. Extended .tools/test_queue_runtime_lua.js with the 2-entry reordered passive queue regression.

October 23, 2026 user report (GitHub #34 follow-up): Breakout popout tooltips on the character sheet dropped immediately when pressing Shift or Ctrl while mousing over ItemRackMenu%d buttons. Root causes: popout buttons lacked .UpdateTooltip, GameTooltip:SetOwner assigned ItemRackMenuFrame instead of the hovered button, and TooltipUpdate wiped TooltipType to nil on zero-cooldown items. Named forever-breakout-comparison-default in .tools/test_identity_matching_lua.js verifies: 1) button.UpdateTooltip exists and runs ItemRack.MenuTooltip(button) synchronously; 2) MODIFIER_STATE_CHANGED invokes UpdateTooltip on the active hovered breakout button; 3) TooltipType remains active for zero-cooldown items; 4) DRESSUP modifier updates inspect cursor and ClearTooltip resets cursor; 5) comparison tooltips cascade away from the breakout menu without mouse capture. In-game acceptance: open character sheet, hover weapon and armor breakouts, press and release Shift and Ctrl; verify tooltips remain visible, comparison tooltips cascade without occluding buttons, and cursor updates on Ctrl.

October 21, 2026 user report (GitHub #33): [BUG] Trinket Queue behavior for two passive trinkets seems to have changed. Root cause: In ItemRackQueue.lua, canSwap in AutoQueueItemToEquip was restricted to not ready or list[i].priority. Because passive trinkets have no cooldown, ShouldHoldEquippedItem returned ready = true (since remaining cooldown is 0 <= 30s). When switching between sets with blank trinket slots and distinct passive queues (e.g. Set 1 Hand of Justice vs Set 2 Mark of the Champion), an equipped passive trinket not in the active set's queue (not matchedCurrent) was permanently held against the queue's preferred passive trinket because ready was true and candidate lacked priority. Fixed by recognizing passive equipped items (not isEquippedActive) and permitting queue candidate swaps when the equipped item is unqueued (not matchedCurrent) and not a manual hold (not manualHold). Named regression in .tools/test_queue_runtime_lua.js verifies: 1) unqueued passive Hand of Justice yields to Set 2's top passive queue item Mark of the Champion; 2) unqueued active ready items (e.g. Earthstrike) continue to hold against non-priority queue items; 3) explicit priority = true on queue items can swap out active ready items. Acceptance: create two sets with blank trinket slots, configure distinct passive trinket queues on slot 14, switch between the sets and verify the passive trinkets swap immediately.

October 21, 2026 user report (GitHub #32): [BUG] Error when Edit Mode is engaged (AuraUtil.lua:25: attempt to call a nil value from ItemRackQueue.lua:655 in ProcessAutoQueue). Root cause: on modern/Retail WoW clients, calling AuraUtil.FindAuraByName during Edit Mode transitions causes an unhandled nil call error inside Blizzard's UnpackAuraData. Because PeriodicQueueCheck runs on OnUpdate, the error was spammed 100x/sec. Fixed by adding ItemRack.FindPlayerAura(buff) with safe pcall guards over modern C_UnitAuras.GetPlayerAuraBySpellName, AuraUtil.FindAuraByName, and UnitBuff fallback across all client versions. Named regression in .tools/test_queue_runtime_lua.js verifies that ItemRack.FindPlayerAura safely traps AuraUtil.FindAuraByName errors, returns nil without raising unhandled Lua exceptions, and returns the expected buff when present. Acceptance: on a Retail client, engage Edit Mode and open/interact with ItemRack buttons; confirm no Lua errors are thrown.

October 13, 2026 Forever report from Venruki: ItemRack breakout item tooltips required the
client comparison modifier because Forever does not enable automatic item
comparison by default, unlike current Retail. Exact ItemRack version, Forever
build and item identities were not supplied. Named
`forever-breakout-comparison-default` in `.tools/test_identity_matching_lua.js`
models that client behavior against production tooltip code. It fails before
the option exists and requires the default-on ItemRack setting to request one
comparison for a flyout row without changing WoW's account CVar. It also checks
that disabling the option returns control to the client, Menu on Shift retains
its intentional comparison suppression, missing comparison APIs remain safe,
and unrelated ItemRack tooltips are unchanged. In-game acceptance: on Forever,
hover armor plus paired ring/trinket flyout rows with the option on and no
modifier, then off with and without the comparison modifier. Repeat with Menu
on Shift, Tiny Tooltips, character-sheet and quick-access flyouts; verify correct
comparison items, no duplicate/overlapping tooltips, Lua errors or taint.

October 9, 2026 local user report: `ItemRack/readme.txt`, which ships inside
every release archive, still described the 2.2-era event design, obsolete future
plans and a non-overlapping-set restriction while omitting the Universal client
matrix and current safety behavior. Named `packaged-readme-current-guide` in
`.tools/check_regressions.js` fails against the old file at the shared
Classic/TBC/Forever documentation assertion and passes only when the packaged
guide identifies the supported clients, combat-weapon option, diagnostics and
explicit script approval while excluding the retired guidance. The replacement
was checked against production click, bank, slash-command, queue and event
handlers. The follow-up named `packaged-readme-settings-catalog` inventories
every label in the production `OptInfo` table plus the Set, Queue, Event, rune,
binding, reset and sound editors. It requires explicit scope/default entries for
value-bearing main options and guards the easily misunderstood Script Test,
destructive reset and character/account scope explanations. These are static
packaged-document regressions; verify the next release ZIP contains the updated
readable text beside `ItemRack.toc`.

October 9 beta publishing report: CurseForge's repository packager reported no
TOC for 7297c8b, while our GitHub CurseForge workflow was skipped by its stable-only
job filter. The GitHub ZIP contained both nested addon TOCs. Named standard-gate
`curseforge-auto-beta-published` in `.tools/check_release_flow.js` fails against
that job filter and passes when both published channels reach verification and
upload. `curseforge-auto-beta-all-flavors` builds a real tagged beta Git archive,
verifies every source byte and both versioned TOCs, maps the same five game-version
IDs as stable, and asserts Beta metadata, unchanged multipart bytes and hash receipt.
Existing checks preserve read-only dispatch, stable Release classification,
missing/ambiguous version refusal, durable reservations and no automatic POST
retry. These are workflow-structure and injected-HTTP checks, not a live upload.
Acceptance: publish a future beta containing the updated workflow, confirm its
Actions run is not skipped and the resulting CurseForge file is Beta with all
supported versions. Stable releases must remain Release. Disable the separate
repository-packager integration in CurseForge project settings; it is not used
by the canonical verified-ZIP uploader. The failed historical beta tag is unchanged;
changing dev does not replay its prior release event or alter its workflow.

GitHub #30 (y00), TBC Anniversary / ItemRack 4.53, enUS: ordinary set-menu
clicks bypassed combat deferral for slots 16-18, then failed with protected
PickupInventoryItem/destination_rejected and lost those requests. Named
`issue-30-combat-weapons-*` cases in `.tools/test_batch_and_dualspec_lua.js`
use the reported current/target weapon, shield and relic identities. The
full-set case fails before correction. Both combat-weapons toggle states and
manual slot queues verify retained requests, no transaction/pickup in combat,
post-combat actual equipment and cleared queue/cursor/transaction/set work.
The existing secure-binding suite retains weapon-only/full-set macro coverage,
identity reconciliation and no replay. Bag locations and API timing are modeled;
exact client build is not supplied. On October 9, y00 confirmed in TBC that
4.54-beta1 retained slots 16-18 during combat, equipped them afterward and
produced no Lua errors; the attached trace shows all three CombatQueue entries,
post-combat equipment transitions, transaction completion and an empty final
queue. This is live acceptance of the originally reported menu/slash deferral
failure. The same reply expected the account-wide combat-weapons option to make
menu and `/itemrack equip` requests immediate, but those paths cannot submit
protected actions. Named static regression `issue-30-combat-hotkey-copy` in
`.tools/check_regressions.js` requires the revised label and tooltip to say the
option applies only to saved-set keys assigned through Sets > Bind Key and that
menu, slash, event and queue requests defer. Secure Bind Key behavior itself
still needs reporter/client acceptance, along with both toggle states, full
sets, individual slots, two-handed/off-hand transitions, casting and rapid
replacement requests. Other supported clients require equivalent protected-
action acceptance before stable release.

GitHub #30 October 9 follow-up on 4.54-beta1: y00 confirmed a Sets-tab Bind Key
securely equips slots 16-18 in combat and successfully finishes non-weapon slots
after combat, but the retained non-weapon items had no pending icon on either the
character sheet or quick-access buttons. The cause was a presentation ownership
gap: secure full-set completion is retained in `PendingSetBindingRequest`, while
`UpdateCombatQueue` rendered only physical `CombatQueue` entries. Named
`issue-30-secure-full-set-pending-overlays` in `.tools/test_set_bindings_lua.js`
executes the production request and renderer. It verifies both surfaces show the
reported pending armor, unobserved weapons remain visible, observed secure weapon
completion clears only the weapon overlays, armor remains visible, no duplicate
execution queue entry is created, combat exit executes once, and all overlays
clear. The pre-fix implementation has no set-request projection and fails the
first icon assertion. Live acceptance: use a bound full set with the combat
option enabled, display matching quick-access slots and the character sheet,
enter combat, press the binding, and verify immediate weapon icons clear while
armor icons retain the requested textures until combat exit. Hover a pending
quick-access icon to confirm its target tooltip; repeat a rejected weapon and a
newer superseding set request. Check for stale icons, Lua errors, taint, duplicate
swaps, and correct final gear on every supported client family.

October 8 character-tooltip hop: https://imgur.com/a/v7eD8FY and supplied
OLaVTW6.mp4 show the same equipped ring tooltip on the right around 6.4 seconds
and on the left around 6.6 seconds. Exact client/build, installed addon version,
profile, other tooltip addons and native refresh ordering remain unknown.
`reported-character-tooltip-anchor-hop` in `.tools/test_identity_matching_lua.js`
executes the production character hover, anchor application and Show/OnHide hooks.
It fails before the fix because native ANCHOR_RIGHT survives manual left placement.
Modeled native layout and repeated Show refreshes retain the intended side after
the fix, with 1/2/40-entry profiles, opposite direction, preserved owner/content,
flyout alignment, stale offset cleanup, unrelated owners, hide cleanup, missing
SetAnchorType safety and disabled menus. The menu renderer is stubbed in this
focused anchor test; actual geometry has separate menu-renderer coverage.
This proves the anchor-state conflict is corrected, not the recording's exact
client refresh sequence or protected-action safety. October 11 follow-up
screenshots from locally installed Dev builds show Foreman Belt and, on Forever,
Frontier Britches and Pioneer Gloves still moving from the right to the left of
the right-side row, including with an already-open breakout. MarketSense tooltip
lines are visible. The affected Forever client confirms
`type(GameTooltip.SetAnchorType) == "function"`, disproving the attempted
missing-API fallback; transient-hide and pre-build-alpha experiments also did not
resolve the live reproduction and were removed. No additional correction is
claimed by those attempts. A subsequent live dump on `CharacterHandsSlot` returned
false for equality with ItemRack's global wrapper and true for equality with the
captured original handler. This confirms Forever retained Blizzard's function
object when the frame was created, so changing the global name never routed real
slot hovers through the tested ItemRack wrapper. The extended named regression now
starts with that reported frame-script binding, runs production registration,
requires idempotent replacement and verifies the captured native handler executes
exactly once before the existing anchor assertions. Static standard-gate coverage
requires registration from `InitButtons`. The exact Forever build remains unknown.
After installing the corrected Dev build and reloading on October 11, the reporter
confirmed the tooltip-hop problem appeared solved. This is live acceptance of the
reported Forever character-slot dispatch failure. Other supported clients and
tooltip-addon combinations retain the acceptance checks below.
In-game acceptance: repeat
the recorded ring/armor hovers and flyout rows with small/large/empty menus,
both directions and multiple UI/menu scales; wait for data/comparison refresh,
rapidly change slots, toggle character menus off and open equipment manager.
Check bags, action bars and Options retain normal tooltips, contents/set lines
stay present, and no hop, Lua errors or taint occurs, including in combat.
Repeat with tooltip addons enabled/disabled.

October 8 Forever report: missing set lines with the setting enabled. The
`forever-modern-set-tooltip` case in `.tools/test_identity_matching_lua.js`
models data-processor registration and invokes the production callback and
membership renderer; verifies public-set filtering, identity differences,
both settings, nil/error/secret links, one registration and Classic fallback.
Pre-fix code has no processor registration or callback. Exact client build,
reporter identity and in-client reproduction remain unavailable. Acceptance:
hover bag, equipped and linked items on Forever with both settings on/off,
including Baganator tooltips; check lines appear once and no Lua/taint errors.
Baganator 834-2-g8c53fdf explicitly excludes Forever from its separate ItemRack
adapter. The suggested upstream change is documented in BAGANATOR_COMPATIBILITY.md;
it is not bundled or claimed to have passed live integration acceptance.

The October 7, 2026 feedback after 4.53 describes zoomed main artwork,
inset breakout artwork and independent breakout spacing. The comparison image,
reporter/client build and skin settings were not supplied. `reported-icon-zoom`
and `reported-breakout-inset` in `.tools/check_secure_templates.js` check full
texture coordinates and bounds; the former fails on 4.53. The production
`reported-breakout-spacing` case in `.tools/test_batch_and_dualspec_lua.js`
fails on the pre-fix renderer and verifies independent spacing, both wrap
orientations, frame containment, legacy defaults, unchanged set-menu spacing
and a scaled short screen. In-client acceptance must compare Tidal Charm to
the action bar at equal effective scale, check trim/selection/cooldown alignment
in both icon pickers, and repeat with Masque enabled/disabled. Geometry tests
do not establish pixel-perfect rendering or resolve the unspecified picker
trim observation.

The October 7 CurseForge deployment request extends `.tools/check_release_flow.js`
in the standard gate. Production deployment verification reads a real `git archive`
fixture and checks both folders, every tag blob, checksum, TOC/project/version
mapping and notes. Injected HTTP responses exercise missing credentials, exact
and missing/ambiguous game versions, beta/stable metadata, the unchanged multipart
ZIP, returned file ID, changed-file refusal and no automatic POST retry. The
workflow reserves a persistent deployment before upload. `curseforge-clean-release-assets`
guards the screenshot's public JSON downloads; production reservation/status
handlers cover legacy guards, all prior deployment states, inaccessible history,
exact tag/hash, unchanged source, receipt mismatch and idempotent successful-receipt
migration without another CurseForge POST. Detailed JSON remains an Actions
artifact, and retiring the old secret prevents historical jobs from bypassing
the migrated guard. The named workflow case fails against the 4.53 asset publisher.
These fixtures do
not prove the account's ItemRack project permission, live API submission,
moderator approval or CurseForge installation; the read-only Actions setup run,
actual upload receipt and client installation remain deployment acceptance.

The October 4, 2026 comparison review and user clarification about weapon-only
saved sets are covered by `weapon-only combat binding is secure and never replayed`
in `.tools/test_set_bindings_lua.js`. It checks weapon-only and opt-in full-set
macro configuration, preserved item fields, repeated combat equip intent,
deferred completion, wrong-copy repair, setting disablement, and unsafe input
rejection. The pre-change empty secure carrier fails the macro assertion.
No affected live-client build or specific weapon identities were supplied;
these are production-Lua contract regressions, not verified protected actions.
The same review's missing/incomplete icon APIs and missing combat-text function
failed before correction in `.tools/test_set_icon_picker_lua.js` and the named
`Forever notification API fallback` case in `.tools/test_cooldown_integration_lua.js`.
Shared-provider taint and actual client rendering remain client acceptance checks.

| Report or failure | Permanent focused coverage |
|---|---|
| October 6 follow-up screenshot: searching `lightning` shows No matching icons | `.tools/test_set_icon_picker_lua.js`: `reported-lightning-cross-class-search` fails against 0d3a1cc's spellbook-only catalog and passes with independently generated game-data aliases and artwork for the matching client family. The fixture has only a rogue spellbook; Lightning Bolt/Chain Lightning remain selectable with and without macro-icon enumeration. `reported-lightning-numeric-string-icon` independently fails against the previous filename-prefix conversion and passes when string file IDs remain numeric textures. Neighboring coverage checks fully qualified paths, Classic `player`/legacy `spell` tokens, matching filtered labels, Era/TBC/Forever (including 1.16) artwork boundaries, scoped selection/reset, terminal gear, policies and cleanup. `ItemRackIconNames.lua` is loaded by the actual Options TOC and standard Lua gate; its compiler records client-data source URLs and SHA-256s. The screenshot supplies the query and empty result; character class, exact client/build and API outputs were requested but remain unavailable. These proven code gaps are not confirmation of the screenshot's exact cause; live Lightning search/rendering and client reload remain acceptance. |
| October 6 request: provide a way to restore a deleted stop-queue row | `.tools/test_set_icon_picker_lua.js`: `queue-restore-deleted-stop-marker` deletes the marker through production `SortMove` and fails against 283711d because there is no restore control. Production restore, selector, renderer, SaveSet and next-item lookup cover appending/selecting one marker, moving it before a carried candidate to enforce the existing runtime boundary, duplicate refusal, empty/disabled and long paginated queues, inactive-set ownership, saved policy/icon snapshots, missing slot/list/set, future schema refusal and closed-editor cleanup. Control rectangles retain the existing non-overlap checks. Terminal equipment, active set, enablement and unrelated queue scopes remain unchanged. No specific client/build, item identities or profile were supplied; these are modeled editor flows. Live label spacing/clicks, scrolling and reload persistence remain acceptance. |
| October 6 item-icon picker screenshot/request: no search field to narrow choices by spell name; include spells and item icons together | `.tools/test_set_icon_picker_lua.js`: `queue-icon-spell-search` fails against 463fb6c's picker without a live search field. `queue-icon-spells-and-items` checks searchable item names and browsing spells absent from the macro icon list alongside item icons. Production search/catalog/picker handlers cover partial spellbook names, shared-icon aliases, literal text, empty results, filtered pagination and stale-cell clearing, clear/reopen, reset with zero results, Classic/modern/incomplete/failing/missing APIs, direct spell-name/ID lookup and cache refresh. They assert unchanged equipment, queue owner and set-icon catalog/selection, scoped saved icon/policy and focus/context cleanup. No specific target spell or client build was supplied; spellbook/API responses are modeled. This initial implementation indexed player spellbook names; the later Lightning report above extends it across classes. Live typing, localized fonts, real lookup availability, tooltip/scroll rendering and reload persistence remain acceptance. |
| October 6 Queue screenshot: selected trinket settings and icon label overlap the Global Queues footer; request a small right-side popout | `.tools/test_set_icon_picker_lua.js`: `queue-controls-right-popout` executes the production selector, layout, reorder/delete, item-policy and queue-enable handlers. It fails against cd55f75 when selecting an item hides the slot header/auto-queue control and passes after moving editing controls into a Queue-owned panel. XML-sized control rectangles cannot overlap each other, the list or scope footer; modeled Options scales 1/1.3/1.6, stop/empty selection, inactive-set ownership, saved policies, unchanged terminal gear and picker cleanup are checked. The screenshot supplies the overlap but no exact item links, client build or full profile; the identity fixture is synthetic. Live fonts, screen-edge placement, skinning, scaling and reopen/reload remain client acceptance. |
| October 5 fresh trace: GetQueueItemLocation line 1830 calls nil while scanning bag 0 for `6256::::::::16:1485::14:::::::` | `.tools/test_set_icon_picker_lua.js`: `reported-queue-container-api-missing-global` uses the supplied full identity, reproduces the unguarded global call against 53af365, and passes through namespaced bag and bank scans after correction. It also renders the Queue with both legacy container and quality globals absent, preserves native-era legacy-only discovery, API precedence, closed-bank semantics, missing-provider unknown status, equipped-item detection and nil counts, and asserts terminal gear, global scope, saved policy and popup cleanup. Client build, ownership/location and complete profile were not supplied; bag/bank locations are modeled, while live Queue opening after reinstall/reload remains acceptance. |
| October 5 Options screenshot: full Universal title overlaps Queue; request compact IRU / IRU-B and hover version | `.tools/check_secure_templates.js`: `compact-version-badge` fails against the unbounded title and passes with a 40-pixel title and 44-pixel hover region measured against the actual window/tab XML geometry. `.tools/test_set_icon_picker_lua.js` executes the production label and hover callbacks for Dev, stable and long beta versions, checks full metadata above the owning badge, and unchanged icon choices. Live font rendering, drag handling, tooltip cleanup and Options scaling remain acceptance checks. |
| October 5 follow-up: Stonesplinter Axe queue nil call at line 2204, quality 2, texture 132410, slot 16, six entries | `.tools/test_set_icon_picker_lua.js`: `reported-axe-quality-api-missing-global` extends the already failing-before/passing-after color-API regression with the reported row values and six-entry visibility. It checks namespaced uncommon coloring, final main-hand gear, global queue scope, saved policy and popup cleanup. The supplied line matches the pre-fix dev call; on-disk clients already contain its fallback. Full item identity, client build and confirmation that this capture followed a reload remain unavailable; live recurrence after reload would require fresh evidence. |
| October 5 local user trace: Hunting Boots queue crashes at SortListScrollFrameUpdate line 2023 with a nil function | `.tools/test_set_icon_picker_lua.js`: `reported-queue-quality-api-missing-global` reproduces the missing global `GetItemQualityColor` failure before correction and renders the reported Hunting Boots name, texture 132592, quality 1, slot 8 and two queue rows afterward. The trace line matches beta/pre-icon source; installed dev code retained the same unguarded API call. Exact saved boot identity and client build were not supplied, so the test uses a synthetic full identity. Neighboring cases retain legacy API precedence, namespaced API support, constants/white fallback and incomplete-provider containment, visible rows, terminal gear/set/global queue scope, entry settings and popup cleanup. This proves the production call failure, while live `/reload` and Queue opening remain pending user acceptance. |
| October 5 report: Era 4.51 global Head Queue page shows Gnomish Mind Control Cap and Catseye Ultra Goggles twice, including with the bank open | `.tools/test_identity_matching_lua.js`: `queue-page-normalized-duplicates` fails against raw item-field keys and passes with normalization. Synthetic identities cover empty/zero fields, retained first-entry settings/order/custom icons, distinct enchants/runes, unavailable saved items, stop-marker cleanup and idempotent reopening without equipment/context changes. `queue-page-missing-variant-tooltip` fails when a missing saved enchant displays a carried same-base copy; strict Queue tooltips correct it while other callers retain compatible fallback. The screenshots establish duplicate names, addon version, client family and global Head scope, but do not expose saved/live identities, enchants or exact client build; these proven code defects are not yet confirmed as the screenshot's cause. |
| Queue item icon feature and unavailable-item presentation | `.tools/test_set_icon_picker_lua.js`: `queue-item-icons` executes production queue policy, picker creation/click/reset/scroll/cancel, row and character/flyout rendering paths, and SaveSet. It checks global/per-set/event inheritance, disabled-queue styling, explicit boundaries, enchant/rune distinction, after-stop styling, stale scope/selection refusal, own character overlays, native defaults, saved policy/icon snapshots, open-bank exact location, closed-bank non-ownership and unchanged terminal gear/context. These modeled frame APIs do not verify live rendering, taint, client bank-event order or reload serialization. |
| Supplied quick-access boot screenshot: item artwork does not fill the button and the gap grows with scale | `.tools/check_secure_templates.js`: `quick-access-full-icon-coverage` measures production XML anchor bounds for the icon and cooldown at 0.5x, 1x, 1.5x and 2x. It fails against the original inset template and passes with full button coverage. Existing template checks retain secure-slot separation and owned presentation. Client build and skin settings were not supplied; real rendering, cooldown masks and Masque reskinning still require client acceptance. |
| Supplied three-rogue complaint: Universal download appears as Anniversary in the addon list | `.tools/check_regressions.js`: named Universal naming complaint guards fail against the old TOC titles and pass after correction. `.tools/check_release_flow.js` executes the shared release-post renderer for beta and stable titles and preserves channel labels. Module identifiers, dependencies and archive naming retain existing standard-gate coverage. Addon-list and Options title layout require client acceptance. |
| GitHub #29 / DefinitelyNotNate: weapon/shield set swaps roll back or finish with wrong weapons after 4.46 pipelining | `.tools/test_batch_and_dualspec_lua.js`: `issue-29-reported-shield` uses the reported 4.51 / Classic Era 1.15.9 identities and settings; `issue-29-followup-stale-source` models the follow-up with a synthetic third weapon. Both fail against candidate e28390c and pass after correction. Neighboring cases cover full bags, paired weapons, partial shield/held-item/main-hand-only moves, no-space refusal, later-pass rejection and rollback, actual endpoints, restoration history, queue context, unequip, and cleanup. `.tools/test_transaction_engine_lua.js` verifies stale expected-source rejection before any pickup. Live item-lock timing and protected equipment acceptance remain required. |
| PR #28 / msromike: Forever 1.60.1, ItemRack 4.51 login fails when GetCurrentBindingSet returns 0 | `.tools/test_set_bindings_lua.js`, `binding save waits for a valid binding set`, reproduces the pre-fix SaveBindings error, verifies deferred persistence once set 2 becomes available and immediate saving for set 1. Login continuity and relog persistence still need client acceptance. |
| PR #26 / msromike: relocated minimap button needs a fixed set-menu direction | `.tools/test_batch_and_dualspec_lua.js`, `minimap-menu-direction`, fails before the fix for Up and verifies Auto/unset compatibility plus all fixed dock directions. Rendering and minimap-collector layering remain client acceptance checks. |
| CurseForge baniro_: Mounted movement restores gear but loses the set and queues | `.tools/test_event_integration_lua.js` verifies final base-set and queue-context restoration. |
| Missing saved items block the remaining set | `.tools/test_transactions_lua.js` verifies partial-set planning while retaining unsafe-transition guards. |
| CurseForge Antatra: missing cooldown-state function produces recurring errors | `.tools/test_cooldown_integration_lua.js` verifies missing-module containment and one warning; it does not establish why the original client module failed to load. |
| GitHub #24: two Bracers of Nimble Thought with different enchants resolve to the wrong copy | `.tools/test_identity_matching_lua.js` uses the reported item/enchant identities and covers exact-first lookup, compatible fallback, queues, and the picker. |
| Live 4.47 Ghost Wolf report: form 1, zero bar forms, enabled event never activates | `.tools/test_event_processors_lua.js` reproduces the reported API values and sanitized specialization/Ghost Wolf/Mounted profile. It verifies event ownership, modeled plan completion, final equipment and logical queue context, plus numeric and legacy/modern localized named-form compatibility. Protected equipment actions still require client acceptance. |
| GitHub #24 follow-up audit: an early fallback steals a later exact source during execution | `.tools/test_batch_and_dualspec_lua.js` reproduces the execution-order failure with synthetic ring identities through production lookup, set planning, batching, and observed transaction completion; also checks an already-equipped exact target, an early wildcard, and a paired-slot exchange. This is not a reproduction of the untriaged SoD report. |
| Forever screenshot: set icon picker contains permanent blank, multiply-highlighted cells | `.tools/test_set_icon_picker_lua.js` models uncached item textures, unsupported slot textures, missing saved icons, invalid spell/macro icons, and late item-data refresh. It verifies a dense twenty-slot prefix and visible fallback icons; final rendering remains an in-client acceptance check. |
| CurseForge fr33lanc3 / ConaldPetersen / PR #25: queue diagnostic branch calls unqualified ResolveProxy causing nil error on Classic Era | `.tools/test_queue_runtime_lua.js` reproduces the nil global call in `ShouldHoldEquippedItem` under active `QueueDiagnostic` and verifies resolution via `ItemRack.ResolveProxy`; `.tools/check_regressions.js` guards against unqualified global calls. |
| ItemRackOptions XML relative frame error: ItemRackOptItemStatsPriority cannot find relative frame ItemRackOptItemStatsDelay | `.tools/check_regressions.js` ensures `ItemRackOptItemStatsDelay` is instantiated without an errant `virtual="true"` attribute. |
| Classic Era nil talent/item API calls: GetTalentTabInfo in GetSpecName, GetItemFamily in ValidBag, and IsEquippableItem in PopulateKnownItems | `.tools/check_regressions.js` verifies `C_Item` fallback shims and nil-safety guards in `ItemRack.lua`, `ItemRackEquip.lua`, and `ItemRackOptions.lua`. |
| Forever / Camelot 1.60 report: MenuMouseover nil error (count 1413) due to missing `MouseIsOver` | `.tools/test_batch_and_dualspec_lua.js` tests `ItemRack.MenuMouseover` without `MouseIsOver` and with `GetMouseFoci`; `.tools/check_regressions.js` verifies the global shim and safe mouseover checks. |
| Forever client: suppress breakout menu during Equipment Manager | `.tools/check_regressions.js` verifies `ItemRack.IsEquipmentManagerOpen` suppression logic and hooks. |
| Forever / Camelot 1.60 report: `ItemRack.ValidBag` nil error due to missing `GetItemFamily` | `.tools/test_batch_and_dualspec_lua.js` tests `ItemRack.ValidBag` with `C_Item.GetItemFamily`; `.tools/check_regressions.js` verifies the global shim and safe `GetContainerNumFreeSlots`/family checks. |
| Universal release package/client metadata | `.tools/check_release_flow.js` verifies the single universal archive name and local client discovery; `.tools/check_regressions.js` verifies both TOCs carry the official Classic and Forever/Camelot interface matrix. |
| Forever / Camelot 1.60 report: `PopulateKnownItems` nil error due to missing `IsEquippableItem` | `.tools/test_batch_and_dualspec_lua.js` tests `ItemRack.PopulateKnownItems` with `C_Item.IsEquippableItem`; `.tools/check_regressions.js` verifies the global shim and safe `IsEquippableItem` checks. |
| Forever / Camelot 1.60 report: `ProcessBuffEvent` secret number comparison error on `GetUnitSpeed` | `.tools/test_batch_and_dualspec_lua.js` tests `ItemRack.IsPlayerMoving` with simulated secret number objects; `.tools/check_regressions.js` verifies `ItemRack.IsPlayerMoving` guards and absence of unguarded `GetUnitSpeed` comparisons. |
| TBC Anniversary: equipped set items do not update minimap icon | `.tools/test_identity_matching_lua.js` verifies normalization of empty vs zero colon-delimited item fields; `.tools/test_batch_and_dualspec_lua.js` verifies `ItemRack.UpdateCurrentSet` auto-scans and matches saved sets when `CurrentSet` is unequipped or nil; `.tools/check_regressions.js` ensures `NormalizeItemFields`, set auto-scanning, and slot-specific queue readiness gating. |
| TBC Anniversary: character sheet swap menus appear despite being disabled | `.tools/test_batch_and_dualspec_lua.js` verifies `PaperDollItemSlotButton_OnEnter` hides open menus and suppresses new ones when `CharacterSheetMenus == "OFF"`; `.tools/check_regressions.js` guards early return in `PaperDollItemSlotButton_OnEnter`, `PaperDollFrame` exclusion from `MenuMouseover` keep-alive, and immediate dismissal in `OptListCheckButtonOnClick`. |
| TBC Anniversary / modern WoW report: TooltipDataProcessor fails to show set info when hovering bag items (e.g. Baganator / modern tooltips) | `.tools/test_identity_matching_lua.js` verifies `OnTooltipItemData` resolves bag and inventory items via `data.getterName`/`data.getterArgs`, resolves `TooltipUtil.GetDisplayedItem`, `data.guid`, `data.hyperlink`, and `data.id`, and `GetIRString` parses raw `item:...` strings without `|h`; duplicate tooltip lines are prevented. |
| GitHub #33 follow-up / neferens: manual item swaps silently hijack CurrentSet and per-set queue context on identical-armor sets | `.tools/test_queue_runtime_lua.js` verifies CurrentSet preservation during live manual swaps, hybrid state tracking via `ItemRack.HybridSet`, split-icon visual rendering via `SetButton20Visual`, and startup recovery when CurrentSet is nil. |



The later supplied three-rogue diagnostic dump confirms runtime 4.51 and a
global boots queue with item 7189 marked priority. It records successful Mount
and Stealth set transactions followed by AutoQueue replacing their boots; this
sequence supports a priority override rather than a blocked keybind. It also
records Mount as mismatched while its saved boots are still worn. A production
Lua diagnostic probe reproduced the predictive queue/set-recognition result,
but no correction or permanent failing regression for that behavior is claimed.
Client build, reporter/source link, comparative working-character state and
any later blocked-keybind sequence remain missing.
The later supplied boot screenshot supports the quick-access sizing complaint.
The original production geometry reproduced a two-pixel inset in a 36-pixel
button, which grew in screen pixels when scaled. The default geometry is now
corrected and covered above; live client and skin-specific rendering remain
unverified.

The recent CurseForge report by leocard about SoD items being reported missing
still needs client build, saved/live item and rune identities, and a diagnostic
dump. Rune-specific matching remains strict; passing synthetic cases does not
establish that report's cause or resolution. The SecureCmdOptionParse comment
by maxon_iv is a longstanding macro enhancement request, not a demonstrated
recent-release regression.

Additional pre-deployment compatibility checks in those standard suites cover
zero-bar numeric Warrior/Rogue/Shaman identities, humanoid form 0, repeated
stance evaluation without frame or gear churn, Dire Bear/Aquatic spell IDs,
exact carried rune lookup, explicit unengraved rune 0, wrong-rune refusal,
and observed partial-set completion when a later item is missing or only one
physical copy exists for two requested slots. Class identity cases model API
responses, not actual client spellbooks or stance availability.

## Large-profile coverage

| Workload | Generated profile | Code-level use cases and invariants |
|---|---:|---|
| Event ownership | 64 physical sets, 100 activations, 80 seeded removals | Overlapping slots, distinct events sharing a set, repeated sets at different depths, Zone-style insertion below a visible owner, stale generations, arbitrary buried removal, manual slot release, and same-event generation replacement. Every operation verifies frame/order indexes, effective physical gear, and final restoration to the original base. |
| Queue policy | 64 sets × 19 slots, 96 event-stack entries | Current-set boundaries, duplicate event-set inheritance, global fallback, missing explicit sets, per-set queues disabled, context inheritance disabled, false enabled values, atomic owner/list/enabled provenance, and no mutation of manual choice, event order, or unknown set fields. |
| SavedVariables migration | 48 sets plus global queues; 931 queues and 3,724 legacy records | Numeric-string slot keys, scalar and canonical entries, sparse gaps, corrupt entries, fail-closed stop markers, legacy priority/keep/delay recovery, nested unknown metadata, quarantine, deep backup, idempotent rerun, and unknown-future-schema refusal. |
| Equipment transactions | 24 complete saved sets across 96 generated switches plus contention cases | Bag↔equipment and equipment↔equipment planning, occupied destinations, exact endpoint observation, serial execution, seven later-step destination failures with full rollback, locked-source resume, rapid-click collision, user cursor ownership, spell targeting, one terminal callback, and zero cursor/transaction residue. |

The event workload uses seed `44501`. Keep that seed stable for the release
gate. If broader fuzzing is added later, report the failing seed and convert
the smallest failure into a named deterministic fixture.

## Test boundary

These tests prove ItemRack's Lua state and its reactions to modeled WoW API
outcomes. They cannot emulate Blizzard's protected-action and taint engine,
real client item-lock timing, unique-equipped restrictions, Masque behavior,
rendering, or frame-time cost. Those remain client acceptance cases in
[`BETA_TEST_CHECKLIST.md`](BETA_TEST_CHECKLIST.md); a green `npm test` must not
be used as evidence that those client-only gates were run.

When adding a reported failure, keep both layers when relevant:

1. Add the smallest focused regression near the owning module under `.tools`.
2. Add or extend a many-set sequence when depth, repetition, migration size,
   or transaction ordering contributed to the failure.
3. Assert the terminal state, not only that an API call was submitted.
4. Preserve unknown SavedVariables fields and verify reruns are idempotent.

### Equipment Manager Sync catalog

`standard-empty-versus-ignored-link` models Standard's saved ammo, ignored
shirt and trinkets and empty off-hand against simulated Blizzard slots.
It failed before the change. Both link directions must preserve slot choices,
refuse real item differences and report unavailable data. The screenshot
shows worn gear, not the native saved snapshot. Retry Link on Forever and
check the resulting link or slot report, then reload and check both sets.

`equipment-manager-standard-pair-link-and-unlink` selects Standard in both
catalogs after copying it, links without a second native write and unlinks
from the Blizzard side. In Forever verify the four actions, the matching-name
hint and link persistence after reload.

`equipment-manager-standard-without-mirror` selects Standard on the left with
no native selection, checks the destination buttons and unsaved-edit guard,
then creates a copy and links it without another write. In Forever, check
the labels and native copy with Standard, Fish and Swimmin as pictured.
The screenshot alone does not establish why the editor reported unsaved edits.

The multi-page selection and link conflict, editor and unsaved changes, and
serialized batch export cases in `.tools/test_equipment_integrations_lua.js`
cover both catalogs, retained queues, reused native IDs, cancellation and delayed
completion. In Forever, repeat with more than nine sets, verify the selected
counts and layout, edit and save a new set, and check native writes, final worn
gear and link persistence after a reload.

The `equipment-manager-two-catalog-import-and-sync` regression in
`.tools/test_equipment_integrations_lua.js` opens Sync without a set selected
in the editor, selects a Blizzard row, imports and links its native ID, refuses
a repeat import, and unlinks without deleting either copy. The Lua harness
models the frame API. Live Forever rendering, native set enumeration, and
both transfer directions still need client verification.

The Forever screenshots show a same-name Fish collision, unsupported slot
messages, and a slot 15 mismatch. The
`equipment-manager-transfer-after-equip-and-safe-existing-link` case exercises
the production completion callback, requires zero native writes before gear
matches, skips ItemRack ammo slot 0 for native transfers, links matching copies
without writing, refuses conflicting copies, and refreshes a visible catalog
after a native deletion. The screenshots do not identify the exact unsupported
slot or the underlying worn and saved item identities. Repeat both transfers
and the Fish link in Forever to confirm client behavior.

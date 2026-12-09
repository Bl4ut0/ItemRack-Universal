# Equipment and Outfit Integration Plan

Updated 2026-12-06 from ItemRack `dev` and EternityUI Gear PR #17.

## Review scope and findings

[EternityUI Gear PR #17](https://github.com/jaimesares/eternity-wow-addon/pull/17) is already merged (merge commit `68f12bd`). It adds a full equipment-set addon, optional mirroring to Blizzard's Equipment Manager, and a one-click ItemRack import for sets, supported event rules, trinket queues, hidden sets, and helm/cloak flags. It skips conflicting set names instead of replacing them. While ItemRack is loaded, its automatic features are paused to prevent two managers from driving swaps. The PR reports emulator tests (68 Gear and 18 Discs tests), but explicitly says it had not been played in game.

GitHub currently returns no PR conversation comments, inline review threads, or review submissions for #17. The connected session has no Dot browser surface, so Chime could not be consulted there. These are evidence limits, not indications of approval or rejection.

ItemRack already suppresses character slot menus while Equipment Manager is open. The new integration uses `C_EquipmentSet` directly. It runs independently of ItemRack's event rules, queue settings and swap ownership.

## Transmog outfit situations

The current transmog outfit API exposes situation configuration and an active-outfit signal. The documented surface includes `C_TransmogOutfitInfo.GetActiveOutfitID()`, `GetOutfitsInfo()`, `GetOutfitInfo()`, situation query/update methods, and `TRANSMOG_DISPLAYED_OUTFIT_CHANGED` / `TRANSMOG_OUTFITS_CHANGED` events. Situation options include specialization, loadout, and Equipment Manager set identifiers. See [C_TransmogOutfitInfo](https://warcraft.wiki.gg/wiki/C_TransmogOutfitInfo), [the active-outfit event](https://warcraft.wiki.gg/wiki/Event:TRANSMOG_DISPLAYED_OUTFIT_CHANGED), and [the API reference](https://warcraft.wiki.gg/wiki/C_CharacterServices).

**Code-level conclusion:** ItemRack can observe outfit changes through the public event and query APIs; it does not need to hook Blizzard UI frames or replace API functions. The event is enough to read the new active outfit and apply an explicit ItemRack mapping if we choose to build one. The public event is not documented with a trigger-reason payload, so it does not tell us which situation caused the change. API presence and event delivery still need confirmation on each supported client; the emulator does not fire these events on its own.

The most promising benefit is indirect: if ItemRack can safely mirror a set into Blizzard's Equipment Manager, the transmog system may be able to select the matching cosmetic outfit through its native Equipment Manager situation. That keeps appearance selection in Blizzard's system and physical gear swaps in ItemRack. Confirm that ItemRack's slot-by-slot swaps cause the client to recognize the mirrored native set and fire the expected outfit change before relying on this path.

## Development build

| Command after `/itemrack integration` | Behavior |
| --- | --- |
| `list` | Show Blizzard set IDs and native equipped status. |
| `preview <ID>` | Show import eligibility and included and unavailable slot counts. |
| `import <ID>` | Copy the equipment portion to a new ItemRack set. It uses base item IDs, preserves explicitly empty slots, skips ignored slots and skips unresolved items whose ID is missing. |
| `export <ItemRack set>` | Create a new Blizzard set from the physically worn slots. Ignored slots remain outside the snapshot. Export requires the original slot positions and an idle character outside combat. Explicit ammo slots are outside the first export scope. |
| `outfit`, `trace on`, `trace off` | Read the active outfit and optionally log active outfit changes in chat for this session. |

The integration runs on Forever. Import and export create independent copies. To create a linked copy, equip the saved ItemRack set, open **Sets → Sync**, and click **Link**. To opt in once for the character, enable **Auto-link Equipment Manager sets** in Options. ItemRack creates a mirror as each set is saved or equipped with the saved gear worn. Turning the option off stops creating new mirrors. Existing links continue to sync until unlinked. **Unlink** preserves both copies and excludes that set from automatic linking.

ItemRack updates a linked copy on save or equip when the saved gear is worn and the native definition still matches the last accepted version. A name collision prevents creation.

A native definition edit asks before updating ItemRack and keeps its saved queues and other ItemRack metadata. `review <name>` reopens a pending definition change. A successful native equip of a linked set asks whether ItemRack should follow up with its queue context. Accepting uses the normal ItemRack set path. A renamed, missing, or unreadable mirror is left alone.

For live acceptance, save a linked set in ItemRack with the new gear already worn and inspect the native copy. Make a native edit, cancel, then use `review` and accept. Confirm the ItemRack gear changes and its queues survive. Equip the linked set from Blizzard, test both answers, and check whether the expected queue runs after accepting. Repeat after reload. Native transmog situation recognition is a separate live check.

## Live client checks

1. On Forever, save a small native set with one equipped item, one empty slot and one ignored slot. Run `list`, `preview <ID>` and `import <ID>`. Open the imported set in ItemRack and confirm slot membership. Repeat import and confirm the original survives.
2. Save a partial ItemRack set with a unique name. Export while wearing it, inspect ignored and empty slots in the native pane, and try exporting a second time. Swap the exact items out and back with ItemRack. Check `list` for Blizzard's equipped status. Repeat after reload and relog.
3. With an outfit situation for that native set available, turn `trace on`. First equip the native set from Blizzard's UI as a control. Then equip other gear and use ItemRack to return to the same set. Record native equipped status and whether the outfit changed on each path. Try a manual outfit switch and confirm a trace appears. Record the Forever client build and missing capabilities.
4. Where EternityUI is installed, add the exported native set to a Disc and confirm it resolves. Check that Gear leaves its automatic rules paused while ItemRack drives gear swaps.

## Follow-ups after the live checks

- Use the control test to decide whether native situations can follow ItemRack swaps on each client. If the native equipped flag updates but the outfit only changes after Blizzard's own equip action, preserve the two routes and report that distinction.
- Test native ID lifetime across delete and recreate. ItemRack checks the ID, name, icon, and gear before writing. A replacement with identical data cannot be distinguished through those fields.
- The previously discussed Keep Menu Open, biome and dual-state events, cooldown font, and queue pause already exist on `dev`. Their live acceptance can be checked in the same client session. Reporter-specific issues with missing evidence remain in [Testing](TESTING.md).

# ItemRack Universal

ItemRack is an equipment-set, quick-swap, event, and cooldown-queue addon for World of Warcraft Classic clients.

One release archive supports:

- Classic Era, Hardcore, and Season of Discovery
- Burning Crusade Classic Anniversary
- WoW Forever/Camelot

There are no separate Forever and TBC editions. Every client uses the same `ItemRack-universal-{Version}.zip` and the same source tree.

## Supported clients

| Client family | Interface metadata | Common installation folder |
|---|---|---|
| Classic Era, Hardcore, Season of Discovery | `11508`, `11509` | `_classic_era_` |
| Burning Crusade Classic Anniversary | `20505`, `20506` | `_anniversary_` or `_classic_` |
| WoW Forever/Camelot | `11601`, `16001`, `AllowLoadGameType: camelot` | `_classic_beta_` |

ItemRack detects the APIs exposed by the running client. Legacy globals, modern `C_*` namespaces, missing UI helpers, and protected/secret-value differences are handled inside one shared compatibility layer.

## Installation

1. Download the newest ZIP from [GitHub Releases](https://github.com/Bl4ut0/ItemRack-Universal/releases) or [CurseForge](https://www.curseforge.com/wow/addons/itemrack-universal).
2. Extract it into the selected client's `Interface\AddOns` directory.
3. Confirm these two folders exist directly under `AddOns`:
   - `ItemRack`
   - `ItemRackOptions`
4. Restart the client or run `/reload`.

`ItemRackOptions` is ItemRack's load-on-demand configuration module. It is included in the same distribution and is not a separate addon download.

The addon list displays **ItemRack Universal** and **ItemRack Universal Options**. Keep the folder names `ItemRack` and `ItemRackOptions`: these stable module identifiers are used by dependencies and asset paths. The product name and ZIP name do not require renaming those folders.

## Main features

- Save and equip full or partial gear sets.
- Bind sets and individual equipment slots to keys.
- Weapon-only saved-set hotkeys equip during combat. Enable **Full-set hotkeys swap weapons in combat** in Global Settings to also equip the weapon portion of full sets immediately and finish the remaining gear after combat. This requires a key assigned with **Sets > Bind Key**; flyout clicks, `/itemrack equip` macros, events, and queues remain deferred. Combat presses equip rather than toggle; empty-slot and rune-specific weapon requests remain deferred.
- Add movable quick-access buttons from the character sheet.
- Open flyout menus containing compatible carried and banked items.
- Automatically equip sets for specializations, stances, mounting, movement, zones, buffs, drinking, and other events.
- Configure per-slot and per-set cooldown queues.
- Distinguish same-base items with different enchants, gems, suffixes, or runes.
- Defer restricted swaps safely through combat, casting, loading screens, and item locks.
- Use one-frame multi-item pipelining where the client permits it.

See the [controls reference](docs/CONTROLS.md) for the full mouse, keybinding, macro, and slash-command reference. The packaged [ItemRack guide](ItemRack/readme.txt) includes a detailed explanation, scope, dependency, and fresh-profile default for every setting.

## Quick start

- `/itemrack opt` opens ItemRack Options.
- Right-click the minimap button to open Options.
- Left-click the minimap button to select a saved set.
- Alt-click an equipment slot on the character sheet to create or remove its quick-access button.
- Alt-click the character model to create or remove the set button.
- Use the **Sets** tab to save gear and assign specialization links.
- Use the **Events** tab to explicitly enable automatic triggers.
- Use the **Queue** tab to prioritize cooldown items.

Linking a set to a specialization does not silently approve every automatic behavior. Review and enable the corresponding event when you want ItemRack to control that transition.

## Script-event safety

Script events execute Lua with addon privileges. ItemRack therefore requires an explicit trust decision:

- A valid script saved through ItemRack's editor is approved for its exact name, trigger, and source.
- A script inserted or changed externally remains disabled until the player accepts ItemRack's warning prompt.
- Changing approved source invalidates the approval.
- Rejected or invalid external additions cannot persist through ItemRack's saved script-event path.

WoW addons share one Lua environment, so no addon can fully sandbox another hostile addon or WeakAura. Remove any untrusted addon or aura that introduced malicious code.

## Diagnostics and bug reports

1. Run `/itemrack debug`.
2. Reproduce the problem.
3. Run `/itemrack dump`.
4. Copy the generated report and review it before sharing.

The dump includes the ItemRack release version/build ID, client state, event ownership, equipment transactions, queues, locks, and recent diagnostic entries. It may contain set names and item information, but not account passwords.

Please include:

- Client family and client build
- ItemRack version
- Exact reproduction steps
- Expected and actual set names
- Relevant item links, enchants, gems, or runes
- Full Lua error text
- `/itemrack dump` output

Report issues at [GitHub Issues](https://github.com/Bl4ut0/ItemRack-Universal/issues) or on the [CurseForge comments page](https://www.curseforge.com/wow/addons/itemrack-universal/comments).

## Development

Run the complete gate from the repository root:

```powershell
npm.cmd ci
npm.cmd test
```

Every reproducible user-reported bug must receive a named permanent regression in the standard `npm test` gate. See the [testing workflow](docs/TESTING.md) and [beta test checklist](docs/BETA_TEST_CHECKLIST.md). The [documentation index](docs/README.md) links the remaining user and engineering references.

Release builds are exported from immutable Git commits. The only supported artifact is `ItemRack-universal-{Version}.zip`; client-specific source branches and packages are retired. See the [release workflow](.agents/workflows/release.md).

## Credits

- Original ItemRack author: **Gello**
- Classic maintainers: **Rottenbeer** and **Roadblock**
- Anniversary and universal maintenance: **Bl4ut0**

This project builds on [ItemRack Classic](https://www.curseforge.com/wow/addons/itemrack-classic) and preserves the original addon's license.

### Community contributions

The links below point to the original submissions, including fixes first incorporated through maintainer commits.

| Contributor | Contribution | Original work |
|---|---|---|
| [UDrew](https://github.com/UDrew) | Zone detection, gear restoration, cooldowns, casting and mount handling | [#2](https://github.com/Bl4ut0/ItemRack-Universal/pull/2), [#3](https://github.com/Bl4ut0/ItemRack-Universal/pull/3), [#7](https://github.com/Bl4ut0/ItemRack-Universal/pull/7), [#10](https://github.com/Bl4ut0/ItemRack-Universal/pull/10), [#11](https://github.com/Bl4ut0/ItemRack-Universal/pull/11), [#12](https://github.com/Bl4ut0/ItemRack-Universal/pull/12), [#13](https://github.com/Bl4ut0/ItemRack-Universal/pull/13) |
| [joaoparada10](https://github.com/joaoparada10) | Restore gear after dismounting | [#14](https://github.com/Bl4ut0/ItemRack-Universal/pull/14) · [Original commit](https://github.com/Bl4ut0/ItemRack-Universal/commit/dc2ab00800a3f9e3b9b1e0b3f95f65a47372e4bc) |
| [Hamdor](https://github.com/Hamdor) | Combat keybinding activation | [#20](https://github.com/Bl4ut0/ItemRack-Universal/pull/20) · [Original commit](https://github.com/Bl4ut0/ItemRack-Universal/commit/7787f2d3d5394a41fa90e7401056a389078a7be0) |
| [samwestb](https://github.com/samwestb) | Trinket cooldown proxies and queue diagnostics | [#23](https://github.com/Bl4ut0/ItemRack-Universal/pull/23), [#25](https://github.com/Bl4ut0/ItemRack-Universal/pull/25) · [Original diagnostic fix](https://github.com/Bl4ut0/ItemRack-Universal/commit/1d7a0f52bac3bc575ef007039b7381dd9593fe3e) |
| [msromike](https://github.com/msromike) | Flyout direction, binding saves at login and docked menu hover | [#26](https://github.com/Bl4ut0/ItemRack-Universal/pull/26), [#28](https://github.com/Bl4ut0/ItemRack-Universal/pull/28), [#55](https://github.com/Bl4ut0/ItemRack-Universal/pull/55) |
| [oliome](https://github.com/oliome) | Native trinket pings | [#51](https://github.com/Bl4ut0/ItemRack-Universal/pull/51) |
| [DevilinAus](https://github.com/DevilinAus) | Forever bank tabs and the smart equip command | [#53](https://github.com/Bl4ut0/ItemRack-Universal/pull/53), [#54](https://github.com/Bl4ut0/ItemRack-Universal/pull/54) |
| [jgo-builder](https://github.com/jgo-builder) | Co-author of the Forever movement speed fix with Cursor Agent | [#56](https://github.com/Bl4ut0/ItemRack-Universal/pull/56) · [Original co-authored commit](https://github.com/Bl4ut0/ItemRack-Universal/commit/155c2c14354d41b0559a675e512dc76360491a61) |

Thanks also to [JanBlahout](https://github.com/Bl4ut0/ItemRack-Universal/pull/9) for proposing right-click trinket use and [kaidobit](https://github.com/Bl4ut0/ItemRack-Universal/pull/36) for the shared queue proposal. Universal implements these features differently.

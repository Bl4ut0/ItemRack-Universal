# ItemRack Skinning API

ItemRack lets theme addons style its menus without ItemRack shipping any themes.
The API follows the same model as Baganator's skin listeners: a theme registers a
function, and ItemRack calls it as menus are built.

## Registering a listener

```lua
if ItemRack and ItemRack.Skins then
    ItemRack.Skins.RegisterListener(function(details)
        -- details.regionType: "MenuFrame" or "MenuButton"
        -- details.region:     the frame or button to skin
        -- details.menu:       "menu" (click menu) or "pinned" (pinned breakout)
        if details.regionType == "MenuFrame" then
            MyTheme.SkinPanel(details.region)
        elseif details.regionType == "MenuButton" then
            MyTheme.SkinButton(details.region)
        end
    end, { name = "MyTheme", replacesBackdrop = true })
end
```

- **Late registration is fine.** Listeners receive every menu region that already exists.
- **Keep listeners idempotent.** ItemRack notifies again each time a menu is rebuilt.
- **Errors are isolated.** A listener that throws is reported through the game's error
  handler, and the remaining listeners still run.
- **`replacesBackdrop = true`** tells ItemRack that the listener paints the menu
  backdrop itself. ItemRack then skips its built-in backdrop for every menu frame.
  Leave it out if you only add to the look.
- **`name`** identifies the listener in error reports.

## Queries

| Call | Returns |
|---|---|
| `ItemRack.Skins.OwnsBackdrop()` | `true` when a registered listener paints the menu backdrop |

## Notes for theme authors

- Menu buttons can be protected frames. Only call skin functions that are safe to run out of combat, or re-skin on the next menu build.
- Listeners cannot be removed once registered.
- Masque remains supported for menu buttons: ItemRack still adds them to its Masque groups.

## EllesmereUI

ItemRack registers with EllesmereUI's skinning API when EllesmereUI is loaded and
its skinning is enabled for ItemRack (`EllesmereUI.RegisterSkin("ItemRack", ...)`).
Menu frames use `S.Panel` and menu buttons use `S.Button`. If that skin is disabled,
EllesmereUI never calls back, and ItemRack keeps its built-in look.

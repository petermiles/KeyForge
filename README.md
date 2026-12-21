<p align="center">
  <img src="Media/icon.png" width="128" alt="KeyForge icon">
</p>

<h1 align="center">KeyForge</h1>

A drag-and-drop key designer for World of Warcraft. Each key can cast a different spell with
**Shift**, **Ctrl** or **Alt/Option** held. KeyForge writes the macro for you, and you drag that
macro onto your own action bar.

```
        Plain        Shift               Ctrl          Alt
  1     Renew        Power Word: Shield  ·             ·
  2     Greater Heal Heal                ·             ·
  Q     Smite        Holy Fire           ·             ·
  Z     Cure Disease Abolish Disease     ·             Dispel Magic
```

This becomes one macro per key, for example `KF Z`:

```
#showtooltip
/cast [mod:shift,@mouseover,help,nodead][mod:shift] Abolish Disease; [mod:alt] Dispel Magic; [@mouseover,help,nodead][] Cure Disease
```

The button's icon changes while you hold a modifier, so you always see what the key will do.

## Features

- **Drag and drop.** Drag spells from your spellbook, or items from your bags, onto a grid of
  keys × modifiers. Drag a cell to move it; right-click for options.
- **Smart targeting by default.** Helpful spells go to the unit under your mouse, else your
  friendly target, else you. Harmful spells go to your target. You can change this per cell:
  mouseover, yourself, at the cursor (for ground spells), or normal.
- **Form and buff rules.** A cell can leave your shapeshift form (`/cancelform`) or cancel a
  buff (`/cancelaura`) before casting, but only when that modifier is pressed. Priests on
  WoW Forever get this set up automatically: heals cancel Shadowform, because Forever's
  Shadowform blocks healing spells.
- **A second bar for a buff form.** Pick a switch spell (Shadowform, Stealth ...) and fill a
  second layout. It lives on main bar page 2 and shows while the buff is on. Casting the switch
  spell from a KeyForge key flips the page, in combat too, using `/changeactionbar`. A
  second-bar spell that cancels the buff first, such as a heal in Shadowform, flips you back.
  Out of combat, the page always follows the buff.
- **Place on bars.** One click puts each key's macro on the button that key presses, for both
  bars.
- **Any key.** It starts with 1–6, Q, E, R, F, Z, X, C, V, G and T. You can add others (F1,
  H, BUTTON4 ...) and remove the ones you don't use.
- **Keeps modifiers working.** WoW ignores a macro's `[mod:shift]` when Shift-<key> has its own
  binding. So KeyForge unbinds only the combinations you use, and saves what they did before.
- **Optional page lock.** You can keep the main bar on page 1, which turns off Shift + mouse
  wheel paging. This is easy to hit by accident once Shift is part of your keys.
- **Undo.** `/kf restore` puts back every binding KeyForge changed and deletes its macros.

## Install

Copy this folder into `World of Warcraft/<flavor>/Interface/AddOns/KeyForge`, then restart the
game. The folder must be named `KeyForge`.

## Use

1. Type `/kf` (or `/keyforge`).
2. Click **Spellbook**, then drag spells onto the grid.
3. Click **Place on bars**, or drag the orange **macro icon** at the end of each row onto the
   bar button you press with that key.
4. Right-click a cell to change who it targets, or what it drops before casting.

### A second bar (Shadowform, Stealth ...)

1. Drop the buff spell on the small square next to the **Second bar** tab.
2. Open the **Second bar** tab. Empty cells there use your normal bar's spell (shown faded), so
   you only fill in what's different.
3. Put the switch spell itself on a key, for example Shift-X, so pressing it flips the bar.
4. Click **Place on bars**. Second-bar macros (`KF2 <key>`) go on main bar page 2.

Only keys bound to the main bar (`ACTIONBUTTON1`–`12`) can switch; WoW pages only that bar.
In combat, the page flips only when you cast the switch spell, or cancel the buff, from a KeyForge
key. If the buff drops some other way, the bar catches up when combat ends.

| Command | What it does |
|---|---|
| `/kf` | Open or close the window |
| `/kf restore` | Put your old keybindings back and delete the `KF` macros (your layout is kept) |
| `/kf help` | List commands |

### For other addons

```lua
-- Fill empty cells from your own layout (spell IDs). Returns false in combat.
KeyForge.Import({ ["1"] = { plain = { id = 139 }, shift = { id = 17 } } }, { "1" })
KeyForge.MacroName("1")  --> "KF 1"
```

## Limits

- **255 letters per macro.** That's WoW's limit. If a row is too long, KeyForge drops the
  mouseover targeting first, then warns you.
- **No changes in combat.** WoW blocks editing macros and bindings during combat. Edits made
  then are applied as soon as combat ends.
- **Character macros.** KeyForge uses your per-character macro slots (18), and falls back to
  account macros when those are full. A second bar can use up to 12 more.
- **Ctrl on a Mac** is the Control key, unless you've set WoW to treat Command as Ctrl.

## Compatibility

Built for the current client (Interface 120100), including WoW Forever. The TOC also lists
16001 and 11509. KeyForge uses `C_Spell` where it exists and falls back to the older global
functions elsewhere. Older Classic clients haven't been tested; issues and pull requests are
welcome.

## Development

The macro builder is pure Lua, so it can be tested outside the game:

```sh
lua tests/test_macro.lua   # Lua 5.1
```

## License

MIT, see [LICENSE](LICENSE).

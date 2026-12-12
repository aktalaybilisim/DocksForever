<p align="center"><img src="media/DocksForever_logo-400.png" width="220" alt="Docks Forever"></p>

# Docks Forever

Version 0.2.6 · WoW Forever (1.60.1) & Classic Era (1.15.9) · [Türkçe README](README.tr.md) · [CurseForge](https://www.curseforge.com/wow/addons/docks-forever)

**Your consumables, trinkets, spells and mounts on docks in WoW Forever's own look, each one click away.** For WoW Forever (1.60) and WoW Classic Era (1.15).

Docks Forever reads your bags, your spellbook and your mounts and lays out what you use on shelves. One item of each kind sits on the dock; the rest wait in a drawer that opens over the bar from the small arrow on that slot's corner. Every button is one of the game's secure action buttons, so the docks work in combat too.

## What it does

### Shelves and drawers

- **Trinkets**: the trinket you use on the dock, both trinkets in its drawer, with their cooldowns.
- **Frequent items**: the items you pin, and if you like, the ones you use most.
- **Attack, offense and defense**: your main attack (Auto Shot, Attack...) on the dock, your other attack and protection spells in drawers.
- **Potions and food**: healing potions and a warlock's healthstones, mana potions and a mage's mana gems, buff food, water and food. The food drawer holds only food that gives a buff (no recipes, no plain food), the best one for your class first: spell damage and Intellect for mages, Strength for warriors, Agility for rogues and hunters. The water slot glows out of combat when your mana is below half. Mages: when you have no water, no conjured food or not your best mana gem, its conjure spell waits faded in the water or mana drawer, one click away; a mana gem goes before the potions.
- **Pet food** (hunters): a click feeds your pet; food it refuses leaves the drawer.
- **Poisons and weapon buffs**: poisons for rogues, sharpening stones, weightstones and oils for everyone.
- **Bandages and explosives**: a bandage goes on you with a left click, on your target with a right click; its slot sits next to the heal slot.
- **Mounts and companion pets**: your chosen mount on the dock, the others in its drawer. Drag mounts in from the spellbook or your bags. Only the mounts your riding skill lets you ride show; with no riding skill the mount slot stays off (class mounts need none).
- **Spell ranks on your action bars**: hold Alt over a spell on an action bar and turn the mouse wheel: down puts a lower rank of it there (a cheaper Frostbolt when mana runs low, rank 1 to stack a slow), up a higher one. Every class, out of combat; Alt + wheel stays yours everywhere else. A lower rank you drag onto a dock casts that rank; the dock's spell tooltips show the rank at the top right, like the action bars.
- **Scrolls**: your most used scroll on the dock, all of them in its list, and a key for the next scroll whose buff you are missing. The list puts attack and crowd control scrolls (Cryoblast, Polymorph...) first, then weapon buffs (Imbue...), the rest, and teleports last, your most used first in each. A weapon buff goes straight onto your weapon: left click the main hand, right click the off hand. Mages in WoW Forever: Comprehend Scroll stays on the scroll slot, and hovering over it opens your scrolls. With no scroll in your bags (and no Comprehend Scroll) the scroll slot stays off.
- **Professions**: the professions you know (and Smelting, Disenchant, Find Herbs, Find Minerals, Poisons) one click away: one on the dock, the others in its drawer.
- **Quest item bar**: usable quest items on a small bar of their own.

### Several docks

- Up to four docks. Each keeps its own shelves, rows (1 to 4), vertical or horizontal layout, minimized toolbox and position lock.
- A shelf sits on one dock only. Pick each dock's shelves from its menu (Shelves: which dock...), or hold Shift + Alt and right click a shelf to send it to the next dock.
- Minimized, a dock becomes a toolbox of the shelves you choose for it.

### Warnings

- **Well Fed**: a warning in the middle of the screen before Well Fed ends (you choose 0, 1, 2 or 5 minutes), when it ends, and every few minutes while it is missing and buff food is in your bags. It names the food to eat.
- **Sleeping bag**: a warning 3 minutes before the Cozy Sleeping Bag's Well-Rested buff ends, one when it ends, and a reminder every few minutes while it is missing and the bag is ready in your bags (not at the top level).

### Arranging

- **Add**: drag an item, a spell or a mount onto a dock, or use Add an item... in its menu.
- **Remove**: Shift + right click. `/docks unhide` brings back what you took off.
- **Order**: Shift + drag a button onto another of its kind; they swap places.
- **Move**: hold Alt and drag a dock, or drag it in the game's Edit Mode. Each character keeps its own places of the docks. Alt + right click opens the dock's menu.
- **Lock**: each dock has its own position lock in its menu.

### Look and keys

- 14 looks, each from a WoW era's own art: Forever (WoW Forever's dark brown panel in a bronze-gold bevel, with the game's own slot frame), the game's own action bar (its frame, dividers and button frames), Classic (the old dialog box), Classic gold, Classic tooltip, Wrath's achievement wood, Warlords' garrison, Legion's class hall stone, Battle for Azeroth's Horde and Alliance war tables, The War Within, Midnight, Bronze and Navy. Pick one in Settings > Look or in the dock's menu; Classic Era has the art of some of them. Size from 0.5 to 2. Group names over the shelves, cut to fit their buttons. The drawer arrow sits on the slot's corner, or, like the game's totem bar, a tab with an arrow shows on the slot's edge where its drawer opens while the mouse is on the slot (Settings: Drawer arrow).
- Cooldowns on the buttons are the game's own, as on your action bars: its sweep (in combat too) and its countdown numbers while its "Show numbers for cooldowns" option is on. Buff times (Well Fed, a scroll's buff) show in the same numbers.
- Keys: the Keys tab of Settings gives every drawer two keys, one for its slot on the dock and one that opens it (click, then press a key or a mouse button; right click clears). They are the game's own key bindings, also in Esc > Key Bindings > Docks Forever, together with keys for each trinket, quest item, scroll and frequent item.
- English and Turkish. It follows the game's language; `/docks lang en` or `/docks lang tr` picks one.

### Settings

`/docks` opens the settings, in the game's own window with six tabs: General, Drawers, Minimized, Warnings, Keys and Look.

<p align="center"><img src="media/settings_1_general.png" width="32%" alt="Settings: General"> <img src="media/settings_2_drawers.png" width="32%" alt="Settings: Drawers"> <img src="media/settings_3_minimized.png" width="32%" alt="Settings: Minimized"><br><img src="media/settings_4_warnings.png" width="32%" alt="Settings: Warnings"> <img src="media/settings_5_keys.png" width="32%" alt="Settings: Keys"></p>

## What it does not do

The game lets an addon change what is on a button, and move a frame, only out of combat. In combat the docks keep their buttons; a change waits until combat ends. Drawers still open and close in combat. Docks Forever never uses an item or casts a spell by itself: every use is your click or key press.

## Getting started

1. Install and log in. The main dock appears near the bottom of the screen with what it finds in your bags.
2. Alt + right click the dock for its menu; `/docks` opens the settings (also in the game's addon menu).
3. Hold Alt, drag the dock where you want it, and lock it from the menu.

## Commands

- `/docks`: settings window
- `/docks lock`: lock or unlock the position
- `/docks show` | `hide`: show or hide the docks
- `/docks mini`: minimize or restore
- `/docks dikey` | `yatay`: vertical or horizontal
- `/docks satir 1-4`: rows (columns when vertical)
- `/docks tema <name>`: look (`forever`, `bar`, `klasik`, `horde`, `tww`...)
- `/docks scale 1.2`: size, 0.5 to 2
- `/docks reset`: every dock of this character back to its first place
- `/docks tus`: Settings > Keys
- `/docks top`: your most used items
- `/docks unhide`: bring back what you took off
- `/docks lang tr` | `en`: language
- `/docks log`: last actions
- `/docks buff`: the buffs the addon reads

## Installation

1. Install it with the CurseForge app, or download it from the [CurseForge page](https://www.curseforge.com/wow/addons/docks-forever).
2. The `DocksForever` folder goes into your client's `Interface\AddOns\` folder:
   - WoW Forever: `...\World of Warcraft\_forever_\Interface\AddOns\DocksForever`
   - WoW Classic Era: `...\World of Warcraft\_classic_era_\Interface\AddOns\DocksForever`
3. Restart the game.

## Development, testing and packaging

```powershell
# Lua 5.1 syntax check, unit tests and a run in a fake game
cd tools\test
npm install   # first time only
npm test

# The CurseForge upload: .release\DocksForever-<version>.zip
powershell -NoProfile -File tools\package.ps1
```

Release notes: [CHANGELOG.md](CHANGELOG.md).

## Feedback

Bugs and ideas: [GitHub issues](https://github.com/aktalaybilisim/DocksForever/issues) or the comments on the [CurseForge page](https://www.curseforge.com/wow/addons/docks-forever). A screenshot of `/docks log` or `/docks buff` helps when something does not show.

## Support

Docks Forever is free. If it helps you, you can support its development on [Buy Me a Coffee](https://buymeacoffee.com/plusworks).

## License

MIT, see [LICENSE](LICENSE).

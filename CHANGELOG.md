# Changelog

## 0.2.6

- 11 new looks, each from a WoW era's own art (taken from the game itself, nothing copied into the addon): the game's own action bar (its frame, dividers and button frames), Classic (the old dialog box), Classic gold, Classic tooltip, Wrath's achievement wood, Warlords' garrison, Legion's class hall stone, Battle for Azeroth's Horde and Alliance war tables, The War Within and Midnight, next to Forever, Bronze and Navy. A look shows only where the client has its art: Classic Era has some of them.
- Settings has a Look tab with all of them, and the dock's menu a Look page (Alt + right click > Look). `/docks tema <name>` puts one on by name.
- Settings is a little wider, so its six tabs fit.

## 0.2.5

- Settings is a window with tabs now, like the other Forever addons (Portal, Translate and Spell Forever): the game's own portrait frame with the logo, and the tabs General, Drawers, Minimized, Warnings and Keys.
- The Keys tab (or `/docks tus`): every drawer gets two keys, one for its slot on the dock and one that opens it. Click a key button, then press a key (with Shift, Ctrl or Alt if you like) or a mouse button; right click clears, Esc cancels. A key the game already uses for something else is asked about first. They are the game's own key bindings, so they also show in Esc > Key Bindings > Docks Forever.
- New key bindings: open / close the mount, companion pet, scroll, explosives, heal, mana, bandage, attack, offense and defense drawers, and the poison / weapon slot on the dock.
- The bandage slot sits right after the heal slot on the dock.

## 0.2.4

- The scroll slot shows only when it has something: a scroll in your bags, or a mage's Comprehend Scroll. Other classes with no scrolls no longer get an empty slot with a red question mark.
- New setting, Drawer arrow: "Like the totem bar" opens drawers the way the game's shaman totem bar opens its flyout. While the mouse is on a slot, the totem bar's tab with its arrow shows on the slot's edge where the drawer opens (on top for a dock at the bottom of the screen); click it to open the drawer, and while it is open its arrow points back to close it. The small arrow on the slot's corner stays the default.
- Each character keeps its own places of the docks and the quest bar: moving a dock on one character no longer moves it on your others. Every character starts where the docks stood before this version; `/docks reset` and Reset position put back only the character you are playing.

## 0.2.3

- Spell cooldowns now show on the docks in combat too. WoW Forever hides a spell's cooldown numbers from addons during combat, so the sweep on the dock's spell buttons stayed empty; the docks now take the cooldown from the game in the form it allows, and the sweep runs as on your action bars.
- Cooldowns are the game's own: its sweep, and its countdown numbers while its "Show numbers for cooldowns" option is on, exactly as on your action bars. The docks no longer write a time of their own over a cooldown, and the "Show cooldown seconds" setting is gone. Buff times (Well Fed, a scroll's buff) show in the same countdown numbers.
- Weapon buff scrolls (Imbue...) go straight onto your weapon from the dock: left click the main hand (a staff too), right click the off hand. No cursor to pick the weapon with any more, the same as an oil from the weapon drawer.

## 0.2.2

- The docks now sit under the game's windows (map, spellbook, bags, character), still over the action bars.
- Professions drawer: the professions you know (and Smelting, Disenchant, Find Herbs, Find Minerals, Poisons) one click away, with key bindings.
- Spell ranks: hold Alt over a spell on an action bar and turn the mouse wheel to put a lower or higher rank of it there (every class, out of combat). A lower rank on a dock casts that rank, and the dock's spell tooltips show the rank.
- Scrolls: attack and crowd control first, then weapon buffs, the rest, teleports last, your most used first in each. Quest items no longer show on the scroll shelf, and the next-scroll key skips scrolls that give no buff. Mages in WoW Forever: Comprehend Scroll stays on the scroll slot, and hovering over it opens your scrolls.
- Mounts: only the mounts your riding skill lets you ride; with no riding skill the mount slot stays off (class mounts need none).
- Food drawer: only food that gives a buff, the best one for your class first. Mages: when your best mana gem is missing, its conjure spell waits in the mana drawer; a mana gem goes before the potions.
- Cooldowns and buff times use the game's own countdown numbers while its "Show numbers for cooldowns" option is on.

## 0.2.1

- Sleeping bag: a warning when Well-Rested ends, and a reminder every few minutes while it is missing and the bag is ready in your bags (Settings: Repeat; not at the top level, not in combat).
- WoW Forever's spellbook no longer marks the spells on a dock as missing from your action bars (its glow).
- Mages: with no water or no conjured food in your bags, Conjure Water or Conjure Food waits in the water drawer; a click makes it.

## 0.2.0

First release on CurseForge.

- Several docks (up to four), each with its own shelves, rows, direction, toolbox and position lock. Shift + Alt + right click sends a shelf to the next dock.
- Shelves and drawers for trinkets, frequent items, attacks and spells, potions, food, water, pet food, poisons, bandages, explosives, mounts, pets and scrolls, plus a quest item bar.
- Well Fed warning, and a warning 3 minutes before the sleeping bag's Well-Rested buff ends.
- Group names in title case, cut with .. when wider than their buttons.
- English and Turkish.

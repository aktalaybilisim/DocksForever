# Changelog

## Unreleased

- Fixed: a better item you found went to the end of its drawer, so the dock kept showing the weaker one you had first. The best one goes on the dock now, in every drawer of items:
  - healing and mana potions by how much they restore, bandages by how much they heal, water and pet food by their level;
  - buff food by the best stats for your class, then by how much it gives;
  - explosives by their damage. One that hurts you too (a Goblin Sapper Charge) comes after the others;
  - poisons, oils, stones and a warlock's stones among their own kind: Instant Poison VI takes the place of V, it does not go before your Crippling Poison.
- A bandage or an explosive that asks for more First Aid or Engineering than you have goes last until you can use it.
- What you put first with Shift + drag stays until a better one than it comes that the drawer has not had before.
- The order of these drawers starts again once, the best first. If you had set one by hand, drag it again.

## 0.4.2

- The bandage drawer has what First Aid makes against poisons, bleedings and diseases too: Anti-Venoms, tourniquets and poultices. While you have one of those on you, the best item against it comes onto the bandage slot by itself and glows; after that the bandage is back.
- In a fight an Anti-Venom shows next to the dock, beside the bandage, while you are poisoned: a click uses it. Tourniquets and poultices cannot be used in a fight (the game's rule), so they come after it.

## 0.4.1

- The trinket you put on shows in the middle of the screen in one of the game's own frames, in the color of its quality: white, green, blue, violet or gold. Each quality has a few, and a different one comes up each time. Before, it was a plain square.

## 0.4.0

- Trinkets: both slots show, side by side on a dock of their own, or one under the other (Settings > Drawers). Each slot has its own drawer with the trinkets in your bags: its arrow, a right click on the slot (in combat too) or its key opens it, and the trinket you click goes in that slot and the drawer closes.
- A click in a trinket drawer only puts the trinket on, it never uses it: choosing one no longer starts a cooldown by mistake. Only a click on the slot itself uses a trinket.
- The trinkets move to their own dock once, next to the main dock; Settings > Drawers puts them back on the main dock. This replaces the one trinket slot with its mixed drawer, the trinket bar and the right click swap menu. Up to 18 trinkets in a drawer (8 before).
- Keys for trinkets: each slot and each slot's drawer has its own in Settings > Keys. The old "trinket on the dock" key still works: it uses the trinket with a Use:.
- A button at the minimap: a click opens and closes the settings, dragging moves it round the minimap. Shift + left click hides it; `/docks minimap` or Settings > General brings it back. It is the same for all your characters.
- A trinket you put on (from a dock, the character window or a gear set) shows its icon and name in the middle of the screen for a few seconds. Settings > Warnings turns it off.
- The trinkets you wear have the game's own mark for an equipped item, a green border around the icon.
- Using a quest item (from your bags, an action bar, anywhere) picks its quest: the game's arrow points to it (on Classic Era it is selected in the quest log) and the quest item bar shows its items. Used in combat, it happens when the fight ends. Questie's focus moves along when it is on another quest.
- Fixed, after a review of every file:
  - A new install spoke Turkish on every client. It follows the game's language now; the one you have stays.
  - A key bound with Shift, Ctrl or Alt did nothing on the buttons you can drag (Shift) or conjured instead of eating (Ctrl). It uses the button like any other key.
  - Foods share their spells, so eating one could count as a use of another one you only carried. The one there is less of afterwards counts.
  - Food, water and potions above your level no longer take the dock's slot or your action bar from one you can use.
  - WoW Forever: the pet food glows for an unhappy pet and its tooltip lists what it eats; the gold rim on an attack that is on (Attack, Auto Shot, Shoot) shows; worn class items are seen.
  - The mount shelf no longer empties when the docks are laid out indoors, in water or on a flight path. Mounts your riding is too low for leave it as soon as you are outside, and stay off it at the next login indoors.
  - Classic Era: the quest bar read the text of the quest selected in the quest log, not of the one it looked for. A quest picked in a fight or with the map open gets its items on the bar afterwards.
  - Trinkets: a swap the game refused during a cast is tried again; one chosen while dead waits until you are alive; one chosen for both slots in a fight goes where you chose last.
  - Drawers: the key of an empty drawer no longer opens an empty box or closes the open one; one whose items change while it is open still closes by itself, also when the mouse was never on it.
  - After a fight the buffs on the docks are right at once, and Esc closes a drawer left open.
  - The icon of a dragged item no longer stays on the mouse, and the scroll list you keep open stays so when the dock was minimized.
  - After a reset of the places or another Edit Mode layout the drawers open toward the screen's middle.
  - Edit Mode: a new layout, also one made from a preset (Modern, Classic), starts with the bars where they were instead of at their default places. Copying, renaming and deleting a layout carries the bars' places for all your characters, not only for the one you are on.
  - An item looted in a fight whose text the game sent late stayed out of its drawer until something else changed in the bags. It comes when its text does.
  - Fewer dropped frames: the docks are laid out again only when something on them changes, not for cloth or ore you loot, bags put in another order, another weapon, a stance, or a pet that is not a hunter's. What an item is gets looked up once instead of at every layout. No more layouts every 2 seconds for items whose tooltip has no "Use:" line, none for a quest log change that leaves the quest bar as it is.
  - Less work in a fight: the buttons are refreshed at most once a frame, and the ones in closed drawers or on hidden docks only when they show again. Other players' auras and casts no longer reach the addon.
  - Alt + mouse wheel on a spell: the first turn no longer freezes the game for a moment while the spell's ranks are looked up.
  - A lower rank in the offense or defense drawer is cast by its rank also when the game sends the rank's name late (right after a login).

## 0.3.1

- Missing buffs are gone from Docks Forever: they are an addon of their own now, Buff Up Forever. Gone with them: the buff buttons on the screen and beside the party frames, their settings (Settings > Warnings) and the "First missing buff" key.
- The protection slot shows and lights up your class's own missing buff (Demon Armor, Ice Armor, Inner Fire...) out of combat again, as before 0.3.0. With Buff Up Forever installed it leaves that to it.
- WoW Forever: the time left on a poison, oil or stone shows on the weapon slot and in its drawer's tooltip.
- A character's settings are found by the character itself now, not only by its name and realm: they stay when the game stops giving the realm's name (announced for WoW Forever) and after a rename.
- Fewer dropped frames: the docks are laid out again only when the items in your bags change, not for every loot onto a stack, every drink or every item another addon asks the game about; and a layout sets only the buttons that change.

## 0.3.0

- Missing buffs (Settings > Warnings): the buffs your class casts that are missing. Yours: as buttons of their own on the screen with no frame around them, shown only then, side by side or top to bottom; a click casts it on you ("Grup" under it: the group buff). Your party's: small buttons beside each one's party frame (the game's own party or raid frames), a click casts it on that one, faded while out of reach; tracking your party can be turned off. A low level one gets the highest rank that lands on them (the game refuses a rank more than 10 levels above its target). When 3 or more miss a buff and its reagent is in your bags, the group buff goes (Arcane Brilliance, Prayer of Fortitude, Prayer of Spirit, Gift of the Wild; the candle, berries or thornroot of the rank you know). Arcane Intellect and Divine Spirit skip warriors and rogues. A paladin's blessing goes by class (Kings when you know it, else Might for warriors and rogues and Wisdom for the others), or the one you set for each class; a blessing of yours already on someone stays (Might you put on yourself), a greater one counts. An armor, an aura, an aspect or a shaman's weapon imbue: the one you used last. Ice Barrier comes among yours as a fight starts and stays until the fight ends, with its cooldown. Touch of Weakness and Shadowguard for Undead and Troll priests. Situational buffs (Unending Breath, Detect Invisibility, Thorns, Fear Ward, Shadow Protection, Dampen and Amplify Magic, Righteous Fury, Battle Shout with the rage for it, Water Walking and Water Breathing with their reagent in the bags) start off. On WoW Forever: weapon imbues are read through C_Item, Omen of Clarity (passive there) is left out, and the blessings it does not have (Salvation, Light, Sanctuary) are not offered. Shift + right click stops tracking one. Yours move like the quest bar (Alt + drag, Edit Mode, their own size), their tooltips sit beside them, and a key can be bound to the first. In combat the game hides auras and nothing may move: they stay as they were (their buttons still cast; one whose buff is on its unit now dims) and are laid out again when combat ends. While they are on, the protection slot no longer glows for a missing buff of yours (it is among them).
- A dock in another part of the screen than the game's tooltip spot (a dock standing on the left, a dock at the top) shows its tooltips next to it, level with the button, on the side its drawers open and past a drawer that is open; before, they went to the game's spot at the bottom right, far from the dock. A dock by the game's spot keeps the place you chose (Settings > General > Tooltip).
- The mana gem's tooltip line read "Ctrl + left click: conjure Conjure Mana Citrine": it names the spell once.

## 0.2.9

- Each character has its own settings, docks and drawers. The settings you had stay with the first character you log in with; every other character starts with the defaults. The interface language stays the same for all.
- Your class's spells come into the spell drawers by themselves, at their highest rank: its protection and buff spells (Demon Armor, Shadow Ward, Ice Armor, Power Word: Fortitude, Mark of the Wild, the aspects, the blessings and auras, Lightning Shield...) into the protection drawer, the damage spells of your spellbook into the offense drawer. A new rank replaces the one the addon put in (one you dragged in keeps its rank); one you take out (Shift + right click) stays out. Settings > Drawers, under the spell drawers.
- While a buff your class keeps on itself is not on you (a warlock's Demon Armor, a mage's armor and Arcane Intellect, a priest's Fortitude and Inner Fire, Mark of the Wild, a paladin's aura, a hunter's aspect, Lightning Shield), the protection drawer's slot shows it and glows, out of combat; one click puts it back.
- A class drawer (Settings > Drawers): your class's own items. A warlock's Soulstone, Spellstone and Firestone, with the Soul Shard count on the slot; with none of a stone in your bags its create spell waits faded in the drawer, and Ctrl + click on a stone makes a new one. Healthstones stay in the heal drawer the same way: Create Healthstone while you have none, Ctrl + click there makes one. The other classes' reagents (Ankh, Arcane Powder and runes, candles, seeds, symbols, Flash Powder) with their counts, and a rogue's Thistle Tea. A key can be bound to it (Keys tab).
- A character without the Cozy Sleeping Bag gets no Well-Rested warning and no `/docks buff` line about it.

## 0.2.8

- Poisons (stones and oils for the other classes) go on the hand your mouse button says: with a weapon in each hand (rogues; warriors and hunters too), a left click puts it on the left hand's weapon (the off hand) and a right click on the right hand's (the main hand), in the drawer and on the dock alike; weapon buff scrolls too. With one weapon, or a shield or an off hand item in the off hand, every click puts it straight on your weapon (before, a right click went to the off hand, where nothing could take it). The tooltip says which click goes where. A key bound to the poison slot clicks it as a left click.

## 0.2.7

- The game's action bars keep up by themselves (Settings > General, each one on by default and each can be turned off): when you learn a new rank, a spell you keep at its highest rank on your action bars moves up to it (a lower rank you chose stays); the food, water, healing potion and mana potion on your bars become the best one in your bags, when it is better than yours or when yours ran out. A healthstone stays a healthstone and a mana gem a gem. Out of combat only: a change waits for combat to end. The chat says what changed.
- 9 more looks from the game's own art: the old main bar (Vanilla's dwarven bar: its stone strip, each button in its socket, its stone pillars at the ends and between the groups) and the same with its gryphons, the siege and natural vehicle bars of Wrath of the Lich King, the pet battle bar of Mists of Pandaria (as the game draws it in a pet battle: its leather with the stone lip above and the red one under it, its buttons in their dark band with its dividers, its tusked posts at both ends), Azerite and N'Zoth's corruption (Battle for Azeroth), the Maw (Shadowlands) and Plunderstorm. A bar's strip is drawn on a dock of one row; its menus, drawers and a dock of several rows or standing upright get a tooltip's frame in the look's colours. The end caps show on a long dock only; a short dock keeps the strip's ends (the old main bar's pillars, the vehicles' riveted ends), so it is closed at its sides, and the pet battle bar, closed by its posts only, gets the plain frame on a one-button dock. A gryphon no longer stays behind the bar after another look was chosen.
- The trinket drawer holds the trinkets in your bags too. A click on one puts it on, in the drawer's slot (right click: in place of the one on the dock); it stays where it is and the drawer stays open, so the next click uses it. Each trinket keeps its place (Shift + drag moves it); in combat the swap waits for its end.
- A trinket bar (Settings > Drawers, under the trinket drawer): all the trinkets side by side on a dock of their own, put in the middle of the screen for you to move. Off: back in their drawer on the main dock.
- Size: a share of the game's action bar buttons, 50% to 100% in steps of 5%, never bigger than them (WoW Forever's are 45 px, Classic Era's 36). Each dock and the quest bar have their own (in the game's Edit Mode, below); Settings > General and `/docks scale 85` set the main dock's. A dock added later starts at the main dock's size. A bigger size saved before shows as 100%.
- Ornaments: the Horde look has the wyverns of WoW Forever's own action bar and the Alliance look its gryphons, as the game puts them by its main bar: 1.6 times as tall as the dock, standing on its bottom edge over the ends of its frame (up to 2 px before the first button). Settings > Look can hide the ornaments (the wyverns, the gryphons, the vehicles' end caps); one that would leave the screen does not show (a dock against the left edge keeps its right one).
- Settings > Look lists the looks again when the game gives their art late.
- Every framed look sits in WoW Forever's own box on WoW Forever: its frame starts 3 px inside the dock's edge (as Forever's heavy bronze frame does), a frame thicker than Forever's is made as thick, and none is drawn larger than its own look (a thin one stays thin); the big frames' corners are kept to their ornament. The buttons are as large as Forever's: their frame as Forever's bag slot frame, their icons showing as much as Forever's (square icons cut to the same part). The strips (the old main bars, the vehicles, the pet battle bar) keep their own.
- A tooltip by the button (Settings) sits above the drawer's tab on the slot's top edge, not over it.
- The menus are as wide as their rows and title, with no empty strip on the right. The add menu's line of help is in its tooltips now.
- The game's Edit Mode moves and sizes the docks: each dock and the quest bar show there in the game's own blue box with their name, like the game's bars. Drag one to move it; click it for its box: its own Size (the other docks keep theirs), Reset Position and a button to the addon's settings. With Edit Mode's Snap option on, a dock dropped within 8 px of the screen's edges or middle, the grid, another dock or a frame of the game's lines up with it, corner to corner first, with the game's red line while you drag, as the game's own bars snap (the game's bars do not snap to the docks: that would mean writing into the game's Edit Mode). Alt + drag outside Edit Mode keeps working after a dock was clicked there. The quest bar shows there even with no quest item, so you can place it. Each Edit Mode layout keeps its own places of the docks (a new layout starts with those of the one it is made from); Alt + drag outside Edit Mode saves in the layout in use too. Not in combat. This comes from LibEditMode by p3lim, bundled unmodified under its own license.
- A new size keeps the docks and the quest bar on the same spot of the screen; before, a smaller size moved them toward the screen's corner they were anchored to.
- The quest item bar holds only the items of the quest you picked, so it takes no room otherwise: on WoW Forever the quest you focus (in the quest tracker or on the map, the one the game's arrow points to), on Classic Era the quest selected in the quest log. To see a quest's item, pick it: right click it in the quest tracker and choose Focus, or click it on the map. Its items are the one the game gives the quest (as its quest tracker does), the usable items Questie's database gives it (when Questie is on: most old quests have no item from the game, like Dark Heart's Horn of Hatetalon) and the quest items in your bags that the quest's text names. A quest focused in Questie's tracker counts too. No quest picked, or none to use for it: no bar. In combat a new pick waits for the end of combat.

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

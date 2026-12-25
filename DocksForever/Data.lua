local ADDON, ns = ...

ns.VERSION = "0.4.3"
ns.LOGO = "Interface\\AddOns\\DocksForever\\Media\\Logo" -- the emblem (tools/make_logo.py)

-- The game's fonts have no ş, ğ, ı, Ş, Ğ, İ: they show as boxes. Every text the addon shows goes through ns.T, which
-- writes them as s, g, i (ç, ö, ü are in the fonts and stay). ns.realLetters = true (/docks harf) keeps them.
local LETTERS = {
	["\196\177"] = "i", ["\196\176"] = "I", -- ı İ
	["\196\159"] = "g", ["\196\158"] = "G", -- ğ Ğ
	["\197\159"] = "s", ["\197\158"] = "S", -- ş Ş
}
function ns.T(s)
	if type(s) ~= "string" or ns.realLetters then return s end
	return (s:gsub("[\196\197][\128-\191]", LETTERS))
end

-- Interface language, "tr" or "en" (/docks lang tr|en). Texts are written in both where they are used:
-- ns.L("Türkçe", "English"). The dock is built once, so a change needs a /reload.
ns.lang = "en" -- (until the settings are read at login)
function ns.L(tr, en)
	if ns.lang == "tr" or en == nil then return tr end
	return en
end

-- A value the game hides from addons ("secret": auras and cooldowns in combat). It cannot be compared, added or
-- used as a table key; check this before touching such a value.
function ns.secret(v)
	return issecretvalue ~= nil and issecretvalue(v) == true
end

ns.DEFAULTS = { -- (no lang: until you choose one, the game client's language; Core's start)
	realLetters = false,
	-- the button at the minimap (MinimapButton.lua): shown, and where (degrees; our other addons start at 200, 215,
	-- 225, 245 and 265). The same for every character (Core.SHARED).
	minimap = true,
	minimapAngle = 180,
	locked = false,
	scale = 1,
	labels = true,      -- group names above the buttons
	rankWheel = true,   -- Alt + mouse wheel over a spell on an action bar: its lower / higher rank (Ranks.lua)
	-- the game's action bars kept up to date (Ranks.lua): a spell at its highest rank moves up to a new rank you learn;
	-- the food, water, healing and mana potion on them become the best one in your bags
	autoRanks = true,
	autoFood = true,
	autoWater = true,
	autoHeal = true,
	autoMana = true,
	decor = true,       -- the looks' ornaments: end caps, the gryphons (Settings > Look)
	theme = "forever",  -- the look (Skins.lua): "forever" (WoW Forever's own UI: dark brown, bronze-gold bevels), "bar"
	                    -- (the game's action bar), an era's frame ("classic", "draenor", "legion", "horde", "tww"...),
	                    -- "bronze" or "navy"
	skin = 0,           -- 1: the "forever" theme was switched on once for an older install
	vertical = false,   -- the dock top to bottom instead of left to right
	drawerArrow = "corner", -- the arrow that opens a drawer: "corner" (a small one on the slot's top left corner) or
	                    -- "edge" (the game's totem bar tab on the slot's edge toward the drawer, while the mouse is on it)
	tipPos = "left",    -- the dock's tooltips: "game" (the game's own spot, bottom right), "left" / "left2" (200 / 400
	                    -- px left of it), "button" (next to the button)
	rows = 1,           -- lines of buttons: 1 to 4 rows (columns when vertical); more lines, a shorter dock
	collapsed = false,  -- minimized: a toolbox of up to 3 buttons (miniKeys), or the addon icon
	miniKeys = nil,     -- the toolbox, e.g. { "spell", "heal", "mount" }; nil: that default (no array default here:
	                    -- copyDefaults would fill a list you emptied back in)
	showTrinkets = true,
	showQuest = true,   -- the quest item bar, away from the dock: quest items you use (a Use:, or one that begins a quest)
	showFavs = true,
	showSpells = true,  -- the attack drawer (melee and ranged attack) and the protection and offense spell drawers
	showHeal = true,    -- the heal drawer (healing potions, healthstones)
	showMana = true,    -- the mana potion drawer (mana potions, gems, runes; classes with mana)
	showBombs = true,   -- the explosives drawer (engineering grenades, bombs, dynamite)
	showFood = true,    -- the food drawer: every food in your bags that makes you Well Fed
	fedWarn = true,     -- a warning in the middle of the screen when Well Fed is about to end, when it ends, and
	                    -- (fedRepeat) while it is missing
	fedWarnBefore = 1,  -- minutes before Well Fed ends to warn (0: only when it ends)
	fedRepeat = 5,      -- minutes between reminders while Well Fed is missing and buff food is in your bags (0: none)
	restWarn = true,    -- warnings in the middle of the screen 3 minutes before the sleeping bag's Well-Rested ends, when
	                    -- it ends, and (restRepeat) while it is missing
	restRepeat = 5,     -- minutes between reminders while Well-Rested is missing and the bag is ready in your bags (0: none)
	showWeapon = true,  -- the weapon drawer: poisons, sharpening stones, weightstones, oils
	showClass = true,   -- the class drawer: your class's own items (a warlock's stones and Soul Shards, reagents)
	autoSpells = true,  -- your class's spells come into the protection and offense drawers by themselves
	showBandage = true, -- the bandage drawer (next to the heal drawer)
	showProfs = true,   -- the professions drawer: a click opens a profession's window (or fishes, or tracks herbs)
	showWater = true,   -- the water drawer (classes with mana)
	showPetFood = true, -- the pet food drawer (hunters): a click feeds your pet
	showMounts = true,  -- the mount shelf: one fixed mount on the dock, the others in its drawer
	showCompanions = true, -- the companion pet shelf (vanity pets), like the mounts
	scrollsOpen = false, -- the popup with every scroll; closed, the dock keeps your most used scroll
	spells = {},        -- old (account-wide spell shelf): moved into the spell drawers of the first character that logs in
	rangedFirst = nil,  -- the attack drawer: the ranged attack on the dock (Shift + drag, right click); nil: hunters and wand users
	spellDrawers = {},  -- ["Name-Realm"] = { guard = { spell IDs }, strike = { spell IDs } }: the spells in the drawers
	spellsSeen = {},    -- [spell name] = true: put in a drawer by the addon once (taken out: it stays out)
	spellsAuto = {},    -- [spell name] = the spell ID the addon put in a drawer: it goes up to each new rank you learn
	                    -- (a rank you dragged in yourself keeps its rank)
	mainMount = nil,    -- "i<itemID>" or "s<spellID>": the fixed mount; nil: the first
	hiddenMounts = {},  -- [key] = true: mounts taken out of the drawer
	mountSpells = {},   -- ["Name-Realm"] = { spell IDs }: mounts each character dragged in from its spellbook
	mountItems = {},    -- [itemID] = true: items you dragged onto the mount shelf
	mountOrder = {},    -- mount keys in the order you set (Shift + drag); the first is the fixed one
	mainCompanion = nil, -- the companion pet on the dock, like mainMount
	hiddenCompanions = {}, companionSpells = {}, companionItems = {}, companionOrder = {}, -- like the mounts' ones
	order = {},         -- [drawer] = item IDs (scrolls: kinds) in the order you set (Shift + drag); the first is on the dock
	bestFirst = nil,    -- true: the heal, mana and water orders of 0.4.2 and before (a better one went last) were dropped once
	allBestFirst = nil, -- true: the same for the food, bandage, explosive, pet food, weapon and class orders
	mainTrinket = nil,  -- the slot the key "The trinket with a Use:" uses: the one you had put on the dock before 0.4.0
	                    -- (it had one trinket slot then); nil: the first with a Use:
	trinketOrder = {},  -- trinket item IDs: where each sits in the trinket drawers, the ones you wear too (Shift + drag)
	trinketsMoved = nil, -- true: the trinkets got their own dock once (0.4.0); after that where they sit is your choice
	trinketSplash = true, -- a trinket just put on: its icon and name in the middle of the screen for a few seconds
	mainScroll = nil,   -- the scroll kind on the dock (Shift + drag onto it); nil: the one you use most
	petRefused = {},    -- [pet family] = { [itemID] = true, or the pet's level when it was too low a food for it }
	mountNo = {},       -- [mount ID] = your riding level when the game last refused it where mounts can be used
	lastPetFood = nil,  -- the food your pet ate last (first in the drawer)
	autoLearn = true,   -- the items you use most come onto the dock by themselves
	autoCount = 6,      -- at most this many learned items
	minUses = 3,        -- a learned item shows after this many uses
	pinned = {},        -- item IDs you put on the dock (drag onto +), in order
	hidden = {},        -- [itemID] = true: learned items you took off (Shift + right click)
	uses = {},          -- [itemID] = times you used it (any bar, macro or bag click)
	scrollUses = {},    -- ["Scroll of Agility"] = times you used a scroll of that kind (every rank)
	places = {},        -- [character] = { pos, questPos, extra = { [n - 1] = dock n's pos }, layouts = { [Edit Mode
	                    -- layout's name] = { pos, questPos, extra } } }: each character's own places of the bars, each
	                    -- { point, relativePoint, x, y } in UIParent's units; not set: the first place (in a layout:
	                    -- the place outside of it). placeUnits = 2 (not a default: set once the old saves, in the bars'
	                    -- own units, are turned into UIParent's)
	pos = nil,          -- the main dock's place from before 0.2.4 (one for every character): a character seen
	questPos = nil,     -- for the first time starts there; questPos: the quest item bar's, like pos
	extra = nil,        -- the docks you added (2 to 4), each with its own settings like the main dock's:
	                    -- { { vertical, rows, collapsed, miniKeys, locked }, ... } (and pos from before 0.2.4)
	home = nil,         -- [shelf key] = the dock it sits on (2 to 4); not set: the main dock
	log = {},
}

-- Trinket slots (inventory slot IDs).
ns.TRINKET_SLOTS = { 13, 14 }
ns.MAX_BAG_TRINKETS = 18 -- trinkets from the bags in each slot's drawer (3 lines of 6)
ns.MAX_FAVS = 12
ns.MAX_SCROLLS = 8
ns.COMPREHEND_SCROLL = 1296017 -- WoW Forever, mages: Comprehend Scroll (reads an undeciphered scroll); on the scroll slot
ns.MAX_DRAWER = 12 -- buttons in a drawer (food, weapon, spells, mounts)
ns.MAX_BANDAGES = 12 -- (what First Aid makes against a poison, a bleeding and a disease is among them)

-- What First Aid makes to take something off you, the best first. In the bandage drawer; on its slot while you have one on
-- you. Classic Era has only three of the Anti-Venoms. In a fight only the Anti-Venoms can be used.
ns.CURE_KINDS = { "poison", "bleed", "disease" }
ns.CURES = {
	poison = { 19440, 255715, 6453, 6452 },          -- Powerful, Potent, Strong Anti-Venom, Anti-Venom
	bleed = { 255722, 255721, 255720 },              -- Surgical, Leather, Woolen Tourniquet
	disease = { 255719, 255718, 255717, 255716 },    -- Powerful, Superior, Clever, Simple Poultice
}
ns.CURE_OF = {} -- [item ID] = the kind
for kind, list in pairs(ns.CURES) do
	for _, id in ipairs(list) do ns.CURE_OF[id] = kind end
end
-- The bleedings, by their spells: the game has no word for them as it has for a poison. From its own tables (mechanic 15).
ns.BLEEDS = {}
for id in ("703 772 1079 1822 1823 1824 1943 3147 4102 4244 5597 5598 6546 6547 6548 8631 8632 8633 8639 8640 8818 9007 9492 9493"
	.. " 9752 9824 9826 9894 9896 9904 10266 11273 11274 11275 11289 11290 11572 11573 11574 11977 12054 12721 13318 13443"
	.. " 13445 13738 14087 14118 14331 14874 14903 15583 15976 16095 16393 16403 16406 16509 17153 17504 18075 18078 18106"
	.. " 18200 18202 19771 21949 24118 24119 24120 24192 24331 24332 27555 27556 27638 28911 28913 29915 30285 407794 412096"
	.. " 412609 414644 417441 417448 424573 424785 430723 436332 458436 458481 458482 462724 462726 462727 462728 462729 462730"
	.. " 468076 1213176 1213442 1231094 1231317 1231387 1231775 1232390 1233361 1235826 1235827 1236125 1245164 1250421 1252000"
	.. " 1263129 1265038 1265039 1265040 1265041 1265042 1265065 1265066 1265067 1265068 1265069 1265883 1271514 1272982"
	.. " 1285903 1287976 1288524 1289140 1289141 1289250 1292029 1293682 1294426 1299332 1299739 1300787 1309069 1310243"
	.. " 1310536 1320824 1323184 1328616 1328617 1334689"):gmatch("%d+") do ns.BLEEDS[tonumber(id)] = true end

-- Spells whose names the game gives in its own language: Drink (water), Food, Feed Pet.
ns.DRINK_SPELL, ns.FOOD_SPELL, ns.FEED_PET = 430, 433, 6991
-- Well Fed: each food gives its own buff (spell). These are known; others are found by the icon and the name.
ns.WELL_FED_SPELL = 19705
ns.WELL_FED = {}
for _, id in ipairs({ 19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 18125, 18141, 18191,
	18192, 18193, 18194, 18222, 22730, 25661 }) do ns.WELL_FED[id] = true end
-- What a buff food gives, by the words of its text (lower case), and how much each class wants it: the food drawer
-- puts the food with the best stat for your class first (Core.foodRank). A stat a class does not list counts nothing.
ns.FOOD_STATS = {
	spell = { "spell damage", "spell power", "damage done by magical spells", "damage done by spells" },
	heal = { "healing done", "healing spells", "healing by" },
	both = { "damage and healing done by magical spells" },
	int = { "intellect" }, spi = { "spirit" }, sta = { "stamina" }, str = { "strength" }, agi = { "agility" },
	ap = { "attack power" }, mp5 = { "mana every 5", "mana per 5" }, crit = { "critical strike" },
	hit = { "chance to hit", "hit rating" },
}
ns.FOOD_WEIGHTS = {
	MAGE = { both = 6, spell = 6, int = 5, mp5 = 4, spi = 3, crit = 2, hit = 2, sta = 1 },
	WARLOCK = { both = 6, spell = 6, sta = 4, int = 4, spi = 3, mp5 = 2, crit = 2, hit = 2 },
	PRIEST = { both = 6, heal = 6, mp5 = 5, int = 5, spi = 4, spell = 3, sta = 1 },
	DRUID = { both = 5, heal = 5, int = 4, mp5 = 4, agi = 4, str = 3, ap = 3, spi = 3, spell = 3, sta = 2 },
	PALADIN = { str = 5, both = 4, heal = 4, int = 4, ap = 4, mp5 = 3, sta = 3, crit = 3, agi = 2, spell = 2 },
	SHAMAN = { both = 5, heal = 5, spell = 5, int = 4, mp5 = 4, agi = 3, str = 3, ap = 3, sta = 2, spi = 1 },
	WARRIOR = { str = 6, ap = 5, agi = 4, crit = 4, hit = 4, sta = 3 },
	ROGUE = { agi = 6, ap = 5, str = 4, crit = 4, hit = 4, sta = 2 },
	HUNTER = { agi = 6, ap = 5, crit = 4, hit = 4, int = 3, mp5 = 2, sta = 2 },
}
-- The Cozy Sleeping Bag (item) and its buff, Well-Rested (up to 3 % more experience for 2 hours): a warning this many
-- minutes before the buff ends (restWarn).
ns.SLEEPING_BAG, ns.WELL_RESTED_SPELL, ns.REST_WARN_BEFORE = 211527, 429959, 3
-- Mage conjuring, lowest rank first: Ctrl + click uses the highest one you know.
ns.CONJURE_WATER = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 }
ns.CONJURE_FOOD = { 587, 597, 990, 6129, 10144, 10145, 28612 }
ns.CONJURE_GEM = { 759, 3552, 10053, 10054 } -- Mana Agate, Jade, Citrine, Ruby
-- the gem each of them makes: while the one of your best spell is not in the bags, the spell waits in the mana drawer
ns.GEM_ITEM = { [759] = 5514, [3552] = 5513, [10053] = 8007, [10054] = 8008 }

-- Each class's own protection and buff spells: they come into the protection drawer by themselves once you know them
-- (Core.autoSpells), at their highest rank. A spell by its first rank's ID (its name is the game's); a list is one
-- family, newest last: only the newest you know comes (Demon Armor, not Demon Skin as well). The damage spells come
-- from your spellbook (their text says "damage") into the offense drawer.
ns.CLASS_GUARD = {
	WARLOCK = { { 687, 706 }, 6229, 5697, { 132, 2970, 11743 }, 19028 },
	MAGE = { { 168, 7302 }, 6117, 1463, 11426, 1459, 23028, 604, 1008, 543, 6143, 11958 },
	PRIEST = { 1243, 21562, 17, 588, 976, 27683, 14752, 27681, 6346, 15473, 1706 },
	DRUID = { 1126, 21849, 467, 22812, 16864, 16689 },
	PALADIN = { 19740, 19742, 20217, 1038, 20911, 19977, 465, 7294, 19746, 20218, 498, 642, 1022, 1044, 25780 },
	WARRIOR = { 6673, 871, 2565, 12975, 18499, 2687, 20230, 1160 },
	HUNTER = { 13165, 13163, 5118, 13159, 20043, 13161, 19506, 19263, 5384, 136 },
	ROGUE = { 5277, 2983, 1856, 1784 },
	SHAMAN = { 324, 8017, 8024, 8033, 8232, 8071, 8075, 8512, 5675, 5394, 131, 546, 2645 },
}
-- Each class's own items, in the class drawer: the ones you use (a click uses it), then the reagents your spells need
-- (only their count: a click does nothing). count: the reagent whose count the drawer's slot shows (Soul Shards). make:
-- a create spell (its ranks, lowest first) and the items it makes (every rank): while none of them is in the bags,
-- the spell waits in the drawer, faded (a click makes one); Ctrl + click on one of them makes a new one.
ns.CLASS_ITEMS = {
	WARLOCK = {
		use = { 5232, 16892, 16893, 16895, 16896, 5522, 13602, 13603, 1254, 13699, 13700, 13701 },
		reagents = { 6265, 5565, 16583 }, -- Soul Shard, Infernal Stone, Demonic Figurine
		count = 6265,
		make = {
			{ spells = { 693, 20752, 20755, 20756, 20757 }, items = { 5232, 16892, 16893, 16895, 16896 } }, -- Soulstone
			{ spells = { 2362, 17727, 17728 }, items = { 5522, 13602, 13603 } },                         -- Spellstone
			{ spells = { 6366, 17951, 17952, 17953 }, items = { 1254, 13699, 13700, 13701 } },            -- Firestone
		},
	},
	MAGE = { reagents = { 17020, 17031, 17032, 17056 } },    -- Arcane Powder, Runes of Teleportation and Portals, Light Feather
	PRIEST = { reagents = { 17028, 17029, 17056 } },         -- Holy Candle, Sacred Candle, Light Feather
	DRUID = { reagents = { 17021, 17026, 17034, 17035, 17036, 17037, 17038 } }, -- Wild Berries, Wild Thornroot, the seeds
	PALADIN = { reagents = { 17033, 21177 } },               -- Symbol of Divinity, Symbol of Kings
	SHAMAN = { reagents = { 17030 } },                       -- Ankh
	ROGUE = { use = { 7676 }, reagents = { 5140, 5530 } },   -- Thistle Tea; Flash Powder, Blinding Powder
}
-- A warlock's healthstones (in the heal drawer): Create Healthstone's ranks and the stones it makes (with the talent's
-- improved ones). While none is in the bags the spell waits in the heal drawer, faded; Ctrl + click there makes one.
ns.HEALTHSTONE = { spells = { 6201, 6202, 5699, 11729, 11730 },
	items = { 5512, 5511, 5509, 5510, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 } }
-- The buffs a class keeps on itself: while none of a family is on you (out of combat), the protection drawer's slot
-- shows that spell and glows, so one click puts it back. Only the ones in the drawer (one you took out: no reminder).
ns.CLASS_UPKEEP = {
	WARLOCK = { { 687, 706 } },                                -- Demon Skin, Demon Armor
	MAGE = { { 168, 7302, 6117 }, { 1459, 23028 } },           -- an armor; Arcane Intellect (or Brilliance)
	PRIEST = { { 1243, 21562 }, { 588 } },                     -- Power Word: Fortitude (or Prayer); Inner Fire
	DRUID = { { 1126, 21849 } },                               -- Mark of the Wild (or Gift)
	PALADIN = { { 465, 7294, 19746, 19876, 19888, 19891, 20218 } }, -- an aura
	HUNTER = { { 13165, 13163, 5118, 13159, 20043, 13161 } },  -- an aspect
	SHAMAN = { { 324 } },                                      -- Lightning Shield
}
-- Professions, each by its spell ranks (Apprentice to Artisan; the highest you know is cast, by name). The professions
-- drawer holds the ones you know, in this order until you Shift + drag them. A click opens the window; Fishing fishes,
-- Find Herbs and Find Minerals turn their tracking on.
ns.PROFESSIONS = {
	{ 2259, 3101, 3464, 11611 },  -- Alchemy
	{ 2018, 3100, 3538, 9785 },   -- Blacksmithing
	{ 7411, 7412, 7413, 13920 },  -- Enchanting
	{ 4036, 4037, 4038, 12656 },  -- Engineering
	{ 2108, 3104, 3811, 10662 },  -- Leatherworking
	{ 3908, 3909, 3910, 12180 },  -- Tailoring
	{ 2656 },                     -- Smelting (Mining)
	{ 13262 },                    -- Disenchant (Enchanting)
	{ 2383 },                     -- Find Herbs (Herbalism)
	{ 2580 },                     -- Find Minerals (Mining)
	{ 2550, 3102, 3413, 18260 },  -- Cooking
	{ 3273, 3274, 7924, 10846 },  -- First Aid
	{ 7620, 7731, 7732, 18248 },  -- Fishing
	{ 2842 },                     -- Poisons (rogues)
}

-- The attack shelf: melee Attack, and the ranged attack of your class and weapon: Auto Shot (hunters), else the spell
-- of the ranged weapon you wear (weapon subclass: bow, gun, thrown, crossbow, wand), else the first one you know.
ns.ATTACK = 6603
ns.AUTO_SHOT = 75
ns.RANGED_BY_WEAPON = { [2] = 2480, [3] = 7918, [16] = 2764, [18] = 7919, [19] = 5019 }
ns.RANGED_SPELLS = { 5019, 2480, 7918, 7919, 2764 } -- Shoot (wand), Shoot Bow, Shoot Gun, Shoot Crossbow, Throw
-- Class mounts (spells): Summon Warhorse, Summon Charger (paladin), Summon Felsteed, Summon Dreadsteed (warlock).
ns.CLASS_MOUNTS = { 13819, 23214, 5784, 23161 }
-- Riding (Core.ridingLevel): 1 Apprentice (level 40, 60% mounts), 2 Journeyman (level 60, epic mounts). WoW Forever:
-- the riding spells (33388, 33391; also 34090, 34091) with your race's own mount skill; Classic Era: the races' riding
-- skills (Horse Riding 824, Wolf 825, Ram 826, Tiger 828, Undead Horsemanship 10906, Mechanostrider 10907, Raptor
-- 10861, Kodo 18995), whose skill line (75 / 150) tells Apprentice from Journeyman.
ns.RIDING_SPELLS = { [33388] = 1, [33391] = 2, [34090] = 2, [34091] = 2, [824] = 1, [825] = 1, [826] = 1, [828] = 1,
	[10906] = 1, [10907] = 1, [10861] = 1, [18995] = 1 }

-- Key bindings (Esc > Key Bindings > Docks Forever, and Settings > Keys). The buttons have fixed names, so a key keeps
-- its role even when the item on it changes.
BINDING_HEADER_DOCKSFOREVER = "Docks Forever"
-- The drawers in their order on the dock: { key, button name, Turkish, English, its arrow's name (...Drawer for a
-- drawer, ...Toggle for a shelf), the slot on the dock in Turkish, in English }. Settings > Keys lists these: a key
-- for the slot on the dock (it uses what is on it) and one that opens / closes the drawer. main: the slot's button, when
-- it is not ...Main.
ns.KEY_ROWS = {
	{ "trinket", "Trinket", "Üst trinket", "Top trinket", "Drawer", "Üst trinket (yuva 13)", "Top trinket (slot 13)", main = "Trinket13" },
	{ "trinket2", "Trinket2", "Alt trinket", "Bottom trinket", "Drawer", "Alt trinket (yuva 14)", "Bottom trinket (slot 14)", main = "Trinket14" },
	{ "spell", "Spell", "Atak", "Attack", "Drawer", "İlk atak", "First attack" },
	{ "strike", "Strike", "Saldırı büyüsü", "Offense spell", "Drawer", "Dock'taki saldırı büyüsü", "The offense spell on the dock" },
	{ "guard", "Guard", "Koruma büyüsü", "Defense spell", "Drawer", "Dock'taki koruma büyüsü", "The protection spell on the dock" },
	{ "heal", "Heal", "Heal", "Heal", "Drawer", "Dock'taki heal (pot, Healthstone)", "The heal on the dock (potion, healthstone)" },
	{ "bandage", "Bandage", "Bandaj", "Bandage", "Drawer", "Dock'taki bandaj", "The bandage on the dock" },
	{ "mana", "Mana", "Mana", "Mana", "Drawer", "Dock'taki mana pot / taş", "The mana potion / gem on the dock" },
	{ "food", "Food", "Yemek", "Food", "Drawer", "Dock'taki buff yemeği", "The buff food on the dock" },
	{ "water", "Water", "Su", "Water", "Drawer", "Dock'taki su", "The water on the dock" },
	{ "petfood", "PetFood", "Pet yemeği", "Pet food", "Drawer", "Dock'taki pet yemeği", "The pet food on the dock" },
	{ "weapon", "Weapon", "Zehir / silah", "Poison / weapon", "Drawer", "Dock'taki zehir / taş (sol tık)", "The poison / stone on the dock (left click)" },
	{ "class", "Class", "Sınıf eşyaları", "Class items", "Drawer", "Dock'taki sınıf eşyası", "The class item on the dock" },
	{ "bomb", "Bomb", "Bomba", "Explosives", "Drawer", "Dock'taki bomba", "The explosive on the dock" },
	{ "mount", "Mount", "Binek", "Mount", "Toggle", "Sabit binek", "Fixed mount" },
	{ "companion", "Companion", "Süs peti", "Companion pet", "Toggle", "Sabit süs peti", "Fixed companion pet" },
	{ "scroll", "Scroll", "Scroll", "Scroll", "Toggle", "En çok kullanılan scroll", "Most used scroll" },
	{ "prof", "Prof", "Meslek", "Professions", "Drawer", "Dock'taki meslek", "The profession on the dock" },
}
-- A row's two key commands: the slot on the dock, its drawer.
function ns.keyCommands(row)
	return "CLICK DocksForever" .. (row.main or row[2] .. "Main") .. ":LeftButton", "CLICK DocksForever" .. row[2] .. row[5] .. ":LeftButton"
end
function ns.setBindingNames()
	local T, L = ns.T, ns.L
	for _, row in ipairs(ns.KEY_ROWS) do
		local main, drawer = ns.keyCommands(row)
		_G["BINDING_NAME_" .. main] = T(L(row[6], row[7]))
		_G["BINDING_NAME_" .. drawer] = T(L(row[3] .. " çekmecesini aç / kapat", "Open / close the " .. row[4]:lower() .. " drawer"))
	end
	_G["BINDING_NAME_CLICK DocksForeverTrinketMain:LeftButton"] = T(L("Kullanılabilen trinket (hangi yuvadaysa)", "The trinket with a Use: (in either slot)"))
	_G["BINDING_NAME_CLICK DocksForeverSpell2:LeftButton"] = T(L("İkinci atak", "Second attack"))
	for i = 1, 4 do
		_G["BINDING_NAME_CLICK DocksForeverQuest" .. i .. ":LeftButton"] = T(L("Görev eşyası ", "Quest item ")) .. i
	end
	_G["BINDING_NAME_CLICK DocksForeverNextScroll:LeftButton"] = T(L("Sıradaki eksik scroll", "Next missing scroll"))
	for i = 1, 8 do
		_G["BINDING_NAME_CLICK DocksForeverFav" .. i .. ":LeftButton"] = T(L("Sık kullanılan ", "Frequent item ")) .. i
	end
	for i = 1, 6 do
		_G["BINDING_NAME_CLICK DocksForeverScroll" .. i .. ":LeftButton"] = "Scroll " .. i
	end
end
ns.setBindingNames()

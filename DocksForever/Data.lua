local ADDON, ns = ...

ns.VERSION = "0.2.8"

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
ns.lang = "tr"
function ns.L(tr, en)
	if ns.lang == "tr" or en == nil then return tr end
	return en
end

-- A value the game hides from addons ("secret": auras and cooldowns in combat). It cannot be compared, added or
-- used as a table key; check this before touching such a value.
function ns.secret(v)
	return issecretvalue ~= nil and issecretvalue(v) == true
end

ns.DEFAULTS = {
	lang = "tr",
	realLetters = false,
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
	showBandage = true, -- the bandage drawer (next to the heal drawer)
	showProfs = true,   -- the professions drawer: a click opens a profession's window (or fishes, or tracks herbs)
	showWater = true,   -- the water drawer (classes with mana)
	showPetFood = true, -- the pet food drawer (hunters): a click feeds your pet
	showMounts = true,  -- the mount shelf: one fixed mount on the dock, the others in its drawer
	showCompanions = true, -- the companion pet shelf (vanity pets), like the mounts
	scrollsOpen = false, -- the popup with every scroll; closed, the dock keeps your most used scroll
	spells = {},        -- old (account-wide spell shelf): moved into the spell drawers of the first character that logs in
	rangedFirst = nil,  -- the attack drawer: the ranged attack on the dock (Shift + drag, right click); nil: hunters and wand users
	spellDrawers = {},  -- ["Name-Realm"] = { guard = { spell IDs }, strike = { spell IDs } }: spells you dragged in
	mainMount = nil,    -- "i<itemID>" or "s<spellID>": the fixed mount; nil: the first
	hiddenMounts = {},  -- [key] = true: mounts taken out of the drawer
	mountSpells = {},   -- ["Name-Realm"] = { spell IDs }: mounts each character dragged in from its spellbook
	mountItems = {},    -- [itemID] = true: items you dragged onto the mount shelf
	mountOrder = {},    -- mount keys in the order you set (Shift + drag); the first is the fixed one
	mainCompanion = nil, -- the companion pet on the dock, like mainMount
	hiddenCompanions = {}, companionSpells = {}, companionItems = {}, companionOrder = {}, -- like the mounts' ones
	order = {},         -- [drawer] = item IDs (scrolls: kinds) in the order you set (Shift + drag); the first is on the dock
	mainTrinket = nil,  -- the trinket slot on the dock (Shift + drag); nil: the first with a Use:
	trinketOrder = {},  -- trinket item IDs: where each sits in the drawer, the ones in the bags too (Shift + drag)
	trinketBar = false, -- the trinkets side by side on a dock of their own, not in a drawer (Settings > Drawers)
	mainScroll = nil,   -- the scroll kind on the dock (Shift + drag onto it); nil: the one you use most
	petRefused = {},    -- [pet family] = { [itemID] = true }: food your pet would not eat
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
ns.MAX_BAG_TRINKETS = 8 -- trinkets from the bags in the trinket drawer
ns.MAX_FAVS = 12
ns.MAX_SCROLLS = 8
ns.COMPREHEND_SCROLL = 1296017 -- WoW Forever, mages: Comprehend Scroll (reads an undeciphered scroll); on the scroll slot
ns.MAX_DRAWER = 12 -- buttons in a drawer (food, weapon, spells, mounts)
ns.MAX_BANDAGES = 6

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
-- for the slot on the dock (it uses what is on it) and one that opens / closes the drawer.
ns.KEY_ROWS = {
	{ "trinket", "Trinket", "Trinket", "Trinket", "Drawer", "Dock'taki trinket", "The trinket on the dock" },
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
	{ "bomb", "Bomb", "Bomba", "Explosives", "Drawer", "Dock'taki bomba", "The explosive on the dock" },
	{ "mount", "Mount", "Binek", "Mount", "Toggle", "Sabit binek", "Fixed mount" },
	{ "companion", "Companion", "Süs peti", "Companion pet", "Toggle", "Sabit süs peti", "Fixed companion pet" },
	{ "scroll", "Scroll", "Scroll", "Scroll", "Toggle", "En çok kullanılan scroll", "Most used scroll" },
	{ "prof", "Prof", "Meslek", "Professions", "Drawer", "Dock'taki meslek", "The profession on the dock" },
}
-- A row's two key commands: the slot on the dock, its drawer.
function ns.keyCommands(row)
	return "CLICK DocksForever" .. row[2] .. "Main:LeftButton", "CLICK DocksForever" .. row[2] .. row[5] .. ":LeftButton"
end
function ns.setBindingNames()
	local T, L = ns.T, ns.L
	for _, row in ipairs(ns.KEY_ROWS) do
		local main, drawer = ns.keyCommands(row)
		_G["BINDING_NAME_" .. main] = T(L(row[6], row[7]))
		_G["BINDING_NAME_" .. drawer] = T(L(row[3] .. " çekmecesini aç / kapat", "Open / close the " .. row[4]:lower() .. " drawer"))
	end
	_G["BINDING_NAME_CLICK DocksForeverTrinket13:LeftButton"] = T(L("Üst trinket (yuva 13)", "Top trinket (slot 13)"))
	_G["BINDING_NAME_CLICK DocksForeverTrinket14:LeftButton"] = T(L("Alt trinket (yuva 14)", "Bottom trinket (slot 14)"))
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

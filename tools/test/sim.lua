-- A fake game: loads the addon's files in TOC order, fires PLAYER_LOGIN and walks scenarios. Grow the stubs as the
-- addon uses more API; add one scenario per feature, ending in expect(...) so a regression fails `npm test`.
-- sim.js fills %DIR%, %FILES% and %ADDON%.
local dir, files, ADDON = "%DIR%", %FILES%, "%ADDON%"
local clock = 1000
local frames, sent, timers, delays = {}, {}, {}, {}

local function expect(ok, what)
	if not ok then error("FAILED: " .. what, 2) end
	print("  ok  " .. what)
end

-- Every frame, texture and font string: methods are no-ops unless listed. Capitalized fields that templates provide
-- as child objects (button.Text, frame.TabSystem) must be nil, or code that does `if f.Text then f.Text:SetText()`
-- calls a function as a table.
local FIELDS = { Text = true, TabSystem = true, NineSlice = true, Bg = true, TitleText = true, CloseButton = true }
local function frameStub(name)
	local f = { _name = name }
	frames[#frames + 1] = f
	return setmetatable(f, { __index = function(_, k)
		if k == "SetScript" then return function(self, ev, fn) self["_" .. ev] = fn end end
		if k == "GetScript" then return function(self, ev) return self["_" .. ev] end end
		if k == "HookScript" then return function(self, ev, fn)
			local old = self["_" .. ev]
			self["_" .. ev] = function(...) if old then old(...) end fn(...) end
		end end
		if k == "RegisterEvent" then return function(self, ev) self._events = self._events or {}; self._events[ev] = true end end
		if k == "UnregisterEvent" then return function(self, ev) if self._events then self._events[ev] = nil end end end
		if k == "CreateTexture" then return function(_, _, layer, _, sub) local t = frameStub(); t._layer = { layer, sub }; return t end end
		if k == "SetDrawLayer" then return function(self, layer, sub) self._layer = { layer, sub } end end
		if k == "CreateMaskTexture" or k == "CreateFontString" or k == "CreateAnimationGroup" then return function() return frameStub() end end
		if k == "SetText" then return function(self, s) self._text = s end end
		if k == "GetText" then return function(self) return self._text end end
		if k == "GetStringWidth" then return function(self) return #(self._text or "") * 5 end end -- 5 px a byte
		if k == "SetTexture" then return function(self, t) self._tex = t end end
		if k == "SetAtlas" then return function(self, a) self._atlas = a end end
		if k == "SetTexCoord" then return function(self, ...) self._coords = { ... } end end
		if k == "SetBackdrop" then return function(self, b) self._backdrop = b end end
		if k == "SetScale" then return function(self, v) self._scale = v end end
		if k == "GetScale" then return function(self) return self._scale or 1 end end
		if k == "SetAttribute" then return function(self, a, v) self["@" .. a] = v end end
		if k == "GetAttribute" then return function(self, a) return self["@" .. a] end end
		if k == "SetPoint" then return function(self, p, rel, rp, x, y) self._pt = { p, rel, rp, x, y } end end
		if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
		if k == "GetCenter" then return function(self) if self._center then return self._center[1], self._center[2] end end end
		if k == "GetFrameLevel" then return function() return 1 end end
		if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
		if k == "GetLeft" or k == "GetTop" then return function() return 100 end end
		if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
		if k == "IsMouseOver" then return function(self) return self._over end end
		if k == "SetAlpha" then return function(self, a) self._alpha = a end end
		if k == "SetCooldown" then return function(self, st, d)
			-- the game: hidden (secret) numbers are refused from an addon
			if issecretvalue and (issecretvalue(st) or issecretvalue(d)) then error("SetCooldown: secret values are not allowed when tainted") end
			self._cdStart, self._cdDur = st, d
		end end
		if k == "SetCooldownFromDurationObject" then return function(self, d) self._durObj = d end end
		if k == "Clear" then return function(self) self._cdStart, self._cdDur = nil, nil end end
		if k == "SetHideCountdownNumbers" then return function(self, v) self._hideNums = v end end
		if k == "SetFrameStrata" then return function(self, v) self._strata = v end end
		if k == "SetFrameLevel" then return function(self, v) self._level = v end end
		if k == "Enable" then return function(self) self._disabled = nil end end
		if k == "Disable" then return function(self) self._disabled = true end end
		if k == "SetSize" then return function(self, w, h) self._w, self._h = w, h end end
		if k == "EnableKeyboard" then return function(self, v) self._kb = v end end
		-- like the game: only a frame set movable moves
		if k == "SetMovable" then return function(self, v) self._movable = v and true or false end end
		if k == "IsMovable" then return function(self) return self._movable == true end end
		if k == "StartMoving" then return function(self)
			if not self._movable then error("StartMoving: " .. tostring(self._name) .. " is not movable") end
			self._moving = true
		end end
		if k == "StopMovingOrSizing" then return function(self) self._moving = nil end end
		if k == "Show" then return function(self)
			if self._shown then return end
			self._shown = true
			if self._OnShow then self._OnShow(self) end
		end end
		if k == "Hide" then return function(self)
			if not self._shown then return end
			self._shown = false
			if self._OnHide then self._OnHide(self) end
		end end
		if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
		if k == "GetName" then return function(self) return self._name end end
		if k == "SetParent" then return function(self, p) self._parent = p end end
		if k == "GetParent" then return function(self) return self._parent end end
		if k == "GetChildren" or k == "GetRegions" then return function() end end
		if FIELDS[k] or not k:match("^%u") then return nil end
		return function() end
	end })
end

-- Fires an event at every frame that registered it, like the game.
local function fire(event, ...)
	for _, f in ipairs(frames) do
		if f._events and f._events[event] and f._OnEvent then f._OnEvent(f, event, ...) end
	end
end

-- Runs the C_Timer callbacks queued so far (and the ones they queue), at most `rounds` times.
local function runTimers(rounds)
	for _ = 1, rounds or 5 do
		local now = timers
		timers = {}
		if #now == 0 then return end
		for _, fn in ipairs(now) do
			local ok, err = pcall(fn)
			if not ok then print("  timer error: " .. tostring(err)) end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The game API the addon uses (grow this list)

local ITEMS = {
	[13446] = { name = "Major Healing Potion", q = 1, loc = "", spell = 17534, spellName = "Healing Potion", lvl = 45, tip = "Use: Restores 1050 to 1750 health." },
	[19013] = { name = "Major Healthstone", q = 1, loc = "", spell = 23476, spellName = "Healthstone", tip = "Use: Instantly restores 1200 life." },
	[5634] = { name = "Free Action Potion", q = 1, loc = "", spell = 6615, spellName = "Free Action",
		tip = "Use: Makes you immune to Stun and Movement Impairing effects for the next 30 sec." },
	[9206] = { name = "Elixir of Giants", q = 1, loc = "", spell = 11405, spellName = "Elixir of the Giants", tip = "Use: Increases your Strength by 25 for 1 hour." },
	[15993] = { name = "Thorium Grenade", q = 1, loc = "", spell = 19769, spellName = "Thorium Grenade",
		tip = "Use: Inflicts 300 to 500 Fire damage and stuns targets in a 3 yard radius for 3 sec. Any damage will break the effect." },
	[10646] = { name = "Goblin Sapper Charge", q = 1, loc = "", spell = 13241, spellName = "Goblin Sapper Charge",
		tip = "Use: Explodes when triggered dealing 450 to 750 Fire damage to all enemies nearby and 375 to 625 damage to you." },
	[8490] = { name = "Cat Carrier (Siamese)", q = 1, loc = "", spell = 10677, spellName = "Siamese Cat", tip = "Use: Right Click to summon and dismiss your cat." },
	[8491] = { name = "Cat Carrier (Black Tabby)", q = 1, loc = "", spell = 10675, spellName = "Black Tabby", tip = "Use: Right Click to summon and dismiss your cat." },
	[2947] = { name = "Small Throwing Knife", q = 1, loc = "INVTYPE_THROWN", class = 2, sub = 16 },
	[13444] = { name = "Major Mana Potion", q = 1, loc = "", spell = 17531, spellName = "Restore Mana", tip = "Use: Restores 1350 to 2250 mana." },
	[10309] = { name = "Scroll of Agility IV", q = 1, loc = "", spell = 12174, spellName = "Agility", tip = "Use: Increases Agility by 17 for 30 min." },
	[4425] = { name = "Scroll of Agility III", q = 1, loc = "", spell = 8117, spellName = "Agility", tip = "Use: Increases Agility by 13 for 30 min." },
	[10310] = { name = "Scroll of Strength IV", q = 1, loc = "", spell = 12179, spellName = "Strength", tip = "Use: Increases Strength by 17 for 30 min." },
	[22954] = { name = "Kiss of the Spider", q = 4, loc = "INVTYPE_TRINKET", spell = 28866, spellName = "Kiss of the Spider",
		tip = "Use: Increases your attack speed by 20% for 15 sec." },
	[21180] = { name = "Earthstrike", q = 4, loc = "INVTYPE_TRINKET", spell = 25891, spellName = "Earthstrike",
		tip = "Use: Increases your melee and ranged attack power by 280 for 20 sec." },
	[11815] = { name = "Hand of Justice", q = 3, loc = "INVTYPE_TRINKET" },
	[6948] = { name = "Hearthstone", q = 1, loc = "", spell = 8690, spellName = "Hearthstone", tip = "Use: Returns you to your home." },
	[13931] = { name = "Nightfin Soup", q = 1, loc = "", spell = 18233, spellName = "Food",
		tip = "Use: Restores 874 health over 27 sec. If you spend at least 10 seconds eating you will become well fed and gain 8 Mana every 5 seconds for 10 min." },
	[12218] = { name = "Monster Omelet", q = 1, loc = "", spell = 18234, spellName = "Food",
		tip = "Use: Restores 1392 health over 27 sec. If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min." },
	[8932] = { name = "Alterac Swiss", q = 1, loc = "", spell = 1131, spellName = "Food", tip = "Use: Restores 2148 health over 30 sec. Must remain seated while eating." },
	[8928] = { name = "Instant Poison VI", q = 1, loc = "", spell = 11340, spellName = "Instant Poison VI", tip = "Use: Coats a weapon with poison that lasts for 30 minutes." },
	[8927] = { name = "Instant Poison V", q = 1, loc = "", spell = 11339, spellName = "Instant Poison V", tip = "Use: Coats a weapon with poison that lasts for 30 minutes." },
	[14530] = { name = "Heavy Runecloth Bandage", q = 1, loc = "", spell = 18610, spellName = "First Aid", tip = "Use: Heals 2000 damage over 8 sec." },
	[18796] = { name = "Horn of the Swift Brown Wolf", q = 4, loc = "", spell = 23250, spellName = "Swift Brown Wolf", class = 15, sub = 5,
		tip = "Use: Summons and dismisses a rideable Swift Brown Wolf." },
	[1132] = { name = "Horn of the Timber Wolf", q = 3, loc = "", spell = 580, spellName = "Timber Wolf", tip = "Use: Summons and dismisses a rideable Timber Wolf." },
	[8766] = { name = "Morning Glory Dew", q = 1, loc = "", spell = 1137, spellName = "Drink", lvl = 45,
		tip = "Use: Restores 2934 mana over 30 sec. Must remain seated while drinking." },
	[8079] = { name = "Conjured Crystal Water", q = 1, loc = "", spell = 22734, spellName = "Drink", lvl = 55,
		tip = "Use: Restores 4200 mana over 30 sec. Must remain seated while drinking." },
	[8952] = { name = "Roasted Quail", q = 1, loc = "", spell = 1131, spellName = "Food", tip = "Use: Restores 2148 health over 30 sec." },
	-- its text comes late (lateUntil): first only "Requires Level 45", then the whole of it
	[13935] = { name = "Baked Salmon", q = 1, loc = "", spell = 18234, spellName = "Food", lateUntil = 0,
		tip = "Use: Restores 1392 health over 27 sec. If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min." },
	-- a buff by another name: "Also increases"
	[13810] = { name = "Blessed Sunfruit", q = 1, loc = "", spell = 18124, spellName = "Food",
		tip = "Use: Restores 1933 health over 27 sec. Also increases your Strength by 10 for 10 min." },
}
local SPELLS = { [19705] = "Well Fed", [746] = "First Aid", [6603] = "Attack", [75] = "Auto Shot", [5019] = "Shoot", [1752] = "Sinister Strike",
	[430] = "Drink", [433] = "Food", [6991] = "Feed Pet", [458] = "Brown Horse", [459] = "Gray Wolf", [2764] = "Throw",
	[5277] = "Evasion", [10901] = "Power Word: Shield" }
local SPELL_TIPS = { [458] = "Summons and dismisses a rideable brown horse.", [459] = "Summons a gray wolf you can ride. This is a fast mount.",
	[1752] = "An instant strike that causes 68 damage in addition to your normal weapon damage. Awards 1 combo point.",
	[5277] = "Increases the rogue's dodge chance by 50% for 15 sec.",
	[10901] = "Draws on the soul of the party member to shield them, absorbing 942 damage. Lasts 30 sec." }
local known = { [6603] = true, [1752] = true, [2764] = true, [5277] = true, [33388] = true } -- (33388: Apprentice Riding)
local bags = { [0] = {
	{ id = 13446, n = 5 }, { id = 13446, n = 4 }, { id = 10309, n = 4 }, { id = 4425, n = 3 },
	{ id = 10310, n = 4 }, { id = 22954, n = 1 }, { id = 6948, n = 1 }, { id = 13444, n = 8 },
	{ id = 13931, n = 6 }, { id = 12218, n = 3 }, { id = 8932, n = 10 }, { id = 8928, n = 10 }, { id = 8927, n = 5 },
	{ id = 14530, n = 20 }, { id = 18796, n = 1 }, { id = 1132, n = 1 },
	{ id = 8766, n = 10 }, { id = 8079, n = 20 }, { id = 8952, n = 12 },
	{ id = 19013, n = 1 }, { id = 5634, n = 5 }, { id = 9206, n = 3 }, { id = 15993, n = 10 }, { id = 10646, n = 5 },
	{ id = 8490, n = 1 }, { id = 8491, n = 1 },
} }
local equipped = { [13] = 21180, [14] = 11815, [18] = 2947 }
local combat, shift, cursor, cursorSpell = false, false, nil, nil
local alt = false
local auras, equips, errors = {}, {}, {}
local secretAuras, secretsApi, secretCd = false, false, false
local mainHandEnchant -- ms left on the main hand's poison
local playerClass, mana, petHappy = "ROGUE", 100, 3
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

GetTime = function() return clock end
cvars = {}
GetCVar = function(k) return cvars[k] end
time, date = os.time, os.date
CreateFrame = function(_, name, parent, template)
	local f = frameStub(name)
	f._parent = parent
	if name then _G[name] = f end
	-- Edit Mode's box over a frame: its OnLoad keeps the frame it is on (EditModeSystemSelectionBaseMixin)
	-- (and it shows when highlighted or selected)
	if type(template) == "string" and template:find("^EditModeSystemSelection") then
		f.parent = parent
		f.ShowHighlighted = function(self) self.isSelected = false; self:Show() end
		f.ShowSelected = function(self) self.isSelected = true; self:Show() end
	end
	return f
end
CreateFont = function() return frameStub() end
UIParent, GameTooltip = frameStub("UIParent"), frameStub("GameTooltip")
GameTooltipTextRight1 = frameStub("GameTooltipTextRight1")
UISpecialFrames, StaticPopupDialogs = {}, {}
tinsert, unpack = table.insert, unpack or table.unpack
InCombatLockdown = function() return combat end
GetLocale = function() return "trTR" end -- a Turkish client: the texts the checks look for
BackdropTemplateMixin = {}
C_Timer = {
	After = function(d, fn) timers[#timers + 1] = fn; delays[#delays + 1] = d end,
	NewTicker = function(_, fn) timers[#timers + 1] = fn end,
}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m)
	print("  [chat] " .. m)
	if m:find("Error %(") or m:find("Hata %(") then errors[#errors + 1] = m end
end }
local party = {} -- [party1..4] = { name, class, auras = { { name } }, far, dead, off }
UnitName = function(u) if u == "player" then return "Rogue" end return party[u] and party[u].name end
UnitClass = function(u) if party[u] then return party[u].class, party[u].class end return playerClass, playerClass end
UnitIsConnected = function(u) return not (party[u] and party[u].off) end
IsSpellInRange = function(_, u) if party[u] then return party[u].far and 0 or 1 end end
UnitPower = function() return mana end
UnitPowerMax = function() return 100 end
UnitExists = function(u) return (u == "pet" and playerClass == "HUNTER") or party[u] ~= nil end
UnitCreatureFamily = function(u) if u == "pet" then return "Wolf" end end
GetPetHappiness = function() return petHappy, 0, 0 end
SPELL_FAILED_WRONG_PET_FOOD = "Your pet doesn't like that food."
NUM_BAG_SLOTS = 4
SlashCmdList = {}
WEAPON = "Weapon"
issecretvalue = function(v) return v == SECRET end

GetItemInfo = function(id)
	local it = ITEMS[tonumber(id)]
	if not it then return nil end
	return it.name, "|Hitem:" .. id .. "|h", it.q, 60, it.lvl or 1, "Consumable", "Consumable", 20, it.loc, "Interface\\Icons\\Item" .. id
end
GetItemInfoInstant = function(id)
	local it = ITEMS[id]
	if it then return id, "Consumable", "Consumable", it.loc, "Interface\\Icons\\Item" .. id, it.class or 0, it.sub or 0 end
end
GetItemSpell = function(id) local it = ITEMS[id]; if it and it.spell then return it.spellName, it.spell end end
SPELL_SUBTEXT = {}
GetSpellInfo = function(id)
	if type(id) == "string" then -- by name, like the game: the highest rank you know of it (7th return: its ID)
		local best
		for sid, n in pairs(SPELLS) do
			if n == id and known[sid] and (not best or (SPELL_SUBTEXT[sid] or "") > (SPELL_SUBTEXT[best] or "")) then best = sid end
		end
		if best then return id, nil, "Interface/Icons/Spell" .. best, 0, 0, 0, best end
	end
	local name = SPELLS[id]
	if not name then
		for _, it in pairs(ITEMS) do if it.spell == id then name = it.spellName end end
	end
	return name or ("Spell" .. tostring(id)), nil, "Interface\\Icons\\Spell" .. tostring(id)
end
IsSpellKnown = function(id) return known[id] == true end
GetSpellCooldown = function()
	if secretCd then return SECRET, SECRET, SECRET end
	return 0, 0, 1
end
C_TooltipInfo = {
	GetItemByID = function(id)
		local it = ITEMS[id]
		if it and it.lateUntil and clock < it.lateUntil then
			return { lines = { { leftText = it.name }, { leftText = "Requires Level 45" } } }
		end
		if it then
			local lines = { { leftText = it.name }, { leftText = it.tip or "" } }
			-- a requirement you do not meet: red, like the game
			if it.redLine then lines[#lines + 1] = { leftText = it.redLine, leftColor = { r = 1, g = 0.125, b = 0.125 } } end
			return { lines = lines }
		end
	end,
	GetSpellByID = function(id)
		if SPELL_TIPS[id] then return { lines = { { leftText = SPELLS[id] }, { leftText = SPELL_TIPS[id] } } } end
	end,
}
C_Container = {
	GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end,
	GetContainerItemID = function(b, s) local e = bags[b] and bags[b][s]; return e and e.id end,
	GetContainerItemInfo = function(b, s) local e = bags[b] and bags[b][s]; return e and { stackCount = e.n, itemID = e.id } end,
	GetItemCooldown = function() return 0, 0, 1 end,
}
GetItemCount = function(id)
	local n = 0
	for _, bag in pairs(bags) do for _, e in ipairs(bag) do if e.id == id then n = n + e.n end end end
	return n
end
GetInventoryItemID = function(_, slot) return equipped[slot] end
GetInventoryItemTexture = function(_, slot) return equipped[slot] and ("Interface\\Icons\\Item" .. equipped[slot]) end
GetInventoryItemQuality = function(_, slot) return equipped[slot] and ITEMS[equipped[slot]].q end
GetInventoryItemCooldown = function()
	if secretCd then return SECRET, SECRET, SECRET end
	return 0, 0, 1
end
GetWeaponEnchantInfo = function() return mainHandEnchant ~= nil, mainHandEnchant, 0, 0, false, nil, 0, 0 end
EquipItemByName = function(id, slot)
	equips[#equips + 1] = id .. ">" .. slot
	for _, bag in pairs(bags) do
		for _, e in ipairs(bag) do if e.id == id then e.id = equipped[slot]; break end end
	end
	equipped[slot] = id
end
UnitIsDeadOrGhost = function(u) return party[u] ~= nil and party[u].dead == true end
IsShiftKeyDown = function() return shift end
IsAltKeyDown = function() return alt end
-- Edit Mode's enter / exit callbacks (EventRegistry:TriggerEvent calls them like the game: owner first)
EventRegistry = { _cb = {} }
function EventRegistry:RegisterCallback(event, fn, owner)
	self._cb[event] = self._cb[event] or {}
	table.insert(self._cb[event], function(...) fn(owner, ...) end)
end
function EventRegistry:TriggerEvent(event, ...)
	for _, fn in ipairs(self._cb[event] or {}) do fn(...) end
end
EventRegistry.RegisterFrameEventAndCallback = EventRegistry.RegisterCallback -- the sim fires the event with TriggerEvent

-- The game's Edit Mode, as LibEditMode (libs\LibEditMode) reads it at load and when a frame is added. Showing
-- EditModeManagerFrame opens Edit Mode like the game (EditMode.Enter, then the library's OnShow hook). The layouts:
-- editLayouts (none known until a scenario sets one: the game loads them after login).
Mixin = function(o, ...)
	for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end
	return o
end
CopyTable = function(t)
	local c = {}
	for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end
	return c
end
securecallfunction = function(fn, ...) return fn(...) end
GenerateClosure = function(fn, ...)
	local bound = { ... }
	return function(...) return fn(unpack(bound), ...) end
end
hooksecurefunc = function(t, k, fn)
	if type(t) == "string" then t, k, fn = _G, t, k end
	local old = t[k]
	t[k] = function(...) local r = { old(...) } fn(...) return unpack(r) end
end
Enum = Enum or {}
Enum.EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 }
EDIT_MODE_MODERN_SYSTEM_MAP = {} -- one preset (fengari's next() does not walk the library's list of presets in order)
HEADER_COLON, RESET_TO_DEFAULT, HUD_EDIT_MODE_RESET_POSITION = ":", "Reset To Default", "Reset Position"
editLayouts = { layouts = {} } -- { activeLayout = index (1 Modern, 2... yours), layouts = { { layoutName } } }
C_EditMode = { GetLayouts = function()
	local l = {}
	for i, x in ipairs(editLayouts.layouts) do l[i] = { layoutName = x.layoutName } end
	return { activeLayout = editLayouts.activeLayout, layouts = l }
end }
local PoolMixin = {}
function PoolMixin:Acquire()
	local o = table.remove(self.free)
	local new = o == nil
	if new then o = self.create(self) end
	self.active[#self.active + 1] = o
	return o, new
end
function PoolMixin:ReleaseAll()
	for _, o in ipairs(self.active) do
		if self.reset then self.reset(self, o) end
		self.free[#self.free + 1] = o
	end
	self.active = {}
end
CreateUnsecuredObjectPool = function(create, reset)
	return setmetatable({ create = create, reset = reset, free = {}, active = {} }, { __index = PoolMixin })
end
EditModeManagerFrame = frameStub("EditModeManagerFrame")
EditModeManagerFrame:SetScript("OnShow", function() EventRegistry:TriggerEvent("EditMode.Enter") end)
EditModeManagerFrame:SetScript("OnHide", function() EventRegistry:TriggerEvent("EditMode.Exit") end)
EditModeManagerFrame.snapEnabled = true -- Edit Mode's Snap option, on as the game's default
function EditModeManagerFrame:IsSnapEnabled() return self.snapEnabled end
EditModeSystemSettingsDialog = frameStub("EditModeSystemSettingsDialog")
GetCursorInfo = function()
	if cursor then return "item", cursor end
	if cursorSpell then return "spell", 1, "spell", cursorSpell end
end
ClearCursor = function() cursor, cursorSpell = nil, nil end
-- the game's action bars: slot -> spell ID; the frame under the mouse; override bindings (key -> button name)
local actionSlots, mouseFocus, overrides = {}, nil, {}
GetActionInfo = function(slot)
	local id = actionSlots[slot]
	if type(id) == "table" then return "item", id.item end -- (an item: { item = ID })
	if id then return "spell", id, "spell" end
end
PickupItem = function(id) -- from the bags
	for _, bag in pairs(bags) do
		for _, e in ipairs(bag) do if e.id == id and (e.n or 1) > 0 then cursor = id; return end end
	end
end
GetMouseFoci = function() return { mouseFocus } end
PickupSpell = function(id) if known[id] then cursorSpell = id end end
PlaceAction = function(slot)
	if cursorSpell then actionSlots[slot], cursorSpell = cursorSpell, actionSlots[slot]
	elseif cursor then actionSlots[slot], cursor = { item = cursor }, nil end
end
SetOverrideBindingClick = function(_, _, key, button) overrides[key] = button end
ClearOverrideBindings = function() for k in pairs(overrides) do overrides[k] = nil end end
GetSpellSubtext = function(id) return SPELL_SUBTEXT[id] end
-- the game's key bindings: key -> command (Space jumps)
local bindings = { ["SHIFT-1"] = "CLICK DocksForeverTrinket13:LeftButton", SPACE = "JUMP" }
local savedBindings, shownPopup, ctrl = 0, nil, false
BINDING_NAME_JUMP, YES, NO = "Jump", "Yes", "No"
GetBindingKey = function(cmd)
	local out = {}
	for k, c in pairs(bindings) do if c == cmd then out[#out + 1] = k end end
	table.sort(out)
	return table.unpack(out)
end
GetBindingAction = function(key) return bindings[key] or "" end
SetBinding = function(key, cmd)
	if combat then error("SetBinding: not in combat") end
	bindings[key] = cmd
	return true
end
GetBindingText = function(key) return (key:gsub("SHIFT%-", "Shift-")) end
SaveBindings = function() savedBindings = savedBindings + 1 end
GetCurrentBindingSet = function() return 2 end
IsControlKeyDown = function() return ctrl end
StaticPopup_Show = function(which, text, _, data) shownPopup = { which = which, text = text, data = data } end
-- auras: refused like WoW Forever does in combat ("Auras cannot be accessed when secret while tainted")
C_UnitAuras = { GetAuraDataByIndex = function(unit, i)
	if secretAuras then error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'DocksForever'") end
	local a = (party[unit] and party[unit].auras or auras)[i]
	if a then return { name = a.name, expirationTime = a.exp, spellId = a.id, icon = a.icon } end
end }
-- the icon of Well Fed (Spell_Misc_Food) as the game gives it: a file ID
GetSpellTexture = function(id) if id == 19705 then return 136000 end end
C_Secrets = { ShouldAurasBeSecret = function() return secretAuras and secretsApi end }
-- WoW Forever's frame art (its character select list): the heavy bronze atlases
C_Texture = { GetAtlasInfo = function(name)
	if type(name) == "string" and name:find("^heavybronze") then return { width = 64, height = 64 } end
end }

-- ---------------------------------------------------------------------------------------------
-- Load the addon like the game: every file gets (addon name, shared namespace table)

local ns = {}
for _, f in ipairs(files) do
	local chunk, err = loadfile(dir .. "/" .. f)
	if not chunk then error("load " .. f .. ": " .. tostring(err)) end
	chunk(ADDON, ns)
end
fire("ADDON_LOADED", ADDON)
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
runTimers()

-- ---------------------------------------------------------------------------------------------
-- Scenarios (one block per feature)

local db = ns.db
local function attr(b, a) return b:GetAttribute(a) end
local function click(b, button) b._OnClick(b, button or "LeftButton", false) end

print("-- login")
expect(DocksForeverDock ~= nil, "the dock frame is built at login")
expect(attr(DocksForeverTrinket13, "type1") == "item" and attr(DocksForeverTrinket13, "item1") == "13", "trinket button uses inventory slot 13")
expect(attr(DocksForeverTrinket14, "item1") == "14", "trinket button uses inventory slot 14")
expect(DocksForeverTrinket13.key._text == "S-1", "the key label shows S-1")
for k, s in pairs(ns.SNIPPETS) do expect(load(s) ~= nil, "the secure snippet compiles: " .. k) end
expect(db.theme == "forever" and db.skin == 1, "the look is WoW Forever's own (dark brown, bronze-gold bevel)")
expect(DocksForeverDock.heavy and DocksForeverDock.heavy.border._shown and DocksForeverDock.bevel == nil,
	"the dock wears WoW Forever's heavy bronze frame (the character select list's), not a drawn bevel")
expect(#DocksForeverDock.heavy.brackets == 2 and DocksForeverDock.heavy.brackets[1]._shown, "with the list's bronze corner brackets")

print("-- trinket drawer")
expect(DocksForeverTrinketMain:IsShown() and attr(DocksForeverTrinketMain, "item1") == "13" and not DocksForeverTrinketPop:IsShown(),
	"trinkets: the one with a Use: on the dock, usable without opening the drawer")
expect(DocksForeverTrinketDrawer:IsShown() and DocksForeverTrinketDrawer._pt[2] == DocksForeverTrinketMain,
	"the drawer's arrow sits on its corner")
click(DocksForeverTrinketDrawer)
expect(DocksForeverTrinketPop:IsShown() and DocksForeverTrinket14:IsShown() and not DocksForeverTrinket13:IsShown(),
	"the arrow opens the drawer: the other trinket")
expect(delays[#delays] == 15, "unused, it closes in 15 seconds")
runTimers()
expect(not DocksForeverTrinketPop:IsShown(), "and it closed")
click(DocksForeverTrinketDrawer)
click(DocksForeverTrinket14)
expect(delays[#delays] == 1, "using a trinket closes the drawer a moment later")
runTimers()
expect(not DocksForeverTrinketPop:IsShown(), "closed after the use")

print("-- trinkets from the bags in the drawer")
local bagTrinket = DocksForeverTrinketBag1
expect(bagTrinket:IsShown() and bagTrinket.itemID == 22954 and attr(bagTrinket, "type1") == nil and bagTrinket.count._text == "",
	"the drawer holds the trinket in your bags too (Kiss of the Spider): no secure action, no count")
local bagAt = { bagTrinket._pt[4], bagTrinket._pt[5] }
local slotAt = { DocksForeverTrinket14._pt[4], DocksForeverTrinket14._pt[5] }
expect(math.abs(slotAt[1]) + math.abs(slotAt[2]) < math.abs(bagAt[1]) + math.abs(bagAt[2]),
	"the other equipped trinket nearest the dock, the bags' ones after it")
click(DocksForeverTrinketDrawer)
click(bagTrinket)
expect(equips[#equips] == "22954>14" and DocksForeverTrinketPop:IsShown(),
	"a click puts it on, in the drawer's slot (the dock keeps its own), and the drawer stays open")
fire("PLAYER_EQUIPMENT_CHANGED")
runTimers()
expect(DocksForeverTrinket14._pt[4] == bagAt[1] and DocksForeverTrinket14._pt[5] == bagAt[2]
	and bagTrinket.itemID == 11815 and bagTrinket._pt[4] == slotAt[1] and bagTrinket._pt[5] == slotAt[2],
	"it stays where it was, now as slot 14 (the next click uses it); Hand of Justice went to the bags, in its own place")
expect(attr(DocksForeverTrinketMain, "item1") == "13" and attr(DocksForeverTrinket14, "item1") == "14",
	"the dock keeps its trinket")
click(bagTrinket, "RightButton")
expect(equips[#equips] == "11815>13", "right click: in place of the dock's one")
fire("PLAYER_EQUIPMENT_CHANGED")
runTimers()
ns.Core.equip(21180, 13)
ns.Core.equip(11815, 14)
fire("PLAYER_EQUIPMENT_CHANGED")
runTimers()
expect(equipped[13] == 21180 and equipped[14] == 11815 and bagTrinket.itemID == 22954, "back as they were")
for i = #equips, 1, -1 do equips[i] = nil end
ns.Dock.heldTrinket = nil

print("-- the trinket bar")
local docksBefore = ns.Dock.dockCount()
ns.Dock.setTrinketBar(true)
expect(db.trinketBar and ns.Dock.dockCount() == docksBefore + 1 and ns.Dock.homeOf("trinket") == docksBefore + 1,
	"Settings > Drawers, trinket bar: a dock of its own")
local barDock = DocksForeverTrinket13:GetParent()
expect(DocksForeverTrinket13:IsShown() and DocksForeverTrinket14:IsShown() and bagTrinket:IsShown()
	and barDock ~= DocksForeverTrinketPop and DocksForeverTrinket14:GetParent() == barDock and bagTrinket:GetParent() == barDock
	and not DocksForeverTrinketMain:IsShown() and not DocksForeverTrinketDrawer:IsShown(),
	"all the trinkets side by side on it, no drawer")
ns.Dock.setTrinketBar(false)
expect(not db.trinketBar and ns.Dock.dockCount() == docksBefore and ns.Dock.homeOf("trinket") == 1
	and DocksForeverTrinketMain:IsShown() and DocksForeverTrinket14:GetParent() == DocksForeverTrinketPop,
	"off: back in their drawer on the main dock, their dock gone")
local compareCleared
TooltipComparisonManager = { Clear = function(_, tt) compareCleared = tt end }
GameTooltip.suppressAutomaticCompareItem = nil
local tipAt
GameTooltip_SetDefaultAnchor = function(tt, owner)
	tipAt = { tt, owner }
	tt:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -13, 64) -- the game's spot
end
GameTooltip.GetPoint = function(self) return table.unpack(self._pt) end
DocksForeverTrinketMain._OnEnter(DocksForeverTrinketMain)
expect(GameTooltip.suppressAutomaticCompareItem == true and compareCleared == GameTooltip,
	"the dock's trinket tooltip: no comparison with the equipped trinkets (it is one of them)")
expect(tipAt and tipAt[1] == GameTooltip and tipAt[2] == DocksForeverTrinketMain and GameTooltip._pt[4] == -213
	and GameTooltip._pt[5] == 64, "the tooltip: at the game's own spot (bottom right), 200 px left of it, not over the screen")
db.tipPos = "game"
DocksForeverTrinketMain._OnEnter(DocksForeverTrinketMain)
expect(GameTooltip._pt[4] == -13, "Settings: at the game's spot itself")
db.tipPos = "button"
GameTooltip.SetOwner = function(self, owner, anchor, x, y) self._owner = { owner, anchor, x, y } end
DocksForeverTrinketMain._OnEnter(DocksForeverTrinketMain)
expect(GameTooltip._owner and GameTooltip._owner[2] == "ANCHOR_TOPRIGHT" and GameTooltip._owner[4] == 0, "or next to the button")
local trinketTab, dockAway = DocksForeverTrinketDrawer.edgeOn, DocksForeverDock.away
DocksForeverTrinketDrawer.edgeOn, DocksForeverDock.away = true, "UP"
DocksForeverTrinketMain._OnEnter(DocksForeverTrinketMain)
expect(GameTooltip._owner[4] == 12, "above its drawer's tab (the totem bar's), not over it")
DocksForeverTrinketDrawer.edgeOn, DocksForeverDock.away = trinketTab, dockAway
db.tipPos = "left"
-- a dock away from the game's spot (standing on the left): the tooltip next to it, level with the button
do
	local b, pop = DocksForeverTrinketMain, DocksForeverTrinketPop
	local D = b.dockAt or DocksForeverDock
	local saved = {}
	local function set(f, k, v) saved[#saved + 1] = { f, k, rawget(f, k) }; rawset(f, k, v) end
	local function rectOf(f, l, r, bot, top)
		set(f, "GetLeft", function() return l end); set(f, "GetRight", function() return r end)
		set(f, "GetBottom", function() return bot end); set(f, "GetTop", function() return top end)
		set(f, "GetEffectiveScale", function() return 1 end)
	end
	rectOf(UIParent, 0, 1000, 0, 800)
	set(UIParent, "GetWidth", function() return 1000 end); set(UIParent, "GetHeight", function() return 800 end)
	set(GameTooltip, "GetEffectiveScale", function() return 1 end)
	rectOf(D, 20, 60, 100, 500)
	rectOf(b, 24, 56, 200, 232)
	rectOf(pop, 60, 300, 190, 240)
	set(D, "away", "RIGHT"); set(D, "screenGrow", "UP")
	set(pop, "IsShown", function() return false end)
	b._OnEnter(b)
	local pt = GameTooltip._pt
	expect(pt[1] == "BOTTOMLEFT" and pt[2] == UIParent and pt[4] == 64 and pt[5] == 200,
		"a dock on the left: its tooltip right of it, level with the button (not at the game's spot, bottom right)")
	pop.IsShown = function() return true end
	b._OnEnter(b)
	expect(GameTooltip._pt[4] == 304, "the slot's drawer open: past the drawer")
	pop.IsShown = function() return false end
	rectOf(D, 900, 940, 100, 500)
	D.away = "LEFT"
	b._OnEnter(b)
	expect(GameTooltip._pt[3] == "BOTTOMRIGHT" and GameTooltip._pt[4] == -213, "a dock by the game's spot (bottom right): the setting's spot")
	rectOf(D, 300, 700, 720, 760)
	D.away, D.screenGrow = "DOWN", "RIGHT"
	b._OnEnter(b)
	expect(GameTooltip._pt[1] == "TOPLEFT" and GameTooltip._pt[4] == 24 and GameTooltip._pt[5] == 716,
		"a dock at the top: under it, lined up with the button")
	for i = #saved, 1, -1 do rawset(saved[i][1], saved[i][2], saved[i][3]) end
end
GameTooltip_SetDefaultAnchor, GameTooltip.GetPoint, GameTooltip.SetOwner = nil, nil, nil
DocksForeverTrinketMain._OnLeave(DocksForeverTrinketMain)
TooltipComparisonManager = nil

print("-- scroll shelf")
expect(attr(DocksForeverScroll1, "item1") == "item:10309", "Agility: rank IV on the shelf, not III")
expect(attr(DocksForeverScroll1, "unit1") == "player" and attr(DocksForeverScroll1, "unit2") == "target"
	and attr(DocksForeverScroll1, "type2") == "item", "scroll: left click on you, right click on your target")
expect(attr(DocksForeverScroll2, "item1") == "item:10310", "Strength IV second on the shelf")
expect(attr(DocksForeverScroll3, "item1") == nil, "no third scroll")
expect(attr(DocksForeverNextScroll, "item1") == "item:10309" and DocksForeverNextScroll:IsShown(), "next scroll: Agility first")
expect(attr(DocksForeverScrollMain, "item1") == "item:10309" and DocksForeverScrollMain:IsShown(), "closed shelf: the dock keeps one scroll (the first, before any use)")
expect(not DocksForeverScrollPop:IsShown() and DocksForeverScrollToggle:IsShown(), "the scroll list starts closed, with its arrow on the dock")
expect(DocksForeverScrollToggle._pt[2] == DocksForeverScrollMain and DocksForeverScrollToggle._pt[3] == "TOPLEFT",
	"its drawer button sits on the scroll's corner, like a drawer slot's mark")
click(DocksForeverScrollToggle)
expect(DocksForeverScrollPop:IsShown() and db.scrollsOpen == true, "the arrow opens the scroll list and remembers it")
click(DocksForeverScrollToggle)
expect(not DocksForeverScrollPop:IsShown() and db.scrollsOpen == false, "and closes it again")

print("-- drawer arrow on the edge (the totem bar's tab)")
db.drawerArrow = "edge"
ns.Dock.relayout()
local tt, tm, art = DocksForeverTrinketDrawer, DocksForeverTrinketMain, ns.Dock.TOTEM_ART
expect(tt._pt[1] == "BOTTOM" and tt._pt[2] == tm and tt._pt[3] == "TOP",
	"edge: the tab sits on the slot's top edge (its drawer opens upward), as on the game's totem bar")
expect(tt._w == art.w and tt._h == art.h and tt.arrow._tex == art.file, "the totem bar's tab art, its size")
expect(DocksForeverScrollToggle._pt[3] == "TOP", "the scroll shelf's arrow too")
-- (the sim's toggles are not secure: no "_onclick"; a secure one also gets the "edge" attribute its snippets read)
local secureTab = tt:GetAttribute("_onclick") ~= nil
expect(not tt:IsShown() and tt.edgeOn and (tt["@edge"] == true or not secureTab), "like the game: hidden (no clicks) until the mouse is on the slot")
tm._over = true
tm._OnEnter(tm)
expect(tt:IsShown(), "the mouse on the slot: the tab shows")
tm._over = false
tt._over = true
tm._OnLeave(tm)
expect(tt:IsShown(), "from the slot onto the tab: it stays")
click(tt)
expect(DocksForeverTrinketPop:IsShown(), "it opens the drawer")
tt._over = false
tt._OnLeave(tt)
expect(tt:IsShown(), "and stays while the drawer is open")
click(tt)
expect(not DocksForeverTrinketPop:IsShown() and not tt:IsShown(), "the drawer closed, the mouse gone: hidden again")
expect(ns.Dock.arrowName() == "Kenardaki ok", "the tooltips name it by where it is")
-- a client without the totem bar's file (Classic Era loads no totem bar): the action bars' flyout arrow
local atlasInfo = C_Texture.GetAtlasInfo
GetFileIDFromPath = function() return nil end
C_Texture.GetAtlasInfo = function(n)
	if n == "UI-HUD-ActionBar-Flyout" or n == "UI-HUD-ActionBar-Flyout-Mouseover" then
		return { file = 4613342, leftTexCoord = 0.89453125, rightTexCoord = 0.96484375, topTexCoord = 0.462890625, bottomTexCoord = 0.4697265625 }
	end
	return atlasInfo(n)
end
ns.Dock.EDGE_ART = nil
ns.Dock.relayout()
expect(tt.arrow._tex == 4613342 and tt._w == 18 and tt._h == 7 and tt._pt[3] == "TOP" and tt._pt[5] == -3,
	"no totem bar art: the action bars' flyout arrow, 4 px out of the slot's edge")
GetFileIDFromPath, C_Texture.GetAtlasInfo, ns.Dock.EDGE_ART = nil, atlasInfo, nil
db.drawerArrow = "corner"
ns.Dock.relayout()
expect(tt._pt[3] == "TOPLEFT" and tt._w == 16 and tt.arrow._tex ~= art.file and not tt.arrow.edge and tt:IsShown()
	and (tt["@edge"] == false or not secureTab), "corner again: the small arrow on the slot's corner, always shown")
do -- the tab's secure show and hide (in combat: wrapped around the slot's OnEnter / OnLeave and its own OnLeave)
	local function fake(shown, under)
		return { s = shown, u = under, IsShown = function(self) return self.s end, Show = function(self) self.s = true end,
			Hide = function(self) self.s = false end, IsUnderMouse = function(self) return self.u end }
	end
	local pop, slot, tab = fake(false, false), fake(true, true), fake(false, false)
	tab.edge = true
	tab.GetAttribute = function(self, k) return self[k] end
	tab.GetFrameRef = function(_, k) if k == "pop" then return pop elseif k == "slot" then return slot end end
	local function run(name, self) load(ns.SNIPPETS[name], name, "t", { self = self, owner = tab })() end
	run("edgeEnter", slot)
	expect(tab.s, "in combat: the mouse onto the slot shows the tab")
	slot.u, tab.u = false, true
	run("edgeLeave", slot)
	expect(tab.s, "in combat: from the slot onto the tab, it stays")
	tab.u, pop.s = false, true
	run("edgeLeave", tab)
	expect(tab.s, "in combat: its drawer open, it stays")
	pop.s = false
	run("edgeLeave", tab)
	expect(not tab.s, "in combat: the mouse gone, the drawer closed: hidden")
	tab.edge = false
	run("edgeEnter", slot)
	expect(not tab.s, "the corner arrow: a hover changes nothing")
end
auras[1] = { name = "Agility", id = 12174, exp = clock + 1700 }
fire("UNIT_AURA", "player")
expect(attr(DocksForeverNextScroll, "item1") == "item:10310", "with the Agility buff on, next scroll is Strength")
expect(DocksForeverScroll1.buffEnd ~= nil, "the Agility button shows the buff's time")

print("-- food drawer")
expect(DocksForeverFoodMain:IsShown() and attr(DocksForeverFoodMain, "item1") == "item:12218",
	"buff food: the best one for your class on the dock (a rogue: Stamina before Mana every 5 seconds), a click eats it")
expect(DocksForeverFoodDrawer:IsShown() and attr(DocksForeverFood1, "item1") == "item:13931", "the other one in the drawer")
expect(attr(DocksForeverFood2, "item1") == nil, "plain food (no Well Fed) is not")
auras[2] = { name = "Well Fed", id = 19709, exp = clock + 900 }
fire("UNIT_AURA", "player")
expect(DocksForeverFoodMain.buffEnd ~= nil, "the slot shows Well Fed's time")
fire("SPELL_UPDATE_COOLDOWN")
expect(DocksForeverFoodMain.buffCd._cdStart == clock and DocksForeverFoodMain.buffCd._cdDur == 900,
	"Well Fed's time: the game's countdown, set at once on a refresh (no blink until the next tick)")
expect(DocksForeverFoodMain.buff:GetText() == "" and DocksForeverFoodMain.cdText == nil,
	"no time of ours on the button (no text, no colour of our own)")
cvars.countdownForCooldowns = "1"
do
	local was = ns.Core.itemCooldown
	ns.Core.itemCooldown = function() return clock - 10, 120, 1 end
	fire("SPELL_UPDATE_COOLDOWN")
	expect(DocksForeverFoodMain.cd._cdDur == 120 and DocksForeverFoodMain.cd._hideNums == false
		and DocksForeverFoodMain.buffCd._cdStart == nil,
		"a cooldown: the game's sweep and numbers, the buff's time waits (one time on a button)")
	cvars.countdownForCooldowns = nil
	fire("SPELL_UPDATE_COOLDOWN")
	expect(DocksForeverFoodMain.cd._hideNums == true, "the game's numbers off: none on the dock either, as on the action bars")
	ns.Core.itemCooldown = was
	fire("SPELL_UPDATE_COOLDOWN")
	expect(DocksForeverFoodMain.buffCd._cdDur == 900, "the cooldown over: Well Fed's time again")
end
auras[2] = { name = "Gut gesättigt", id = 24799, exp = clock + 900 }
fire("UNIT_AURA", "player")
expect(DocksForeverFoodMain.buffEnd ~= nil, "another food's Well Fed (its own spell, its own name): its time too")
auras[2] = { name = "Sated", id = 777001, icon = 136000, exp = clock + 900 }
fire("UNIT_AURA", "player")
expect(DocksForeverFoodMain.buffEnd ~= nil, "a Well Fed the addon does not know: found by the game's Well Fed icon")
expect(ns.Core.wellFedName() == "Sated", "and the name seen on you is the one the tooltips use")
local report = table.concat(ns.Dock.buffReport(), " | ")
expect(report:find("Sated", 1, true) and report:find("<<", 1, true), "/plus buff lists your buffs and marks Well Fed")
auras[2] = { name = "Well Fed", id = 19709, exp = clock + 900 }
fire("UNIT_AURA", "player")
click(DocksForeverScrollToggle)
click(DocksForeverFoodDrawer)
expect(DocksForeverFoodPop:IsShown() and not DocksForeverScrollPop:IsShown() and db.scrollsOpen == false,
	"one drawer at a time: the food drawer closes the scroll list")
local before = #delays
shift = true
click(DocksForeverFood1)
shift = false
expect(#delays == before, "Shift + click in a drawer (moving it) does not close the drawer")
click(DocksForeverTrinketDrawer)
expect(DocksForeverTrinketPop:IsShown() and not DocksForeverFoodPop:IsShown(), "and the trinkets close the food")
click(DocksForeverTrinketDrawer)
do -- the secure snippet (in combat): opening one hides the others
	local function fake(shown)
		return { s = shown, IsShown = function(self) return self.s end, Show = function(self) self.s = true end,
			Hide = function(self) self.s = false end, RegisterAutoHide = function() end }
	end
	local pop, other1, other2 = fake(false), fake(true), fake(false)
	local refs = { pop = pop, other1 = other1, other2 = other2 }
	local me = { GetFrameRef = function(_, k) return refs[k] end, GetAttribute = function(_, k) if k == "others" then return 2 end end,
		SetAttribute = function(self, k, v) self[k] = v end }
	load(ns.SNIPPETS.drawer, "drawer", "t", { self = me })()
	expect(pop.s and not other1.s, "the secure snippet opens its popup and hides the open one")
	expect(me.pinned == true, "opened by its arrow: pinned (another button does not close it)")
	load(ns.SNIPPETS.drawer, "drawer", "t", { self = me })()
	expect(not pop.s and me.pinned == false, "a second click closes it")
	-- another dock button under the mouse (SNIPPETS.unpeek around its OnEnter, owner: the scroll arrow)
	local owner = { GetFrameRef = function(_, k) return refs[k] end, GetAttribute = function(self, k) return self[k] end }
	pop.s, owner.pinned = true, false
	load(ns.SNIPPETS.unpeek, "unpeek", "t", { self = {}, owner = owner })()
	expect(not pop.s, "the mouse onto another button: a list a hover opened closes (in combat too)")
	pop.s, owner.pinned = true, true
	load(ns.SNIPPETS.unpeek, "unpeek", "t", { self = {}, owner = owner })()
	expect(pop.s, "one its arrow opened stays")
end
do -- the secure Shift + hover snippet (wrapped around the slot's OnEnter: in combat too)
	local function fake(shown)
		return { s = shown, IsShown = function(self) return self.s end, Show = function(self) self.s = true end,
			Hide = function(self) self.s = false end, RegisterAutoHide = function(self, d) self.after = d end,
			AddToAutoHide = function(self, f) self.with = f end }
	end
	local pop, other, slot = fake(false), fake(true), {}
	local refs = { pop = pop, other1 = other, main = slot }
	local peekOn, hoverOn = true, false
	local owner = { GetFrameRef = function(_, k) return refs[k] end,
		GetAttribute = function(_, k)
			if k == "others" then return 1 elseif k == "peek" then return peekOn elseif k == "hover" then return hoverOn end
		end,
		SetAttribute = function(self, k, v) self[k] = v end }
	local env = { self = slot, owner = owner, IsShiftKeyDown = function() return true end }
	load(ns.SNIPPETS.peek, "peek", "t", env)()
	expect(pop.s and not other.s and pop.after == 1 and pop.with == slot and owner.pinned == false,
		"Shift + hover: the drawer opens, the open one closes; it closes a second after the mouse leaves it and the slot")
	pop.s = false
	env.IsShiftKeyDown = function() return false end
	load(ns.SNIPPETS.peek, "peek", "t", env)()
	expect(not pop.s, "without Shift: nothing opens")
	hoverOn = true
	load(ns.SNIPPETS.peek, "peek", "t", env)()
	expect(pop.s and pop.after == 1, "a slot that opens on hover (Comprehend Scroll): a plain hover opens it")
	pop.s, hoverOn = false, false
	env.IsShiftKeyDown, peekOn = function() return true end, false
	load(ns.SNIPPETS.peek, "peek", "t", env)()
	expect(not pop.s, "a slot with nothing in its drawer: nothing opens")
end
expect(DocksForeverDock._strata == "MEDIUM" and DocksForeverDock._level == 520 and DocksForeverFoodPop._strata == "MEDIUM",
	"the dock and its drawers: over the action bars (MEDIUM, above their level-500 texts), under the windows the game raises")

print("-- poison drawer")
expect(DocksForeverWeaponMain:IsShown() and attr(DocksForeverWeaponMain, "item1") == "item:8928"
	and attr(DocksForeverWeapon1, "item1") == nil, "poisons: Instant Poison VI on the dock, not V")
expect(not DocksForeverWeaponDrawer:IsShown(), "nothing else: no drawer arrow")
shift = true
DocksForeverWeaponMain._OnEnter(DocksForeverWeaponMain)
shift = false
expect(not DocksForeverWeaponPop:IsShown(), "and Shift + hover opens no empty drawer")
expect(attr(DocksForeverWeaponMain, "target-slot1") == 16 and attr(DocksForeverWeaponMain, "target-slot2") == 16
	and attr(DocksForeverWeaponMain, "type2") == "item", "one weapon: every click puts it straight on it")
mainHandEnchant = 1200000
fire("UNIT_INVENTORY_CHANGED", "player")
expect(DocksForeverWeaponMain.buffEnd ~= nil, "the slot shows the main hand poison's time")
do
	-- a weapon in each hand: the mouse button says which hand
	ITEMS[5267] = { name = "Scarlet Kris", q = 3, loc = "INVTYPE_WEAPON" }
	ITEMS[1203] = { name = "Aegis of Stormwind", q = 3, loc = "INVTYPE_SHIELD" }
	equipped[16], equipped[17] = 5267, 5267
	fire("PLAYER_EQUIPMENT_CHANGED")
	runTimers()
	local M = DocksForeverWeaponMain
	expect(attr(M, "item1") == "item:8928" and attr(M, "target-slot1") == 17 and attr(M, "target-slot2") == 16
		and attr(M, "type2") == "item" and attr(M, "item2") == "item:8928",
		"a weapon in each hand: left click on the left hand's (off hand), right click on the right hand's (main hand)")
	local lines, add = {}, GameTooltip.AddLine
	GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
	M._OnEnter(M)
	GameTooltip.AddLine = add
	local want = ns.T(ns.L("Sol tık: sol el silahına · Sağ tık: sağ el silahına", "Left click: off hand weapon · Right click: main hand weapon"))
	local said = false
	for _, t in ipairs(lines) do if t == want then said = true end end
	expect(said, "its tooltip says so")
	equipped[17] = 1203
	fire("PLAYER_EQUIPMENT_CHANGED")
	runTimers()
	expect(attr(M, "target-slot1") == 16 and attr(M, "target-slot2") == 16, "a shield in the off hand: every click on the weapon again")
	equipped[16], equipped[17] = nil, nil
	fire("PLAYER_EQUIPMENT_CHANGED")
	runTimers()
end

print("-- bandage drawer: its own, next to the heal drawer")
expect(attr(DocksForeverBandageMain, "item1") == "item:14530" and attr(DocksForeverBandageMain, "unit1") == "player"
	and attr(DocksForeverBandageMain, "unit2") == "target", "bandage: on you, or on your target")
do
	local inHeal = false
	for _, b in ipairs(DocksForeverHealMain.group.list) do if b.itemID == 14530 then inHeal = true end end
	expect(not inHeal and attr(DocksForeverHealMain, "item1") ~= "item:14530", "no bandage in the heal drawer")
	local after
	for k, key in ipairs(ns.Dock.SHELVES) do if key == "heal" then after = ns.Dock.SHELVES[k + 1] end end
	expect(after == "bandage", "the bandage slot comes right after the heal slot")
end

print("-- potions and explosives")
expect(DocksForeverHealMain:IsShown() and attr(DocksForeverHealMain, "item1") == "item:13446",
	"healing potions: a drawer, the best one on the dock")
expect(attr(DocksForeverHeal1, "item1") == "item:19013", "the healthstone in it too")
expect(not DocksForeverManaMain:IsShown(), "a rogue (no mana): no mana potion drawer")
local bombs = {}
for i = 0, 12 do
	local v = attr(i == 0 and DocksForeverBombMain or _G["DocksForeverBomb" .. i], "item1")
	if v then bombs[v] = true end
end
expect(DocksForeverBombMain:IsShown() and bombs["item:15993"] and bombs["item:10646"], "explosives: grenades and sapper charges in their drawer")

print("-- attack shelf and spell drawers")
expect(attr(DocksForeverSpellMain, "spell1") == "Attack" and attr(DocksForeverSpell2, "spell1") == "Throw"
	and DocksForeverSpell2.drawerPop == DocksForeverSpellPop and DocksForeverSpell2:IsShown(),
	"the attack drawer: melee Attack on the dock, the ranged attack of the weapon you wear (Throw) in its drawer")
expect(DocksForeverSpellDrawer:IsShown() and not DocksForeverSpellPop:IsShown(), "not side by side: a drawer arrow, closed")
shift = true
DocksForeverSpellMain._OnEnter(DocksForeverSpellMain)
shift = false
expect(DocksForeverSpellPop:IsShown(), "Shift + hover over the slot opens its drawer (the other attack)")
DocksForeverSpellPop:Hide()
DocksForeverSpellMain._OnEnter(DocksForeverSpellMain)
expect(not DocksForeverSpellPop:IsShown(), "without Shift: just its tooltip")
DocksForeverSpellMain._over = true
fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
DocksForeverSpellMain._over = nil
expect(DocksForeverSpellPop:IsShown(), "Shift pressed with the mouse already on it: the drawer opens too")
DocksForeverSpellPop:Hide()
expect(attr(DocksForeverSpellMain, "shift-type1") == "", "Shift + click does not use it (Shift is for moving it)")
expect(not DocksForeverStrikeMain:IsShown() and DocksForeverGuardMain:IsShown() and attr(DocksForeverGuardMain, "spell1") == "Evasion",
	"a rogue's own spell it knows (Evasion) is in the protection drawer by itself; no offense drawer before a damage spell")
cursorSpell = 1752
ns.Dock.dropCursor()
expect(DocksForeverStrikeMain:IsShown() and attr(DocksForeverStrikeMain, "spell1") == "Sinister Strike",
	"a damage spell dragged onto the dock goes to the offense drawer")
cursorSpell = 5277
ns.Dock.dropCursor()
expect(attr(DocksForeverGuardMain, "spell1") == "Evasion", "a spell without damage goes to the protection drawer")
cursorSpell = 10901
ns.Dock.dropCursor()
expect(attr(DocksForeverGuard1, "spell1") == "Power Word: Shield" and DocksForeverGuardDrawer:IsShown(),
	"a shield goes to protection, though its text speaks of damage")
click(DocksForeverGuard1, "RightButton")
expect(attr(DocksForeverGuardMain, "spell1") == "Power Word: Shield" and attr(DocksForeverGuard1, "spell1") == "Evasion",
	"right click in the drawer puts it on the dock")
shift = true
click(DocksForeverGuard1, "RightButton")
shift = false
expect(attr(DocksForeverGuard1, "spell1") == nil and not DocksForeverGuardDrawer:IsShown(), "Shift + right click takes it out")
cursorSpell = 6603
ns.Dock.dropCursor()
expect(attr(DocksForeverStrike1, "spell1") == nil, "Attack dragged in: it is on the attack shelf already")
cursorSpell = 10901
DocksForeverStrikeMain._OnReceiveDrag(DocksForeverStrikeMain)
expect(attr(DocksForeverStrike1, "spell1") == "Power Word: Shield" and not DocksForeverGuardMain:IsShown(),
	"dropped on a drawer, a spell goes in that one (and leaves the other)")

print("-- mount shelf")
expect(attr(DocksForeverMountMain, "item1") == "item:18796" and attr(DocksForeverMount1, "item1") == "item:1132", "one fixed mount, the other in the drawer")
click(DocksForeverMount1, "RightButton")
expect(attr(DocksForeverMountMain, "item1") == "item:1132" and db.mainMount == "i1132", "right click makes it the fixed mount")
shift = true
click(DocksForeverMount1, "RightButton")
shift = false
expect(db.hiddenMounts.i18796 and not DocksForeverMountToggle:IsShown(), "Shift + right click takes a mount out (nothing else: no arrow)")
expect(DocksForeverMountAdd == nil, "no + slot in the drawer")
cursor = 18796
DocksForeverMountMain._OnReceiveDrag(DocksForeverMountMain)
expect(not db.hiddenMounts.i18796 and attr(DocksForeverMountMain, "item1") == "item:18796", "dragged onto the shelf again, it is back")
cursorSpell = 458
DocksForeverMountMain._OnReceiveDrag(DocksForeverMountMain)
expect(cursorSpell == nil and ns.Core.myMountSpells()[1] == 458 and attr(DocksForeverMountMain, "spell1") == "Brown Horse",
	"a mount from the spellbook dropped on the fixed mount becomes the fixed mount")
cursorSpell = 459
ns.Dock.dropCursor()
local onShelf = false
for i = 1, 12 do if attr(_G["DocksForeverMount" .. i], "spell1") == "Gray Wolf" then onShelf = true end end
local onSpells = false
for _, k in ipairs({ "guard", "strike" }) do
	for _, id in ipairs(ns.Core.spellDrawer(k)) do if id == 459 then onSpells = true end end
end
expect(onShelf and not onSpells, "a mount spell dropped anywhere on the dock goes on the mount shelf, not a spell drawer")
SlashCmdList.DOCKSFOREVER("unhide")
expect(attr(DocksForeverMountMain, "spell1") == "Brown Horse", "/plus unhide keeps the shelf")

print("-- companion pets")
expect(DocksForeverCompanionMain:IsShown() and attr(DocksForeverCompanionMain, "item1") == "item:8490", "pets in the bags: a pet shelf, one on the dock")
expect(attr(DocksForeverCompanion1, "item1") == "item:8491" and DocksForeverCompanionToggle:IsShown(), "the other in its drawer")
local petAsMount = false
for i = 0, 12 do
	local v = attr(i == 0 and DocksForeverMountMain or _G["DocksForeverMount" .. i], "item1")
	if v == "item:8490" or v == "item:8491" then petAsMount = true end
end
expect(not petAsMount, "a pet is not a mount")
click(DocksForeverCompanion1, "RightButton")
expect(attr(DocksForeverCompanionMain, "item1") == "item:8491" and db.mainCompanion == "i8491", "right click makes it the fixed pet")
shift = true
click(DocksForeverCompanion1, "RightButton")
shift = false
expect(db.hiddenCompanions.i8490 and not DocksForeverCompanionToggle:IsShown(), "Shift + right click takes one out")
cursor = 8490
ns.Dock.dropCursor()
expect(not db.hiddenCompanions.i8490 and attr(DocksForeverCompanion1, "item1") == "item:8490", "dragged onto the dock again, it is back on the pet shelf")

print("-- learning")
expect(attr(DocksForeverFav1, "item1") == nil, "no frequent items before any use")
for i = 1, 3 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. i, 6615) end
expect(db.uses[5634] == 3, "three Free Action Potion casts counted")
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverFav1, "item1") == "item:5634", "it comes onto the dock after 3 uses")
for i = 1, 3 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-h" .. i, 17534) end
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverFav2, "item1") == nil and attr(DocksForeverHealMain, "item1") == "item:13446",
	"a healing potion stays in its drawer, not in frequent items")
for _ = 1, 5 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast", 12174) end
expect(db.uses[10309] == 5 and db.scrollUses["Scroll of Agility"] == 5, "scroll uses counted, per item and per kind")
for _ = 1, 6 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast", 12179) end
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverScrollMain, "item1") == "item:10310", "the dock's scroll becomes the most used kind (Strength)")
expect(attr(DocksForeverFav2, "item1") == nil, "a scroll stays on the shelf, not in frequent items")
for _ = 1, 4 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast", 25891) end
expect(db.uses[21180] == 4 and attr(DocksForeverFav2, "item1") == nil, "an equipped trinket is counted but is not a frequent item")
fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast", 6615)
expect(db.uses[5634] == 3, "someone else's cast is not counted")
for _ = 1, 3 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast", 18233) end
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverFoodMain, "item1") == "item:12218" and attr(DocksForeverFood1, "item1") == "item:13931",
	"the food on the dock stays put, however much another one is used (only Shift + drag changes it)")
expect(attr(DocksForeverFav2, "item1") == nil, "a buff food stays in its drawer, not in frequent items")

print("-- take off / add menu")
shift = true
click(DocksForeverFav1, "RightButton")
shift = false
expect(db.hidden[5634] == true and attr(DocksForeverFav1, "item1") == nil, "Shift + right click takes it off the dock")
DocksForeverDock._OnMouseUp(DocksForeverDock, "RightButton")
expect(DocksForeverAddMenu ~= nil and DocksForeverAddMenu:IsShown(), "right click on the dock opens the add menu")
expect(DocksForeverAddMenu.hint == nil, "no line of help under its buttons (it is in their tooltips): no empty strip")
expect(DocksForeverAddItem1.itemID == 5634, "the most used item not on the dock comes first")
local offered = {}
for i = 1, 24 do
	local b = _G["DocksForeverAddItem" .. i]
	if b and b:IsShown() then offered[b.itemID] = true end
end
expect(offered[8932] and not offered[10309] and not offered[13931] and not offered[8928] and not offered[14530] and not offered[18796]
	and not offered[13446] and not offered[15993] and not offered[8490],
	"it offers plain items, not scrolls, buff food, poisons, bandages, mounts, potions, explosives or pets")
click(DocksForeverAddItem1)
expect(db.pinned[1] == 5634 and not db.hidden[5634] and attr(DocksForeverFav1, "item1") == "item:5634"
	and not DocksForeverAddMenu:IsShown(), "a click pins it")
cursor = 6948
ns.Dock.dropCursor()
expect(cursor == nil and db.pinned[2] == 6948 and attr(DocksForeverFav2, "item1") == "item:6948", "dragging an item onto the dock still pins it")
click(DocksForeverFav1, "RightButton")
expect(DocksForeverAddMenu:IsShown(), "right click on a frequent item opens the add menu too")
ns.Dock.toggleAddMenu()

print("-- minimize, vertical, directions")
SlashCmdList.DOCKSFOREVER("mini")
expect(db.collapsed and not DocksForeverTrinketMain:IsShown() and not DocksForeverFav1:IsShown() and not DocksForeverStrikeMain:IsShown(),
	"minimized: only the toolbox stays")
expect(attr(DocksForeverFav1, "item1") == "item:5634", "the hidden buttons keep their items (key bindings)")
expect(DocksForeverSpellMain:IsShown() and DocksForeverSpellDrawer:IsShown() and DocksForeverHealMain:IsShown()
	and DocksForeverMountMain:IsShown(), "the default toolbox: the attack drawer (with its arrow), a healing potion, the mount")
expect(DocksForeverSpellMain._pt[4] < DocksForeverHealMain._pt[4] and DocksForeverHealMain._pt[4] < DocksForeverMountMain._pt[4]
	and DocksForeverHealMain._pt[4] == DocksForeverSpellMain._pt[4] + 40, "in that order, side by side")
expect(#DocksForeverHealMain.group.current > 0 and DocksForeverHealDrawer:IsShown(), "a toolbox slot keeps its drawer arrow")
ns.Dock.setMini("trinket", true)
expect(not ns.Dock.inMini("trinket") and #ns.Dock.miniKeys() == 3, "a 4th is refused")
ns.Dock.setMini("heal", false)
ns.Dock.setMini("trinket", true)
expect(DocksForeverTrinketMain:IsShown() and not DocksForeverHealMain:IsShown()
	and DocksForeverTrinketMain._pt[4] > DocksForeverMountMain._pt[4], "heal off, trinket on: it comes last (the order you tick)")
ns.Dock.setMini("spell", false)
ns.Dock.setMini("mount", false)
ns.Dock.setMini("trinket", false)
expect(DocksForeverIcon:IsShown(), "nothing ticked: the addon icon (it restores the dock)")
db.miniKeys = { "shot", "melee", "heal" }
local mk = ns.Dock.miniKeys()
expect(#mk == 2 and mk[1] == "spell" and mk[2] == "heal", "a saved toolbox with the old shot / melee: the attack drawer once")
db.miniKeys = nil
ns.Dock.relayout()
expect(DocksForeverSpellMain:IsShown() and DocksForeverHealMain:IsShown(), "the default again")
local lines = 0
for _, d in pairs(ns.Dock.dividers) do if d:IsShown() then lines = lines + 1 end end
expect(lines == 0, "minimized: no group lines left behind")
expect(not DocksForeverDock.heavy.brackets[1]._shown and DocksForeverDock.heavy.border._shown,
	"minimized: the frame without the corner brackets (they crowd one button)")
SlashCmdList.DOCKSFOREVER("mini")
expect(not db.collapsed and DocksForeverTrinketMain:IsShown() and DocksForeverDock.heavy.brackets[1]._shown, "/plus mini again restores the dock")
DocksForeverDock._center = { 90, 10 } -- bottom right of the screen
ns.Dock.relayout()
expect(DocksForeverScrollPop._pt[1] == "BOTTOMRIGHT", "at the bottom: the scroll list (right end of the dock) opens up and to the left")
expect(DocksForeverTrinketPop._pt[1] == "BOTTOMLEFT", "the trinket drawer (left end) opens up and to the right: both over the dock")
DocksForeverDock._center = { 10, 90 } -- top left
ns.Dock.relayout()
expect(DocksForeverScrollPop._pt[1] == "TOPRIGHT" and DocksForeverTrinketPop._pt[1] == "TOPLEFT",
	"at the top: they open down, still over the dock")
SlashCmdList.DOCKSFOREVER("dikey")
expect(db.vertical and DocksForeverScrollPop._pt[1] == "BOTTOMLEFT" and DocksForeverScrollPop._pt[3] == "BOTTOMRIGHT",
	"vertical on the left: popups open to the right; the last group's grows up along the dock")
expect(DocksForeverTrinketPop._pt[1] == "TOPLEFT" and DocksForeverTrinketPop._pt[3] == "TOPRIGHT", "the first group's grows down")
DocksForeverDock._center = { 90, 90 }
ns.Dock.relayout()
expect(DocksForeverScrollPop._pt[1] == "BOTTOMRIGHT" and DocksForeverScrollPop._pt[3] == "BOTTOMLEFT", "vertical on the right: to the left")
SlashCmdList.DOCKSFOREVER("yatay")
DocksForeverDock._center = nil
ns.Dock.relayout()
expect(not db.vertical, "/plus yatay: horizontal again")

print("-- group names")
local names = {}
for _, lab in ipairs(DocksForeverDock.labels) do if lab._shown and lab._text then names[lab._text] = lab end end
expect(names["Trinket"] and names["Trinket"]._pt[1] == "TOP", "group names in title case, centred over their group")
local fs = DocksForeverDock:CreateFontString()
expect(ns.Dock.fitText(fs, "Heal Pot", 42) == "Heal Pot" and fs._text == "Heal Pot", "a name that fits stays whole")
expect(ns.Dock.fitText(fs, "Pet Yemeği", 42) == "Pet Ye.." and fs._text == "Pet Ye..", "a wider one is cut with ..")
expect(ns.Dock.fitText(fs, "Water/Food", 36) == "Water..", "the cut never ends on a slash or a space")
expect(ns.Dock.fitText(fs, "Süs Peti", 24) == "S..", "nor in the middle of a letter (UTF-8)")

print("-- hidden auras and cooldowns (combat)")
local function scrollButton(id)
	for i = 1, 8 do
		local b = _G["DocksForeverScroll" .. i]
		if b and attr(b, "item1") == "item:" .. id then return b end
	end
end
secretAuras, secretsApi = true, true
fire("UNIT_AURA", "player")
expect(scrollButton(10309).buffEnd ~= nil, "auras hidden (C_Secrets): the buffs seen last stay")
secretsApi = false
fire("UNIT_AURA", "player")
expect(scrollButton(10309).buffEnd ~= nil and #errors == 0, "the game refuses the read: no error, the buffs stay")
secretCd = true
do
	local durObj, was = {}, ns.Core.spellCooldownDuration
	ns.Core.spellCooldownDuration = function() return durObj end
	fire("SPELL_UPDATE_COOLDOWN")
	fire("BAG_UPDATE_COOLDOWN")
	expect(#errors == 0, "hidden cooldowns: no error")
	local sb
	for _, f in ipairs(frames) do
		if f.shownEntry and f.shownEntry.spell and f.cd and f:IsShown() then sb = f break end
	end
	expect(sb and sb.cd._durObj == durObj,
		"a spell's cooldown hidden in combat: the game's duration object on its cooldown frame (it refuses hidden numbers)")
	ns.Core.spellCooldownDuration = was
end
secretAuras, secretCd = false, false
auras[1], auras[2] = nil, nil
fire("UNIT_AURA", "player")
expect(scrollButton(10309).buffEnd == nil, "readable again: the buff list is fresh")

print("-- combat")
click(DocksForeverTrinketDrawer)
combat = true
fire("PLAYER_REGEN_DISABLED")
runTimers()
expect(DocksForeverTrinketPop:IsShown(), "a drawer cannot close itself in combat (old client): it waits")
cursor = 9206
ns.Dock.dropCursor()
expect(db.pinned[3] == 9206, "a drop in combat is saved")
expect(attr(DocksForeverFav3, "item1") ~= "item:9206" and ns.Dock.isDirty(), "but the buttons wait for the end of combat")
click(DocksForeverTrinketMain, "RightButton")
expect(DocksForeverFlyout ~= nil and DocksForeverFlyout:IsShown() and DocksForeverFlyout._pt[2] == DocksForeverTrinketPop,
	"right click on the trinket on the dock opens the swap menu (next to the open drawer)")
ns.Core.equip(22954, 13)
expect(#equips == 0 and ns.Core.pending(13) == 22954, "no swap in combat: it waits")
combat = false
fire("PLAYER_REGEN_ENABLED")
expect(not DocksForeverTrinketPop:IsShown(), "after combat the drawer closes")
expect(equips[1] == "22954>13", "after combat Kiss of the Spider goes in slot 13")
expect(attr(DocksForeverFav3, "item1") == "item:9206" and not ns.Dock.isDirty(), "the waiting layout is applied after combat")
expect(ns.Core.pending(13) == nil, "nothing left waiting")
combat = true
click(DocksForeverFoodDrawer)
expect(not DocksForeverFoodPop:IsShown(), "without secure handlers (old client) a drawer does not open in combat")
combat = false

print("-- one menu at a time; no empty swap menu")
local onScreen
UIErrorsFrame = { AddMessage = function(_, m) onScreen = m end }
ns.Dock.toggleMenu()
expect(DocksForeverMenu:IsShown(), "the dock's menu opens")
ns.Dock.toggleFlyout(13)
expect(DocksForeverFlyout:IsShown() and not DocksForeverMenu:IsShown(), "the trinket swap menu closes the dock's menu: they open in the same place")
ns.Dock.toggleMenu()
expect(DocksForeverMenu:IsShown() and not DocksForeverFlyout:IsShown(), "and the other way round")
ns.Dock.toggleAddMenu()
expect(DocksForeverAddMenu:IsShown() and not DocksForeverMenu:IsShown(), "the add menu too")
ns.Dock.toggleAddMenu()
local realBagTrinkets = ns.Core.bagTrinkets
ns.Core.bagTrinkets = function() return {} end
ns.Dock.toggleFlyout(13)
expect(not DocksForeverFlyout:IsShown() and onScreen and onScreen:find("trinket"),
	"no other trinket in the bags: no empty menu, the game's message line says so")
ns.Core.bagTrinkets = realBagTrinkets
UIErrorsFrame = nil

print("-- water and pet food (hunter)")
expect(not DocksForeverWaterMain:IsShown() and not DocksForeverPetFoodMain:IsShown(), "a rogue has no water or pet food drawer")
playerClass = "HUNTER"
fire("BAG_UPDATE", 0)
runTimers()
expect(DocksForeverWaterMain:IsShown() and attr(DocksForeverWaterMain, "item1") == "item:8079"
	and attr(DocksForeverWater1, "item1") == "item:8766", "a hunter gets the water drawer, the best water on the dock")
expect(attr(DocksForeverWater2, "item1") == nil, "a mana potion is not water")
expect(DocksForeverManaMain:IsShown() and attr(DocksForeverManaMain, "item1") == "item:13444", "a hunter (mana): the mana potion drawer")
expect(DocksForeverPetFoodMain:IsShown() and attr(DocksForeverPetFoodMain, "type1") == "macro"
	and attr(DocksForeverPetFoodMain, "macrotext1") == "/cast Feed Pet\n/use item:8932", "pet food: a click casts Feed Pet on it")
local fed = {}
for i = 0, 12 do
	local t = attr(_G[i == 0 and "DocksForeverPetFoodMain" or ("DocksForeverPetFood" .. i)], "macrotext1")
	if t then fed[tonumber(t:match("item:(%d+)"))] = true end
end
expect(fed[8952] and not fed[13931] and not fed[8766], "plain food only: buff food stays in its drawer, water is not food")
petHappy = 2
ns.Dock.update()
expect(DocksForeverPetFoodMain.glowOn == true, "a pet that is not happy: the pet food glows")
click(DocksForeverPetFoodMain)
fire("UI_ERROR_MESSAGE", 51, "Your pet doesn't like that food.")
expect(db.petRefused.Wolf and db.petRefused.Wolf[8932] and attr(DocksForeverPetFoodMain, "macrotext1"):find("8952") ~= nil,
	"food the pet refuses leaves the drawer")
click(DocksForeverPetFoodMain)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-feed", 6991)
expect(db.lastPetFood == 8952, "the food it ate is remembered (first next time)")
mana = 30
ns.Dock.update()
expect(DocksForeverWaterMain.glowOn == true, "mana below half out of combat: the water glows")
mana = 100
playerClass = "ROGUE"
fire("BAG_UPDATE", 0)
runTimers()
expect(not DocksForeverWaterMain:IsShown(), "a rogue again: no water drawer")
SlashCmdList.DOCKSFOREVER("unhide")
expect(next(db.petRefused) == nil, "/plus unhide brings back the food a pet refused")

print("-- mage: conjured food with the water, Ctrl + click conjures")
ITEMS[8076] = { name = "Conjured Sweet Roll", q = 1, loc = "", spell = 1131, spellName = "Food", lvl = 45,
	tip = "Conjured Item Use: Restores 2148 health over 30 sec. Must remain seated while eating." }
SPELLS[10140], SPELLS[28612], SPELLS[10054], SPELLS[3552] = "Conjure Water", "Conjure Food", "Conjure Mana Ruby", "Conjure Mana Jade"
table.insert(bags[0], { id = 8076, n = 20 })
playerClass = "MAGE"
known[10138], known[10140], known[28612], known[3552], known[10054] = true, true, true, true, true
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverWaterMain, "item1") == "item:8079" and attr(DocksForeverWater2, "item1") == "item:8076",
	"conjured food sits in the water drawer, after the water")
expect(attr(DocksForeverWaterMain, "ctrl-type1") == "spell" and attr(DocksForeverWaterMain, "ctrl-spell1") == "Conjure Water"
	and attr(DocksForeverWater2, "ctrl-spell2") == "Conjure Food", "Ctrl + left click conjures water, Ctrl + right click food")
expect(attr(DocksForeverManaMain, "ctrl-spell1") == "Conjure Mana Ruby", "mana drawer: Ctrl + left click conjures the best gem")
expect(attr(DocksForeverFoodMain, "ctrl-type1") == nil, "other drawers: Ctrl + click is a plain click")
local roll
for _, e in ipairs(bags[0]) do if e.id == 8076 then roll = e; e.id = 0 end end
fire("BAG_UPDATE", 0)
runTimers()
local function waterSpell(name)
	for i = 1, 13 do
		local b = _G["DocksForeverWater" .. i]
		if b and attr(b, "type1") == "spell" and attr(b, "spell1") == name then return b end
	end
end
expect(attr(DocksForeverWaterMain, "item1") == "item:8079" and waterSpell("Conjure Food") and not waterSpell("Conjure Water"),
	"water but no conjured food in the bags: Conjure Food in the water drawer (a click makes it)")
roll.id = 8076
fire("BAG_UPDATE", 0)
runTimers()
expect(not waterSpell("Conjure Food"), "conjured food in the bags again: no Conjure Food in the drawer")
local kept = {}
for _, e in ipairs(bags[0]) do
	if e.id == 8766 or e.id == 8079 or e.id == 8076 then kept[#kept + 1] = { e = e, id = e.id }; e.id = 0 end
end
fire("BAG_UPDATE", 0)
runTimers()
expect(DocksForeverWaterMain:IsShown() and attr(DocksForeverWaterMain, "spell1") == "Conjure Water",
	"nothing to drink or eat: the slot is Conjure Water itself")
expect(waterSpell("Conjure Food") ~= nil, "and Conjure Food in its drawer")
expect(DocksForeverWaterMain.icon._alpha == 0.45, "a conjure spell for what is missing is faded")
for _, k in ipairs(kept) do k.e.id = k.id end
-- the mana drawer: the gem of the best Conjure Mana (Ruby) faded while missing, potions first; a gem goes on top
do
	local function manaSpell(name)
		if attr(DocksForeverManaMain, "spell1") == name then return DocksForeverManaMain end
		for i = 1, 13 do
			local b = _G["DocksForeverMana" .. i]
			if b and b:IsShown() and attr(b, "spell1") == name then return b end
		end
	end
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(attr(DocksForeverManaMain, "item1") == "item:13444" and manaSpell("Conjure Mana Ruby") ~= nil
		and manaSpell("Conjure Mana Ruby") ~= DocksForeverManaMain,
		"no gem: the mana potion on the dock, Conjure Mana Ruby in the drawer (a click makes it)")
	expect(manaSpell("Conjure Mana Ruby").icon._alpha == 0.45, "and faded")
	expect(DocksForeverManaMain.icon._alpha == 1, "the potion is not faded")
	ITEMS[8008] = { name = "Mana Ruby", q = 1, loc = "", spell = 10058, spellName = "Restore Mana", lvl = 58,
		tip = "Conjured Item\nUse: Restores 1000 to 1200 mana." }
	table.insert(bags[0], { id = 8008, n = 1 })
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(attr(DocksForeverManaMain, "item1") == "item:8008" and attr(DocksForeverMana1, "item1") == "item:13444",
		"the gem comes: on top, the potion after it")
	expect(manaSpell("Conjure Mana Ruby") == nil, "and no Conjure Mana Ruby any more")
	local potion
	for _, e in ipairs(bags[0]) do if e.id == 13444 then potion = e; e.id = 0 end end
	table.remove(bags[0]) -- the ruby is used
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(attr(DocksForeverManaMain, "spell1") == "Conjure Mana Ruby" and DocksForeverManaMain.icon._alpha == 0.45,
		"no potion and no gem: the slot is Conjure Mana Ruby, faded")
	potion.id = 13444
end
table.remove(bags[0])
playerClass = "ROGUE"
known[10138], known[10140], known[28612], known[3552], known[10054] = nil, nil, nil, nil, nil
fire("BAG_UPDATE", 0)
runTimers()

print("-- a warlock: its own spells, buffs and items")
do
	local realName = UnitName
	UnitName = function(u) if u == "player" then return "Lock" end end
	playerClass = "WARLOCK"
	SPELLS[687], SPELLS[706], SPELLS[11735], SPELLS[6229] = "Demon Skin", "Demon Armor", "Demon Armor", "Shadow Ward"
	SPELLS[686], SPELLS[1454] = "Shadow Bolt", "Life Tap"
	SPELLS[20757], SPELLS[17728], SPELLS[11730] = "Create Soulstone (Major)", "Create Spellstone (Major)", "Create Healthstone (Major)"
	SPELL_SUBTEXT[706], SPELL_SUBTEXT[11735] = "Rank 1", "Rank 5"
	SPELL_TIPS[686] = "Sends a shadowy bolt at the enemy, causing 13 to 18 Shadow damage."
	SPELL_TIPS[1454] = "Converts 20 health into 20 mana."
	for _, id in ipairs({ 687, 706, 6229, 686, 1454, 20757, 17728, 11730 }) do known[id] = true end
	ITEMS[6265] = { name = "Soul Shard", q = 1, loc = "" }
	ITEMS[16896] = { name = "Major Soulstone", q = 1, loc = "", spell = 20765, spellName = "Soulstone Resurrection",
		tip = "Use: Stores the friendly target's soul. If the target dies while his soul is stored, he will be able to resurrect." }
	table.insert(bags[0], { id = 6265, n = 12 })
	table.insert(bags[0], { id = 16896, n = 1 })
	-- the spellbook: General, then a class tab (Classic Era's API)
	local book = { 6603, 686, 1454, 706, 687 }
	GetNumSpellTabs = function() return 2 end
	GetSpellTabInfo = function(tab) if tab == 1 then return "General", nil, 0, 1 end return "Destruction", nil, 1, 4 end
	GetSpellBookItemInfo = function(i) if book[i] then return "SPELL", book[i] end end
	fire("SPELLS_CHANGED")
	fire("BAG_UPDATE", 0)
	runTimers()
	local guard, strike = ns.Core.spellDrawer("guard"), ns.Core.spellDrawer("strike")
	local function has(list, id) for _, x in ipairs(list) do if x == id then return true end end return false end
	expect(has(guard, 706) and has(guard, 6229) and not has(guard, 687),
		"its protection spells come by themselves: Demon Armor (not Demon Skin as well), Shadow Ward")
	expect(has(strike, 686) and not has(strike, 1454) and not has(strike, 6603) and not has(guard, 1454),
		"its damage spells from the spellbook into the offense drawer: Shadow Bolt; not Life Tap, not Attack")
	-- Demon Armor is not on: the protection slot shows it and glows (the missing buff bar off)
	db.showBuffs = false
	ns.Core.setSpellDrawer("guard", { 6229, 706 })
	ns.Dock.relayout()
	expect(attr(DocksForeverGuardMain, "spell1") == "Demon Armor" and DocksForeverGuardMain.glowOn == true
		and attr(DocksForeverGuard1, "spell1") == "Shadow Ward",
		"Demon Armor is not on you: the protection slot shows it, glowing")
	auras[1] = { name = "Demon Armor", id = 706, exp = clock + 1800 }
	fire("UNIT_AURA", "player")
	expect(attr(DocksForeverGuardMain, "spell1") == "Shadow Ward" and not DocksForeverGuardMain.glowOn,
		"cast it: the slot is Shadow Ward again (your first), no glow")
	auras[1] = nil
	combat = true
	fire("UNIT_AURA", "player")
	expect(attr(DocksForeverGuardMain, "spell1") == "Shadow Ward", "in combat: nothing changes on the dock")
	combat = false
	fire("PLAYER_REGEN_ENABLED")
	fire("UNIT_AURA", "player")
	expect(attr(DocksForeverGuardMain, "spell1") == "Demon Armor", "out of combat, still missing: on the slot again")
	-- the missing buff bar on: Demon Armor there, the protection slot as you set it
	db.showBuffs = true
	ns.Dock.relayout()
	expect(DocksForeverBuffBar:IsShown() and attr(DocksForeverBuff1, "type1") == "spell" and attr(DocksForeverBuff1, "spell1") == "Demon Armor"
		and attr(DocksForeverBuff1, "unit1") == "player" and not DocksForeverGuardMain.glowOn
		and attr(DocksForeverGuardMain, "spell1") == "Shadow Ward",
		"the buff bar: Demon Armor missing is on it (a click casts it); the protection slot does not glow")
	expect(tostring(DocksForeverBuff1.count._text) == "", "a buff of your own: no count on it")
	auras[1] = { name = "Demon Armor", id = 706, exp = clock + 1800 }
	fire("UNIT_AURA", "player")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown(), "cast: nothing missing, no bar")
	auras[1] = nil
	fire("UNIT_AURA", "player")
	runTimers()
	-- a new rank: the addon's Demon Armor goes up to it
	known[11735] = true
	fire("SPELLS_CHANGED")
	runTimers()
	expect(has(ns.Core.spellDrawer("guard"), 11735) and not has(ns.Core.spellDrawer("guard"), 706),
		"a new rank of Demon Armor: the drawer's goes up to it")
	-- taken out: it stays out
	shift = true
	click(attr(DocksForeverGuardMain, "spell1") == "Shadow Ward" and DocksForeverGuardMain or DocksForeverGuard1, "RightButton")
	shift = false
	fire("SPELLS_CHANGED")
	runTimers()
	expect(not has(ns.Core.spellDrawer("guard"), 6229), "Shadow Ward taken out (Shift + right click): it does not come back")
	db.autoSpells = false
	ns.Core.setSpellDrawer("strike", {})
	fire("SPELLS_CHANGED")
	runTimers()
	expect(#ns.Core.spellDrawer("strike") == 0, "the setting off: nothing comes by itself")
	db.autoSpells = true
	-- the class drawer: the Soulstone on the slot with the Soul Shards' count; the Spellstone's create spell; the shards
	expect(DocksForeverClassMain:IsShown() and attr(DocksForeverClassMain, "item1") == "item:16896",
		"a warlock's class drawer: the Soulstone on the dock")
	expect(tostring(DocksForeverClassMain.extra._text) == "12", "and the Soul Shards' count on it")
	expect(attr(DocksForeverClassMain, "ctrl-type1") == "spell" and attr(DocksForeverClassMain, "ctrl-spell1") == "Create Soulstone (Major)",
		"Ctrl + click on the Soulstone makes a new one")
	local spellstone, shard
	for i = 1, 13 do
		local b = _G["DocksForeverClass" .. i]
		if b and b:IsShown() and attr(b, "spell1") == "Create Spellstone (Major)" then spellstone = b end
		if b and b:IsShown() and b.itemID == 6265 then shard = b end
	end
	expect(spellstone and spellstone.icon._alpha == 0.45, "no Spellstone in the bags: Create Spellstone in the drawer, faded")
	expect(shard and attr(shard, "type1") == nil, "the Soul Shards in the drawer: their count only (a click does nothing)")
	local fav = false
	for i = 1, 12 do local b = _G["DocksForeverFav" .. i]; if b and b.itemID == 6265 then fav = true end end
	expect(not fav, "not among the frequent items")
	-- the heal drawer: Create Healthstone while no healthstone is in the bags
	expect(attr(DocksForeverHealMain, "ctrl-spell1") == "Create Healthstone (Major)" and attr(DocksForeverHeal1, "item1") == "item:19013",
		"the heal drawer: its healthstone, and Ctrl + click makes a new one")
	local hs
	for _, e in ipairs(bags[0]) do if e.id == 19013 then hs = e; e.id = 0 end end
	fire("BAG_UPDATE", 0)
	runTimers()
	local stone = attr(DocksForeverHealMain, "spell1") == "Create Healthstone (Major)"
	for i = 1, 13 do
		local b = _G["DocksForeverHeal" .. i]
		if b and b:IsShown() and attr(b, "spell1") == "Create Healthstone (Major)" then stone = true end
	end
	expect(stone and attr(DocksForeverHealMain, "ctrl-spell1") == "Create Healthstone (Major)",
		"no healthstone in the bags: Create Healthstone in the heal drawer (a click makes one)")
	hs.id = 19013
	for i = #bags[0], 1, -1 do
		if bags[0][i].id == 6265 or bags[0][i].id == 16896 then table.remove(bags[0], i) end
	end
	for _, id in ipairs({ 687, 706, 11735, 6229, 686, 1454, 20757, 17728, 11730 }) do known[id] = nil end
	GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = nil, nil, nil
	ns.Core.setSpellDrawer("guard", {})
	ns.Core.setSpellDrawer("strike", {})
	UnitName = realName
	playerClass = "ROGUE"
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(not DocksForeverClassMain:IsShown(), "a rogue with no class items in the bags: no class drawer")
end

print("-- missing buffs: a mage in a party (yours on the screen, theirs beside their party frames), then a paladin")
do
	-- the game's party frames
	for k = 1, 4 do
		local f = CreateFrame("Frame", "PartyMemberFrame" .. k, UIParent)
		f.unit = "party" .. k
		f:Show()
	end
	local function pb(k, i) return _G["DocksForeverPartyBuff" .. k .. "_" .. i] end
	playerClass = "MAGE"
	SPELLS[1459], SPELLS[10157], SPELLS[23028], SPELLS[7302] = "Arcane Intellect", "Arcane Intellect", "Arcane Brilliance", "Ice Armor"
	known[1459], known[10157], known[7302] = true, true, true
	ITEMS[17020] = { name = "Arcane Powder", q = 1, loc = "" }
	auras[1] = { name = "Ice Armor", id = 7302, exp = clock + 1800 }
	party.party1 = { name = "Ali", class = "PRIEST", auras = {} }
	party.party2 = { name = "Veli", class = "WARRIOR", auras = {} }
	party.party3 = { name = "Ayse", class = "DRUID", auras = {}, far = true }
	fire("GROUP_ROSTER_UPDATE")
	runTimers()
	expect(DocksForeverBuffBar:IsShown() and attr(DocksForeverBuff1, "spell1") == "Arcane Intellect"
		and attr(DocksForeverBuff1, "unit1") == "player" and tostring(DocksForeverBuff1.count._text) == ""
		and tostring(DocksForeverBuff1.who._text) == "" and not DocksForeverBuff2:IsShown(),
		"yours: Arcane Intellect on the screen, a click casts it on you (Ice Armor is on you: only it)")
	expect(DocksForeverBuffBar._w == 40 and DocksForeverBuffBar._h == 52, "no frame around it")
	expect(pb(1, 1):IsShown() and attr(pb(1, 1), "spell1") == "Arcane Intellect" and attr(pb(1, 1), "unit1") == "party1"
		and pb(1, 1)._pt[2] == PartyMemberFrame1 and pb(1, 1)._pt[1] == "LEFT" and pb(1, 1)._alpha == 1 and not pb(1, 2):IsShown(),
		"the priest's: beside his party frame, a click casts it on him")
	expect(not pb(2, 1):IsShown(), "not for the warrior")
	expect(pb(3, 1):IsShown() and pb(3, 1)._alpha == 0.45, "the druid's: out of reach, faded")
	auras[2] = { name = "Arcane Intellect", id = 10157, exp = clock + 1800 }
	fire("UNIT_AURA", "player")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown() and pb(1, 1):IsShown() and pb(3, 1):IsShown(),
		"you have it now: nothing on the screen, theirs stay beside their frames")
	party.party1.auras = { { name = "Arcane Intellect" } }
	fire("UNIT_AURA", "party1")
	runTimers()
	expect(not pb(1, 1):IsShown() and pb(3, 1):IsShown(), "the priest has it: his goes")
	-- a low level one: the rank that lands on him (by name the game casts the highest, which it refuses on him)
	party.party3.far = false
	SPELLS[1461], SPELL_SUBTEXT[1461], SPELL_SUBTEXT[10157] = "Arcane Intellect", "Rank 3", "Rank 5"
	known[1461] = true
	UnitLevel = function(u) if u == "party3" then return 20 end return 60 end
	ns.Dock.layoutBuffs()
	expect(attr(pb(3, 1), "spell1") == "Arcane Intellect(Rank 3)" and pb(3, 1)._alpha == 1,
		"the druid is level 20, within reach: Arcane Intellect rank 3 (learned at 28, lands up to 10 levels above him)")
	UnitLevel = function() return 60 end
	ns.Dock.layoutBuffs()
	expect(attr(pb(3, 1), "spell1") == "Arcane Intellect", "level 60: the highest, by name")
	UnitLevel, known[1461] = nil, nil
	-- 3 miss it, Arcane Brilliance known, Arcane Powder in the bags: the group version
	auras[2], party.party1.auras = nil, {}
	known[23028] = true
	table.insert(bags[0], { id = 17020, n = 20 })
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(attr(DocksForeverBuff1, "spell1") == "Arcane Brilliance" and attr(DocksForeverBuff1, "unit1") == "player"
		and tostring(DocksForeverBuff1.who._text) == "Grup" and attr(pb(1, 1), "spell1") == "Arcane Brilliance",
		"3 miss it and Arcane Powder is in the bags: Arcane Brilliance (\"Grup\" under yours), theirs too")
	party.party1.auras = { { name = "Arcane Brilliance" } }
	fire("UNIT_AURA", "party1")
	runTimers()
	expect(attr(DocksForeverBuff1, "spell1") == "Arcane Intellect" and not pb(1, 1):IsShown()
		and attr(pb(3, 1), "spell1") == "Arcane Intellect", "Arcane Brilliance counts as Arcane Intellect; 2 left: the single one")
	party.party3.dead = true
	fire("UNIT_AURA", "party3")
	runTimers()
	expect(not pb(3, 1):IsShown(), "a dead one: nothing beside his frame")
	party.party3.dead = nil
	-- in combat it stays as it was; yours dims once its buff is on you
	combat = true
	auras[2] = { name = "Arcane Intellect", id = 10157, exp = clock + 1800 }
	fire("UNIT_AURA", "player")
	runTimers()
	expect(DocksForeverBuffBar:IsShown() and attr(DocksForeverBuff1, "spell1") == "Arcane Intellect" and DocksForeverBuff1._alpha == 0.35,
		"in combat: it stays where it is, dimmed (Arcane Intellect is on you now)")
	combat = false
	fire("PLAYER_REGEN_ENABLED")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown() and pb(3, 1):IsShown(), "combat over: laid out again (yours gone, the druid's there)")
	-- Shift + right click: no longer tracked
	shift = true
	click(pb(3, 1), "RightButton")
	shift = false
	expect(db.buff_intellect == false and not pb(3, 1):IsShown(), "Shift + right click: Arcane Intellect is no longer tracked")
	db.buff_intellect = true
	-- your party not tracked: only yours
	db.buffParty = false
	ns.Dock.relayout()
	expect(not pb(3, 1):IsShown() and not DocksForeverBuffBar:IsShown(), "your party not tracked (Settings): nothing beside their frames")
	db.buffParty = true
	ns.Dock.relayout()
	expect(pb(3, 1):IsShown(), "tracked again")
	-- Ice Barrier: missing, among yours; on, not; as a fight starts among them, dimmed while on you
	SPELLS[11426], known[11426] = "Ice Barrier", true
	ns.Dock.layoutBuffs()
	expect(attr(DocksForeverBuff1, "spell1") == "Ice Barrier", "Ice Barrier not on you: among yours")
	party.party3.auras = { { name = "Arcane Intellect" } }
	auras[3] = { name = "Ice Barrier", id = 11426, exp = clock + 60 }
	ns.Dock.layoutBuffs()
	expect(not DocksForeverBuffBar:IsShown() and not pb(3, 1):IsShown(), "Ice Barrier on you, everyone has Arcane Intellect: nothing")
	fire("PLAYER_REGEN_DISABLED")
	combat = true
	expect(DocksForeverBuffBar:IsShown() and attr(DocksForeverBuff1, "spell1") == "Ice Barrier" and DocksForeverBuff1._alpha == 0.35,
		"a fight starts: Ice Barrier on the screen (to cast it again), dimmed while it is on you")
	auras[3] = nil
	fire("UNIT_AURA", "player")
	expect(DocksForeverBuff1._alpha == 1, "it breaks (Classic Era reads auras in a fight): bright")
	secretAuras, secretsApi = true, true
	fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 11426)
	fire("UNIT_AURA", "player")
	expect(DocksForeverBuff1._alpha == 1 and not next(errors), "WoW Forever hides auras in a fight: Ice Barrier stays bright, no error")
	secretAuras, secretsApi = false, false
	combat = false
	auras[3] = { name = "Ice Barrier", id = 11426, exp = clock + 60 }
	fire("PLAYER_REGEN_ENABLED")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown(), "the fight is over, Ice Barrier on you: nothing")
	known[11426], auras[3], party.party3.auras = nil, nil, {}
	-- a paladin: each class its blessing
	playerClass = "PALADIN"
	SPELLS[19740], SPELLS[19742], SPELLS[20217] = "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings"
	known[19740], known[19742] = true, true
	party.party3 = nil
	fire("GROUP_ROSTER_UPDATE")
	runTimers()
	expect(attr(DocksForeverBuff1, "spell1") == "Blessing of Wisdom" and attr(DocksForeverBuff1, "unit1") == "player"
		and not DocksForeverBuff2:IsShown() and attr(pb(1, 1), "spell1") == "Blessing of Wisdom"
		and attr(pb(2, 1), "spell1") == "Blessing of Might" and attr(pb(2, 1), "unit1") == "party2" and not pb(3, 1):IsShown(),
		"a paladin: Wisdom for you and the priest, Might for the warrior")
	known[20217] = true
	ns.Dock.layoutBuffs()
	expect(attr(DocksForeverBuff1, "spell1") == "Blessing of Kings" and attr(pb(1, 1), "spell1") == "Blessing of Kings"
		and attr(pb(2, 1), "spell1") == "Blessing of Kings", "Kings known: Kings for everyone")
	db.bless_WARRIOR = "salvation"
	ns.Dock.layoutBuffs()
	expect(attr(pb(2, 1), "spell1") == "Blessing of Kings", "Salvation set for warriors but not known (WoW Forever has none): as if not set")
	db.bless_WARRIOR = "might"
	ns.Dock.layoutBuffs()
	expect(attr(pb(2, 1), "spell1") == "Blessing of Might", "the warrior set to Might in the settings: Might for him")
	party.party2.auras = { { name = "Greater Blessing of Might" } }
	SPELLS[25782] = "Greater Blessing of Might"
	fire("UNIT_AURA", "party2")
	runTimers()
	expect(not pb(2, 1):IsShown(), "a greater blessing counts")
	auras[3] = { name = "Blessing of Might", id = 19740, exp = clock + 3600 }
	fire("UNIT_AURA", "player")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown() and attr(pb(1, 1), "spell1") == "Blessing of Kings",
		"Might of yours on you (Kings would be yours): it stays, nothing on the screen; Kings for the priest")
	-- standing: top to bottom
	party.party1.auras, auras[3] = {}, nil
	party.party2.auras = {}
	SPELLS[465], known[465] = "Devotion Aura", true
	db.buffVertical = true
	ns.Dock.relayout()
	local pt = DocksForeverBuff2._pt
	expect(attr(DocksForeverBuff2, "spell1") == "Devotion Aura" and pt[4] == 2 and pt[5] == -(2 + 36 + 12 + 4)
		and DocksForeverBuffBar._w == 40, "standing: the second (an aura) under the first")
	db.buffVertical, known[465] = false, nil
	-- no party frames shown (another addon's): nothing beside them
	PartyMemberFrame1:Hide()
	ns.Dock.layoutBuffs()
	expect(not pb(1, 1):IsShown(), "the priest's party frame hidden: nothing beside it")
	PartyMemberFrame1:Show()
	-- a druid on WoW Forever: Omen of Clarity is passive there, never offered
	playerClass = "DRUID"
	SPELLS[16864], known[16864] = "Omen of Clarity", true
	for k in pairs(party) do party[k] = nil end
	C_Spell = C_Spell or {}
	local passive = C_Spell.IsSpellPassive
	C_Spell.IsSpellPassive = function(id) return id == 16864 end
	fire("GROUP_ROSTER_UPDATE")
	runTimers()
	expect(not DocksForeverBuffBar:IsShown(), "a druid on WoW Forever: Omen of Clarity is passive, not on the bar")
	C_Spell.IsSpellPassive = passive
	ns.Dock.layoutBuffs()
	expect(attr(DocksForeverBuff1, "spell1") == "Omen of Clarity", "on Classic Era it is cast: on the bar")
	known[16864] = nil
	-- a shaman on WoW Forever (no GetWeaponEnchantInfo, C_Item's): Rockbiter Weapon missing on the main hand
	playerClass = "SHAMAN"
	SPELLS[8017], known[8017] = "Rockbiter Weapon", true
	local gwe, cItem, mh = GetWeaponEnchantInfo, C_Item, equipped[16]
	GetWeaponEnchantInfo, C_Item = nil, { GetWeaponEnchantInfo = gwe }
	equipped[16], mainHandEnchant = 1201, nil
	ns.Dock.layoutBuffs()
	expect(attr(DocksForeverBuff1, "spell1") == "Rockbiter Weapon", "a shaman's weapon without an imbue: Rockbiter Weapon on the bar")
	mainHandEnchant = 1200000
	ns.Dock.layoutBuffs()
	expect(not DocksForeverBuffBar:IsShown(), "imbued: no bar")
	mainHandEnchant, equipped[16] = nil, nil
	ns.Dock.layoutBuffs()
	expect(not DocksForeverBuffBar:IsShown(), "no weapon in the main hand: nothing to imbue")
	GetWeaponEnchantInfo, C_Item, equipped[16], known[8017] = gwe, cItem, mh, nil
	-- a warrior: Battle Shout (ticked) only with the rage for it
	playerClass = "WARRIOR"
	SPELLS[6673], known[6673], db.buff_shout = "Battle Shout", true, true
	mana = 5
	ns.Dock.layoutBuffs()
	expect(not DocksForeverBuffBar:IsShown(), "Battle Shout with 5 rage: not offered")
	mana = 20
	ns.Dock.layoutBuffs()
	expect(attr(DocksForeverBuff1, "spell1") == "Battle Shout", "with 20 rage: offered")
	known[6673], db.buff_shout = nil, nil
	-- back to the rogue alone
	db.bless_WARRIOR = nil
	for _, id in ipairs({ 1459, 10157, 23028, 7302, 19740, 19742, 20217 }) do known[id] = nil end
	for k in pairs(party) do party[k] = nil end
	auras[1], auras[2] = nil, nil
	for i = #bags[0], 1, -1 do if bags[0][i].id == 17020 then table.remove(bags[0], i) end end
	playerClass = "ROGUE"
	fire("GROUP_ROSTER_UPDATE")
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(not DocksForeverBuffBar:IsShown(), "a rogue: no buffs, no bar")
end
expect(attr(DocksForeverFav1, "item1") ~= nil and not DocksForeverWaterMain:IsShown(), "a rogue again")

print("-- moving: Alt + drag, Edit Mode")
local cover = DocksForeverMover
expect(DocksForeverHandle == nil and cover ~= nil, "no handle (no - + or gear buttons)")
expect(not cover:IsShown(), "Alt up: nothing on the dock for moving")
local function setAlt(down)
	alt = down
	fire("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end
setAlt(true)
expect(cover:IsShown() and not cover.tint._shown, "Alt down: an unseen cover over the dock takes the mouse")
cover._OnDragStart(cover)
expect(DocksForeverDock._moving, "Alt + drag moves the dock")
setAlt(false)
expect(cover:IsShown(), "letting go of Alt mid-drag keeps the drag")
cover._OnDragStop(cover)
expect(not DocksForeverDock._moving and ns.Dock.posOf(1) ~= nil, "dropped: the place is saved")
expect(not cover:IsShown(), "after the drag, Alt up: the cover goes")
setAlt(true)
click(cover, "RightButton")
expect(DocksForeverMenu ~= nil and DocksForeverMenu:IsShown(), "Alt + right click opens the menu")
click(cover, "RightButton")
expect(not DocksForeverMenu:IsShown(), "and closes it")
cover._OnUpdate(cover)
expect(cover:IsShown(), "Alt still down: the cover stays")
alt = false -- the key-up never came (Alt + Tab)
cover._OnUpdate(cover)
expect(not cover:IsShown(), "Alt up without an event: the cover goes on its own")
setAlt(true)
SlashCmdList.DOCKSFOREVER("lock")
cover._OnDragStart(cover)
expect(db.locked and not DocksForeverDock._moving, "locked: Alt + drag does not move it")
expect(cover:IsShown(), "locked: the cover still opens the menu")
SlashCmdList.DOCKSFOREVER("lock")
expect(not db.locked, "/plus lock again unlocks it")
cover._OnDragStart(cover)
combat = true
fire("PLAYER_REGEN_DISABLED")
expect(not DocksForeverDock._moving and not cover:IsShown(), "combat starts: the drag stops, the cover goes")
setAlt(true)
expect(not cover:IsShown(), "in combat Alt does nothing")
setAlt(false)
combat = false
fire("PLAYER_REGEN_ENABLED")
EditModeManagerFrame:Show()
expect(not cover:IsShown() and ns.LibEditMode:IsInEditMode() and ns.LibEditMode.frameSelections[DocksForeverDock],
	"Edit Mode: no cover, the game's own box is over the dock (LibEditMode)")
setAlt(true)
expect(not cover:IsShown(), "Edit Mode: not with Alt either")
setAlt(false)
EditModeManagerFrame:Hide()
-- without the library (a client where it does not work): the cover does it
DocksForeverDock.lem = nil
EventRegistry:TriggerEvent("EditMode.Enter")
expect(cover:IsShown() and cover.tint._shown and cover.name._shown, "no LibEditMode: in Edit Mode the cover shows, tinted, with the name")
cover._OnDragStart(cover)
expect(DocksForeverDock._moving, "Edit Mode: drag without Alt")
EventRegistry:TriggerEvent("EditMode.Exit")
expect(not DocksForeverDock._moving and not cover:IsShown(), "Edit Mode closed: the drag ends, the cover goes")
DocksForeverDock.lem = true
print("-- each character its own settings")
do
	expect(DocksForeverDB.chars and DocksForeverDB.chars[ns.Core.charKey()] == db and rawget(db, "lang") == nil,
		"the settings are this character's (DocksForeverDB.chars), the language is the account's")
	-- the settings from before (one set for everyone): the first character to log in keeps them
	local root = { theme = "navy", rows = 2, lang = "en", spellDrawers = { ["Mage-R"] = { guard = { 10 } }, ["Lock-R"] = { strike = { 20 } } },
		places = { ["Lock-R"] = { pos = { "TOP", "TOP", 0, 0 } } } }
	local mage = ns.Core.profile(root, "Mage-R")
	expect(mage.theme == "navy" and mage.rows == 2 and mage.lang == "en" and root.lang == "en" and rawget(mage, "lang") == nil,
		"the first character keeps the old settings; the language stays the account's")
	local lock = ns.Core.profile(root, "Lock-R")
	expect(lock.theme == nil and lock.rows == nil and lock.lang == "en", "another character: the defaults (and the account's language)")
	expect(lock.spellDrawers["Lock-R"].strike[1] == 20 and lock.places["Lock-R"].pos[1] == "TOP"
		and mage.spellDrawers["Lock-R"] == nil and mage.spellDrawers["Mage-R"].guard[1] == 10,
		"but what was already its own comes with it: its spells in the drawers, its bars' places")
	lock.theme, lock.lang = "bar", "tr"
	expect(mage.theme == "navy" and mage.lang == "tr", "a setting changed on one character stays its own; the language is everyone's")
	expect(ns.Core.profile(root, "Mage-R") == mage or ns.Core.profile(root, "Mage-R").theme == "navy", "logging in again: the same settings")
end

print("-- each character keeps its own places")
do
	local mine, me = ns.Dock.posOf(1), ns.Core.charKey()
	expect(type(mine) == "table" and db.pos == nil and db.places[me].pos == mine, "the place is saved for this character only")
	local realName = UnitName
	UnitName = function(u) if u == "player" then return "Mage" end end
	local other = ns.Core.charKey()
	ns.Dock.place()
	expect(other ~= me and ns.Dock.posOf(1) == nil and DocksForeverDock._pt[1] == "BOTTOM",
		"another character: its dock in its own place (the first one), not where the first character moved it")
	ns.Dock.setPos(1, { "CENTER", "CENTER", 10, 20 })
	ns.Dock.place()
	expect(DocksForeverDock._pt[1] == "CENTER" and DocksForeverDock._pt[4] == 10, "it moves its dock: its own place")
	SlashCmdList.DOCKSFOREVER("reset")
	expect(ns.Dock.posOf(1) == nil and DocksForeverDock._pt[1] == "BOTTOM", "/docks reset puts back its own dock")
	UnitName = realName
	ns.Dock.place()
	expect(ns.Dock.posOf(1) == mine and DocksForeverDock._pt[1] == mine[1] and DocksForeverDock._pt[4] == mine[3],
		"back on the first character: its dock where it left it")
	db.pos, db.questPos = { "TOP", "TOP", 0, -50 }, { "LEFT", "LEFT", 5, 0 }
	UnitName = function(u) if u == "player" then return "Priest" end end
	local p, q = ns.Dock.posOf(1), ns.Dock.posOf("quest")
	expect(p and p[1] == "TOP" and p[4] == -50 and p ~= db.pos and q and q[1] == "LEFT",
		"a character seen first after the update starts where the bars were before (a copy of the shared place)")
	db.places[ns.Core.charKey()] = nil
	UnitName = realName
	db.pos, db.questPos, db.places[other] = nil, nil, nil
end
ns.Dock.setPos(1, nil)
ns.Dock.place()

print("-- the game's Edit Mode (LibEditMode): the bars move and size there, a place for each layout")
do
	local lem, D, Q = ns.LibEditMode, DocksForeverDock, DocksForeverQuestBar
	local me = ns.Core.charKey()
	local sel = lem.frameSelections[D]
	expect(sel and sel.parent == D and D.lem and Q.lem and lem.frameSelections[Q], "the dock and the quest bar are in the game's Edit Mode")
	expect(sel.system:GetSystemName() == "Docks Forever" and lem.frameSelections[Q].system:GetSystemName() == "Docks Forever · Görev",
		"each with its name")
	db.scale = 0.5
	ns.Dock.relayout()
	expect(D._scale == 0.5 and D._pt[1] == "BOTTOM" and D._pt[5] == 340,
		"a smaller dock: its first place still 170 px over the bottom of the screen (offsets in UIParent's units)")
	expect(D.lemDefault.point == "BOTTOM" and D.lemDefault.y == 340, "Edit Mode's Reset Position: the same place, in the dock's own units")
	-- the game loads its layouts after login: Modern in use
	editLayouts = { activeLayout = 1, layouts = { { layoutName = "Raid" } } }
	EventRegistry:TriggerEvent("EDIT_MODE_LAYOUTS_UPDATED", C_EditMode.GetLayouts())
	expect(ns.Dock.layoutName() == "Modern", "the layout in use: Modern")
	local wasQuest = Q:IsShown()
	EditModeManagerFrame:Show()
	expect(Q:IsShown(), "in Edit Mode the quest bar shows, with no quest item too, to be moved")
	-- the dock's box dragged: the game's code anchors it to the nearest corner, in the dock's own units
	D.GetLeft, D.GetRight = function() return 200 end, function() return 300 end
	D.GetBottom, D.GetTop = function() return 40 end, function() return 100 end
	UIParent.GetSize = function() return 1000, 800 end
	sel._OnDragStart(sel)
	sel._OnDragStop(sel)
	local P = db.places[me]
	local p = P.layouts and P.layouts.Modern and P.layouts.Modern.pos
	expect(p and p[1] == "BOTTOMLEFT" and p[3] == 100 and p[4] == 20 and P.pos == nil,
		"dropped: saved for this character and layout, in UIParent's units")
	local size = lem.frameSettings[D][1]
	expect(size.kind == lem.SettingType.Slider and size.minValue == 50 and size.maxValue == 100 and size.valueStep == 5
		and size.get("Modern") == 50 and size.formatter(85) == "%85", "Size in the dock's Edit Mode box: 50% to 100%, steps of 5")
	expect(lem.frameButtons[D] and lem.frameButtons[D][1].text == "Docks Forever ayarlari", "and a button to the addon's settings")
	size.set("Modern", 80)
	expect(D._scale == 0.8 and D._pt[1] == "BOTTOMLEFT" and math.abs(D._pt[4] - 125) < 1e-9 and math.abs(D._pt[5] - 25) < 1e-9,
		"a new size: the dock bigger, on the same spot of the screen")
	expect(math.abs(D.lemDefault.y - 170 / 0.8) < 1e-9, "its first place too")
	expect(Q._scale == 1 and ns.Dock.scale("quest") == 1, "the quest bar keeps its own size")
	lem.frameSettings[Q][1].set("Modern", 60)
	expect(Q._scale == 0.6 and db.questScale == 0.6 and D._scale == 0.8, "the quest bar's box sizes the quest bar only")
	expect(lem.frameSettings[Q][1].get("Modern") == 60 and size.get("Modern") == 80, "each box shows its own bar's size")
	combat = true
	expect(size.disabled(), "in combat the size is greyed out")
	size.set("Modern", 60)
	expect(D._scale == 0.8, "and does not change")
	combat = false
	-- snapping, as the game's own frames do: the screen's edges and middle, the grid, other boxes (a corner first)
	do
		local selQ = lem.frameSelections[Q]
		local function box(f, l, r, b, t)
			f.GetLeft, f.GetRight = function() return l end, function() return r end
			f.GetBottom, f.GetTop = function() return b end, function() return t end
		end
		local function snap() return ns.Dock.snapFind(D) end
		box(selQ, 600, 700, 300, 344)
		expect(selQ:IsVisible(), "the quest bar's box shows in Edit Mode: a box to snap to")
		box(sel, 445, 553, 300, 340) -- its middle 1 px left of the screen's
		local dx, dy, lines = snap()
		expect(dx == 1 and dy == 0 and #lines == 1 and lines[1].x == 500, "near the screen's middle: lines up with it")
		box(sel, 445, 553, 381, 421)
		dx, dy, lines = snap()
		expect(dx == 1 and dy == -1 and lines[1].x == 500 and lines[2].y == 400, "near its middle both ways: both")
		box(sel, 300, 595, 305, 345) -- 5 px left of the quest bar, its top 1 px over the quest bar's
		dx, dy, lines = snap()
		expect(dx == 5 and dy == -1 and lines[1].x == 600 and lines[2].y == 344,
			"beside another bar, a corner near its corner: corner to corner (side by side, the tops lined up)")
		box(sel, 300, 595, 280, 330)
		dx, dy, lines = snap()
		expect(dx == 5 and dy == 0 and #lines == 1 and lines[1].x == 600, "beside it, no corner near: edge to edge")
		box(sel, 100, 300, 500, 540)
		expect(snap() == nil, "nothing within 8 px: it stays where it is dropped")
		-- the game's own frames in Edit Mode, and its grid
		local bags = CreateFrame("Frame")
		bags.Selection = CreateFrame("Frame")
		bags.Selection:Show()
		box(bags.Selection, 600, 700, 400, 440)
		EditModeMagnetismManager = { magneticFrames = { [bags] = true } }
		box(sel, 300, 595, 360, 420)
		dx, dy, lines = snap()
		expect(dx == 5 and dy == 0 and lines[1].x == 600, "a frame of the game's (its Edit Mode box): edge to edge")
		EditModeMagnetismManager.magneticGridLines = { vertical = { 597 }, horizontal = {} }
		dx, dy, lines = snap()
		expect(dx == 2 and lines[1].x == 597, "a nearer line of the game's grid wins")
		EditModeMagnetismManager = nil
		-- dragged: the red line; dropped: the snapped spot is the one saved
		local gl, gr, gb, gt = D.GetLeft, D.GetRight, D.GetBottom, D.GetTop
		D.GetLeft, D.GetBottom = function(self) return self._pt[4] end, function(self) return self._pt[5] end
		D.GetRight, D.GetTop = function(self) return self._pt[4] + 100 end, function(self) return self._pt[5] + 60 end
		box(sel, 445, 553, 300, 340)
		D:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 125, 25) -- 100, 20 in UIParent's units (0.8)
		sel._OnDragStart(sel)
		local F = ns.Dock.snapLines
		expect(F and F:IsShown() and F._strata == "DIALOG" and F.x:IsShown() and not F.y:IsShown() and F.x._pt[4] == 500,
			"dragged near the screen's middle: the game's red line there")
		sel._OnDragStop(sel)
		local p = db.places[me].layouts.Modern.pos
		expect(not F:IsShown() and p[1] == "BOTTOMLEFT" and math.abs(p[3] - 101) < 1e-9 and math.abs(p[4] - 20) < 1e-9,
			"dropped: 1 px over, lined up, and saved there")
		-- Edit Mode's Snap option off: no line, no snap
		EditModeManagerFrame.snapEnabled = false
		D:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 125, 25)
		sel._OnDragStart(sel)
		expect(not F:IsShown(), "Snap off in Edit Mode: no line")
		sel._OnDragStop(sel)
		p = db.places[me].layouts.Modern.pos
		expect(math.abs(p[3] - 100) < 1e-9, "and it stays where it is dropped")
		EditModeManagerFrame.snapEnabled = true
		D.GetLeft, D.GetRight, D.GetBottom, D.GetTop = gl, gr, gb, gt
		sel.GetLeft, sel.GetRight, sel.GetBottom, sel.GetTop = nil, nil, nil, nil
		selQ.GetLeft, selQ.GetRight, selQ.GetBottom, selQ.GetTop = nil, nil, nil, nil
	end
	sel.isSelected = true -- clicked in Edit Mode: the library leaves it unmovable when Edit Mode closes
	EditModeManagerFrame:Hide()
	expect(Q:IsShown() == wasQuest, "Edit Mode closed: the quest bar as before")
	setAlt(true)
	cover._OnDragStart(cover)
	expect(D._moving, "after Edit Mode (the dock clicked there), Alt + drag still moves it")
	cover._OnDragStop(cover)
	setAlt(false)
	expect(P.layouts.Modern.pos[1] == "CENTER" and P.pos == nil, "Alt + drag saves it for the layout in use too")
	-- another layout: the dock where it is outside the layouts (here its first place)
	editLayouts.activeLayout = 2
	EventRegistry:TriggerEvent("EDIT_MODE_LAYOUTS_UPDATED", C_EditMode.GetLayouts())
	expect(ns.Dock.layoutName() == "Raid" and D._pt[1] == "BOTTOM", "another layout in use: the dock at its place there")
	editLayouts.activeLayout = 1
	EventRegistry:TriggerEvent("EDIT_MODE_LAYOUTS_UPDATED", C_EditMode.GetLayouts())
	expect(D._pt[1] == "CENTER", "back on Modern: where you put it there")
	-- a layout made from Modern starts with its places; renamed it keeps them; deleted they go
	EditModeManagerFrame:ShowNewLayoutDialog({ layoutName = "Modern" })
	editLayouts.layouts[2] = { layoutName = "Healing" }
	EventRegistry:TriggerEvent("EditMode.SavedLayouts")
	local h = P.layouts.Healing
	expect(h and h.pos and h.pos[1] == "CENTER" and h.pos ~= P.layouts.Modern.pos, "a new layout from Modern: a copy of its places")
	editLayouts.layouts[2] = { layoutName = "Heal" }
	EventRegistry:TriggerEvent("EditMode.SavedLayouts")
	expect(P.layouts.Heal == h and P.layouts.Healing == nil, "renamed: its places go with it")
	table.remove(editLayouts.layouts, 2)
	EventRegistry:TriggerEvent("EditMode.SavedLayouts")
	expect(P.layouts.Heal == nil and P.layouts.Modern, "deleted: its places go")
	-- places saved before 0.2.7 (in the bars' own units): turned into UIParent's once, at the size in use
	db.placeUnits, db.places[me] = nil, { pos = { "TOP", "TOP", 10, -20 } }
	ns.Dock.convertPlaces()
	local c = db.places[me].pos
	expect(db.placeUnits == 2 and math.abs(c[3] - 8) < 1e-9 and math.abs(c[4] + 16) < 1e-9, "an old place: turned into UIParent's units")
	ns.Dock.convertPlaces()
	expect(math.abs(c[3] - 8) < 1e-9, "only once")
	db.places[me] = P
	SlashCmdList.DOCKSFOREVER("reset")
	expect(db.places[me].layouts == nil and D._pt[1] == "BOTTOM", "/docks reset: the first place again, in every layout")
	D.GetLeft, D.GetRight, D.GetBottom, D.GetTop, UIParent.GetSize = nil, nil, nil, nil, nil
	db.scale, db.questScale = 1, 1
	ns.Dock.relayout()
	lem.activeLayout, editLayouts = nil, { layouts = {} } -- the next scenarios: no layout known
	expect(D._scale == 1 and D._pt[5] == 170, "back to the first size")
end

print("-- rows: 1 to 4 lines of buttons")
local oneW, oneH = DocksForeverDock._w, DocksForeverDock._h
expect(db.rows == 1 and DocksForeverTrinketMain.line == 0 and DocksForeverScrollMain.line == 0, "one row by default")
SlashCmdList.DOCKSFOREVER("satir 2")
expect(db.rows == 2 and DocksForeverTrinketMain.line == 0, "/plus satir 2: two rows")
expect(DocksForeverDock._w < oneW * 0.7 and DocksForeverDock._h > oneH, "two rows: a much shorter, taller dock")
-- the buttons on the dock, in reading order (top row left to right, then the next row)
local function onDock()
	local out = {}
	for _, f in ipairs(frames) do
		if f._shown and f.line and f._pt and f._pt[2] == DocksForeverDock then out[#out + 1] = f end
	end
	table.sort(out, function(a, b)
		if a._pt[5] ~= b._pt[5] then return a._pt[5] > b._pt[5] end -- y offsets go down (negative)
		return a._pt[4] < b._pt[4]
	end)
	return out
end
local function inGrid()
	local list = onDock()
	for _, f in ipairs(list) do
		if (f._pt[4] - 8) % 40 ~= 0 or (-f._pt[5] - 8) % 40 ~= 0 then return false end
	end
	return #list > 8
end
local function fullFirst()
	local seenOther, full, other = false, 0, 0
	for _, f in ipairs(onDock()) do
		local g = f.group
		if f.kind == "main" and g and g.cornerOn and (g.count or 0) > 0 then
			if seenOther then return false end
			full = full + 1
		else
			seenOther, other = true, other + 1
		end
	end
	return full > 2 and other > 2
end
expect(inGrid(), "two rows: every button on an even grid, in line with the other row's")
expect(fullFirst(), "the slots whose drawer holds something come first: the top row")
ns.Dock.setRows(4)
local upper, lower
for _, f in ipairs(onDock()) do
	if f.kind == "main" and f.group and f.group.cornerOn and (f.group.count or 0) > 0 then
		if f.line == 0 and not upper then upper = f end
		if f.line == 1 and not lower then lower = f end
	end
end
expect(upper and lower and lower.group.pop._pt[5] - upper.group.pop._pt[5] == 40,
	"four rows: a drawer from the second row opens past the top row too")
ns.Dock.setRows(2)
ns.Dock.setRows()
expect(db.rows == 3, "the menu's button steps to 3 rows")
ns.Dock.setRows(9)
expect(db.rows == 4, "at most 4 rows")
local fourW = DocksForeverDock._w
expect(fourW < oneW / 2.5, "four rows: a quarter-ish of the length")
ns.Dock.setCollapsed(true)
expect(DocksForeverDock._h <= oneH and DocksForeverDock._w < 140 and DocksForeverSpellMain.line == 0 and DocksForeverMountMain.line == 0,
	"minimized with 4 rows: still its toolbox in one row")
ns.Dock.setCollapsed(false)
ns.Dock.setVertical(true)
expect(DocksForeverDock._w > 150 and DocksForeverDock._w < 200, "vertical, 4: four columns side by side")
expect(inGrid() and fullFirst(), "vertical, 4: an even grid, the full drawers in the top rows")
ns.Dock.setVertical(false)
ns.Dock.setRows(1)
expect(DocksForeverDock._w == oneW and DocksForeverScrollMain.line == 0, "back to one row: as before")

print("-- Shift + drag: order")
local function dragOnto(from, to, withShift)
	shift = withShift ~= false
	from._OnDragStart(from)
	to._over = true
	from._OnDragStop(from)
	to._over = nil
	shift = false
end
local first, third = attr(DocksForeverFav1, "item1"), attr(DocksForeverFav3, "item1")
dragOnto(DocksForeverFav1, DocksForeverFav3, false)
expect(attr(DocksForeverFav1, "item1") == first, "a drag without Shift does not move it")
dragOnto(DocksForeverFav1, DocksForeverFav3)
expect(attr(DocksForeverFav1, "item1") == third and attr(DocksForeverFav3, "item1") == first,
	"Shift + drag a frequent item onto another: they swap")
expect(db.pinned[1] == 9206 and db.pinned[3] == 5634, "and the order is saved")
local wasMain, wasFirst = attr(DocksForeverMountMain, "spell1"), attr(DocksForeverMount1, "spell1") or attr(DocksForeverMount1, "item1")
dragOnto(DocksForeverMount1, DocksForeverMountMain)
expect((attr(DocksForeverMountMain, "spell1") or attr(DocksForeverMountMain, "item1")) == wasFirst
	and attr(DocksForeverMount1, "spell1") == wasMain, "Shift + drag a mount onto the fixed one: it becomes the fixed mount")
expect(db.mountOrder[1] == db.mainMount, "the mount order is saved")
local mount2 = attr(DocksForeverMount2, "spell1") or attr(DocksForeverMount2, "item1")
dragOnto(DocksForeverMount2, DocksForeverMount1)
expect((attr(DocksForeverMount1, "spell1") or attr(DocksForeverMount1, "item1")) == mount2, "mounts in the drawer swap too")
fire("BAG_UPDATE", 0)
runTimers()
expect((attr(DocksForeverMount1, "spell1") or attr(DocksForeverMount1, "item1")) == mount2, "and stay in that order")
dragOnto(DocksForeverSpell2, DocksForeverSpellMain)
expect(attr(DocksForeverSpellMain, "spell1") == "Throw" and attr(DocksForeverSpell2, "spell1") == "Attack" and db.rangedFirst == true,
	"Shift + drag the ranged attack onto the melee one: it comes first")
combat = true
dragOnto(DocksForeverSpell2, DocksForeverSpellMain)
combat = false
expect(attr(DocksForeverSpellMain, "spell1") == "Throw", "not in combat")
click(DocksForeverSpell2, "RightButton")
expect(attr(DocksForeverSpellMain, "spell1") == "Attack" and db.rangedFirst == false, "right click in the attack drawer: it goes on the dock")
click(DocksForeverSpell2, "RightButton")
expect(attr(DocksForeverSpellMain, "spell1") == "Throw" and db.rangedFirst == true, "and back")
dragOnto(DocksForeverStrike1, DocksForeverStrikeMain)
expect(attr(DocksForeverStrikeMain, "spell1") == "Power Word: Shield" and attr(DocksForeverStrike1, "spell1") == "Sinister Strike",
	"spells in a drawer swap too")
local foodMain, food1 = attr(DocksForeverFoodMain, "item1"), attr(DocksForeverFood1, "item1")
dragOnto(DocksForeverFood1, DocksForeverFoodMain)
expect(attr(DocksForeverFoodMain, "item1") == food1 and attr(DocksForeverFood1, "item1") == foodMain,
	"Shift + drag a food from the drawer onto the one on the dock: it goes on the dock")
fire("BAG_UPDATE", 0)
runTimers()
expect(attr(DocksForeverFoodMain, "item1") == food1, "and stays there (the order is saved)")
dragOnto(DocksForeverTrinket14, DocksForeverTrinketMain)
expect(attr(DocksForeverTrinketMain, "item1") == "14" and db.mainTrinket == 14, "trinkets too: the other one goes on the dock")
dragOnto(DocksForeverTrinket13, DocksForeverTrinketMain)
expect(attr(DocksForeverTrinketMain, "item1") == "13", "and back")
local scroll1, scroll2 = attr(DocksForeverScroll1, "item1"), attr(DocksForeverScroll2, "item1")
dragOnto(DocksForeverScroll2, DocksForeverScroll1)
expect(attr(DocksForeverScroll1, "item1") == scroll2 and attr(DocksForeverScroll2, "item1") == scroll1, "scrolls in the list swap")
dragOnto(DocksForeverScroll2, DocksForeverScrollMain)
expect(attr(DocksForeverScrollMain, "item1") == scroll1 and db.mainScroll ~= nil, "a scroll dropped on the dock's scroll stays on the dock")

print("-- Esc")
click(DocksForeverFoodDrawer)
local inList = false
for _, n in ipairs(UISpecialFrames) do if n == "DocksForeverEsc" then inList = true end end
expect(DocksForeverFoodPop:IsShown() and DocksForeverEsc:IsShown() and inList, "an open drawer is in the game's Esc list")
DocksForeverEsc:Hide() -- what the game does on Esc
expect(not DocksForeverFoodPop:IsShown(), "Esc closes it")
click(DocksForeverScrollToggle)
DocksForeverEsc:Hide()
expect(not DocksForeverScrollPop:IsShown() and db.scrollsOpen == false, "the scroll list too")

print("-- item text that comes late")
ITEMS[13935].lateUntil = clock + 1
table.insert(bags[0], { id = 13935, n = 5 })
table.insert(bags[0], { id = 13810, n = 5 })
local function inFood(id)
	if attr(DocksForeverFoodMain, "item1") == "item:" .. id then return true end
	for i = 1, 12 do if attr(_G["DocksForeverFood" .. i], "item1") == "item:" .. id then return true end end
	return false
end
fire("BAG_UPDATE", 0)
runTimers(1)
expect(not inFood(13935), "its text not there yet: not in the food drawer")
expect(inFood(13810), "food that also increases a stat is buff food")
clock = clock + 3
runTimers()
expect(inFood(13935), "the bags are read again: the buff food comes when its text does")

print("-- food drawer: no recipes, the best buff food for your class first")
do
	local function takeOut(id)
		for i = #bags[0], 1, -1 do if bags[0][i].id == id then table.remove(bags[0], i) end end
	end
	takeOut(13935); takeOut(13810)
	local WELL = "Use: Restores 1933 health over 27 sec. If you spend at least 10 seconds eating you will become well fed and "
	ITEMS[13928] = { name = "Grilled Squid", q = 1, loc = "", spell = 18230, spellName = "Food", tip = WELL .. "gain 10 Agility for 10 min." }
	ITEMS[20452] = { name = "Smoked Desert Dumplings", q = 1, loc = "", spell = 24800, spellName = "Food", tip = WELL .. "gain 20 Strength for 15 min." }
	ITEMS[18254] = { name = "Runn Tum Tuber Surprise", q = 1, loc = "", spell = 22731, spellName = "Food",
		tip = "Use: Restores 1933 health over 27 sec. Also increases your Intellect by 10 for 10 min." }
	ITEMS[90010] = { name = "Spiced Arcane Stew", q = 1, loc = "", spell = 90011, spellName = "Food",
		tip = WELL .. "increase damage done by magical spells and effects by up to 12 for 15 min." }
	-- recipes: their text holds the food's, "well fed" too
	ITEMS[90001] = { name = "Recipe: Smoked Desert Dumplings", q = 1, loc = "", spell = 24801, spellName = "Smoked Desert Dumplings", class = 9,
		tip = "Requires Cooking (285)\nUse: Teaches you how to cook Smoked Desert Dumplings.\n\nSmoked Desert Dumplings\n" .. WELL .. "gain 20 Strength for 15 min." }
	ITEMS[90002] = { name = "Recipe: Grilled Squid", q = 1, loc = "", spell = 18231, spellName = "Grilled Squid",
		tip = "Use: Teaches you how to cook Grilled Squid.\n\nGrilled Squid\n" .. WELL .. "gain 10 Agility for 10 min." }
	ITEMS[90003] = { name = "Recipe: Nightfin Soup", q = 1, loc = "", spell = 18232, spellName = "Nightfin Soup", class = 9,
		tip = WELL .. "gain 8 Mana every 5 seconds for 10 min." }
	for _, id in ipairs({ 13928, 20452, 18254, 90010, 90001, 90002, 90003 }) do table.insert(bags[0], { id = id, n = 2 }) end
	-- WoW Forever: only C_Item.GetItemInfoInstant, no global
	local instant = GetItemInfoInstant
	C_Item, GetItemInfoInstant = { GetItemInfoInstant = instant }, nil
	local function relayout(class)
		playerClass = class
		fire("BAG_UPDATE", 0)
		runTimers()
		return attr(DocksForeverFoodMain, "item1"), attr(DocksForeverFood1, "item1")
	end
	relayout("ROGUE")
	expect(not inFood(90001) and not inFood(90003), "a recipe (its class, read with C_Item.GetItemInfoInstant) is not buff food")
	expect(not inFood(90002), "nor one whose class is not known (Use: Teaches you)")
	expect(not inFood(8932) and not inFood(8952), "plain food is not in the food drawer")
	local main, second = relayout("ROGUE")
	expect(main == "item:13928" and second == "item:20452", "a rogue: Agility first, then Strength")
	main, second = relayout("HUNTER")
	expect(main == "item:13928" and second == "item:18254", "a hunter: Agility first, then Intellect")
	main, second = relayout("WARRIOR")
	expect(main == "item:20452" and second == "item:13928", "a warrior: Strength first, then Agility")
	main, second = relayout("MAGE")
	expect(main == "item:90010" and second == "item:18254", "a mage: spell damage first, then Intellect")
	main = relayout("ROGUE")
	expect(main == "item:13928", "each class keeps its own order (the settings are shared by every character)")
	C_Item, GetItemInfoInstant = nil, instant
	for _, id in ipairs({ 13928, 20452, 18254, 90010, 90001, 90002, 90003 }) do takeOut(id) end
	fire("BAG_UPDATE", 0)
	runTimers()
end

print("-- quest item bar")
-- the quest log (WoW Forever's): the focused quest (C_SuperTrack) picks what the bar holds
local focus = 0
local QUESTS = {
	[201] = { idx = 1, title = "Seaforium Charges", text = "Place the Seaforium Booster on the cannon, then catch its soul in the Soul Gem.",
		obj = "Destroy the cannon" },
	[202] = { idx = 2, title = "Soul Catcher", text = "Bring me souls.", obj = "Souls captured: 0/3", special = "|cffffffff|Hitem:3912::::::::60:::::|h[Soul Gem]|h|r" },
	[203] = { idx = 3, title = "Wolf Pelts", text = "Bring me 8 pelts.", obj = "Wolf Pelt: 0/8" },
}
local function questAt(i) for id, q in pairs(QUESTS) do if q.idx == i then return q, id end end end
C_SuperTrack = { GetSuperTrackedQuestID = function() return focus end }
C_QuestLog = {
	GetLogIndexForQuestID = function(id) return QUESTS[id] and QUESTS[id].idx end,
	GetTitleForQuestID = function(id) return QUESTS[id] and QUESTS[id].title end,
}
GetQuestLogQuestText = function(i) local q = questAt(i) if q then return q.text, q.obj end end
GetQuestLogSpecialItemInfo = function(i) local q = questAt(i) if q then return q.special end end
local function focusOn(id)
	focus = id
	fire("SUPER_TRACKING_CHANGED")
	runTimers()
end
ITEMS[5862] = { name = "Seaforium Booster", q = 1, loc = "", spell = 6476, spellName = "Seaforium Booster", class = 12,
	tip = "Quest Item Use: Place the booster on the cannon." }
ITEMS[1307] = { name = "Gold Pickup Schedule", q = 1, loc = "", class = 12, tip = "This Item Begins a Quest" }
ITEMS[1931] = { name = "Huge Gnoll Claw", q = 1, loc = "", class = 12, tip = "Quest Item" }
ITEMS[3912] = { name = "Soul Gem", q = 1, loc = "", spell = 3651, spellName = "Capture Soul", class = 12,
	tip = "Quest Item Use: Captures the soul of a slain creature." }
ITEMS[226000] = { name = "Craftsman's Writ: Dusky Bracers", q = 1, loc = "", class = 12,
	tip = "This Item Begins a Quest \"A pending crafting order. Acquire the requested items and deliver them to the customer for a reward.\"" }
table.insert(bags[0], { id = 1307, n = 1 })
table.insert(bags[0], { id = 1931, n = 8 })
table.insert(bags[0], { id = 226000, n = 1 })
fire("BAG_UPDATE", 0)
runTimers()
local bar = DocksForeverQuestBar
expect(bar and not bar:IsShown(), "only quest items to hand in or that begin a quest: no quest bar at all")
table.insert(bags[0], { id = 5862, n = 2 })
table.insert(bags[0], { id = 3912, n = 1 })
fire("BAG_UPDATE", 0)
runTimers()
expect(not bar:IsShown(), "quest items, but no quest focused: no quest bar (it takes no room)")
focusOn(202)
expect(bar:IsShown() and attr(DocksForeverQuest1, "item1") == "item:3912" and not DocksForeverQuest2:IsShown(),
	"a quest focused: its item only (the one the game gives it, as its quest tracker does)")
focusOn(203)
expect(not bar:IsShown(), "a quest with nothing to use: no quest bar")
focusOn(201)
expect(bar and bar:IsShown() and bar._strata == "MEDIUM" and bar._level == 520 and DocksForeverQuestMain == nil,
	"quest items: a bar of their own, away from the dock (not a drawer on it)")
local questOn = {}
for i = 1, 12 do
	local b = _G["DocksForeverQuest" .. i]
	local v = attr(b, "item1")
	if v and b:IsShown() then questOn[v] = b end
end
expect(questOn["item:5862"] and questOn["item:3912"], "the quest items you click to use, side by side, one click each")
expect(not questOn["item:1307"], "not an item that begins a quest")
expect(not questOn["item:1931"], "a quest item with nothing to use (a gnoll claw to hand in) is not")
expect(not questOn["item:226000"], "nor a Craftsman's Writ (a crafting order: it begins a quest, but there is nothing to use it on)")
expect(ns.Core.inDrawer(5862) and not ns.Core.inDrawer(1931), "not offered as a frequent item")
expect(bar._w == 8 * 2 + 2 * 40 - 4, "as wide as its two buttons")
local wasLocked = db.locked
db.locked = false
alt = true
fire("MODIFIER_STATE_CHANGED", "LALT", 1)
expect(DocksForeverQuestMover:IsShown() and DocksForeverMover:IsShown(), "Alt down: a cover over the quest bar too")
DocksForeverQuestMover._OnDragStart(DocksForeverQuestMover)
expect(bar._moving and not DocksForeverDock._moving, "Alt + drag moves the quest bar, not the dock")
DocksForeverQuestMover._OnDragStop(DocksForeverQuestMover)
alt = false
fire("MODIFIER_STATE_CHANGED", "LALT", 0)
expect(not bar._moving and ns.Dock.posOf("quest") ~= nil and db.questPos == nil and not DocksForeverQuestMover:IsShown(),
	"dropped: its own place is saved (for this character)")
EditModeManagerFrame:Show()
expect(not DocksForeverQuestMover:IsShown() and ns.LibEditMode.frameSelections[bar] and bar:IsShown(),
	"in Edit Mode the game's box moves it, like the dock")
EditModeManagerFrame:Hide()
db.locked = wasLocked
local q1, q2 = attr(DocksForeverQuest1, "item1"), attr(DocksForeverQuest2, "item1")
dragOnto(DocksForeverQuest2, DocksForeverQuest1)
expect(attr(DocksForeverQuest1, "item1") == q2 and attr(DocksForeverQuest2, "item1") == q1, "Shift + drag: they swap places")
db.showQuest = false
ns.Dock.relayout()
expect(not bar:IsShown(), "Settings: the quest bar off")
db.showQuest = true
SlashCmdList.DOCKSFOREVER("reset")
expect(ns.Dock.posOf("quest") == nil, "/plus reset puts it back too")
-- WoW Forever Classic quests (e.g. Dark Heart / Horn of Hatetalon): no GetQuestLogSpecialItemInfo,
-- item name absent from objective text, and GetQuestLogQuestText reads C_QuestLog.GetSelectedQuest()!
do
	QUESTS[3062] = { idx = 4, title = "Dark Heart", text = "Blow the Horn of Hatetalon at the ruins.", obj = "0/1 Edana's Dark Heart" }
	ITEMS[9530] = { name = "Horn of Hatetalon", q = 1, loc = "", spell = 12345, spellName = "Summon Edana Hatetalon", class = 12,
		tip = "Quest Item Use: Summons Edana Hatetalon." }
	table.insert(bags[0], { id = 9530, n = 1 })
	fire("BAG_UPDATE", 0)
	runTimers()

	-- 1. Without Questie: GetQuestLogQuestText ignores idx and returns only C_QuestLog.GetSelectedQuest()'s text!
	local origTextFn = GetQuestLogQuestText
	local selQuest = 203
	C_QuestLog.GetSelectedQuest = function() return selQuest end
	C_QuestLog.SetSelectedQuest = function(qid) selQuest = qid end
	GetQuestLogQuestText = function()
		local q = QUESTS[selQuest]
		if q then return q.text, q.obj end
	end
	focusOn(3062)
	expect(bar:IsShown() and attr(DocksForeverQuest1, "item1") == "item:9530" and selQuest == 203,
		"WoW Forever without Questie: reads focused quest text safely and restores prior Quest Log selection")

	-- 2. With Questie DB (even if quest text is translated / empty): sourceItemId finds Horn of Hatetalon (9530), skips non-usable drops!
	QUESTS[3062].text = "Harabelerde boynuzu cal." -- translated text without English item name
	_G.QuestieLoader = {
		ImportModule = function(_, name)
			if name == "QuestieDB" then
				return {
					QueryQuestSingle = function(qid, field)
						if qid == 3062 and field == "sourceItemId" then return 9530 end
						if qid == 3062 and field == "requiredSourceItems" then return { 1931 } end -- non-usable claw must be skipped!
					end,
				}
			end
		end,
	}
	focusOn(203)
	focusOn(3062)
	expect(bar:IsShown() and attr(DocksForeverQuest1, "item1") == "item:9530" and not DocksForeverQuest2:IsShown(),
		"With Questie DB: focused Dark Heart shows Horn of Hatetalon via sourceItemId and skips passive drops")

	-- 3. Questie TrackerFocus fallback when C_SuperTrack is 0
	_G.Questie = { db = { char = { TrackerFocus = 3062 } } }
	focusOn(0)
	expect(bar:IsShown() and attr(DocksForeverQuest1, "item1") == "item:9530",
		"Questie TrackerFocus alone still surfaces the focused quest's usable item on the quest bar")
	_G.Questie = nil
	_G.QuestieLoader = nil
	C_QuestLog.GetSelectedQuest = nil
	C_QuestLog.SetSelectedQuest = nil
	GetQuestLogQuestText = origTextFn
	QUESTS[3062] = nil
	for i = #bags[0], 1, -1 do
		if bags[0][i].id == 9530 then table.remove(bags[0], i) end
	end
	fire("BAG_UPDATE", 0)
	runTimers()
end
-- Classic Era: no focus there, the quest selected in the quest log picks
C_SuperTrack, C_QuestLog = nil, nil
local selected = 2
GetQuestLogSelection = function() return selected end
GetQuestLogTitle = function(i)
	local q, id = questAt(i)
	if q then return q.title, 60, nil, false, false, false, nil, id end
end
fire("QUEST_LOG_UPDATE")
runTimers()
expect(bar:IsShown() and attr(DocksForeverQuest1, "item1") == "item:3912" and not DocksForeverQuest2:IsShown(),
	"Classic Era: the quest selected in the quest log")
selected = 0
fire("QUEST_LOG_UPDATE")
runTimers()
expect(not bar:IsShown(), "none selected: no quest bar")
selected = 1
fire("QUEST_LOG_UPDATE")
runTimers()
GetQuestLogSelection, GetQuestLogTitle, GetQuestLogQuestText, GetQuestLogSpecialItemInfo = nil, nil, nil, nil
for i = #bags[0], 1, -1 do
	local id = bags[0][i].id
	if id == 5862 or id == 3912 or id == 1307 or id == 1931 or id == 226000 then table.remove(bags[0], i) end
end
fire("BAG_UPDATE", 0)
runTimers()
expect(not bar:IsShown(), "the quest took them: the bar goes")

print("-- Well Fed warning")
do
	local warned = {}
	RaidWarningFrame = {}
	RaidNotice_AddMessage = function(_, m) warned[#warned + 1] = m end
	db.fedWarn, db.fedWarnBefore, db.fedRepeat = true, 1, 5
	ns.Core.pin(13931)
	ns.Dock.relayout()
	local favSoup
	for i = 1, 12 do
		local b = _G["DocksForeverFav" .. i]
		if b and b:IsShown() and attr(b, "item1") == "item:13931" then favSoup = b end
	end
	auras[1] = { name = "Well Fed", id = 19709, exp = clock + 300 }
	fire("UNIT_AURA", "player")
	expect(favSoup and favSoup.buffEnd ~= nil, "buff food on the frequent items shelf: Well Fed's time on it too")
	ns.Core.unpin(13931)
	ns.Dock.relayout()
	auras[1] = { name = "Well Fed", id = 19709, exp = clock + 300 }
	fire("UNIT_AURA", "player")
	ns.Dock.checkFed()
	expect(#warned == 0 and ns.Dock.buffReport()[#ns.Dock.buffReport()]:find("5:00", 1, true),
		"Well Fed for 5 more minutes: no warning")
	clock = clock + 250
	ns.Dock.checkFed()
	ns.Dock.checkFed()
	expect(#warned == 1 and warned[1]:find("1 dk", 1, true), "a minute before it ends: a warning in the middle of the screen, once")
	clock = clock + 60
	auras[1] = nil
	fire("UNIT_AURA", "player")
	ns.Dock.checkFed()
	expect(#warned == 2 and warned[2]:find("bitti", 1, true) and warned[2]:find("Ye: ", 1, true),
		"it ends: a warning, naming the buff food to eat")
	local first, second = warned[2]:match("^([^\n]+)\n([^\n]+)$")
	expect(first == "Yemek buff'in bitti!" and second and second:find("^Ye: "), "in two short lines: what happened, then what to eat")
	clock = clock + 200
	ns.Dock.checkFed()
	expect(#warned == 2, "missing: no reminder before 5 minutes")
	clock = clock + 120
	ns.Dock.checkFed()
	expect(#warned == 3 and warned[3]:find("yok", 1, true), "5 minutes without it, buff food in the bags: a reminder")
	combat = true
	clock = clock + 600
	ns.Dock.checkFed()
	combat = false
	expect(#warned == 3, "no reminder in combat (you cannot eat then)")
	db.fedRepeat = 0
	clock = clock + 600
	ns.Dock.checkFed()
	expect(#warned == 3, "reminders off (0): none")
	db.fedWarn = false
	auras[1] = { name = "Well Fed", id = 19709, exp = clock + 30 }
	fire("UNIT_AURA", "player")
	ns.Dock.checkFed()
	auras[1] = nil
	fire("UNIT_AURA", "player")
	clock = clock + 60
	ns.Dock.checkFed()
	expect(#warned == 3, "the warning off: nothing")
	db.fedWarn, db.fedRepeat = true, 5

	print("-- sleeping bag warning")
	local itemCooldown = ns.Core.itemCooldown
	local w0 = #warned
	db.restWarn, db.restRepeat = true, 5
	-- a character with no sleeping bag: nothing about it, not even when the buff ends
	auras[1] = { name = "Well-Rested", id = 429959, exp = clock + 100 }
	fire("UNIT_AURA", "player")
	ns.Dock.checkRested()
	clock = clock + 200
	auras[1] = nil
	fire("UNIT_AURA", "player")
	ns.Dock.checkRested()
	clock = clock + 900
	ns.Dock.checkRested()
	local said = false
	for _, l in ipairs(ns.Dock.buffReport()) do if l:find("Uyku tulumu", 1, true) then said = true end end
	expect(#warned == w0 and not said, "no sleeping bag in the bags: no sleeping bag warning, no line for it in /docks buff")
	table.insert(bags[0], { id = 211527, n = 1 })
	ns.Core.itemCooldown = function() return clock - 10, 3600, 1 end -- (just slept on it)
	auras[1] = { name = "Well-Rested", id = 429959, exp = clock + 600 }
	fire("UNIT_AURA", "player")
	ns.Dock.checkRested()
	expect(#warned == w0 and ns.Dock.buffReport()[#ns.Dock.buffReport()]:find("10m", 1, true),
		"Well-Rested for 10 more minutes: no warning (/docks buff shows its time)")
	clock = clock + 420
	ns.Dock.checkRested()
	ns.Dock.checkRested()
	expect(#warned == w0 + 1 and warned[#warned]:find("^Uyku tulumu buff'in 3 dk"),
		"3 minutes before the sleeping bag's buff ends: a warning in the middle of the screen, once")
	clock = clock + 200
	auras[1] = nil
	fire("UNIT_AURA", "player")
	ns.Dock.checkRested()
	expect(#warned == w0 + 2 and warned[#warned]:find("^Uyku tulumu buff'in bitti!\nKullan: "),
		"it ends: a warning naming the bag on a second line")
	clock = clock + 300
	ns.Dock.checkRested()
	expect(#warned == w0 + 2, "missing, the bag still on its cooldown: no reminder")
	ns.Core.itemCooldown = nil
	clock = clock + 600
	ns.Dock.checkRested()
	expect(#warned == w0 + 3 and warned[#warned]:find("^Uyku tulumu buff'in yok!\nKullan: "),
		"missing, the bag in the bags and ready: a reminder naming it on a second line")
	ns.Dock.checkRested()
	expect(#warned == w0 + 3, "not again before 5 minutes")
	ns.Core.itemCooldown = itemCooldown
	UnitLevel, GetMaxPlayerLevel = function() return 60 end, function() return 60 end
	clock = clock + 300
	ns.Dock.checkRested()
	expect(#warned == w0 + 3, "at the top level: no reminder (the buff only gives experience)")
	UnitLevel, GetMaxPlayerLevel = nil, nil
	combat = true
	clock = clock + 300
	ns.Dock.checkRested()
	combat = false
	expect(#warned == w0 + 3, "no reminder in combat")
	db.restWarn = false
	auras[1] = { name = "Well-Rested", id = 429959, exp = clock + 100 }
	fire("UNIT_AURA", "player")
	ns.Dock.checkRested()
	auras[1] = nil
	fire("UNIT_AURA", "player")
	clock = clock + 600
	ns.Dock.checkRested()
	expect(#warned == w0 + 3, "the setting off: nothing")
	db.restWarn = true
	for i = #bags[0], 1, -1 do if bags[0][i].id == 211527 then table.remove(bags[0], i) end end
	RaidNotice_AddMessage, RaidWarningFrame = nil, nil
end

print("-- settings and commands")
SlashCmdList.DOCKSFOREVER("lock")
expect(db.locked == true, "/plus lock locks the dock")
-- the game's action bar buttons: 45 px (WoW Forever's)
ActionButton1 = CreateFrame("CheckButton", "ActionButton1")
ActionButton1.GetWidth = function() return 45 end
ActionButton1.GetEffectiveScale = function() return 1 end
UIParent.GetEffectiveScale = function() return 1 end
SlashCmdList.DOCKSFOREVER("scale 90")
expect(math.abs(db.scale - 0.9 * 45 / 36) < 1e-9 and DocksForeverDock._scale == db.scale and ns.Dock.sizeName() == "Boyut: %90",
	"/docks boyut 90: 90% of the action bar's buttons")
SlashCmdList.DOCKSFOREVER("scale 130")
expect(math.abs(db.scale - 45 / 36) < 1e-9, "never bigger than them: 100%")
db.scale = 2
ns.Dock.relayout()
expect(DocksForeverDock._scale == 45 / 36, "a size saved bigger (before) shows as big as them")
ns.Dock.setSize(0.3)
expect(ns.Dock.sizeShare() == 0.5, "50% at the least")
db.scale = 1
ns.Dock.relayout()
ActionButton1 = nil
UIParent.GetEffectiveScale = nil
SlashCmdList.DOCKSFOREVER("top")
SlashCmdList.DOCKSFOREVER("")
expect(DocksForeverOptions ~= nil and DocksForeverOptions:IsShown(), "/plus opens the settings window")
ns.Dock.toggleAddMenu()
expect(DocksForeverAddMenu:IsShown() and not DocksForeverOptions:IsShown(), "the add menu closes the settings window: not one over the other")
ns.Dock.toggleOptions()
expect(DocksForeverOptions:IsShown() and not DocksForeverAddMenu:IsShown(), "and the settings window closes the dock's menus")
local autoCb
for _, cb in ipairs(DocksForeverOptions.checks) do if cb.key == "autoLearn" then autoCb = cb end end
db.showFavs = false
DocksForeverOptions.refreshChecks()
expect(autoCb and autoCb.sub == "showFavs" and autoCb._disabled, "\"add my most used\" sits under the frequent items shelf: greyed out while it is off")
db.showFavs = true
DocksForeverOptions.refreshChecks()
expect(not autoCb._disabled, "and on again with it")
do
	local questCb, lines = nil, {}
	for _, cb in ipairs(DocksForeverOptions.checks) do if cb.key == "showQuest" then questCb = cb end end
	local add = GameTooltip.AddLine
	GameTooltip.AddLine = function(self, s) lines[#lines + 1] = s end
	questCb._OnEnter(questCb)
	GameTooltip.AddLine = add
	expect(lines[1] and lines[1]:find("Focus", 1, true) and lines[1]:find("harita", 1, true),
		"the quest item bar's box says how to pick a quest: Focus in the quest list, or on the map")
	questCb._OnLeave(questCb)
end
expect(DocksForeverOptions.fedBefore._text:find("1 dk", 1, true) and DocksForeverOptions.fedRepeat._text:find("5 dk", 1, true),
	"the Well Fed warning's two settings: 1 min before, a reminder every 5 min")
DocksForeverOptions.fedBefore._OnClick(DocksForeverOptions.fedBefore)
expect(db.fedWarnBefore == 2 and DocksForeverOptions.fedBefore._text:find("2 dk", 1, true), "a click: the next value (2 min)")
DocksForeverOptions.fedBefore._OnClick(DocksForeverOptions.fedBefore)
DocksForeverOptions.fedBefore._OnClick(DocksForeverOptions.fedBefore)
expect(db.fedWarnBefore == 0, "5, then none (only when it ends)")
DocksForeverOptions.fedBefore._OnClick(DocksForeverOptions.fedBefore)
expect(DocksForeverOptions.tipButton._text:find("biraz solda", 1, true), "the tooltip button: a bit left (default)")
DocksForeverOptions.tipButton._OnClick(DocksForeverOptions.tipButton)
expect(db.tipPos == "left2" and DocksForeverOptions.tipButton._text:find("daha solda", 1, true), "a click: more left")
db.tipPos = "left"
db.fedWarn = false
DocksForeverOptions.refreshChecks()
expect(DocksForeverOptions.fedBefore._disabled and DocksForeverOptions.fedRepeat._disabled, "the warning off: its settings greyed out")
db.fedWarn = true
DocksForeverOptions.refreshChecks()
SlashCmdList.DOCKSFOREVER("tema lacivert")
expect(db.theme == "navy", "/plus tema lacivert: the navy theme")
SlashCmdList.DOCKSFOREVER("tema")
expect(db.theme == "forever", "/plus tema goes on to the next look (forever)")
SlashCmdList.DOCKSFOREVER("tema bronz")
expect(db.theme == "bronze", "/plus tema bronz")
expect(not DocksForeverDock.heavy.border._shown, "bronze: its own border, not the game's frame")
SlashCmdList.DOCKSFOREVER("doku")
expect(db.caps == nil, "the gryphon setting is gone")
runTimers()

print("-- looks: the frames of every WoW era, from the game's own art (Skins.lua)")
do
	local Skins = ns.Skins
	local function have()
		local t = {}
		for _, s in ipairs(Skins.available()) do t[s.key] = true end
		return t
	end
	local h = have()
	expect(h.forever and h.classic and h.gold and h.tooltip and h.wrath and h.bronze and h.navy
		and not h.horde and not h.tww and not h.bar, "a client without the expansions' art: only the looks it can draw")
	SlashCmdList.DOCKSFOREVER("tema horde")
	expect(db.theme == "bronze", "a look whose art is missing: refused, the look stays")
	expect(Skins.missing("horde") == "HordeFrame-Corner-TopLeft" and Skins.missing("classic") == nil,
		"/docks doku names the first piece of art a hidden look lacks")
	SlashCmdList.DOCKSFOREVER("tema klasik")
	local D, b = DocksForeverDock, DocksForeverTrinketMain
	local art = D.skinArt
	expect(db.theme == "classic" and art and art._shown and art._backdrop and art._backdrop.edgeFile:find("UI-DialogBox-Border", 1, true),
		"/docks tema klasik: the old dialog box around the dock")
	expect(not D.heavy.border._shown and art._level == 0 and D.skinArt._parent == D, "its frame one level under the dock's buttons and names")
	expect(b.frame._tex == "Interface\\Buttons\\UI-Quickslot2" and b.frame._w > b._w and not b.masked,
		"the old quick slot frame around square icons")
	expect(DocksForeverTrinketPop.skinArt and DocksForeverTrinketPop.skinArt._shown, "the drawers in the same frame")
	-- WoW Forever: every expansion's art
	local atlasInfo = C_Texture.GetAtlasInfo
	C_Texture.GetAtlasInfo = function(n)
		-- where two of them sit in their files (the pet battle bar is drawn from parts of them)
		if n == "_BattleBar-Mid" then
			return { file = 1001, width = 256, height = 124, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0,
				bottomTexCoord = 0.5, tilesHorizontally = true }
		end
		if n == "BattleBar-EndCap" then
			return { file = 1002, width = 127, height = 125, leftTexCoord = 0.5, rightTexCoord = 0.75, topTexCoord = 0.25,
				bottomTexCoord = 0.5 }
		end
		return { width = 64, height = 64, tilesHorizontally = n:sub(1, 1) == "_", tilesVertically = n:sub(1, 1) == "!" }
	end
	ns.Dock.refreshSkin()
	h = have()
	expect(h.horde and h.alliance and h.kultiras and h.oribos and h.venthyr and h.nightfae and h.necrolord and h.tww
		and h.midnight and h.bar and h.legion and h.draenor, "WoW Forever: the looks of every expansion")
	SlashCmdList.DOCKSFOREVER("tema horde")
	art = D.skinArt
	local k = 0.16
	expect(db.theme == "horde" and math.abs(art._scale - k) < 1e-6 and art.tex.tl._atlas == "HordeFrame-Corner-TopLeft"
		and art.tex.br._shown and art.tex.bg._atlas == "UI-Frame-Horde-BackgroundTile" and art._backdrop == nil,
		"Horde: Battle for Azeroth's war table frame, made small for the dock, never larger than its own scale")
	-- in WoW Forever's own box: its band (columns 4 to 26 of the art, the corners 6 px out) starting 3 px inside the
	-- dock's edge (5 px before the buttons); in a drawer (6 px around its buttons) 1 px inside
	expect(math.abs(art.out - ((4 - 6) * k - 3)) < 1e-6 and math.abs((-art.out + (4 - 6) * k) - 3) < 1e-6,
		"in Forever's box: its band 3 px inside the dock's edge")
	local popArt = DocksForeverTrinketPop.skinArt
	expect(math.abs(popArt.out - ((4 - 6) * k - 1)) < 1e-6, "a drawer: the same band 1 px inside its edge (its buttons 6 px in)")
	expect(art.tex.bg._pt[4] == -((4 + 26) / 2 - 6), "its background from the middle of the band")
	local div
	for _, d in pairs(D.dividers) do if d._shown then div = d end end
	expect(div and div.art and div.art[2]._shown and div.art[2]._atlas:find("divider", 1, true) and div._alpha == 0,
		"the action bars' own dividers between the groups")
	-- the buttons as Forever's own: the frame as large as its slot frame (here the action bars' icon frame: 44 of its
	-- 46 px drawn over the button), the icons masked as Forever's
	local fk = ns.Dock.buttonFit(ns.Skins.BY.horde, ns.Skins.barButton())
	expect(b.frame._atlas == "UI-HUD-ActionBar-IconFrame" and math.abs(b.frame._w * 44 / 46 - b._w * 44 / 46) < 1e-6
		and fk < 1 and b.masked, "the action bars' icon frame around the icons, as large as Forever's")
	SlashCmdList.DOCKSFOREVER("tema klasik")
	local win = ns.Dock.ICON_WINDOW
	expect(math.abs(b.frame._w * 39 / 64 - b._w * 44 / 46) < 1e-6 and math.abs(b.icon._w - b._w * win) < 1e-6
		and math.abs(b.icon._coords[1] - (1 - win) / 2) < 1e-6 and not b.masked,
		"the old quick slot frame as large as Forever's, its square icons cut to what Forever's mask shows")
	local slotW = b.slotBg._w
	SlashCmdList.DOCKSFOREVER("tema horde")
	expect(slotW < b._w, "the slot under the smaller frame, not out of it")
	SlashCmdList.DOCKSFOREVER("tema The War Within")
	expect(db.theme == "tww" and art.tex.sliced._shown and art.tex.sliced._atlas == "ui-frame-thewarwithin-border-small"
		and not art.tex.tl._shown, "The War Within: one frame that slices itself")
	-- the bars made of a strip: the pet battle bar
	SlashCmdList.DOCKSFOREVER("tema pet")
	expect(db.theme == "petbattle" and art.tex.sbg._shown and art.tex.sbg._atlas == "_BattleBar-Mid" and not art.tex.tl._shown,
		"/docks tema pet: the pet battle bar's leather strip behind the dock")
	expect(not (art.tex.sbg2 and art.tex.sbg2._shown) and math.abs(art.tex.sbg._pt[5] + 7.5 * art:GetHeight() / 75) < 1e-6,
		"as in a pet battle: the whole strip, not mirrored; its red stone lip closes it just under the dock")
	expect(art.tex.cap1 and not art.tex.cap1._shown, "a panel as tall as it is wide: no end caps")
	art.GetWidth = function() return 400 end
	ns.Skins.layStrip(art)
	expect(art.tex.cap1._shown and art.tex.cap2._shown and art.tex.cap2._atlas == "BattleBar-EndCap" and art.tex.cap1._w == art.tex.cap2._w
		and not (art.tex.cap3 and art.tex.cap3._shown), "a long dock: the bar's tusked posts on both ends, whole, as in a pet battle")
	expect(art.tex.cap1._pt[5] > 30, "the leather behind the buttons, the stone lip and the hooks above the dock")
	expect(art.tex.band and art.tex.band._shown and art.tex.band._atlas == "_BattleBar-ButtonBGMid" and art.tex.bandL._shown
		and art.tex.bandR._atlas == "BattleBar-ButtonBG-EndCap", "the buttons in the bar's dark band, as in a pet battle")
	local keep = { art.GetLeft, art.GetEffectiveScale, GetScreenWidth, UIParent.GetEffectiveScale }
	art.GetLeft = function() return 0 end
	art.GetEffectiveScale = function() return 1 end
	UIParent.GetEffectiveScale = function() return 1 end
	GetScreenWidth = function() return 1000 end
	ns.Skins.layStrip(art)
	expect(art.tex.cap1._shown and art.tex.cap2._shown, "against the screen's edge the pet battle bar keeps its ends: they close the strip")
	art.GetLeft, art.GetEffectiveScale, GetScreenWidth, UIParent.GetEffectiveScale = keep[1], keep[2], keep[3], keep[4]
	db.decor = false
	ns.Skins.layStrip(art)
	expect(art.tex.cap1._shown and art.tex.cap2._shown, "and with the ornaments off")
	db.decor = true
	local popArt = DocksForeverTrinketPop.skinArt
	expect(popArt._backdrop and popArt._backdrop.edgeFile:find("UI-Tooltip-Border", 1, true) and not popArt.tex.sbg,
		"a drawer: a tooltip's frame in the look's colours, not a stretched strip")
	art.GetWidth = nil
	div = nil
	for _, d in pairs(D.dividers) do if d._shown then div = d end end
	expect(div and div.art[1]._shown and div.art[1]._atlas == "BattleBar-ButtonBG-Divider" and not div.art[2]._shown and div._alpha == 0,
		"its own divider between the groups")
	local len = D.len
	D.len = 52 -- one button: shorter than its hooked ends
	ns.Skins.paint(D, ns.Skins.BY.petbattle)
	expect(art._backdrop and art._backdrop.edgeFile:find("UI-Tooltip-Border", 1, true) and not art.tex.sbg._shown,
		"a one-button dock: the pet battle bar's plain frame, not its strip open at the sides")
	D.len = len
	ns.Skins.paint(D, ns.Skins.BY.petbattle)
	expect(art.tex.sbg._shown and not art._backdrop, "a longer dock: its strip again")
	SlashCmdList.DOCKSFOREVER("tema arac")
	expect(db.theme == "vehicle" and art.tex.sbg._tex == "Interface\\Vehicles\\UI-Vehicles-Endcap" and art.tex.stop._shown
		and art.tex.sbottom._shown and art.tex.side1._tex == art.tex.sbg._tex, "the siege vehicle bar: its steel strip, borders and riveted ends")
	expect(art:GetWidth() < art:GetHeight() * 1.5 and art.tex.side1._shown and art.tex.side2._shown,
		"a short dock keeps the riveted ends too: closed at its sides")
	expect(b.frame._tex == "Interface\\Buttons\\UI-Quickslot2", "with the old button frames")
	SlashCmdList.DOCKSFOREVER("tema eski bar")
	expect(db.theme == "oldbar" and b.slotBg._tex == "Interface\\MainMenuBar\\UI-MainMenuBar-Dwarf" and b.slotBg._w > b._w
		and b.frame._tex == "Interface\\Buttons\\UI-Quickslot2", "the old main bar: each button in its socket from the bar's art")
	div = nil
	for _, d in pairs(D.dividers) do if d._shown then div = d end end
	expect(art.tex.sbg._shown and art.tex.sbg._tex == b.slotBg._tex and div.art[1]._tex == b.slotBg._tex
		and div.art[1]._h > div._h, "on the bar's stone strip, its stone pillar between the groups")
	SlashCmdList.DOCKSFOREVER("tema plunderstorm")
	expect(db.theme == "plunderstorm" and b.frame._atlas == "plunderstorm-actionbar-slot-border" and b.slotBg._w > b._w,
		"Plunderstorm: its slot border and background")
	SlashCmdList.DOCKSFOREVER("tema azerite")
	expect(db.theme == "azerite" and art.tex.tl._atlas == "tooltip-azerite-nineslice-CornerTopLeft" and art.tex.bg._shown,
		"Azerite: the Azerite tooltip's frame")
	expect(art._scale == 0.6 and math.abs(art.out - (3 * 0.6 - 3)) < 1e-6,
		"a thin frame in Forever's box but at its own scale: not made heavy (and its small art coarse) to be as thick")
	SlashCmdList.DOCKSFOREVER("tema legion")
	expect(math.abs(art._scale - 6.5 / 24) < 1e-6, "a frame thicker than Forever's made smaller: as thick")
	SlashCmdList.DOCKSFOREVER("tema maw")
	expect(db.theme == "maw" and not art.tex.sbg._shown, "the Maw: and the strip is gone")
	SlashCmdList.DOCKSFOREVER("tema grifon")
	expect(db.theme == "gryphon" and art.tex.cap1._tex == "Interface\\MainMenuBar\\UI-MainMenuBar-EndCap-Dwarf"
		and art.tex.cap2._tex == art.tex.cap1._tex, "/docks tema grifon: the old main bar with its gryphons")
	SlashCmdList.DOCKSFOREVER("tema vehicle")
	local vehicleCap = art.tex.cap1._layer[1]
	SlashCmdList.DOCKSFOREVER("tema grifon")
	expect(art.tex.cap1._layer[1] == "OVERLAY" and art.tex.side1._layer[1] == "BORDER",
		"the gryphons over the bar's ends, after a look that drew its end caps elsewhere (" .. tostring(vehicleCap) .. ")")
	SlashCmdList.DOCKSFOREVER("tema horde")
	expect(art.tex.deco1._atlas == "ui-hud-actionbar-wyvern-left-c60" and art.tex.deco2._atlas == "ui-hud-actionbar-wyvern-right-c60"
		and math.abs(art.tex.deco1._h - 1.6 * art:GetHeight()) < 0.01 and math.abs(art.tex.deco1._w - art.tex.deco1._h * 240 / 140) < 0.01
		and art.tex.deco1._pt[1] == "BOTTOMRIGHT" and art.tex.deco1._pt[5] == 0 and art.tex.deco1._pt[4] > 0,
		"the Horde's war table with WoW Forever's own wyverns from its action bar: 1.6 docks tall, on its bottom edge, over its frame's ends")
	SlashCmdList.DOCKSFOREVER("tema alliance")
	expect(art.tex.deco1._atlas == "ui-hud-actionbar-gryphon-left-c60" and art.tex.deco2._atlas == "ui-hud-actionbar-gryphon-right-c60",
		"the Alliance's with its gryphons")
	SlashCmdList.DOCKSFOREVER("tema bar")
	expect(not art.tex.deco1._shown, "the action bar look: no ornaments")
	SlashCmdList.DOCKSFOREVER("tema maw")
	-- the dock's menu: a page of looks
	if DocksForeverMenu and DocksForeverMenu:IsShown() then DocksForeverMenu:Hide() end
	ns.Dock.toggleMenu(D)
	local function row(s)
		for _, r in ipairs(DocksForeverMenu.rows) do
			if r._shown and r.text._text and r.text._text:find(s, 1, true) then return r end
		end
	end
	click(row("Görünüm: Maw"))
	click(row(ns.T("Sınıf salonu")))
	expect(db.theme == "legion" and DocksForeverMenu:IsShown() and row("Garnizon") and row("Venthyr"),
		"the menu's Look page: every look, a click puts it on")
	DocksForeverMenu:Hide()
	-- Settings > Look
	local O = DocksForeverOptions
	if not O:IsShown() then ns.Dock.toggleOptions() end
	O.selectTab(O.LOOKS)
	local page = O.pages[O.LOOKS]
	local gold
	local shown = 0
	for _, rb in ipairs(page.radios) do
		if rb._shown then shown = shown + 1 end
		if rb.key == "gold" and rb._shown then gold = rb end
	end
	expect(page:IsShown() and shown >= 20 and gold, "Settings > Look: every look this client can draw, in two columns")
	click(gold)
	expect(db.theme == "gold", "a click on one puts it on")
	O:Hide()
	-- back to Forever's own: its frame, not an era's
	C_Texture.GetAtlasInfo = atlasInfo
	ns.Dock.refreshSkin()
	SlashCmdList.DOCKSFOREVER("tema forever")
	expect(db.theme == "forever" and not D.skinArt._shown and D.heavy.border._shown, "Forever again: the game's own heavy frame")
	SlashCmdList.DOCKSFOREVER("tema bronz")
end

print("-- more docks: one minimized, another like an action bar")
local function menuRow(s)
	for _, r in ipairs(DocksForeverMenu.rows) do
		if r._shown and r.text._text and r.text._text:find(s, 1, true) then return r end
	end
end
if DocksForeverMenu:IsShown() then DocksForeverMenu:Hide() end
expect(ns.Dock.dockCount() == 1 and not (DocksForeverDock2 and DocksForeverDock2:IsShown()), "one dock to start with (the trinket bar's gone)")
ns.Dock.toggleMenu()
local addRow = menuRow("Yeni dock ekle")
expect(addRow ~= nil and not menuRow("Raflar"), "the dock's menu: add a dock (no shelves page with one dock)")
local mainW, mainPos = DocksForeverDock._w, ns.Dock.posOf(1)
click(addRow)
expect(ns.Dock.dockCount() == 2 and DocksForeverDock2 ~= nil and DocksForeverDock2:IsShown(), "Dock 2 is added and shows")
expect(DocksForeverDock2._pt[1] == "CENTER" and DocksForeverDock2._strata == "MEDIUM" and DocksForeverDock2._level == 520, "in the middle of the screen, over the action bars too")
expect(DocksForeverDock2.empty:IsShown() and DocksForeverDock2.empty._parent == DocksForeverDock2, "empty: the addon icon on it")
expect(db.extra[1].scale == db.scale and DocksForeverDock2._scale == ns.Dock.scale(DocksForeverDock2), "a new dock: the main dock's size")
ns.Dock.setSize(0.5, DocksForeverDock2)
expect(DocksForeverDock2._scale == 0.5 and db.extra[1].scale == 0.5 and DocksForeverDock._scale == ns.Dock.scale() and db.scale ~= 0.5,
	"each dock its own size: Dock 2 smaller, the main dock as it was")
ns.Dock.setSize(1)
expect(DocksForeverDock2._scale == 0.5, "the main dock's size (Settings > General) leaves Dock 2's")
ns.Dock.setSize(1, DocksForeverDock2)
expect(DocksForeverMenu:IsShown() and DocksForeverMenu.page == "shelves" and DocksForeverMenu.dockAt == DocksForeverDock2,
	"and its menu opens on the shelves")
local mountRow = menuRow("Binek:")
expect(mountRow ~= nil and mountRow.text._text:find("Ana dock", 1, true) ~= nil, "the mount shelf: on the main dock")
click(mountRow)
expect(db.home.mount == 2 and DocksForeverMountMain._parent == DocksForeverDock2 and DocksForeverMountMain:IsShown()
	and DocksForeverMountMain._pt[2] == DocksForeverDock2, "a click moves the mount shelf to Dock 2")
expect(DocksForeverMountPop._parent == DocksForeverDock2 and DocksForeverMountToggle._parent == DocksForeverDock2,
	"its drawer and drawer arrow go with it")
expect(not DocksForeverDock2.empty:IsShown() and DocksForeverDock._w < mainW, "Dock 2 holds it now: no icon; the main dock is shorter")
expect(menuRow("Binek: Dock 2") ~= nil and DocksForeverMenu:IsShown(), "the menu stays open and shows where it is")
ns.Dock.setHome("scroll", 2)
expect(DocksForeverScrollMain._parent == DocksForeverDock2 and DocksForeverScrollPop._parent == DocksForeverDock2, "the scrolls too")

-- Dock 2 as an action bar: the trinkets and the frequent items too
ns.Dock.setHome("trinket", 2)
ns.Dock.setHome("favs", 2)
expect(DocksForeverTrinketMain._parent == DocksForeverDock2 and DocksForeverFav1._parent == DocksForeverDock2 and DocksForeverFav1:IsShown(),
	"the trinkets and the frequent items go on Dock 2")
local dock2W, rows2 = DocksForeverDock2._w, db.rows
ns.Dock.setCollapsed(true)
expect(db.collapsed and DocksForeverSpellMain._parent == DocksForeverDock and DocksForeverSpellMain:IsShown() and not DocksForeverStrikeMain:IsShown(),
	"main dock minimized: its toolbox only")
expect(DocksForeverMountMain._parent == DocksForeverDock2 and DocksForeverMountMain:IsShown(),
	"the mount (in the main toolbox) is Dock 2's: it stays there, never on both")
expect(DocksForeverDock2._w == dock2W and DocksForeverTrinketMain:IsShown() and DocksForeverFav1:IsShown() and not db.extra[1].collapsed,
	"Dock 2 does not change: the docks are apart")
if DocksForeverOptions:IsShown() then DocksForeverOptions:Hide() end
ns.Dock.toggleOptions()
local miniBox = {}
for _, c in ipairs(DocksForeverOptions.minis) do miniBox[c.key] = c end
expect(miniBox.mount._disabled and not miniBox.spell._disabled and ns.Dock.inMini("spell") and not ns.Dock.inMini("mount"),
	"Settings' toolbox: the main dock's; a shelf on Dock 2 greyed out")
DocksForeverOptions:Hide()
ns.Dock.setCollapsed(false)

ns.Dock.setRows(2)
expect(DocksForeverDock2:IsShown() and DocksForeverDock2._w == dock2W and DocksForeverFav1:IsShown(), "the main dock's rows: Dock 2 stays as it is")
ns.Dock.setRows(1)
expect(DocksForeverDock2:IsShown() and DocksForeverDock2._w == dock2W, "one row again: Dock 2 still there")
local mainW2 = DocksForeverDock._w
if DocksForeverMenu:IsShown() then DocksForeverMenu:Hide() end
ns.Dock.toggleMenu(DocksForeverDock2)
click(menuRow("Simge haline"))
expect(db.extra[1].collapsed and not db.collapsed, "Dock 2's menu minimizes Dock 2 only")
expect(DocksForeverTrinketMain:IsShown() and DocksForeverMountMain:IsShown() and DocksForeverScrollMain:IsShown()
	and not DocksForeverFav1:IsShown() and DocksForeverDock2._w < dock2W, "minimized Dock 2: its own first three shelves")
expect(DocksForeverDock._w == mainW2 and not db.collapsed, "the main dock stays as it is")
ns.Dock.toggleMenu(DocksForeverDock2, "mini")
expect(DocksForeverMenu.page == "mini" and menuRow("Binek") and not menuRow("Atak"), "its toolbox page: only its own shelves")
click(menuRow("Binek"))
expect(not ns.Dock.inMini("mount", DocksForeverDock2) and not DocksForeverMountMain:IsShown() and DocksForeverMenu:IsShown(),
	"a click takes the mount out of its toolbox")
ns.Dock.setCollapsed(false, DocksForeverDock2)
expect(DocksForeverMountMain:IsShown() and DocksForeverFav1:IsShown() and DocksForeverDock2._w == dock2W and db.rows == rows2,
	"restored: all its shelves again")

if DocksForeverMenu:IsShown() then DocksForeverMenu:Hide() end
click(DocksForeverDock2.empty, "RightButton") -- (hidden, but its click still opens Dock 2's menu)
expect(DocksForeverMenu:IsShown() and DocksForeverMenu.dockAt == DocksForeverDock2 and DocksForeverMenu.page == nil
	and DocksForeverMenu.title._text == "Docks Forever · Dock 2", "Dock 2's own menu")
expect(menuRow("Bu dock'u kald") and menuRow("Simge haline") and not menuRow("Yeni dock"), "remove it there, minimize it on its own; no new dock")
local vRow = menuRow("Dikey yap")
click(vRow)
expect(db.extra[1].vertical == true and not db.vertical and DocksForeverDock2._h > DocksForeverDock2._w,
	"its menu turns Dock 2 vertical, not the main dock")
ns.Dock.toggleMenu(DocksForeverDock2)
click(menuRow("Sütun"))
expect(db.extra[1].rows == 2 and ns.Dock.rows() == 1, "and its rows (columns) are its own")

db.locked = false
alt = true
fire("MODIFIER_STATE_CHANGED", "LALT", 1)
local cover2 = DocksForeverMover2
expect(cover2 ~= nil and cover2:IsShown(), "Alt down: Dock 2 has its cover too")
cover2._OnDragStart(cover2)
expect(DocksForeverDock2._moving, "Alt + drag moves Dock 2")
cover2._OnDragStop(cover2)
expect(type(ns.Dock.posOf(2)) == "table" and db.extra[1].pos == nil and ns.Dock.posOf(1) == mainPos,
	"dropped: Dock 2's own place is saved (for this character), the main dock's stays")
click(cover2, "RightButton")
expect(DocksForeverMenu.dockAt == DocksForeverDock2, "Alt + right click on Dock 2: its menu")
if not DocksForeverMenu:IsShown() then ns.Dock.toggleMenu(DocksForeverDock2) end
click(menuRow("Konumu kilitle"))
expect(db.extra[1].locked and not db.locked and menuRow("Konum kilidini"), "Dock 2's menu locks Dock 2 only")
cover2._OnDragStart(cover2)
expect(not DocksForeverDock2._moving, "locked: Dock 2 does not move")
cover._OnDragStart(cover)
expect(DocksForeverDock._moving, "the main dock still moves: each dock has its own lock")
cover._OnDragStop(cover)
db.locked = true
db.extra[1].locked = nil
cover2._OnDragStart(cover2)
expect(DocksForeverDock2._moving, "and the main dock's lock does not hold Dock 2")
cover2._OnDragStop(cover2)
db.locked = false
local menuWas = DocksForeverMenu:IsShown()
DocksForeverMountMain._over, shift = true, true
click(cover2, "RightButton")
DocksForeverMountMain._over, shift = nil, false
expect(ns.Dock.homeOf("mount") == 1 and DocksForeverMountMain._parent == DocksForeverDock and DocksForeverMountMain:IsShown()
	and DocksForeverMenu:IsShown() == menuWas, "Shift + Alt + right click over the mount on Dock 2: it moves to the main dock (no menu)")
DocksForeverMountMain._over, shift = true, true
click(cover, "RightButton")
DocksForeverMountMain._over, shift = nil, false
expect(ns.Dock.homeOf("mount") == 2 and DocksForeverMountMain._parent == DocksForeverDock2, "and from the main dock back to Dock 2")
shift = true
click(cover2, "RightButton") -- not over a shelf: the menu, as without Shift
shift = false
expect(DocksForeverMenu:IsShown() ~= menuWas and ns.Dock.homeOf("mount") == 2, "Shift + Alt + right click beside the shelves: the menu")
alt = false
fire("MODIFIER_STATE_CHANGED", "LALT", 0)
SlashCmdList.DOCKSFOREVER("gizle")
expect(not DocksForeverDock:IsShown() and not DocksForeverDock2:IsShown(), "/plus gizle hides every dock")
SlashCmdList.DOCKSFOREVER("goster")
expect(DocksForeverDock:IsShown() and DocksForeverDock2:IsShown(), "/plus goster shows them again")
SlashCmdList.DOCKSFOREVER("reset")
expect(ns.Dock.posOf(2) == nil and ns.Dock.posOf(1) == nil, "/plus reset: every dock back in its first place")
local A, B = { "TOP", "TOP", 0, -100 }, { "TOP", "TOP", 0, -200 }
db.places["Other-Realm"] = { extra = { A, B } }

ns.Dock.toggleMenu(DocksForeverDock2)
if not DocksForeverMenu:IsShown() then ns.Dock.toggleMenu(DocksForeverDock2) end
click(menuRow("Bu dock'u kald"))
expect(ns.Dock.dockCount() == 1 and db.extra == nil and db.home.mount == nil and not DocksForeverDock2:IsShown(),
	"removed: Dock 2 goes")
expect(db.places["Other-Realm"].extra[1] == B and db.places["Other-Realm"].extra[2] == nil,
	"every character's places of the docks after it move up one")
db.places["Other-Realm"] = nil
expect(DocksForeverMountMain._parent == DocksForeverDock and DocksForeverMountMain:IsShown()
	and DocksForeverScrollMain._parent == DocksForeverDock, "and its shelves come back to the main dock")

print("-- scroll slot: Comprehend Scroll, the scrolls grouped")
do
	local new = {
		{ 277497, "Scroll of Imbue Flame", "Use: Imbues your staff with flame for 1 hour, increasing Fire spell damage by up to 12." },
		{ 90020, "Scroll of Polymorph: Odd Melon", "Use: Polymorphs the target into an Odd Melon." },
		{ 217495, "Scroll of Cryoblast", "Use: Deals 115 to 129 Frost damage to enemies within 5 yards." },
		{ 213548, "Scroll of Liminal Passage", "Use: Teleports you to a party member while you both rest." },
		{ 277492, "Scroll of Khadgar's Unlocking", "Use: Magically open a lock of difficulty 125 or lower." },
		{ 4904, "Scroll of Myzrael", "Quest Item. Unique. Use: Summon Myzrael from the Shards of Myzrael.", 12 },
	}
	for i, n in ipairs(new) do
		ITEMS[n[1]] = { name = n[2], q = 1, loc = "", spell = 990000 + i, spellName = n[2]:sub(11), lvl = 20, tip = n[3],
			class = n[4] }
		table.insert(bags[0], { id = n[1], n = 3 })
	end
	db.scrollUses["Scroll of Polymorph: Odd Melon"] = 14
	SPELLS[1296017], known[1296017] = "Comprehend Scroll", true
	fire("SPELLS_CHANGED")
	runTimers()
	expect(attr(DocksForeverScrollMain, "type1") == "spell" and attr(DocksForeverScrollMain, "spell1") == "Comprehend Scroll",
		"a mage who knows Comprehend Scroll: it stays on the scroll slot")
	local row = {}
	for i = 1, 8 do
		local b = _G["DocksForeverScroll" .. i]
		if b:IsShown() and attr(b, "item1") then row[#row + 1] = tonumber(attr(b, "item1"):match("%d+")) end
	end
	expect(row[1] == 90020 and row[2] == 217495, "attack and crowd control first, the most used of them first")
	expect(row[3] == 277497, "then the weapon buffs")
	local imbue, agility = scrollButton(277497), scrollButton(10309)
	expect(imbue and attr(imbue, "target-slot1") == 16 and attr(imbue, "target-slot2") == 16 and attr(imbue, "unit1") == nil,
		"a weapon buff scroll goes straight onto the weapon (one weapon: every click on it)")
	expect(agility and attr(agility, "unit1") == "player" and attr(agility, "target-slot1") == nil,
		"a buff scroll: on you (left click), your target (right click)")
	expect(row[#row] == 213548 and #row >= 6, "the rest after them, teleports last")
	local quest = false
	for _, id in ipairs(row) do if id == 4904 then quest = true end end
	expect(not quest, "a quest item is not on the scroll shelf, scroll or not (Scroll of Myzrael)")
	DocksForeverScrollPop:Hide()
	db.scrollsOpen = false
	DocksForeverScrollMain._OnEnter(DocksForeverScrollMain)
	expect(DocksForeverScrollToggle.peek == true and DocksForeverScrollPop:IsShown(), "a hover over the slot opens the scrolls")
	local watch = ns.Dock.scrollWatch
	expect(watch._parent == UIParent and watch:IsShown(), "the watcher is its own frame (it does not hide with the list)")
	DocksForeverScrollMain._over = true
	watch._OnUpdate(watch, 2)
	expect(DocksForeverScrollPop:IsShown(), "it stays while the mouse is on the slot")
	DocksForeverScrollMain._over = nil
	DocksForeverScroll1._OnEnter(DocksForeverScroll1)
	DocksForeverScrollToggle._OnEnter(DocksForeverScrollToggle)
	expect(DocksForeverScrollPop:IsShown(), "the mouse onto the list's own buttons or its arrow: it stays")
	DocksForeverFoodMain._OnEnter(DocksForeverFoodMain)
	expect(not DocksForeverScrollPop:IsShown() and db.scrollsOpen == false,
		"the mouse onto another dock button: the list a hover opened closes at once")
	DocksForeverScrollMain._OnEnter(DocksForeverScrollMain)
	DocksForeverScrollPop._over = true
	watch._OnUpdate(watch, 2)
	ns.Dock.relayout()
	expect(DocksForeverScrollPop:IsShown(), "and on the list (a relayout does not close it under the mouse)")
	DocksForeverScrollPop._over = nil
	watch._OnUpdate(watch, 0.5)
	expect(DocksForeverScrollPop:IsShown(), "the mouse gone: half a second, still open")
	watch._OnUpdate(watch, 0.6)
	expect(not DocksForeverScrollPop:IsShown(), "a second after the mouse leaves it and its slot: it closes")
	DocksForeverScrollPop:Show()
	db.scrollsOpen = true
	watch._OnUpdate(watch, 5)
	DocksForeverFoodMain._OnEnter(DocksForeverFoodMain)
	expect(DocksForeverScrollPop:IsShown(), "kept open with its arrow: it stays (another button does not close it)")
	db.scrollsOpen = false
	DocksForeverScrollPop:Hide()
	local nxt = attr(DocksForeverNextScroll, "item1")
	expect(nxt == nil or nxt == "item:10309" or nxt == "item:10310",
		"next missing scroll: only scrolls with a buff on you (not an attack, weapon, teleport or lock scroll)")
	local buffs = {}
	for _, sc in ipairs(ns.Dock.buffScrolls()) do buffs[sc.id] = true end
	expect(not buffs[277492] and (buffs[10309] or buffs[10310]), "Khadgar's Unlocking (opens a lock): never the next scroll")
	local main = db.mainScroll
	dragOnto(DocksForeverScroll2, DocksForeverScrollMain)
	expect(attr(DocksForeverScrollMain, "spell1") == "Comprehend Scroll" and db.mainScroll == main,
		"a scroll dropped on Comprehend Scroll does not take its place")
	known[1296017] = nil
	fire("SPELLS_CHANGED")
	runTimers()
	expect(attr(DocksForeverScrollMain, "type1") == "item" and DocksForeverScrollToggle.peek == false,
		"without the spell: a scroll on the slot again, the list opens from its arrow")
	for _, e in ipairs(bags[0]) do
		for _, n in ipairs(new) do if e.id == n[1] then e.id = 0 end end
	end
	db.scrollUses["Scroll of Polymorph: Odd Melon"] = nil
	fire("BAG_UPDATE", 0)
	runTimers()

	-- no scroll in the bags and no Comprehend Scroll (every class but a mage): no scroll shelf, not an empty "?" slot
	local away = {}
	for bag = 0, 4 do
		for _, e in ipairs(bags[bag] or {}) do
			if e.id ~= 0 and ns.Core.isScroll(e.id) then away[#away + 1] = { e = e, id = e.id }; e.id = 0 end
		end
	end
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(#away > 0 and not DocksForeverScrollMain:IsShown() and not DocksForeverScrollToggle:IsShown(),
		"no scrolls and no Comprehend Scroll: the scroll shelf is gone (no empty question mark slot)")
	SPELLS[1296017], known[1296017] = "Comprehend Scroll", true
	fire("SPELLS_CHANGED")
	runTimers()
	expect(DocksForeverScrollMain:IsShown() and attr(DocksForeverScrollMain, "spell1") == "Comprehend Scroll",
		"a mage with Comprehend Scroll keeps the shelf with no scrolls in the bags")
	known[1296017] = nil
	fire("SPELLS_CHANGED")
	for _, a in ipairs(away) do a.e.id = a.id end
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(DocksForeverScrollMain:IsShown() and attr(DocksForeverScrollMain, "type1") == "item",
		"any class with a scroll in the bags (Scroll of Agility): the shelf is back with it")
end

print("-- spell ranks on the action bars: Alt + mouse wheel")
do
	SPELLS[116], SPELLS[205], SPELLS[837], SPELLS[150] = "Frostbolt", "Frostbolt", "Frostbolt", "Frostbolt"
	SPELL_SUBTEXT[116], SPELL_SUBTEXT[205], SPELL_SUBTEXT[837] = "Rank 1", "Rank 2", "Rank 3"
	known[116], known[205], known[837] = true, true, true -- (150: a monster's Frostbolt, not yours)
	ns.Ranks.MAX_ID = 1000
	local said
	UIErrorsFrame = { AddMessage = function(_, m) said = m end }
	actionSlots[1], mouseFocus = 837, { action = 1 } -- the game's action button 1 holds Frostbolt (Rank 3)
	alt = true
	fire("MODIFIER_STATE_CHANGED", "LALT", 1)
	expect(overrides["ALT-MOUSEWHEELDOWN"] == "DocksForeverRankDown" and overrides["ALT-MOUSEWHEELUP"] == "DocksForeverRankUp",
		"Alt held over a spell on an action bar: Alt + wheel is the addon's")
	click(DocksForeverRankDown)
	expect(actionSlots[1] == 205 and cursorSpell == nil, "wheel down: rank 2 on that slot, nothing left on the cursor")
	expect(said and said:find("Rank 2", 1, true), "and the rank is said in the middle of the screen")
	expect(#ns.Ranks.ranksOf(205) == 3, "the ranks are the spells of that name you know (not a monster's)")
	click(DocksForeverRankDown)
	click(DocksForeverRankDown)
	expect(actionSlots[1] == 116 and said and not said:find("Rank", 1, true), "rank 1 is the lowest: it stays, and says so")
	click(DocksForeverRankUp)
	expect(actionSlots[1] == 205, "wheel up: a higher rank")
	-- on the dock: Frostbolt (Rank 1) and (Rank 3) in the offense drawer
	ns.Core.addToSpellDrawer("strike", 116, true)
	ns.Core.addToSpellDrawer("strike", 837, true)
	ns.Dock.relayout()
	local low, high
	for i = 0, 13 do
		local b = i == 0 and DocksForeverStrikeMain or _G["DocksForeverStrike" .. i]
		if b and b.spellID == 116 then low = b elseif b and b.spellID == 837 then high = b end
	end
	expect(low and attr(low, "spell1") == "Frostbolt(Rank 1)" and (low.count._text or "") == "",
		"a lower rank on the dock casts that rank (no label on the button)")
	expect(high and attr(high, "spell1") == "Frostbolt" and (high.count._text or "") == "",
		"the highest rank: cast by name, no label")
	GameTooltipTextRight1._text = nil
	low._OnEnter(low)
	expect(GameTooltipTextRight1._text == "Rank 1", "its tooltip says the rank at the top right, as the action bars do")
	high._OnEnter(high)
	expect(GameTooltipTextRight1._text == "Rank 3", "every rank does (Rank 3)")
	ns.Core.setSpellDrawer("strike", {})
	mouseFocus = { action = 2 } -- an empty slot
	DocksForeverRanks._OnUpdate(DocksForeverRanks, 1)
	expect(next(overrides) == nil, "the mouse over no spell: Alt + wheel is yours again (camera, your bindings)")
	mouseFocus = { _state_type = "action", _state_action = 1 } -- a bar addon's button (LibActionButton)
	DocksForeverRanks._OnUpdate(DocksForeverRanks, 1)
	expect(overrides["ALT-MOUSEWHEELUP"] ~= nil, "bar addons' buttons too")
	fire("PLAYER_REGEN_DISABLED")
	expect(next(overrides) == nil, "combat starts: let go at once")
	combat = true
	click(DocksForeverRankDown)
	expect(actionSlots[1] == 205, "in combat: no change")
	combat = false
	alt = false
	fire("MODIFIER_STATE_CHANGED", "LALT", 0)
	expect(next(overrides) == nil, "Alt up: nothing bound")
	db.rankWheel = false
	alt = true
	fire("MODIFIER_STATE_CHANGED", "LALT", 1)
	expect(next(overrides) == nil, "the setting off: Alt + wheel is never taken")
	alt, db.rankWheel = false, true
	fire("MODIFIER_STATE_CHANGED", "LALT", 0)
	UIErrorsFrame, mouseFocus, actionSlots[1] = nil, nil, nil
	known[116], known[205], known[837] = nil, nil, nil
end

print("-- the action bars kept up to date: new ranks, the best water and potions")
do
	SPELLS[116], SPELLS[205], SPELLS[837], SPELLS[7322] = "Frostbolt", "Frostbolt", "Frostbolt", "Frostbolt"
	SPELL_SUBTEXT[116], SPELL_SUBTEXT[205], SPELL_SUBTEXT[837], SPELL_SUBTEXT[7322] = "Rank 1", "Rank 2", "Rank 3", "Rank 4"
	known[116], known[205] = true, true
	local said
	local print0 = DEFAULT_CHAT_FRAME.AddMessage
	DEFAULT_CHAT_FRAME.AddMessage = function(self, m, ...) said = m; return print0(self, m, ...) end
	actionSlots[1], actionSlots[2] = 205, 116 -- Frostbolt at its highest rank, and the rank 1 you chose
	fire("SPELLS_CHANGED")
	runTimers()
	expect(actionSlots[1] == 205 and actionSlots[2] == 116, "nothing new learned: the bars stay")
	known[837] = true -- Frostbolt (Rank 3) learned
	fire("SPELLS_CHANGED")
	runTimers()
	expect(actionSlots[1] == 837 and cursorSpell == nil, "a new rank: the action bar's Frostbolt moves up to it")
	expect(actionSlots[2] == 116, "the lower rank you chose stays")
	expect(said and said:find("Frostbolt (Rank 3)", 1, true), "and the chat says what changed")
	combat = true
	known[7322] = true -- rank 4, learned in combat
	fire("SPELLS_CHANGED")
	runTimers()
	expect(actionSlots[1] == 837, "in combat: no change")
	combat = false
	fire("PLAYER_REGEN_ENABLED")
	runTimers()
	expect(actionSlots[1] == 7322, "after combat: the new rank")
	known[7322], db.autoRanks = nil, false
	fire("SPELLS_CHANGED")
	runTimers()
	actionSlots[1] = 837
	known[7322] = true
	fire("SPELLS_CHANGED")
	runTimers()
	expect(actionSlots[1] == 837, "the setting off: the bars keep their ranks")
	db.autoRanks = true
	-- water and potions
	ITEMS[3928] = { name = "Superior Healing Potion", q = 1, loc = "", spell = 17534, spellName = "Healing Potion", lvl = 35,
		tip = "Use: Restores 700 to 900 health." }
	actionSlots[3] = { item = 8766 } -- Morning Glory Dew (level 45); the bags have Conjured Crystal Water (55)
	actionSlots[4] = { item = 3928 } -- a healing potion you have no more of
	actionSlots[5] = { item = 8932 } -- Alterac Swiss: as good as the Roasted Quail in the bags
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(actionSlots[3].item == 8079 and cursor == nil, "a better water in the bags: it goes on the action bar")
	expect(actionSlots[4].item == 13446, "the potion ran out: the best one you have takes its place")
	expect(actionSlots[5].item == 8932, "food no better than yours: yours stays")
	db.autoWater = false
	actionSlots[3] = { item = 8766 }
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(actionSlots[3].item == 8766, "the water setting off: your water stays")
	db.autoWater = true
	cursor = 8932 -- you are dragging something
	fire("BAG_UPDATE", 0)
	runTimers(1)
	expect(actionSlots[3].item == 8766 and cursor == 8932, "something on the cursor: hands off")
	cursor = nil
	runTimers()
	expect(actionSlots[3].item == 8079, "and once you let go, the bars are brought up to date")
	DEFAULT_CHAT_FRAME.AddMessage = print0
	for i = 1, 5 do actionSlots[i] = nil end
	known[116], known[205], known[837], known[7322] = nil, nil, nil, nil
	ITEMS[3928] = nil
end

print("-- mounts: only the ones your riding lets you ride")
do
	local function mountsShown()
		local out = {}
		for i = 0, 13 do
			local b = i == 0 and DocksForeverMountMain or _G["DocksForeverMount" .. i]
			if b and b:IsShown() then
				local v = attr(b, "item1") or attr(b, "spell1")
				if v then out[v] = true end
			end
		end
		return out
	end
	expect(mountsShown()["item:1132"] and mountsShown()["item:18796"], "Apprentice Riding: the mounts on the shelf")
	known[33388] = nil -- (the game then shows the items' riding requirement in red)
	ITEMS[1132].redLine, ITEMS[18796].redLine = "Requires Wolf Riding (75)", "Requires Wolf Riding (150)"
	fire("SPELLS_CHANGED")
	runTimers()
	expect(next(mountsShown()) == nil and attr(DocksForeverMountMain, "type1") == nil,
		"no riding skill: the mount slot is off, no mount to click (the Brown Horse spell too)")
	expect(ns.Core.ridingLevel() == 0, "and the slot's tooltip says why")
	SPELLS[13819], known[13819] = "Summon Warhorse", true
	fire("SPELLS_CHANGED")
	runTimers()
	expect(mountsShown()["Summon Warhorse"] and not mountsShown()["item:1132"], "a class mount needs no riding skill")
	known[13819] = nil
	known[33388] = true
	ITEMS[1132].redLine = nil
	fire("SPELLS_CHANGED")
	runTimers()
	expect(mountsShown()["item:1132"] and not mountsShown()["item:18796"] and ns.Core.unridable == 1,
		"riding, but not enough for the epic wolf (its requirement in red): the others only")
	ITEMS[18796].redLine = nil
	fire("BAG_UPDATE", 0)
	runTimers()
	expect(mountsShown()["item:18796"], "Journeyman Riding (no red line): it comes back")
end

print("-- professions drawer")
SPELLS[2259], SPELLS[11611], SPELLS[2656], SPELLS[3273] = "Alchemy (Apprentice)", "Alchemy", "Smelting", "First Aid"
known[2259], known[11611], known[2656], known[3273] = true, true, true, true
fire("SPELLS_CHANGED")
runTimers()
local function profAt(b) return b:IsShown() and attr(b, "type1") == "spell" and attr(b, "spell1") or nil end
expect(profAt(DocksForeverProfMain) == "Alchemy", "the first profession you know on the dock, at its highest rank")
expect(profAt(DocksForeverProf1) == "Smelting" and profAt(DocksForeverProf2) == "First Aid", "the others in its drawer")
expect(profAt(DocksForeverProf3) == nil, "nothing else: a profession you do not know is not there")
dragOnto(DocksForeverProf2, DocksForeverProfMain)
expect(profAt(DocksForeverProfMain) == "First Aid" and profAt(DocksForeverProf2) == "Alchemy",
	"Shift + drag First Aid onto the dock: they swap")
expect(db.order.prof and db.order.prof[1] == 3273 and db.order.prof[3] == 2259, "the order is saved by each first rank")
SPELLS[3274], known[3274] = "First Aid (Journeyman)", true
fire("SPELLS_CHANGED")
runTimers()
expect(profAt(DocksForeverProfMain) == "First Aid (Journeyman)", "a new rank: it keeps its place, at the new rank")
SPELL_SUBTEXT[3273], SPELL_SUBTEXT[3274] = "Apprentice", "Journeyman"
SPELLS[90003], known[90003] = "First Aid (Journeyman)", true -- (the game's own ID for the name: not in our list)
ns.Dock.relayout()
expect(profAt(DocksForeverProfMain) == "First Aid (Journeyman)" and (DocksForeverProfMain.count._text or "") == "",
	"professions: no rank label, cast by name (only attack and defense spells show ranks)")
GameTooltipTextRight1._text = nil
DocksForeverProfMain._OnEnter(DocksForeverProfMain)
expect(GameTooltipTextRight1._text == nil, "a profession's tooltip: no rank at the top right (Journeyman is not a rank)")
known[90003] = nil
db.showProfs = false
fire("BAG_UPDATE", 0)
runTimers()
expect(not DocksForeverProfMain:IsShown(), "Professions drawer off: it goes")
db.showProfs = true
known[2259], known[11611], known[2656], known[3273], known[3274] = nil, nil, nil, nil, nil
fire("SPELLS_CHANGED")
runTimers()
expect(not DocksForeverProfMain:IsShown(), "no profession: no slot")

print("-- spellbook glow (WoW Forever)")
do
	hooksecurefunc = function(t, k, fn)
		local old = t[k]
		t[k] = function(...) old(...); fn(...) end
	end
	local function item(id)
		local anim = { playing = true }
		function anim:IsPlaying() return self.playing end
		function anim:Stop() self.playing = false end
		return { Button = { ActionBarHighlight = { Anim = anim } }, spellBookItemInfo = { actionID = id } }
	end
	SpellBookItemMixin = { UpdateActionBarAnim = function() end }
	ns.Dock.relayout()
	local onDock = DocksForeverSpellMain.spellID
	local early = item(onDock)
	early.UpdateActionBarAnim = SpellBookItemMixin.UpdateActionBarAnim -- made before the hook
	PlayerSpellsFrame = { SpellBookFrame = { PagedSpellsFrame = { EnumerateFrames = function() return ipairs({ early }) end } } }
	fire("ADDON_LOADED", "Blizzard_PlayerSpells")
	local other, mine = item(999001), item(onDock)
	SpellBookItemMixin.UpdateActionBarAnim(other)
	SpellBookItemMixin.UpdateActionBarAnim(mine)
	early:UpdateActionBarAnim()
	expect(onDock and not mine.Button.ActionBarHighlight.Anim.playing and other.Button.ActionBarHighlight.Anim.playing,
		"the spellbook's not-on-a-bar glow stops for a spell on the dock, not for the others")
	expect(not early.Button.ActionBarHighlight.Anim.playing, "also on a book item made before the hook")
	SpellBookItemMixin, PlayerSpellsFrame, hooksecurefunc = nil, nil, nil
end

print("-- keys (Settings > Keys)")
do
	local xml, bad = %BINDINGS%, {}
	for _, row in ipairs(ns.KEY_ROWS) do
		for _, cmd in ipairs({ ns.keyCommands(row) }) do
			if not xml:find('"' .. cmd .. '"', 1, true) then bad[#bad + 1] = cmd end
		end
	end
	for cmd, btn in xml:gmatch('name="(CLICK (%w+):LeftButton)"') do
		if not _G[btn] or not _G["BINDING_NAME_" .. cmd] then bad[#bad + 1] = btn end
	end
	expect(#bad == 0, "every drawer's slot and arrow are in Bindings.xml; every key there is a button with a name"
		.. (#bad > 0 and (": " .. table.concat(bad, ", ")) or ""))
	expect(_G["BINDING_NAME_CLICK DocksForeverMountToggle:LeftButton"]:find("Binek", 1, true)
		and _G["BINDING_NAME_CLICK DocksForeverBombDrawer:LeftButton"]:find("Bomba", 1, true), "the mount and explosives drawers have keys")

	local O = DocksForeverOptions
	if O:IsShown() then O:Hide() end
	ns.Dock.toggleOptions()
	expect(O:IsShown() and #O.pages == 6 and O.pages[O.tab]:IsShown(), "Settings: six tabs, one of them showing")
	O.selectTab(2)
	expect(O.tab == 2 and O.pages[2]:IsShown() and not O.pages[1]:IsShown(), "a tab: its page, the others hidden")
	local onDrawers = false
	for _, cb in ipairs(O.checks) do if cb.key == "showBandage" and cb:GetParent() == O.pages[2] then onDrawers = true end end
	expect(onDrawers, "the bandage drawer's box is on the Drawers tab")
	ns.Dock.toggleKeys()
	local K = DocksForeverKeys
	expect(K and K == O.pages[O.KEYS] and K:IsShown() and O.tab == O.KEYS and not O.pages[2]:IsShown(),
		"/docks tus: Settings on its Keys tab")
	local mount, heal
	for _, b in ipairs(K.buttons) do
		if b.cmd == "CLICK DocksForeverMountToggle:LeftButton" then mount = b end
		if b.cmd == "CLICK DocksForeverHealMain:LeftButton" then heal = b end
	end
	expect(#K.buttons == 2 * #ns.KEY_ROWS and mount and heal and mount._text == "-", "two key buttons a row; the mount drawer has no key yet")
	mount._OnClick(mount, "LeftButton")
	expect(mount._text:find("...", 1, true) and K._kb, "a click: it waits for a key")
	shift = true
	K._OnKeyDown(K, "LSHIFT")
	expect(mount._text:find("...", 1, true) and K._kb, "Shift alone is not a key: still waiting")
	K._OnKeyDown(K, "B")
	shift = false
	expect(GetBindingKey(mount.cmd) == "SHIFT-B" and not K._kb and mount._text == "Shift-B" and savedBindings > 0,
		"Shift + B: the mount drawer's key, saved in the game's key bindings")
	mount._OnClick(mount, "LeftButton")
	K._OnKeyDown(K, "N")
	expect(GetBindingKey(mount.cmd) == "N" and bindings["SHIFT-B"] == nil, "a new key: the old one lets go")
	mount._OnClick(mount, "LeftButton")
	K._OnKeyDown(K, "ESCAPE")
	expect(GetBindingKey(mount.cmd) == "N" and mount._text == "N" and not K._kb, "Esc: cancel, the key stays")
	heal._OnClick(heal, "LeftButton")
	heal._OnClick(heal, "Button4")
	expect(GetBindingKey(heal.cmd) == "BUTTON4", "a mouse button (4) can be the key")
	heal._OnClick(heal, "LeftButton")
	K._OnKeyDown(K, "SPACE")
	expect(shownPopup and shownPopup.which == "DOCKSFOREVER_BIND" and shownPopup.text:find("Jump", 1, true) and bindings.SPACE == "JUMP"
		and GetBindingKey(heal.cmd) == "BUTTON4", "Space jumps: asked first, nothing changes yet")
	StaticPopupDialogs.DOCKSFOREVER_BIND.OnAccept(nil, shownPopup.data)
	expect(bindings.SPACE == heal.cmd and bindings.BUTTON4 == nil and heal._text == "SPACE", "Yes: Space is the heal's key")
	heal._OnClick(heal, "RightButton")
	expect(GetBindingKey(heal.cmd) == nil and heal._text == "-", "right click: no key")
	combat = true
	mount._OnClick(mount, "LeftButton")
	expect(not K._kb and GetBindingKey(mount.cmd) == "N", "in combat a key cannot change")
	combat = false
	bindings.N = nil
	fire("UPDATE_BINDINGS")
	expect(mount._text == "-", "the game's key bindings changed: the window follows")
	O:Hide()
	O.selectTab(1)
	SlashCmdList.DOCKSFOREVER("tus")
	expect(O:IsShown() and K:IsShown() and not O.pages[1]:IsShown(), "/docks tus opens it on the Keys tab")
	SlashCmdList.DOCKSFOREVER("tus")
	expect(not O:IsShown(), "again: it closes")
end

expect(#errors == 0, "no event handler errors")
print("SIM DONE")

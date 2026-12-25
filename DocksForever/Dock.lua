local ADDON, ns = ...

-- The dock: groups left to right (or top to bottom when vertical), in 1 to 4 lines (Settings, the menu, /docks satir):
--   TRINKET         both trinket slots, each with its own drawer of the trinkets in your bags: a click in it puts one
--                   in that slot and never uses it. On a dock of their own at first (Settings > Drawers)
--   SIK KULLANILAN  the items you pinned and the ones you use most
--   BÜYÜ            a shelf: your main spell (Auto Shot, Attack...) on the dock, the others in its drawer
--   YEMEK           a drawer of the buff food in your bags
--   SU              a drawer of water (classes with mana); it glows out of combat when your mana is below half
--   PET YEMEĞİ      a drawer of plain food (hunters): a click feeds your pet; food it refuses leaves the drawer
--   ZEHİR / SİLAH   a drawer of poisons (rogues), sharpening stones, weightstones and oils
--   SINIF           a drawer of your class's own items: a warlock's stones and Soul Shards, the reagents of a class
--   HEAL            a drawer of healing potions and healthstones
--   BANDAJ          a drawer of bandages, next to the heal drawer
--   MANA            a drawer of a mage's mana gems and mana potions
--   BİNEK          a shelf: your fixed mount on the dock, the others in its drawer (drag mounts in from the
--                   spellbook or the bags)
--   SCROLL          a shelf: your most used scroll (a mage's Comprehend Scroll) on the dock, all scrolls in its list
--   MESLEK          a drawer of the professions you know: a click opens one's window (Fishing fishes)
-- Every drawer has one of its items on the dock (a click uses it) and a small arrow on that slot's corner that
-- opens the drawer with the rest. Minimized, the dock is a toolbox of up to 3 buttons chosen in Settings. Nothing on
-- screen is there for moving: hold Alt over the dock and drag it (right click: the menu), or drag it in Edit Mode.
-- Settings: the game's addon menu or /docks. Shift + drag anything onto another of its kind (a frequent item, a food
-- in its drawer, a mount...): they swap places; onto the slot on the dock, it goes on the dock.
-- Popups open away from the dock (toward the middle of the screen) and grow over it, toward its middle; they are
-- clamped to the screen. The "forever" look follows WoW Forever's own UI: a dark brown panel in a bronze-gold bevel,
-- and the game's own slot frame (the bag bar's) around the icons when the client has it.
-- Item and spell buttons are secure action buttons, so they work in combat; what is ON them (and where the dock sits)
-- changes only out of combat: a change in combat waits for PLAYER_REGEN_ENABLED. Drawers open and close in combat
-- too (secure handlers); the game closes one 15 seconds after the mouse leaves it.
local Dock = {}
ns.Dock = Dock

local T, L, secret = ns.T, ns.L, ns.secret
local Parser = ns.Parser
local Core, db

local SIZE, GAP, GROUP_GAP, PAD, LABEL_H = 36, 4, 12, 8, 14
-- the buttons' middle from a dock's bottom edge, the padding and the buttons' size (Skins.lua: what it draws by them)
ns.Skins.mid, ns.Skins.pad, ns.Skins.size = PAD + SIZE / 2, PAD, SIZE
local CORNER = 16      -- the drawer button on a slot's corner
local LINE_GAP = GAP   -- between two lines of buttons on the dock (rows; columns when vertical): an even grid
local POP_PAD = 6      -- inside a popup, around its buttons
local PER_LINE = 6     -- buttons in one line of a drawer; more start the next line
local DRAWER_OPEN = 15 -- seconds a drawer stays open after the mouse leaves it
local DRAWER_PEEK = 1  -- a drawer opened by Shift + hover: seconds it stays open after the mouse leaves it and its slot
-- The docks, their drawers and the quest bar: in the action bars' strata, over them (their key and count texts are at
-- level 500, the bar art lower) and under every window the game opens (spellbook, bags, character, map: it raises a
-- window over everything in its strata when it opens it). The menus and Settings: DIALOG.
local STRATA = "MEDIUM"
local LEVEL = 520
local FONT = "Fonts\\FRIZQT__.TTF"
local NUM_FONT = "Fonts\\ARIALN.TTF"
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
local WHITE = "Interface\\Buttons\\WHITE8X8"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local ADDON_ICON = ns.LOGO
local EMPTY_TRINKET = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"
local ARROW_UP = "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up"
local ARROW_DOWN = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"
local PLUS = "Interface\\Buttons\\UI-PlusButton-Up"

-- The looks (Skins.lua; Settings > Görünüm, the dock's menu or /docks tema): "forever", WoW Forever's own UI (a dark
-- brown panel in a bronze-gold bevel, the game's slot frame), the game's own action bar, the frames of each WoW era
-- (the ones this client has the art of) and two plain ones, "bronze" and "navy" (like Portal Forever).
local THEMES = ns.Skins.BY
local THEME_ORDER = ns.Skins.KEYS
local GOLD = { 0.95, 0.78, 0.25 }
local PET_ICON = "Interface\\Icons\\INV_Box_PetCarrier_01"
local MOUNT_ICON = "Interface\\Icons\\Ability_Mount_RidingHorse"
local function theme()
	local s = THEMES[ns.db and ns.db.theme]
	return (s and ns.Skins.ok(s)) and s or THEMES.forever
end
local PANEL_BACKDROP = {
	bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- The restricted snippets of the popup toggles (they run in the game's secure environment, in combat too; the sim
-- compiles them). Opening one closes the others ("other1".."otherN"): one drawer is open at a time.
local function snippet(autoHide)
	return [=[
		local pop = self:GetFrameRef("pop")
		if pop:IsShown() then
			pop:Hide()
			self:SetAttribute("pinned", false)
		elseif self:GetAttribute("ready") then -- (its key, with nothing in the drawer or its slot not on a dock: nothing)
			for i = 1, self:GetAttribute("others") or 0 do
				local other = self:GetFrameRef("other" .. i)
				if other and other:IsShown() then other:Hide() end
			end
			pop:Show()
			self:SetAttribute("pinned", true)
]=] .. (autoHide and ("\t\t\tpop:RegisterAutoHide(" .. DRAWER_OPEN .. ")\n")
		or (type(UnregisterAutoHide) == "function" and "\t\t\tpop:UnregisterAutoHide()\n" or "")) .. [=[
		end
	]=]
end
-- Shift + hover over a slot opens its drawer (a plain hover where its drawer button's "hover" is set: the scroll slot
-- holding Comprehend Scroll). Wrapped around the slot's OnEnter (self: the slot, owner: its drawer button, the
-- header), or run on the drawer button when Shift goes down over the slot (out of combat).
ns.SNIPPETS = {}
ns.SNIPPETS.peek = [=[
	local shift = (IsShiftKeyDown and IsShiftKeyDown()) or (SecureCmdOptionParse and SecureCmdOptionParse("[mod:shift] 1"))
	if not (shift or owner:GetAttribute("hover")) or not owner:GetAttribute("peek") then return end
	local pop = owner:GetFrameRef("pop")
	if pop:IsShown() then return end
	for i = 1, owner:GetAttribute("others") or 0 do
		local other = owner:GetFrameRef("other" .. i)
		if other and other:IsShown() then other:Hide() end
	end
	pop:Show()
	owner:SetAttribute("pinned", false)
	pop:RegisterAutoHide(]=] .. DRAWER_PEEK .. [=[)
	local slot = owner:GetFrameRef("main")
	if slot then pop:AddToAutoHide(slot) end
]=]
-- An open drawer laid out again under the mouse: the game closes one only while it has the size it measured, so it
-- measures it again (run on the drawer button, out of combat).
ns.SNIPPETS.rehover = [=[
	local pop, slot = self:GetFrameRef("pop"), self:GetFrameRef("main")
	if not pop:IsShown() then return end
	local pinned = self:GetAttribute("pinned")
	pop:RegisterAutoHide(pinned and ]=] .. DRAWER_OPEN .. " or " .. DRAWER_PEEK .. [=[)
	if slot and not pinned then pop:AddToAutoHide(slot) end
]=]
-- The mouse goes onto another button of the dock: a scroll list a hover opened closes at once (one its arrow opened,
-- "pinned", stays). Wrapped around the other buttons' OnEnter (owner: the scroll drawer button), in combat too.
ns.SNIPPETS.unpeek = [=[
	if owner:GetAttribute("pinned") then return end
	local pop = owner:GetFrameRef("pop")
	if pop and pop:IsShown() then pop:Hide() end
]=]
ns.SNIPPETS.toggle, ns.SNIPPETS.drawer = snippet(false), snippet(true)
-- A key bound with Shift, Ctrl or Alt clicks the button with that modifier held, and there it would do what that
-- modifier does for the mouse (Shift: nothing, it drags; Ctrl: conjure). Such a click, the mouse not on the button,
-- comes as another mouse button ("Key") with the plain left click's action. Wrapped around OnClick, in combat too.
ns.SNIPPETS.key = [=[
	if button ~= "LeftButton" or not IsModifierKeyDown() or (self:IsVisible() and self:IsUnderMouse()) then return end
	self:SetAttribute("*type-Key", self:GetAttribute("type1"))
	self:SetAttribute("*item-Key", self:GetAttribute("item1"))
	self:SetAttribute("*spell-Key", self:GetAttribute("spell1"))
	self:SetAttribute("*unit-Key", self:GetAttribute("unit1"))
	self:SetAttribute("*macrotext-Key", self:GetAttribute("macrotext1"))
	self:SetAttribute("*target-slot-Key", self:GetAttribute("target-slot1"))
	return "Key"
]=]
-- The totem bar's tab (the "edge" drawer arrow; its "edge" attribute set while it is one) shows while the mouse is on
-- its slot or on it, and while its drawer is open, like the game's: wrapped around the slot's OnEnter and OnLeave and
-- the tab's own OnLeave (owner: the tab), in combat too. Hidden, it takes no clicks.
ns.SNIPPETS.edgeEnter = [=[
	if owner:GetAttribute("edge") then owner:Show() end
]=]
ns.SNIPPETS.edgeLeave = [=[
	if not owner:GetAttribute("edge") or not owner:IsShown() then return end
	local pop, slot = owner:GetFrameRef("pop"), owner:GetFrameRef("slot")
	if (pop and pop:IsShown()) or owner:IsUnderMouse(true) or (slot and slot:IsUnderMouse(true)) then return end
	owner:Hide()
]=]

local wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local dock, cover, options, addMenu, gearMenu, iconButton
local editMode -- the game's Edit Mode is open
local lineCount = 1 -- lines of buttons on the dock now (rows; columns when vertical)
local escFrame -- in the game's Esc list while a drawer is open: Esc closes the drawers
local labels, dividers = {}, {}
Dock.dividers = dividers -- (the sim checks they hide)
-- docks[1]: the dock; 2 to 4: the ones you added (db.extra). docks.cur: the one being laid out, or whose popups and
-- menus open now (useDock).
local docks = {}
Dock.docks = docks
local allButtons = {}     -- every named button (key labels)
local painted = {}        -- every button (theme colours)
local toggles = {}        -- drawer slots and the shelves' corner buttons
local shown = {}          -- the buttons Dock.update and tick refresh
local favButtons, addButtons = {}, {}
local G = {}              -- the popup groups by key: trinket, trinket2, spell, food, ..., mount, companion, scroll
local nextButton
local favIds = {}         -- [itemID] = true for the frequent items on the dock (the add menu skips them)
local bestFood            -- the buff food the Well Fed warning names (the first in the food drawer's order; relayout)
local currentScrolls = {} -- the shelf's entries (Parser.bestScrolls)
local dirty               -- a layout change waits for the end of combat
local buffs = {}          -- [spell name or ID] = expiration time (0 = no end)
local away, grow = "UP", "RIGHT" -- where popups open (away from the dock) and which way they grow along it
local screenGrow = "RIGHT"       -- along the dock toward the middle of the screen (the menus)
local showTip

-- ---------------------------------------------------------------------------------------------
-- Small helpers

local function text(parent, size, r, g, b, flags, justify, font, fontObject)
	local f = parent:CreateFontString(nil, "OVERLAY")
	if fontObject then
		f:SetFontObject(fontObject)
	else
		f:SetFont(font or FONT, size, flags or "")
		f:SetTextColor(r, g, b)
	end
	f:SetJustifyH(justify or "LEFT")
	return f
end

local function setText(f, s) f:SetText(T(s)) end

-- s on font string f, cut letter by letter to w pixels with ".." at the end when it is wider. The width is measured
-- with the box wide open: a font string narrower than its text measures (and shows) only what fits.
function Dock.fitText(f, s, w)
	local t = T(s)
	if f.SetWidth then f:SetWidth(1000) end
	f:SetText(t)
	local function width()
		local v = f.GetUnboundedStringWidth and f:GetUnboundedStringWidth() or (f.GetStringWidth and f:GetStringWidth())
		return type(v) == "number" and v or 0
	end
	if width() <= w then return t end
	while #t > 0 do
		local n = #t
		while n > 1 and t:byte(n) >= 128 and t:byte(n) < 192 do n = n - 1 end -- the last letter's first byte (UTF-8)
		t = t:sub(1, n - 1)
		local cut = t:gsub("[%s/]+$", "")
		f:SetText(cut .. "..")
		if cut == "" or width() <= w then return cut .. ".." end
	end
end

local function backdrop(f, bd, bg, border)
	if not f.SetBackdrop then return end
	f:SetBackdrop(bd)
	if bg then f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
	if border then f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1) end
end

local function atlasExists(name)
	if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
	local ok, info = pcall(C_Texture.GetAtlasInfo, name)
	return ok and info ~= nil
end

local function setAtlas(tex, atlas, natural)
	return atlas ~= nil and tex.SetAtlas ~= nil and pcall(tex.SetAtlas, tex, atlas, natural) == true
end

-- A flat colour (it also clears a gradient).
local function colour(tex, c, a)
	tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
	if tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 1) end
end

-- A vertical gradient from bottom to top (both clients' ways), else the top colour.
local function gradient(tex, bottom, top)
	tex:SetColorTexture(1, 1, 1, 1)
	local ok = false
	if CreateColor and tex.SetGradient then
		ok = pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], bottom[4] or 1),
			CreateColor(top[1], top[2], top[3], top[4] or 1))
	end
	if not ok and tex.SetGradientAlpha then
		ok = pcall(tex.SetGradientAlpha, tex, "VERTICAL", bottom[1], bottom[2], bottom[3], bottom[4] or 1,
			top[1], top[2], top[3], top[4] or 1)
	end
	if not ok then colour(tex, top) end
end

-- Four 1-pixel lines around f, inset pixels inside its edge: top, left, bottom, right.
local function edgeLines(f, inset, sub)
	local t = {}
	for i = 1, 4 do t[i] = f:CreateTexture(nil, "BORDER", nil, sub) end
	t[1]:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
	t[1]:SetPoint("TOPRIGHT", f, "TOPRIGHT", -inset, -inset)
	t[1]:SetHeight(1)
	t[2]:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
	t[2]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", inset, inset)
	t[2]:SetWidth(1)
	t[3]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", inset, inset)
	t[3]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
	t[3]:SetHeight(1)
	t[4]:SetPoint("TOPRIGHT", f, "TOPRIGHT", -inset, -inset)
	t[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
	t[4]:SetWidth(1)
	return t
end

-- WoW Forever's own frame art (its character select list and character creation): a heavy bronze border, a dark
-- brown background, bronze corner brackets. A client without it (Classic Era) gets a drawn bevel instead.
local HEAVY = { bg = "heavybronze-frame-background", border = "heavybronze-frame-basic",
	tl = "heavybronze-horz-cornerbracket-TL", tr = "heavybronze-horz-cornerbracket-TR" }
local heavy
local function hasHeavy()
	if heavy == nil then heavy = atlasExists(HEAVY.bg) and atlasExists(HEAVY.border) end
	return heavy
end

local function makeHeavy(f)
	local h = {}
	h.bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	h.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
	h.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
	setAtlas(h.bg, HEAVY.bg)
	h.border = f:CreateTexture(nil, "BORDER", nil, 1)
	h.border:SetPoint("TOPLEFT", f, "TOPLEFT", -3, 3)
	h.border:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 3, -3)
	setAtlas(h.border, HEAVY.border)
	h.all, h.brackets = { h.bg, h.border }, {}
	if f.brackets then -- the dock: the corner brackets of the character select list, at most 28 pixels wide
		for _, corner in ipairs({ "tl", "tr" }) do
			local t = f:CreateTexture(nil, "BORDER", nil, 2)
			if setAtlas(t, HEAVY[corner], true) then
				local w, hh = t:GetSize()
				if type(w) == "number" and w > 28 and type(hh) == "number" then t:SetSize(28, 28 * hh / w) end
				t:SetPoint(corner == "tl" and "TOPLEFT" or "TOPRIGHT", h.border, corner == "tl" and "TOPLEFT" or "TOPRIGHT", 0, 0)
				h.brackets[#h.brackets + 1] = t
			end
		end
	end
	return h
end

-- The dock, the popups and the menus: one panel look, repainted when the theme changes. "forever": the game's heavy
-- bronze frame, or (without it) a bevel: a black line, a bronze-gold line lit from the top left, a dark line, around
-- dark brown with warm light on top.
local panels = {}
local function paintPanel(f)
	local c = theme()
	-- an era's frame (Skins.lua) in a child frame under f: f's own backdrop, bevel and heavy frame hidden; framed like
	-- WoW Forever's own frame where the game has it (Skins.FIT)
	ns.Skins.fitOn = hasHeavy()
	if ns.Skins.paint(f, c) then
		if f.SetBackdropColor then f:SetBackdropColor(0, 0, 0, 0) end
		if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0, 0, 0, 0) end
		if f.heavy then
			for _, t in ipairs(f.heavy.all) do t:Hide() end
			for _, t in ipairs(f.heavy.brackets) do t:Hide() end
		end
		if f.bevel then
			for _, set in pairs(f.bevel) do
				for _, t in ipairs(set) do t:Hide() end
			end
			f.shade:Hide()
		end
		return
	end
	local bv = c.bevel
	local art = c.heavy and hasHeavy()
	if art and not f.heavy then f.heavy = makeHeavy(f) end
	if f.heavy then
		for _, t in ipairs(f.heavy.all) do t:SetShown(art and true or false) end
		for _, t in ipairs(f.heavy.brackets) do t:SetShown((art and not f.noBrackets) and true or false) end
	end
	local drawn = bv ~= nil and not art
	if f.SetBackdropColor then
		f:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], art and 0 or (f.solid and math.max(0.96, c.panel[4]) or c.panel[4]))
	end
	if f.SetBackdropBorderColor then f:SetBackdropBorderColor(c.edge[1], c.edge[2], c.edge[3], bv and 0 or c.edge[4]) end
	if drawn and not f.bevel then
		f.bevel = { outer = edgeLines(f, 0, 5), mid = edgeLines(f, 1, 6), inner = edgeLines(f, 2, 7) }
		f.shade = f:CreateTexture(nil, "BACKGROUND", nil, 2)
		f.shade:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
		f.shade:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
	end
	if not f.bevel then return end
	for _, set in pairs(f.bevel) do
		for _, t in ipairs(set) do t:SetShown(drawn) end
	end
	f.shade:SetShown(drawn)
	if not drawn then return end
	for _, t in ipairs(f.bevel.outer) do colour(t, bv.outer) end
	for i, t in ipairs(f.bevel.mid) do colour(t, i <= 2 and bv.light or bv.dark) end
	for _, t in ipairs(f.bevel.inner) do colour(t, bv.inner) end
	gradient(f.shade, { c.shade[1], c.shade[2], c.shade[3], 0 }, { c.shade[1], c.shade[2], c.shade[3], 0.32 })
end
local function panel(f, solid)
	f.solid = solid
	backdrop(f, PANEL_BACKDROP)
	paintPanel(f)
	panels[#panels + 1] = f
end

local function tipLine(s, r, g, b)
	GameTooltip:AddLine(T(s), r or 1, g or 1, b or 1, true)
end

-- Group names: on a horizontal dock in one row only (in more rows the buttons sit in an even grid, so a name could
-- not sit over its own group without pushing the next one out of line).
-- C: a dock's settings (db for the main dock); the dock in docks.cur when not given.
local function labelH(C)
	C = C or (docks.cur and docks.cur.cfg) or db
	if C.vertical or C.collapsed or not db.labels or Dock.rows(C) > 1 then return 0 end
	return LABEL_H
end

local function isRogue()
	if not UnitClass then return false end
	local _, class = UnitClass("player")
	return class == "ROGUE"
end

local TITLES = { -- the names over the groups; cut to the group's width with ".." (see Dock.fitText)
	trinket = { "Trinket", "Trinket" },
	favs = { "Sık Kullanılan", "Frequent" },
	quest = { "Görev", "Quest" },
	spell = { "Atak", "Attack" },
	strike = { "Saldırı", "Offense" },
	guard = { "Koruma", "Defense" },
	heal = { "Heal", "Healing" },
	mana = { "Mana Pot", "Mana" },
	bomb = { "Bomba", "Bombs" },
	food = { "Yemek", "Food" },
	water = { "Su/Yemek", "Water/Food" },
	petfood = { "Pet Yemeği", "Pet Food" },
	weapon = { "Silah", "Weapon" },
	poison = { "Zehir", "Poison" },
	bandage = { "Bandaj", "Bandages" },
	mount = { "Binek", "Mounts" },
	companion = { "Süs Peti", "Pets" },
	scroll = { "Scroll", "Scrolls" },
	prof = { "Meslek", "Professions" },
	class = { "Sınıf", "Class" },
}
local function title(key)
	if key == "weapon" and isRogue() then key = "poison" end
	if key == "class" and UnitClass then -- your class's name, as the game writes it (Warlock)
		local ok, name = pcall(UnitClass, "player")
		if ok and type(name) == "string" and not secret(name) then return name end
	end
	local t = TITLES[key]
	return L(t[1], t[2])
end

local function closeHint()
	return L("Kullanmazsan, fare ayrıldıktan " .. DRAWER_OPEN .. " sn sonra kendisi kapanır.",
		"Closes by itself " .. DRAWER_OPEN .. " s after the mouse leaves it.")
end

-- ---------------------------------------------------------------------------------------------
-- Buffs. In combat the game hides auras from addons ("secret"): reading one then is an error. The buffs seen last
-- stay (their end times keep counting down) until the auras can be read again.

local function aurasHidden()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, hidden = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and hidden == true then return true end
	end
	return false
end

-- One buff: true, name, expires, spellId, icon; false when the game refuses it; nil past the last one.
local function readAura(i)
	if C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret then
		local ok, hidden = pcall(C_Secrets.ShouldUnitAuraIndexBeSecret, "player", i, "HELPFUL")
		if ok and hidden == true then return false end
	end
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or secret(a) then return false end
		if type(a) ~= "table" then return nil end
		return true, a.name, a.expirationTime, a.spellId, a.icon
	elseif UnitBuff then
		local ok, n, icon, _, _, _, exp, _, _, _, sid = pcall(UnitBuff, "player", i)
		if not ok or secret(n) then return false end
		if n == nil then return nil end
		return true, n, exp, sid, icon
	end
	return nil
end

-- Well Fed: food gives many buffs, each its own spell, and the client may name it its own way. One key for all of them,
-- found by the known spell IDs, by the icon of the game's Well Fed (Spell_Misc_Food), or by the name.
local FED = "@wellfed"
local isWellFed
do
	local fedIcon
	function isWellFed(name, spellId, icon)
		if spellId ~= nil and ns.WELL_FED[spellId] then return true end
		if icon ~= nil then
			if fedIcon == nil then fedIcon = Core.spellIcon(ns.WELL_FED_SPELL) or false end
			if fedIcon and icon == fedIcon then return true end
			if type(icon) == "string" and icon:lower():find("spell_misc_food", 1, true) then return true end
		end
		return name ~= nil and (name == "Well Fed" or name == Core.wellFedName())
	end
end

local function readBuffs()
	if aurasHidden() then return end
	local fresh, refused = {}, false
	for i = 1, 40 do
		local ok, name, expires, spellId, icon = readAura(i)
		if ok == nil then break end
		if ok then
			local exp = 0
			if not secret(expires) and type(expires) == "number" then exp = expires end
			if secret(name) then name = nil end
			if secret(spellId) then spellId = nil end
			if secret(icon) then icon = nil end
			if name ~= nil then fresh[name] = exp end
			if spellId ~= nil then fresh[spellId] = exp end
			if isWellFed(name, spellId, icon) then
				fresh[FED] = exp
				Core.noteWellFed(name)
			end
		else
			refused = true
		end
	end
	if refused then
		for k, v in pairs(fresh) do buffs[k] = v end -- some were hidden: keep what was known, add what was read
	else
		buffs = fresh
	end
end

-- Seconds left until an expiration time; math.huge for no end; nil when gone.
local function timeLeft(exp)
	if not exp then return nil end
	if exp == 0 then return math.huge end
	local left = exp - GetTime()
	return left > 0 and left or nil
end

-- The buff of a scroll's spell on you.
local function buffLeft(itemID)
	local name, spellID = Core.itemSpell(itemID)
	return timeLeft((spellID and buffs[spellID]) or (name and buffs[name]))
end

local function wellFedLeft() return timeLeft(buffs[FED]) end

-- A spell's buff on you (a protection spell: an armor, a shield), by its ID or name.
local function timeLeftOf(spellID)
	local name = Core.spellName(spellID)
	return timeLeft(buffs[spellID] or (name and buffs[name]))
end

-- ---------------------------------------------------------------------------------------------
-- The Well Fed warning, in the middle of the screen like a raid warning. Settings: on / off (fedWarn), minutes before
-- the end (fedWarnBefore), minutes between reminders while it is missing and buff food is in your bags (fedRepeat).
-- Checked every second (also in combat, from the buffs seen last).

do
	local fed = {} -- had: Well Fed was on you; soon: "ends soon" was said; last: when the last warning was (or the start)

	local function warnOnScreen(s)
		s = T(s)
		if RaidNotice_AddMessage and RaidWarningFrame then
			RaidNotice_AddMessage(RaidWarningFrame, s, { r = 1, g = 0.6, b = 0.1 })
		elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
			UIErrorsFrame:AddMessage(s, 1, 0.6, 0.1)
		end
	end

	function Dock.checkFed()
		if not db then return end
		local now = GetTime()
		if not db.fedWarn or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
			fed.had, fed.soon, fed.last = false, false, now -- dead: the buffs are gone, no "it ended"
			return
		end
		local food = bestFood and Core.itemInfo(bestFood)
		local eat = food and "\n" .. L("Ye: ", "Eat: ") .. food or "" -- on a second line: one line is too long
		local left = wellFedLeft()
		if left then
			local before = (db.fedWarnBefore or 0) * 60
			if left ~= math.huge and before > 0 and left <= before then
				if not fed.soon then
					fed.soon = true
					local m = math.max(1, math.ceil(left / 60))
					warnOnScreen(L("Yemek buff'ın " .. m .. " dk içinde bitiyor", "Well Fed ends in " .. m .. " min") .. eat)
				end
			else
				fed.soon = false -- (eaten again)
			end
			fed.had, fed.last = true, now
			return
		end
		if fed.had then
			fed.had, fed.soon, fed.last = false, false, now
			warnOnScreen(L("Yemek buff'ın bitti!", "Well Fed is gone!") .. eat)
			return
		end
		if not fed.last then fed.last = now end -- not at login: the first reminder comes after fedRepeat minutes
		local every = (db.fedRepeat or 0) * 60
		if every > 0 and bestFood and not InCombatLockdown() and now - fed.last >= every then
			fed.last = now
			warnOnScreen(L("Yemek buff'ın yok!", "No Well Fed!") .. eat)
		end
	end

	-- The sleeping bag's Well-Rested (restWarn): a warning REST_WARN_BEFORE minutes before it ends, one when it ends, and
	-- every restRepeat minutes while it is missing, the bag is in your bags and ready, out of combat, below the top level
	-- (the buff only gives experience). The bag's name on a second line. Death takes the buff away: no "it ended" then.
	-- A character with no sleeping bag in its bags gets none of them.
	local rest = {} -- had: Well-Rested was on you; soon: "ends soon" was said; last: the last reminder (or the start)
	function Dock.restedLeft()
		local left = timeLeftOf(ns.WELL_RESTED_SPELL) or timeLeft(buffs["Well-Rested"])
		if left == math.huge then return nil end
		return left
	end
	local function bagReady() -- the bag in your bags and off its cooldown
		if Core.count(ns.SLEEPING_BAG) <= 0 then return false end
		if not Core.itemCooldown then return true end
		local ok, start, dur = pcall(Core.itemCooldown, ns.SLEEPING_BAG)
		if not ok or secret(start) or secret(dur) or type(start) ~= "number" or type(dur) ~= "number" then return true end
		return start == 0 or start + dur <= GetTime()
	end
	local function topLevel()
		if not UnitLevel then return false end
		local lv, top = UnitLevel("player"), GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
		return type(lv) == "number" and type(top) == "number" and lv >= top
	end
	function Dock.checkRested()
		if not db then return end
		local now = GetTime()
		if not db.restWarn or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or Core.count(ns.SLEEPING_BAG) <= 0 then
			rest.had, rest.soon, rest.last = false, false, now
			return
		end
		local function bagLine(tr, en)
			return "\n" .. L(tr, en) .. (Core.itemInfo(ns.SLEEPING_BAG) or "Cozy Sleeping Bag")
		end
		local left = Dock.restedLeft()
		if left then
			if left <= ns.REST_WARN_BEFORE * 60 then
				if not rest.soon then
					rest.soon = true
					local m = math.max(1, math.ceil(left / 60))
					warnOnScreen(L("Uyku tulumu buff'ın " .. m .. " dk içinde bitiyor", "Well-Rested ends in " .. m .. " min")
						.. bagLine("Yenile: ", "Renew: "))
				end
			else
				rest.soon = false -- (slept on the bag again)
			end
			rest.had, rest.last = true, now
			return
		end
		if rest.had then
			rest.had, rest.soon, rest.last = false, false, now
			warnOnScreen(L("Uyku tulumu buff'ın bitti!", "Well-Rested is gone!") .. bagLine("Kullan: ", "Use: "))
			return
		end
		if not rest.last then rest.last = now end -- not at login: the first reminder comes after restRepeat minutes
		local every = (db.restRepeat or 0) * 60
		if every > 0 and not InCombatLockdown() and now - rest.last >= every and bagReady() and not topLevel() then
			rest.last = now
			warnOnScreen(L("Uyku tulumu buff'ın yok!", "No Well-Rested!") .. bagLine("Kullan: ", "Use: "))
		end
	end
end

-- /docks buff: the buffs on you as the addon reads them, and which one counts as Well Fed (for a screenshot when the
-- food slot shows no time).
function Dock.buffReport()
	local function show(v) if secret(v) then return "?" end return tostring(v) end
	readBuffs()
	local out = {
		L("Aura okuma: ", "Reading auras: ") .. (aurasHidden() and L("gizli (savaş)", "hidden (combat)") or L("açık", "open")),
		L("Yemek buff'ının adı: ", "Well Fed's name: ") .. show(Core.wellFedName()) .. " · " .. ns.WELL_FED_SPELL
			.. L(" simgesi: ", " icon: ") .. show(Core.spellIcon(ns.WELL_FED_SPELL)),
	}
	for i = 1, 40 do
		local ok, name, _, spellId, icon = readAura(i)
		if ok == nil then break end
		if ok then
			local fedOne = not secret(name) and not secret(spellId) and not secret(icon) and isWellFed(name, spellId, icon)
			out[#out + 1] = i .. ". " .. show(name) .. " · id " .. show(spellId) .. L(" · simge ", " · icon ") .. show(icon)
				.. (fedOne and L("  << yemek buff'ı", "  << Well Fed") or "")
		else
			out[#out + 1] = i .. ". " .. L("(oyun gizledi)", "(hidden by the game)")
		end
	end
	local left = wellFedLeft()
	out[#out + 1] = L("Yemek buff'ı: ", "Well Fed: ") .. (left and (left == math.huge and "+" or Parser.fmtTime(left)) or L("yok", "none"))
	local rest = Dock.restedLeft()
	if rest or Core.count(ns.SLEEPING_BAG) > 0 then -- (no sleeping bag: no line for it)
		out[#out + 1] = L("Uyku tulumu buff'ı: ", "Well-Rested: ") .. (rest and Parser.fmtTime(rest) or L("yok", "none"))
	end
	return out
end

-- Seconds left on the temporary enchants (poisons, stones, oils) of the main hand and the off hand; nil: none.
local function weaponEnchants()
	local function left(has, ms)
		if secret(has) or secret(ms) or not has or type(ms) ~= "number" or ms <= 0 then return nil end
		return ms / 1000
	end
	if C_Item and C_Item.GetWeaponEnchantInfo then -- WoW Forever: a list for each hand; the one that ends first
		local function hand(slot)
			local ok, list = pcall(C_Item.GetWeaponEnchantInfo, slot)
			if not ok or secret(list) or type(list) ~= "table" then return nil end
			local first
			for _, e in pairs(list) do
				local t = type(e) == "table" and left(e.hasEnchant, e.timeLeft) or nil
				if t and (not first or t < first) then first = t end
			end
			return first
		end
		return hand(0), hand(1) -- (Enum.WeaponSlot: MainHand, OffHand)
	end
	if not GetWeaponEnchantInfo then return nil, nil end
	local ok, hasMain, mainExp, _, _, hasOff, offExp = pcall(GetWeaponEnchantInfo)
	if not ok then return nil, nil end
	return left(hasMain, mainExp), left(hasOff, offExp)
end

-- Water: drinking now (the Drink buff), and your mana.
local function drinkLeft() return timeLeft(buffs[Core.spellName(ns.DRINK_SPELL) or "Drink"]) end

-- A buff your class keeps on itself (ns.CLASS_UPKEEP) that is not on you: the first of the given spells (the protection
-- drawer's) of such a family. nil when none is missing, in combat, dead, or while the game hides the auras. (A spell
-- you took out of the drawer: no reminder for it. Nor with Buff Up Forever on: it shows your missing buffs itself.)
function Dock.missingUpkeep(ids)
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	if loaded and loaded("BuffUpForever") then return nil end
	if InCombatLockdown() or aurasHidden() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return nil end
	for _, family in ipairs(ns.CLASS_UPKEEP[Core.playerClass() or ""] or {}) do
		local names, on = {}, false
		for _, first in ipairs(family) do
			local n = Core.spellName(first)
			if n then
				names[n] = true
				if buffs[n] then on = true end
			end
		end
		if not on then
			for _, id in ipairs(ids) do
				if names[Core.spellName(id) or ""] then return id end
			end
		end
	end
	return nil
end

local function manaPercent()
	if not (UnitPower and UnitPowerMax) then return nil end
	local ok, cur = pcall(UnitPower, "player", 0)
	local ok2, max = pcall(UnitPowerMax, "player", 0)
	if not (ok and ok2) or secret(cur) or secret(max) or type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
	return cur / max
end

-- The water drawer glows out of combat while your mana is below half and you are not drinking.
local function manaLow()
	if InCombatLockdown() then return false end
	local p = manaPercent()
	return p ~= nil and p < 0.5 and not drinkLeft()
end

-- The pet's happiness: 3 happy, 2 content, 1 unhappy; 0 unknown; nil: no pet.
local function petHappiness()
	if not UnitExists then return nil end
	local ok, has = pcall(UnitExists, "pet")
	if not ok or secret(has) or not has then return nil end
	local mood = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness -- (WoW Forever: only C_PetInfo's)
	if not mood then return 0 end
	local ok2, h = pcall(mood)
	if not ok2 or secret(h) or type(h) ~= "number" then return 0 end
	return h
end

-- The pet food drawer glows out of combat while your pet is not happy.
local function petUnhappy()
	if InCombatLockdown() then return false end
	local h = petHappiness()
	return h ~= nil and h > 0 and h < 3
end

-- (only scrolls that leave a buff on you, Core.scrollBuffs: not an attack, weapon, teleport or lock scroll)
function Dock.buffScrolls()
	local out = {}
	for _, s in ipairs(currentScrolls) do
		if (s.kind or 3) == 3 and s.buff ~= false then out[#out + 1] = s end
	end
	return out
end

local function nextScroll()
	return Parser.nextScroll(Dock.buffScrolls(), function(s) return buffLeft(s.id) ~= nil end,
		function(s) return Core.count(s.id) end)
end

-- Trinkets: true when it has a Use: and it is ready; false on cooldown; nil (no Use:, empty, or hidden in combat).
local function trinketReady(slot)
	local id = Core.equippedTrinket(slot)
	if not (id and Core.itemSpell(id)) then return nil end
	if not GetInventoryItemCooldown then return true end
	local s, d = GetInventoryItemCooldown("player", slot)
	if secret(s) or secret(d) then return nil end
	return not (type(s) == "number" and type(d) == "number" and s > 0 and d > 1.5)
end

-- The slot the key "The trinket with a Use:" uses (before 0.4.0 "The trinket on the dock", when the dock had only one):
-- the one you had put on the dock then, else the first with a Use:, else the first slot.
function Dock.useTrinketSlot()
	if db.mainTrinket and Core.equippedTrinket(db.mainTrinket) then return db.mainTrinket end
	for _, slot in ipairs(ns.TRINKET_SLOTS) do
		local id = Core.equippedTrinket(slot)
		if id and Core.itemSpell(id) then return slot end
	end
	return ns.TRINKET_SLOTS[1]
end

local function trinketState(slot)
	local id = Core.equippedTrinket(slot)
	if not id then return L("boş", "empty"), 0.6, 0.6, 0.6 end
	if not Core.itemSpell(id) then return L("pasif", "passive"), 0.6, 0.6, 0.6 end
	local r = trinketReady(slot)
	if r then return L("hazır", "ready"), 0.4, 1, 0.4 end
	if r == false then return L("bekliyor", "on cooldown"), 1, 0.6, 0.2 end
	return "", 1, 1, 1
end

-- Auto Shot, Shoot or Attack switched on.
local function spellActive(id)
	local function says(fn, what)
		if not (fn and what) then return false end
		local ok, on = pcall(fn, what)
		return ok and not secret(on) and on and true or false
	end
	local S = C_Spell or {} -- (WoW Forever has only these)
	return says(S.IsAutoRepeatSpell, id) or says(S.IsCurrentSpell, id)
		or says(not S.IsAutoRepeatSpell and IsAutoRepeatSpell, Core.spellName(id)) or says(not S.IsCurrentSpell and IsCurrentSpell, id)
end

-- ---------------------------------------------------------------------------------------------
-- Buttons: square icons in a frame, hotkey and count in the game's number fonts. In the "forever" look the frame is
-- the game's own: the bag bar's slot frame (an atlas) copied with its size and offset, or the action bars' icon frame;
-- a client without them gets a drawn bronze-gold frame.

local skin -- { atlas, w, h, dx, dy (relative to the button), source }; false: none found

local function copySlotFrame(name)
	local src = _G[name]
	local tex = src and src.GetNormalTexture and src:GetNormalTexture()
	local atlas = tex and tex.GetAtlas and tex:GetAtlas()
	if type(atlas) ~= "string" or atlas == "" then return nil end
	local bw, bh = src:GetSize()
	local w, h = tex:GetSize()
	if not (type(bw) == "number" and bw > 0 and type(bh) == "number" and bh > 0 and type(w) == "number" and w > 0) then return nil end
	if w / bw > 2.5 or w / bw < 0.8 then return nil end
	local dx, dy = 0, 0
	local cx, cy = src:GetCenter()
	local tx, ty = tex:GetCenter()
	if cx and tx then dx, dy = (tx - cx) / bw, (ty - cy) / bh end
	-- vis: how much of the art's width its frame fills (the bag slot's: 89 of 92 px)
	return { atlas = atlas, w = w / bw, h = (h or w) / bh, dx = dx, dy = dy, source = name, vis = 89 / 92 }
end

-- The rest of the game's button (its action bars'): the slot art behind the icon, the hover light (also its "on"
-- look) and the mask that rounds the icon's corners.
local PARTS = { slot = "UI-HUD-ActionBar-IconFrame-Slot", over = "UI-HUD-ActionBar-IconFrame-Mouseover",
	mask = "UI-HUD-ActionBar-IconFrame-Mask" }

local function findSkin()
	if skin ~= nil then return skin or nil end
	skin = copySlotFrame("CharacterBag0Slot") or copySlotFrame("MainMenuBarBackpackButton") or false
	if not skin and atlasExists("UI-HUD-ActionBar-IconFrame") then
		skin = { atlas = "UI-HUD-ActionBar-IconFrame", w = 1, h = 1, dx = 0, dy = 0, source = "ActionButton", vis = 44 / 46 }
	end
	if skin then
		for k, atlas in pairs(PARTS) do
			if atlasExists(atlas) then skin[k] = atlas end
		end
	end
	return skin or nil
end

-- A look's button frame: "slot" the bag bar's (above), "bar" the action bars', "classic" the old quick slot; nil: drawn.
function Dock.buttonSkin(c)
	if c.button == "slot" then return findSkin() end
	if c.button == "bar" then return ns.Skins.barButton() end
	if c.button == "classic" then return ns.Skins.classicButton() end
	if c.button == "socket" then return ns.Skins.socketButton() end
	if c.button == "plunder" then return ns.Skins.plunderButton() end
	return nil
end

-- A framed look's button as WoW Forever's own (Skins.FIT for the frames): its frame as large as Forever's bag slot
-- frame, its icon showing as much as Forever's (masked, the middle ICON_WINDOW of the button shows). The factor for
-- the look's frame; 1: its own size (Forever, the strips, a client without Forever's frame).
Dock.ICON_WINDOW = 0.63 -- the action bars' icon mask stretched over the icon: its opening, 40 of its 64 px
function Dock.buttonFit(c, s)
	if not s or c.button == "slot" or not c.frame or c.frame.strip then return 1 end
	local f = findSkin()
	if not (f and f.w and s.w and s.w > 0) then return 1 end
	return (f.w * (f.vis or 1)) / (s.w * (s.vis or 1))
end

-- The rim: bronze (lit from the top in the "forever" look), gold while the button is active (Auto Shot on...).
local function setRim(b, gold)
	gold = gold and true or false
	local key = tostring(ns.db and ns.db.theme) .. tostring(gold) .. tostring(b.skinned)
	if b.rimKey == key then return end
	b.rimKey, b.gold = key, gold
	local c = theme()
	if b.skinned then
		b.activeTex:SetShown(gold)
		return
	end
	b.activeTex:Hide()
	if gold then
		colour(b.rim, GOLD)
	elseif c.rimLow then
		gradient(b.rim, c.rimLow, c.rim)
	else
		colour(b.rim, c.rim)
	end
end

local function paintButton(b)
	local c = theme()
	local s = Dock.buttonSkin(c)
	local k = Dock.buttonFit(c, s)
	local square = k ~= 1 and s and not s.mask -- square icons, cut to Forever's window
	b.icon:ClearAllPoints()
	b.slotBg:ClearAllPoints()
	if s then
		if not b.frame then b.frame = b:CreateTexture(nil, "OVERLAY", nil, -2) end
		if s.file then
			b.frame:SetTexture(s.file)
			b.frame:SetTexCoord(0, 1, 0, 1)
		else
			b.frame:SetTexCoord(0, 1, 0, 1)
			setAtlas(b.frame, s.atlas)
		end
		local w, h = b:GetSize()
		w, h = w or SIZE, h or SIZE
		b.frame:ClearAllPoints()
		b.frame:SetPoint("CENTER", b, "CENTER", s.dx * w * k, s.dy * h * k)
		b.frame:SetSize(s.w * w * k, s.h * h * k)
		b.frame:Show()
		b.edge:Hide()
		b.rim:Hide()
		-- like the game's buttons: the icon fills the slot under the frame, corners masked, the slot art behind it
		if square then
			b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
			b.icon:SetSize(w * Dock.ICON_WINDOW, h * Dock.ICON_WINDOW)
		else
			b.icon:SetAllPoints(b)
		end
		if s.slotW then -- a slot larger than the button (the old main bar's socket, Plunderstorm's)
			b.slotBg:SetPoint("CENTER", b, "CENTER", (s.slotDx or 0) * w * k, (s.slotDy or 0) * h * k)
			b.slotBg:SetSize(s.slotW * w * k, s.slotH * h * k)
		elseif k ~= 1 then -- under the smaller frame
			b.slotBg:SetPoint("CENTER", b, "CENTER", 0, 0)
			b.slotBg:SetSize(w * k, h * k)
		else
			b.slotBg:SetAllPoints(b)
		end
		if s.slotFile then
			b.slotBg:SetTexture(s.slotFile)
			b.slotBg:SetTexCoord(s.slotCoords[1], s.slotCoords[2], s.slotCoords[3], s.slotCoords[4])
			b.slotBg:SetVertexColor(1, 1, 1, 1)
		elseif setAtlas(b.slotBg, s.slot) then
			b.slotBg:SetVertexColor(1, 1, 1, 1)
		else
			b.slotBg:SetColorTexture(c.slot[1], c.slot[2], c.slot[3], 1)
		end
		if s.mask and not b.mask and b.CreateMaskTexture then
			local m = b:CreateMaskTexture()
			if m and setAtlas(m, s.mask) then
				m:SetAllPoints(b.icon)
				b.mask = m
			end
		end
		if s.mask and b.mask and not b.masked and b.icon.AddMaskTexture then
			b.icon:AddMaskTexture(b.mask)
			b.masked = true
		elseif not s.mask and b.masked then -- the old quick slot: square icons
			if b.icon.RemoveMaskTexture then b.icon:RemoveMaskTexture(b.mask) end
			b.masked = false
		end
		if s.over then
			setAtlas(b.hlTex, s.over)
			setAtlas(b.activeTex, s.over)
		else
			b.hlTex:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
			b.hlTex:SetTexCoord(0, 1, 0, 1)
			b.activeTex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
			b.activeTex:SetTexCoord(0, 1, 0, 1)
		end
	else
		if b.frame then b.frame:Hide() end
		b.edge:Show()
		b.rim:Show()
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
		b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
		b.slotBg:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
		b.slotBg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
		b.slotBg:SetColorTexture(c.slot[1], c.slot[2], c.slot[3], 1)
		if b.masked and b.icon.RemoveMaskTexture then b.icon:RemoveMaskTexture(b.mask) end
		b.masked = false
		b.hlTex:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		b.hlTex:SetTexCoord(0, 1, 0, 1)
		b.activeTex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		b.activeTex:SetTexCoord(0, 1, 0, 1)
	end
	if not b.keepCoords then
		local cut = (1 - Dock.ICON_WINDOW) / 2
		if b.masked then
			b.icon:SetTexCoord(0, 1, 0, 1)
		elseif square then -- the part of the icon Forever's mask shows
			b.icon:SetTexCoord(cut, 1 - cut, cut, 1 - cut)
		else
			b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		end
	end
	b.skinned = s ~= nil
	b.windowed = b.masked or square or false -- only the icon's middle shows (Dock.ICON_WINDOW)
	if b.worn then Dock.fitWorn(b) end
	b.rimKey = nil
	setRim(b, b.gold)
end

local function makeButton(name, parent, template, size)
	size = size or SIZE
	local tpl = (template == true and "SecureActionButtonTemplate") or (type(template) == "string" and template) or nil
	local b = CreateFrame("Button", name, parent, tpl)
	b:SetSize(size, size)
	if template == true then
		-- both down and up: the game acts on the one its "cast on key down" option picks; our own handlers act on up
		b:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp", "RightButtonDown")
		if name and SecureHandlerWrapScript then -- (first: our own handlers are hooked onto it afterwards)
			Dock.keyHeader = Dock.keyHeader or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
			pcall(SecureHandlerWrapScript, b, "OnClick", Dock.keyHeader, ns.SNIPPETS.key)
		end
	else
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	b.edge = b:CreateTexture(nil, "BACKGROUND", nil, 0) -- a dark outer line
	b.edge:SetColorTexture(0, 0, 0, 1)
	b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
	b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
	b.rim = b:CreateTexture(nil, "BACKGROUND", nil, 1) -- the rim (bronze, or gold when active)
	b.rim:SetAllPoints()
	b.slotBg = b:CreateTexture(nil, "BACKGROUND", nil, 2) -- the dark slot
	b.slotBg:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
	b.slotBg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local pushed = b:CreateTexture(nil, "OVERLAY")
	pushed:SetColorTexture(0, 0, 0, 0.45)
	pushed:SetAllPoints(b.icon)
	if b.SetPushedTexture then b:SetPushedTexture(pushed) end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	hl:SetAllPoints(b.icon)
	if b.SetHighlightTexture then b:SetHighlightTexture(hl) end
	b.hlTex = hl
	b.activeTex = b:CreateTexture(nil, "OVERLAY", nil, 1) -- active (game frame look): a gold light over the icon
	b.activeTex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.activeTex:SetBlendMode("ADD")
	b.activeTex:SetAllPoints(b.icon)
	b.activeTex:Hide()

	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints(b.icon)
	if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
	if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
	-- the time left on the buff the button gives, in the game's countdown numbers: a cooldown frame that draws only
	-- its numbers (no sweep: the button is not on cooldown)
	b.buffCd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.buffCd:SetAllPoints(b.icon)
	if b.buffCd.SetDrawSwipe then b.buffCd:SetDrawSwipe(false) end
	if b.buffCd.SetDrawEdge then b.buffCd:SetDrawEdge(false) end
	if b.buffCd.SetDrawBling then b.buffCd:SetDrawBling(false) end
	if b.buffCd.SetHideCountdownNumbers then b.buffCd:SetHideCountdownNumbers(false) end

	-- the ready glow, the texts and the marks sit above the cooldown sweep
	local k = size / 36
	b.over = CreateFrame("Frame", nil, b)
	b.over:SetAllPoints()
	b.over:SetFrameLevel((b.cd:GetFrameLevel() or 1) + 2)
	b.over:EnableMouse(false)
	b.glow = b.over:CreateTexture(nil, "OVERLAY")
	b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.glow:SetBlendMode("ADD")
	b.glow:SetVertexColor(1, 0.82, 0.2, 1)
	b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.glow:SetSize(66 * k, 66 * k)
	b.glow:Hide()
	local ok, ag = pcall(b.glow.CreateAnimationGroup, b.glow)
	if ok and ag then -- a slow pulse while a trinket is ready
		pcall(function()
			local a = ag:CreateAnimation("Alpha")
			a:SetFromAlpha(1)
			a:SetToAlpha(0.35)
			a:SetDuration(0.9)
			ag:SetLooping("BOUNCE")
		end)
		b.glowAnim = ag
	end
	b.count = text(b.over, 13, 1, 1, 1, "OUTLINE", "RIGHT", NUM_FONT, NumberFontNormal)
	b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.key = text(b.over, 10, 0.9, 0.9, 0.9, "OUTLINE", "RIGHT", NUM_FONT, NumberFontNormalSmall)
	b.key:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -3)
	b.buff = text(b.over, 10, 1, 1, 1, "OUTLINE", "LEFT", NUM_FONT) -- "+": a buff without an end is on
	b.buff:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 3, 3)
	b.pend = b.over:CreateTexture(nil, "OVERLAY")
	b.pend:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01") -- the watch: waits for the end of combat
	b.pend:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.pend:SetSize(13, 13)
	b.pend:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
	b.pend:Hide()

	b:SetScript("OnEnter", function(self)
		showTip(self)
		Dock.leaveScrolls(self)
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	if name then allButtons[#allButtons + 1] = b end
	painted[#painted + 1] = b
	paintButton(b)
	return b
end

local ACTION_ATTRS = { "type1", "item1", "unit1", "spell1", "target-slot1", "macrotext1", "clickbutton1",
	"type2", "item2", "unit2", "spell2", "target-slot2", "clickbutton2" }

-- What a secure button does: an entry { item = id }, { spell = id } or { slot = inventory slot }, nil for nothing.
-- Out of combat only.
-- opts: unit1/unit2 (on whom), slot1/slot2 (the weapon slot a poison or stone goes on), feed (the item is pet food:
-- the button casts Feed Pet on it).
local function actionOf(b, e, opts)
	local want = {}
	if not e then return want end
	opts = opts or {}
	if e.reagent then -- a reagent your spells use (a class drawer's): only its count, nothing to use
		return want
	elseif e.slot then
		want.type1 = "item"
		want.item1 = tostring(e.slot)
		if b.group then -- right click: the slot's drawer, in combat too (the game clicks its arrow)
			want.type2 = "click"
			want.clickbutton2 = b.group.toggle
		end
	elseif e.bagTrinket then
		-- a trinket in the bags is never used from here: the click closes the drawer (it clicks its arrow, in combat too)
		-- and Dock.trinketClick puts the trinket on
		want.type1, want.type2 = "click", "click"
		want.clickbutton1, want.clickbutton2 = b.group.toggle, b.group.toggle
	elseif e.item and opts.feed then
		want.type1 = "macro"
		want.macrotext1 = "/cast " .. (Core.spellName(ns.FEED_PET) or "Feed Pet") .. "\n/use item:" .. e.item
	elseif e.item then
		local item = "item:" .. e.item
		want.type1 = "item"
		want.item1 = item
		if opts.unit1 then want.unit1 = opts.unit1 end
		if opts.slot1 then want["target-slot1"] = opts.slot1 end
		if opts.unit2 or opts.slot2 then
			want.type2 = "item"
			want.item2 = item
			if opts.unit2 then want.unit2 = opts.unit2 end
			if opts.slot2 then want["target-slot2"] = opts.slot2 end
		end
	elseif e.spell then
		-- an attack or defense spell: a lower rank you put there casts that rank (its tooltip says which: tipRank); the
		-- highest is cast by name. (Not professions, mounts or conjures: always by name.)
		local key = b.group and b.group.key
		local cast
		if key == "strike" or key == "guard" then cast = ns.Ranks.lower(e.spell) end
		want.type1 = "spell"
		want.spell1 = cast or Core.spellName(e.spell) or e.spell
	end
	return want
end

-- Puts it on the button: only what is different from before (a layout goes over every button of every drawer, and most
-- of them stay as they were).
local function assign(b, e, opts)
	b.entry = e
	b.itemID = e and e.item or nil
	b.spellID = e and e.spell or nil
	local have, want = b.attrsSet, actionOf(b, e, opts)
	for _, a in ipairs(ACTION_ATTRS) do
		if not have or have[a] ~= want[a] then b:SetAttribute(a, want[a]) end
	end
	b.attrsSet = want
end

-- What Ctrl + click (button 1 left, 2 right) casts: spell, nil for nothing. Set only when it is another than before.
function Dock.ctrlCast(b, button, spell)
	b.ctrlSet = b.ctrlSet or {}
	local cast = spell and (Core.spellName(spell) or spell) or nil
	if b.ctrlSet[button] == cast then return end
	b.ctrlSet[button] = cast
	b:SetAttribute("ctrl-type" .. button, cast and "spell" or nil)
	b:SetAttribute("ctrl-spell" .. button, cast)
end

local function setGlow(b, on)
	on = on and true or false
	if b.glowOn == on then return end
	b.glowOn = on
	if on then
		b.glow:Show()
		if b.glowAnim and not b.glowAnim:IsPlaying() then b.glowAnim:Play() end
	else
		if b.glowAnim then b.glowAnim:Stop() end
		b.glow:Hide()
	end
end

-- Countdown numbers: the game's own, on its cooldown frames, while its option shows them (Options > Action Bars > Show
-- numbers for cooldowns: CVar countdownForCooldowns). A time on the docks then looks like one on the action bars, and a
-- cooldown hidden from addons in combat still shows its seconds. With that option off: our own text, in the same place.
function Dock.gameNumbers()
	if not GetCVar then return false end
	local ok, v = pcall(GetCVar, "countdownForCooldowns")
	return ok and (v == "1" or v == 1 or v == true)
end

-- spell: the spell the button casts (its cooldown can come as the game's duration object)
local function setCooldown(b, start, dur, enable, spell)
	b.cdStart, b.cdDur, b.cdHidden = nil, nil, nil
	if secret(start) or secret(dur) or secret(enable) then
		-- hidden from addons (cooldowns restricted: combat). The cooldown frame refuses hidden numbers from an addon
		-- (SetCooldown); a spell's cooldown comes as the game's duration object instead, which it takes as it is.
		b.cdHidden = true
		local d = spell and Core.spellCooldownDuration(spell)
		if d and b.cd.SetCooldownFromDurationObject then
			pcall(b.cd.SetCooldownFromDurationObject, b.cd, d, true)
		else
			pcall(b.cd.SetCooldown, b.cd, start, dur)
		end
		return
	end
	local on = type(start) == "number" and type(dur) == "number" and start > 0 and dur > 1.5 and enable ~= 0 and enable ~= false
	if on then
		b.cd:SetCooldown(start, dur)
		b.cdStart, b.cdDur = start, dur
	else
		if b.cd.Clear then b.cd:Clear() else b.cd:SetCooldown(0, 0) end
	end
end

-- One time on a button, always the game's own (no text of ours): its cooldown, the game's sweep, with the game's
-- countdown numbers as its "Show numbers for cooldowns" option says, like the action bars; else the time left on the
-- buff it gives (a scroll's, Well Fed on the food, the weapon's enchant) in the game's countdown numbers, without a
-- sweep. game: Dock.gameNumbers(), read once by tick() for every button.
function Dock.showTime(b, now, game)
	if game == nil then game = Dock.gameNumbers() end
	if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(not game) end
	local cdLeft = b.cdStart and b.cdStart + b.cdDur - now
	if cdLeft and cdLeft <= 0 then cdLeft = nil end
	local buffLeft = not (cdLeft or b.cdHidden) and b.buffEnd and b.buffEnd - now or nil
	if buffLeft and buffLeft <= 0 then buffLeft = nil end
	if buffLeft then
		if not b.buffCdEnd or math.abs(b.buffCdEnd - b.buffEnd) > 0.5 then -- (set again only when the end moves)
			b.buffCdEnd = b.buffEnd
			b.buffCd:SetCooldown(now, buffLeft)
		end
	elseif b.buffCdEnd then
		b.buffCdEnd = nil
		if b.buffCd.Clear then b.buffCd:Clear() else b.buffCd:SetCooldown(0, 0) end
	end
end

-- icon, count (nil: none), start, duration, enabled
local function entryInfo(e)
	if not e then return nil end
	if e.slot then
		local id = Core.equippedTrinket(e.slot)
		local icon = id and ((GetInventoryItemTexture and GetInventoryItemTexture("player", e.slot)) or select(4, Core.itemInfo(id)))
		local s, d, en
		if GetInventoryItemCooldown then s, d, en = GetInventoryItemCooldown("player", e.slot) end
		return icon or EMPTY_TRINKET, nil, s, d, en
	elseif e.item then
		local s, d, en
		if Core.itemCooldown then s, d, en = Core.itemCooldown(e.item) end
		return select(4, Core.itemInfo(e.item)), (not e.bagTrinket) and Core.count(e.item) or nil, s, d, en
	elseif e.spell then
		local s, d, en = Core.spellCooldown(e.spell)
		return Core.spellIcon(e.spell), nil, s, d, en
	end
end

-- Icon, count, cooldown, fade, buff, glow and rim of one button. Any time, in combat too.
local function refreshButton(b)
	local e = b.entry
	if b.represent then e = b.represent() end -- a drawer's slot shows one of its entries
	b.shownEntry = e
	local icon, count, start, dur, enable = entryInfo(e)
	b.icon:SetTexture(icon or b.emptyIcon or QUESTION)
	setCooldown(b, start, dur, enable, e and e.spell)

	local fade, grey = 1, false
	if not e and b.emptyIcon then fade, grey = 0.5, true end -- an empty shelf: drop something on it
	if b.kind == "next" then
		local _, missing = nextScroll()
		b.count:SetText(missing > 0 and missing or "")
		if missing == 0 then fade, grey = 0.45, true end
	elseif type(count) == "number" then
		b.count:SetText(b.noCount and "" or count)
		if count == 0 then fade, grey = 0.45, true end
	else
		b.count:SetText("")
	end
	if e and e.conjure then fade, grey = 0.45, true end -- a mage's conjure spell for what is not in the bags
	if b.extra then -- the class drawer's slot: the count of a reagent (Soul Shards) at its bottom left
		local id = b.extraItem and b.extraItem()
		local n = id and Core.count(id) or 0
		b.extra:SetText((id and n > 0 and not (e and e.item == id)) and n or "")
	end
	-- a buff the button gives: a scroll's buff, Well Fed on the food drawer, the main hand enchant on the weapon drawer.
	-- Its time is written here at once, not left to tick(): a refresh comes on every aura and cooldown event, several
	-- times a second while you eat, and an empty text until the next tick made the time blink.
	b.buffEnd = nil
	local left = b.buffLeft and b.buffLeft(e)
	if left then
		fade = math.min(fade, 0.6)
		if left ~= math.huge then b.buffEnd = GetTime() + left end
	end
	b.buff:SetText(left == math.huge and "+" or "")
	Dock.showTime(b, GetTime())
	b.icon:SetDesaturated(grey)
	b.icon:SetAlpha(fade)
	setGlow(b, b.glows and b.glows(e) or false)
	setRim(b, b.kind == "next" or (e ~= nil and e.spell ~= nil and spellActive(e.spell)))
	b.pend:SetShown(b.pending and b.pending(e) ~= nil or false)
	if b.worn then b.worn:SetShown(e ~= nil and e.slot ~= nil and Core.equippedTrinket(e.slot) ~= nil) end
end

-- A button in a closed drawer, or on a hidden dock: it is not kept up to date, but refreshed when it shows again (its
-- drawer opens: makePop, in combat too; the docks come back: Dock.setHidden).
function Dock.unseen(b)
	local pop, D = b.drawerPop, b.dockAt
	if pop then
		if not pop:IsShown() then return true end
		D = pop:GetParent()
	end
	return D ~= nil and D.dockNo ~= nil and not D:IsShown()
end

-- Seconds on cooldowns and buffs, four times a second.
local function tick()
	if not dock then return end
	local now, game = GetTime(), Dock.gameNumbers()
	for _, b in ipairs(shown) do
		if not Dock.unseen(b) then
			if b.liveGlow then setGlow(b, b.glows(b.shownEntry)) end -- low mana, an unhappy pet
			if (b.cdStart and b.cdStart + b.cdDur <= now) or (b.buffEnd and b.buffEnd <= now) then
				refreshButton(b) -- a cooldown or a buff ended
			elseif b.cdStart or b.buffEnd then
				Dock.showTime(b, now, game)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Directions. A popup opens "away" from the dock (up or down for a horizontal dock, left or right for a vertical
-- one) and grows along it, both toward the middle of the screen, so it stays on the screen.

local VEC = { UP = { 0, 1 }, DOWN = { 0, -1 }, RIGHT = { 1, 0 }, LEFT = { -1, 0 } }
local FLIP = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }
local OPPOSITE = { UP = "DOWN", DOWN = "UP", LEFT = "RIGHT", RIGHT = "LEFT" }
local ROTATION = { UP = 0, LEFT = math.pi / 2, DOWN = math.pi, RIGHT = -math.pi / 2 }

local function vertical(d) return d == "UP" or d == "DOWN" end

local function computeDirs(D)
	D = D or dock
	local right, up = true, true
	local cx, cy = D:GetCenter()
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	if type(cx) == "number" and type(cy) == "number" and type(w) == "number" and type(h) == "number" and w > 0 then
		local s = D:GetScale() or 1
		right, up = cx * s <= w / 2, cy * s <= h / 2
	end
	if (D.cfg or db).vertical then return right and "RIGHT" or "LEFT", up and "UP" or "DOWN" end
	return up and "UP" or "DOWN", right and "RIGHT" or "LEFT"
end

-- Popups and menus open from the dock their slot sits on: its directions and lines of buttons (set by relayout).
local function useDock(D)
	D = D or dock
	docks.cur = D
	away, screenGrow, lineCount = D.away or away, D.screenGrow or screenGrow, D.lineCount or 1
	grow = screenGrow
end

-- The popup corner next to the dock: vertical part, horizontal part.
local function corner()
	local v = vertical(away) and away or grow
	local h = vertical(away) and grow or away
	return (v == "UP" and "BOTTOM" or "TOP"), (h == "RIGHT" and "LEFT" or "RIGHT")
end

-- ---------------------------------------------------------------------------------------------
-- A poison, a bleeding or a disease on you, and what First Aid makes against it (ns.CURES). Out of a fight it comes on the
-- bandage slot by itself (Dock.relayout). In a fight no slot may change, and WoW Forever tells no addon what is on you: the
-- slot keeps its bandage, and a button for the Anti-Venom waits next to the dock beside it, with nothing drawn on it. While
-- you are poisoned the game itself shows our picture over it: its aura container, which takes a kind (it has none for a
-- bleeding; tourniquets and poultices cannot be used in a fight anyway). Nobody may touch such a picture then: it is made
-- and filled before.
do
	local KIND = { Poison = "poison", Disease = "disease" } -- (the game's words, in every language)
	local button, veil, face -- the secure button, the frame over it, the picture in that
	local boxed = false      -- the game shows and hides the picture (its aura container)
	local fighting = false

	local function debuff(i)
		if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
			local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HARMFUL")
			if secret(a) then return true end
			if type(a) ~= "table" then return false end
			return true, a.dispelName, a.spellId
		elseif UnitDebuff then
			local name, _, _, word, _, _, _, _, _, id = UnitDebuff("player", i)
			return secret(name) or name ~= nil, word, id
		end
		return false
	end
	-- [kind] = true for what is on you; nil: the game does not tell now
	function Dock.ails()
		if aurasHidden() then return nil end
		local out = {}
		for i = 1, 60 do
			local ok, is, word, id = pcall(debuff, i)
			if not ok then return nil end
			if not is then break end
			if not secret(id) and id ~= nil and ns.BLEEDS[id] then out.bleed = true end
			if not secret(word) and word ~= nil and KIND[word] then out[KIND[word]] = true end
		end
		return out
	end

	-- The item that belongs on the bandage slot now; nil: none.
	function Dock.cureNow()
		if fighting or not (db and db.showBandage) then return nil end
		local any = false
		for id in pairs(ns.CURE_OF) do any = any or ns.bag[id] ~= nil end
		if not any then return nil end
		local ails = Dock.ails()
		if not ails then return Dock.cureShown end -- (hidden: as it was)
		for _, kind in ipairs(ns.CURE_KINDS) do
			local id = ails[kind] and Core.cureFor(kind)
			if id then return id end
		end
	end

	local function build()
		button = CreateFrame("Button", "DocksForeverCure", G.bandage.main, "SecureActionButtonTemplate")
		button:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
		button:SetSize(SIZE, SIZE)
		button:Hide()
		veil = CreateFrame("Frame", nil, UIParent)
		veil:SetSize(SIZE, SIZE)
		veil:SetPoint("CENTER", button, "CENTER", 0, 0)
		veil:SetFrameStrata(STRATA)
		veil:SetFrameLevel((dock:GetFrameLevel() or 1) + 1) -- (under an open drawer)
		veil:EnableMouse(false)
		veil:SetAlpha(0) -- (never hidden: the game keeps its container up to date)
		local function picture(parent)
			face = makeButton(nil, parent)
			painted[#painted] = nil -- (painted by us: the game may refuse it)
			face:ClearAllPoints()
			face:SetPoint("CENTER", parent, "CENTER", 0, 0)
			face:EnableMouse(false)
		end
		boxed = pcall(function()
			local load = C_AddOns and C_AddOns.LoadAddOn
			if load then pcall(load, "Blizzard_AuraContainer") end
			local box = CreateFrame("AuraContainer", nil, veil, "CustomAuraContainerTemplate")
			box:SetAllPoints(veil)
			box:SetUnit("player")
			box:AddAuraSlot("poison", "HARMFUL", { candidateFilters = { includeDispelTypes = { Poison = true } }, initializeFrame = function(f)
				f:SetAllPoints(veil)
				f:EnableMouse(false)
				picture(f)
			end })
		end) and face ~= nil
		if not face then picture(veil) end
		button.veil, button.face = veil, face
	end

	-- The picture: any time, in a fight too.
	function Dock.cureFace()
		if not button then return end
		local on = fighting and button:IsVisible() and Core.count(button.item) > 0
		if on and not boxed then
			local ails = Dock.ails()
			on = ails ~= nil and ails.poison == true
		end
		veil:SetAlpha(on and 1 or 0)
		if on then pcall(refreshButton, face) end
	end

	-- The last moment a button may change.
	function Dock.fightStarts()
		if not dock or InCombatLockdown() then return end
		fighting = true
		local main = G.bandage.main
		local id = db.showBandage and main:IsShown() and Core.cureFor("poison")
		if id and not button then build() end
		-- (WoW Forever without its container: nothing could show it, an Anti-Venom on the slot stays there)
		if id and not boxed and select(4, GetBuildInfo()) >= 16000 then id = nil end
		if Dock.cureShown and (id or ns.CURE_OF[Dock.cureShown] ~= "poison") then Dock.relayout() end -- the slot gets its bandage back
		if not id then return end
		local D = main.dockAt or dock
		local side = D.away or away
		local x, y = 0, 0
		local mx, my = main:GetCenter()
		local dx, dy = D:GetCenter()
		if type(mx) == "number" and type(dx) == "number" then x, y = mx - dx, my - dy end
		button:ClearAllPoints()
		if vertical(side) then
			button:SetPoint(OPPOSITE[side] == "DOWN" and "BOTTOM" or "TOP", D, side == "UP" and "TOP" or "BOTTOM", x, side == "UP" and 14 or -14)
		else
			button:SetPoint(OPPOSITE[side], D, side, side == "RIGHT" and 14 or -14, y)
		end
		button.item = id
		button:SetAttribute("type1", "item")
		button:SetAttribute("item1", "item:" .. id)
		button:SetAttribute("unit1", "player")
		button:Show()
		veil:SetScale((D:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1))
		face.entry = { item = id, cure = "poison" }
		face.glows = function() return true end
		pcall(paintButton, face)
		pcall(refreshButton, face)
		Dock.cureFace()
	end
	function Dock.fightOver()
		fighting = false
		if not button then return end
		if not InCombatLockdown() then button:Hide() end
		veil:SetAlpha(0)
	end
end

-- From a slot's edge to the dock's edge, on the side popups open: past the other lines of buttons on that side.
-- Line 0 is the top row (the left column when vertical).
local function edgeGap(slot)
	local k = slot and slot.line or 0
	local beyond = (away == "UP" or away == "LEFT") and k or math.max(0, lineCount - 1 - k)
	local gap = PAD + beyond * (labelH() + SIZE + LINE_GAP)
	if away == "UP" then gap = gap + labelH() end
	return gap
end

-- Puts a popup next to a slot: gap away from it, shifted back along the dock by shift.
local function anchorPop(pop, slot, gap, shift)
	local V, H = corner()
	local sV, sH = V, H
	if vertical(away) then sV = FLIP[V] else sH = FLIP[H] end
	local a, g = VEC[away], VEC[grow]
	pop:ClearAllPoints()
	pop:SetPoint(V .. H, slot, sV .. sH, a[1] * gap - g[1] * shift, a[2] * gap - g[2] * shift)
end

-- A button inside a popup: a steps away from the dock, c steps along it (extra pixels along it).
local function cell(pop, b, a, c, extra)
	local V, H = corner()
	local av, gv = VEC[away], VEC[grow]
	local step = SIZE + GAP
	local sx = av[1] ~= 0 and av[1] or gv[1]
	local sy = av[2] ~= 0 and av[2] or gv[2]
	local x = sx * POP_PAD + (av[1] * a + gv[1] * c) * step + gv[1] * (extra or 0)
	local y = sy * POP_PAD + (av[2] * a + gv[2] * c) * step + gv[2] * (extra or 0)
	b:ClearAllPoints()
	b:SetPoint(V .. H, pop, V .. H, x, y)
end

-- A popup's size for `along` cells away from the dock and `across` cells along it.
local function sizePop(pop, along, across, extra)
	local step = SIZE + GAP
	local a = 2 * POP_PAD + along * step - GAP
	local c = 2 * POP_PAD + across * step - GAP + (extra or 0)
	if vertical(away) then pop:SetSize(c, a) else pop:SetSize(a, c) end
end

local function point(tex, dir)
	if tex.SetRotation then
		tex:SetTexture(ARROW_UP)
		pcall(tex.SetRotation, tex, ROTATION[dir])
	else
		tex:SetTexture(dir == "DOWN" and ARROW_DOWN or ARROW_UP)
	end
end

-- The drawer arrow's two looks (Settings: db.drawerArrow). "corner": a small button on the slot's top left corner, the
-- arrow filling it, always there. "edge": the game's totem bar (MultiCastActionBarFrame): a tab with an arrow on the
-- slot's edge on the side its drawer opens (on top for a dock at the bottom of the screen), shown like the game's while
-- the mouse is on the slot or the tab, and while its drawer is open (then its arrow points back, the flyout's close
-- button). In combat the secure SNIPPETS.edgeEnter / edgeLeave show and hide it; out of combat Dock.edgeShow too.
Dock.EDGE_POINT = { UP = "TOP", DOWN = "BOTTOM", LEFT = "LEFT", RIGHT = "RIGHT" }
-- The totem bar's tab (Interface\Buttons\UI-TotemBar, drawn pointing up; 28x18 over the game's 30 px slot, here
-- scaled to ours): "up" opens (the open button), "down" closes (the flyout's close button); its highlight is added over
-- it. inset: how far the tab reaches over the slot (none: it sits on the slot's edge, as in the game).
Dock.TOTEM_ART = { file = "Interface\\Buttons\\UI-TotemBar", l = 0.7734375, r = 0.9921875, up = { 0.328125, 0.3984375 },
	down = { 0.25390625, 0.32421875 }, w = 34, h = 22, inset = 0,
	hl = { l = 0.5625, r = 0.71875, up = { 0.34375, 0.3828125 }, down = { 0.26953125, 0.30859375 }, w = 24, h = 13, blend = "ADD" } }

-- The edge art this client has: the totem bar's; without that file (Classic Era loads no totem bar) the action bars'
-- flyout arrow (UI-HUD-ActionBar-Flyout, 18x7, 4 px out of the slot's edge), turned around while open.
function Dock.edgeArt()
	if Dock.EDGE_ART then return Dock.EDGE_ART end
	local art, missing = Dock.TOTEM_ART, false
	if GetFileIDFromPath then
		local ok, id = pcall(GetFileIDFromPath, art.file)
		missing = ok and id == nil
	end
	local get = missing and C_Texture and C_Texture.GetAtlasInfo
	local a, h = get and get("UI-HUD-ActionBar-Flyout"), get and get("UI-HUD-ActionBar-Flyout-Mouseover")
	if a and a.file then
		art = { file = a.file, l = a.leftTexCoord, r = a.rightTexCoord, up = { a.topTexCoord, a.bottomTexCoord }, w = 18, h = 7, inset = 3 }
		if h and h.file then
			art.hl = { file = h.file, l = h.leftTexCoord, r = h.rightTexCoord, up = { h.topTexCoord, h.bottomTexCoord }, w = 18, h = 7, blend = "BLEND" }
		end
	end
	Dock.EDGE_ART = art
	return art
end

function Dock.placeToggle(t, slot, dir)
	local edge = db.drawerArrow == "edge"
	t:ClearAllPoints()
	t.arrow:ClearAllPoints()
	t.hl:ClearAllPoints()
	t.arrow.edge = edge
	if not edge then
		t:SetSize(CORNER, CORNER)
		t:SetPoint("CENTER", slot, "TOPLEFT", 4, -4)
		t.arrow:SetAllPoints()
		t.arrow:SetTexCoord(0, 1, 0, 1)
		t.hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
		t.hl:SetTexCoord(0, 1, 0, 1)
		t.hl:SetBlendMode("ADD")
		t.hl:SetAllPoints()
		return
	end
	local a = Dock.edgeArt()
	local across = vertical(dir) -- the tab lies along a top or bottom edge
	local w, h = a.w, a.h
	if not across then w, h = h, w end
	local p, v = Dock.EDGE_POINT[dir] or "TOP", VEC[dir] or VEC.UP
	t:SetSize(w, h)
	t:SetPoint(FLIP[p], slot, p, -v[1] * (a.inset or 0), -v[2] * (a.inset or 0))
	t.arrow:SetAllPoints()
	local hl = a.hl or a
	t.hl:SetTexture(hl.file or a.file)
	t.hl:SetBlendMode(hl.blend or "ADD")
	if across then t.hl:SetSize(hl.w, hl.h) else t.hl:SetSize(hl.h, hl.w) end
	t.hl:SetPoint("CENTER")
end

-- The arrow's name in the tooltips: where it sits.
function Dock.arrowName()
	if db.drawerArrow == "edge" then return L("Kenardaki ok", "The arrow on its edge") end
	return L("Köşedeki ok", "The arrow on its corner")
end

-- The art turned to dir with its corners' texture coords (drawn pointing up; no SetRotation).
Dock.EDGE_TURN = {
	UP = function(l, r, t, b) return l, t, l, b, r, t, r, b end,
	DOWN = function(l, r, t, b) return r, b, r, t, l, b, l, t end,
	LEFT = function(l, r, t, b) return r, t, l, t, r, b, l, b end,
	RIGHT = function(l, r, t, b) return l, b, r, b, l, t, r, t end,
}
function Dock.turnEdge(tex, part, dir, open)
	local y = (open and part.down) or part.up
	if open and not part.down then dir = OPPOSITE[dir] end -- one arrow only: turned around
	if tex.SetRotation then pcall(tex.SetRotation, tex, 0) end
	tex:SetTexCoord((Dock.EDGE_TURN[dir] or Dock.EDGE_TURN.UP)(part.l, part.r, y[1], y[2]))
end

-- The tab of toggle t on a dock whose drawers open toward away: its art, and shown while the mouse is on it or its
-- slot, or while its drawer is open.
function Dock.edgeLook(t, away_)
	local a, open = Dock.edgeArt(), t.pop:IsShown()
	t.arrow:SetTexture(a.file)
	Dock.turnEdge(t.arrow, a, away_, open)
	Dock.turnEdge(t.hl, a.hl or a, away_, open)
	Dock.edgeShow(t)
end

-- Out of combat (edgeOn: the slot has a drawer arrow, and it is the tab); in combat the secure snippets do it.
function Dock.edgeShow(t)
	if not (t and t.edgeOn) or InCombatLockdown() then return end
	local slot = t.group and t.group.main
	local on = t.pop:IsShown() or (t:IsShown() and t:IsMouseOver()) or (slot and slot:IsShown() and slot:IsMouseOver())
	if on then t:Show() else t:Hide() end
end

-- Closed, an arrow points where its popup opens; open, back toward the dock.
local function updateArrows()
	for _, t in ipairs(toggles) do
		local a = (t.group and t.group.main.dockAt or dock).away or away -- its own dock's
		if t.arrow.edge then
			Dock.edgeLook(t, a)
		else
			point(t.arrow, t.pop:IsShown() and OPPOSITE[a] or a)
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Popups and their toggles. A toggle is a secure handler: it opens and closes its popup in combat too. A drawer
-- (autoClose) is closed by the game 15 seconds after the mouse leaves it (RegisterAutoHide). Without the secure
-- handlers (an old client) a popup opens out of combat only and a timer closes it.

local function closeLater(pop, sec)
	pop.token = (pop.token or 0) + 1
	local token = pop.token
	C_Timer.After(sec, function()
		if pop.token ~= token or not pop:IsShown() then return end
		if InCombatLockdown() then pop.closeAfterCombat = true else pop:Hide() end
	end)
end

-- A drawer opened by its arrow or key was laid out again with the mouse not on it: the game closes it 15 seconds after the
-- mouse leaves it, and it may never have been there. So it closes after 15 seconds, unless the mouse comes first (then
-- the game closes it as always).
function Dock.closeUntouched(pop)
	local runs = pop.untouched
	pop.untouched = DRAWER_OPEN
	if runs then return end
	local token = pop.token
	local function tick()
		if pop.token ~= token then return end -- (closed since)
		pop.untouched = pop.untouched - 1
		if pop:IsMouseOver() then
			pop.untouched = nil
		elseif pop.untouched > 0 then
			C_Timer.After(1, tick)
		else
			pop.untouched = nil
			if InCombatLockdown() then pop.closeAfterCombat = true else pop:Hide() end
		end
	end
	C_Timer.After(1, tick)
end

-- Another drawer closed the scroll list: it is no longer kept open (db.scrollsOpen). Not when it was not open at all
-- (no scrolls in the bags, its dock minimized): it comes back then.
function Dock.listClosed()
	local g = G.scroll
	if not g then return end
	local open = g.pop:IsShown() and true or false
	if g.wasOpen and not open then db.scrollsOpen = false end
	g.wasOpen = open
end

local function afterToggle(t)
	updateArrows()
	Dock.listClosed() -- (only its own arrow keeps it open: a list a hover opened is not kept)
	if t.onToggle then t.onToggle() end
	if t.pop:IsShown() and t.autoClose and not t.autoHide then closeLater(t.pop, DRAWER_OPEN) end
	if GameTooltip:IsOwned(t) then showTip(t) end
end

-- (a secure frame of its own: the snippets may ask a drawer only while it is protected, and the trinkets' has no
-- secure button in it while they are on their bar)
local function makePop(name)
	local tpl = BD
	if SecureHandler_OnClick then tpl = BD and "SecureFrameTemplate," .. BD or "SecureFrameTemplate" end
	local pop = CreateFrame("Frame", name, dock, tpl)
	pop.skinPad = POP_PAD
	panel(pop)
	pop:SetFrameStrata(STRATA)
	pop:SetFrameLevel((dock:GetFrameLevel() or 1) + 10)
	ns.Skins.level(pop)
	pop:SetClampedToScreen(true)
	pop:Hide()
	pop:SetScript("OnShow", function()
		for _, b in ipairs(shown) do
			if b.drawerPop == pop then refreshButton(b) end -- (closed, they were left as they were: Dock.unseen)
		end
		updateArrows()
		if escFrame and not escFrame:IsShown() then escFrame:Show() end
	end)
	pop:SetScript("OnHide", function()
		pop.closeAfterCombat, pop.untouched = nil, nil
		pop.token = (pop.token or 0) + 1
		updateArrows()
		if not escFrame then return end
		for _, t in ipairs(toggles) do
			if t.pop:IsShown() then return end
		end
		escFrame:Hide()
	end)
	return pop
end

-- The small button on a slot's corner: the slot uses its item, the corner opens the drawer with the rest.
local function makeToggle(name, pop, autoClose)
	local secure = SecureHandler_OnClick ~= nil
	local tpl = secure and "SecureHandlerClickTemplate" or nil
	local t = CreateFrame("Button", name, dock, tpl)
	t:SetSize(CORNER, CORNER)
	t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	t.corner = true
	t.arrow = t:CreateTexture(nil, "ARTWORK")
	t.arrow:SetAllPoints()
	t.hl = t:CreateTexture(nil, "HIGHLIGHT")
	t.hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
	t.hl:SetBlendMode("ADD")
	t.hl:SetAllPoints()
	t:SetScript("OnEnter", function(self)
		Dock.edgeShow(self)
		showTip(self)
		Dock.leaveScrolls(self)
	end)
	t:SetScript("OnLeave", function(self)
		Dock.edgeShow(self)
		GameTooltip:Hide()
	end)
	t.isToggle, t.pop, t.autoClose = true, pop, autoClose
	t.autoHide = secure and autoClose and type(RegisterAutoHide) == "function"
	if secure then
		t:SetFrameRef("pop", pop)
		t:SetAttribute("_onclick", t.autoHide and ns.SNIPPETS.drawer or ns.SNIPPETS.toggle)
		t:HookScript("OnClick", function() afterToggle(t) end)
	else
		t:SetScript("OnClick", function()
			if InCombatLockdown() then
				Core.Print(L("Savaşta açılamıyor; savaştan sonra dene.", "Cannot open in combat; try after combat."))
				return
			end
			if pop:IsShown() then
				pop:Hide()
			elseif t.ready then
				for _, o in ipairs(toggles) do
					if o ~= t and o.pop:IsShown() then o.pop:Hide() end
				end
				pop:Show()
			end
			afterToggle(t)
		end)
	end
	point(t.arrow, away)
	toggles[#toggles + 1] = t
	return t
end

-- Every other dock button closes a scroll list a hover opened when the mouse goes onto it: SNIPPETS.unpeek around its
-- OnEnter, in combat too (once, when the dock is built; out of combat Dock.leaveScrolls does it as well).
function Dock.wrapUnpeek()
	local sg = G.scroll
	if not (sg and SecureHandlerWrapScript and sg.toggle:GetAttribute("_onclick")) then return end
	local function wrap(f)
		if not f or f == sg.main or f == sg.toggle or f.unpeek then return end
		local p = f
		while p do
			if p == sg.pop then return end -- (the list's own buttons)
			p = p.GetParent and p:GetParent()
		end
		local ok, protected = pcall(f.IsProtected, f)
		if not (ok and protected) then return end
		f.unpeek = pcall(SecureHandlerWrapScript, f, "OnEnter", sg.toggle, ns.SNIPPETS.unpeek)
	end
	for _, b in ipairs(allButtons) do wrap(b) end
	for _, t in ipairs(toggles) do wrap(t) end
end

-- Every secure toggle knows the other popups, so its snippet can close them (once, when the dock is built).
local function linkToggles()
	for _, t in ipairs(toggles) do
		if t:GetAttribute("_onclick") then
			local n = 0
			for _, o in ipairs(toggles) do
				if o ~= t then
					n = n + 1
					t:SetFrameRef("other" .. n, o.pop)
				end
			end
			t:SetAttribute("others", n)
		end
	end
end

-- Shift + hover (or Shift pressed over a slot): its drawer opens, and closes DRAWER_PEEK seconds after the mouse leaves
-- it and the slot. Out of combat here; in combat the secure wrapper around the slot's OnEnter does it.
local function peek(g)
	local t = g.toggle
	if not (t and t.peek) or g.pop:IsShown() or InCombatLockdown() then return end
	if t:GetAttribute("_onclick") and SecureHandlerExecute then
		SecureHandlerExecute(t, ns.SNIPPETS.peek)
	else
		for _, o in ipairs(toggles) do
			if o ~= t and o.pop:IsShown() then o.pop:Hide() end
		end
		g.pop:Show()
		closeLater(g.pop, DRAWER_OPEN)
	end
	Dock.listClosed()
end

-- The mouse went onto a dock button (f): a scroll list a hover opened closes when f is not its slot, its arrow or one
-- of its own buttons (the arrow keeps it open: db.scrollsOpen). Out of combat; in combat SNIPPETS.unpeek does it.
function Dock.leaveScrolls(f)
	local sg = G.scroll
	if not (sg and sg.pop:IsShown()) or db.scrollsOpen or InCombatLockdown() then return end
	local p = f
	while p do
		if p == sg.pop or p == sg.main or p == sg.toggle then return end
		p = p.GetParent and p:GetParent()
	end
	sg.away = nil
	sg.pop:Hide()
end

-- Which drawers Shift + hover opens: the ones whose drawer button is on the dock (set by relayout, out of combat).
local function setPeek(t, on)
	t.peek = on and true or false
	if t:GetAttribute("_onclick") then t:SetAttribute("peek", t.peek) end
end

-- Right click on a popup button (or Shift + right click on a shelf's main button).
local function onRight(b, shift)
	local g = b.group
	if not g then return end
	if g.key == "spell" and b.spellID then
		if b.kind ~= "main" then
			db.rangedFirst = b.spellID ~= ns.ATTACK
			Dock.relayout()
		end
	elseif (g.key == "strike" or g.key == "guard") and b.spellID then
		if shift then
			Core.removeFromSpellDrawer(g.key, b.spellID)
		elseif b.kind ~= "main" then
			Core.firstInSpellDrawer(g.key, b.spellID)
		end
		Dock.relayout()
	elseif (g.key == "mount" or g.key == "companion") and b.entry then
		if shift then
			Core.hideInCollection(g.key, b.entry)
		elseif b.kind ~= "main" then
			Core.setCollectionMain(g.key, b.entry)
		end
		Dock.relayout()
	end
end

-- A left click that uses the button's item: not with Shift and the mouse on it (that does nothing, Shift drags). Its
-- key bound with Shift does use it (ns.SNIPPETS.key).
function Dock.usesIt(b, button)
	return button == "LeftButton" and not (IsShiftKeyDown() and b:IsVisible() and b:IsMouseOver())
end

local function popClick(self, button, down)
	if down then return end
	if button == "RightButton" then
		onRight(self, IsShiftKeyDown())
	elseif Dock.usesIt(self, button) and self.group and self.group.autoClose
		and not (self.entry and self.entry.bagTrinket) then -- (a trinket put on: its click has closed the drawer)
		-- used: the drawer closes a moment later (in combat the game's 15 seconds close it)
		if not InCombatLockdown() and self.drawerPop:IsShown() then closeLater(self.drawerPop, 1) end
	end
end

local function mainClick(self, button, down)
	if down or button ~= "RightButton" then return end
	if self.group and self.group.slot then
		Dock.noTrinkets() -- (the drawer is opened by the button itself: actionOf)
	elseif IsShiftKeyDown() then
		onRight(self, true)
	end
end

-- A popup group: a main button on the dock (it uses its item) and the popup with the rest, opened by the arrow on the
-- main button's corner (named ...Drawer for a drawer, ...Toggle for a shelf, as the key bindings know them).
-- mainName: the main button's name, when it is not ...Main.
local function makeGroup(key, name, style, autoClose, max, buttonName, mainName)
	local g = { key = key, current = {}, buttons = {}, list = {}, autoClose = autoClose }
	g.pop = makePop("DocksForever" .. name .. "Pop")
	g.main = makeButton(mainName or ("DocksForever" .. name .. "Main"), dock, true)
	g.main.group, g.main.kind = g, "main"
	g.main:HookScript("OnClick", mainClick)
	g.toggle = makeToggle("DocksForever" .. name .. (style == "drawer" and "Drawer" or "Toggle"), g.pop, autoClose)
	g.toggle.group = g
	-- the totem bar's tab (the "edge" drawer arrow) shows while the mouse is on the slot: the secure snippets (in combat
	-- too), and Dock.edgeShow (out of combat; also a client without secure handlers)
	if g.toggle:GetAttribute("_onclick") and SecureHandlerWrapScript then
		g.toggle:SetFrameRef("slot", g.main)
		SecureHandlerWrapScript(g.main, "OnEnter", g.toggle, ns.SNIPPETS.edgeEnter)
		SecureHandlerWrapScript(g.main, "OnLeave", g.toggle, ns.SNIPPETS.edgeLeave)
		SecureHandlerWrapScript(g.toggle, "OnLeave", g.toggle, ns.SNIPPETS.edgeLeave)
	end
	g.main:HookScript("OnEnter", function() Dock.edgeShow(g.toggle) end)
	g.main:HookScript("OnLeave", function() Dock.edgeShow(g.toggle) end)
	if autoClose then
		-- Shift + hover over the slot opens the drawer: the game's secure wrapper (in combat too); else peek()
		local secure = g.toggle:GetAttribute("_onclick") and SecureHandlerWrapScript and true or false
		if secure then
			g.toggle:SetFrameRef("main", g.main)
			SecureHandlerWrapScript(g.main, "OnEnter", g.toggle, ns.SNIPPETS.peek)
		end
		g.main:HookScript("OnEnter", function()
			if not secure and IsShiftKeyDown() then peek(g) end
			Dock.listClosed()
		end)
	end
	for i = 1, max do
		local b = makeButton(buttonName and buttonName(i) or ("DocksForever" .. name .. i), g.pop, true)
		b.group, b.kind, b.drawerPop = g, "pop", g.pop
		b:HookScript("OnClick", popClick)
		g.buttons[i] = b
	end
	G[key] = g
	return g
end

-- ---------------------------------------------------------------------------------------------
-- Tooltip

local DRAWERS = { trinket = true, spell = true, strike = true, guard = true, heal = true, mana = true, food = true, water = true, petfood = true, weapon = true,
	bandage = true, bomb = true, prof = true, class = true }

-- Everything a drawer holds: the one on the dock and the rest.
local function total(g) return #g.current + (g.main.entry and 1 or 0) end

local function orderHint()
	tipLine(L("Shift + sürükle: başka biriyle yer değiştir (bardakinin üstüne bırak: barda o dursun)",
		"Shift + drag: swap places with another (drop it on the one on the dock: it stays on the dock)"), 0.7, 0.7, 0.7)
end

-- A dock in another part of the screen than the game's tooltip spot (a dock on the left, at the top): its tooltips go
-- next to it, on the side its drawers open (towards the middle of the screen), past the drawer open there, level with
-- the button. false: the dock is by the game's spot (or not known), so the game's spot it is.
function Dock.tipBeside(b)
	local g = b.group
	local p = b.GetParent and b:GetParent()
	local D = b.dockAt or (g and g.main and g.main.dockAt) or (p and p.dockNo and p) or (g and g.main and dock) or nil
	if not (D and D.away and D.screenGrow and UIParent) then return false end
	-- a frame's edges in screen pixels (its scale counted)
	local function rect(f)
		if not (f and f.GetLeft and f.GetEffectiveScale) then return nil end
		local l, r, bot, top, s = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop(), f:GetEffectiveScale()
		for _, v in ipairs({ l or false, r or false, bot or false, top or false, s or false }) do
			if type(v) ~= "number" then return nil end
		end
		return l * s, r * s, bot * s, top * s
	end
	local W, H, us = UIParent:GetWidth(), UIParent:GetHeight(), UIParent:GetEffectiveScale()
	local ts = GameTooltip:GetEffectiveScale()
	if type(W) ~= "number" or type(H) ~= "number" or type(us) ~= "number" or type(ts) ~= "number" or W <= 0 then return false end
	W, H = W * us, H * us
	local dl, dr, dbot, dtop = rect(D)
	if not dl then return false end
	-- the game's spot (bottom right, or where you moved it): where GameTooltip_SetDefaultAnchor put the tooltip
	local pt, rel, rp, x, y = GameTooltip:GetPoint(1)
	if type(pt) ~= "string" then return false end -- on the cursor (the game's setting): the game's way
	local rl, rr, rb, rt = rect(type(rel) == "table" and rel or UIParent)
	if not rl then return false end
	rp = type(rp) == "string" and rp or pt
	local sx = (rp:find("LEFT") and rl) or (rp:find("RIGHT") and rr) or (rl + rr) / 2
	local sy = (rp:find("BOTTOM") and rb) or (rp:find("TOP") and rt) or (rb + rt) / 2
	sx, sy = sx + (tonumber(x) or 0) * ts, sy + (tonumber(y) or 0) * ts
	local cx, cy = (dl + dr) / 2, (dbot + dtop) / 2
	if (sx < W / 2) == (cx < W / 2) and (sy < H / 2) == (cy < H / 2) then return false end
	-- past the dock, or past the drawer open on that side (the one the button is in, or the slot's own)
	local E = D
	local pop = b.drawerPop or (b.kind == "main" and g and g.pop)
	if pop and pop:IsShown() then E = pop end
	local el, er, eb, et = rect(E)
	local bl, br, bb, bt = rect(b)
	if not (el and bl) then return false end
	local A, G, gap = D.away, D.screenGrow, 4 * ts
	local point, px, py
	if A == "RIGHT" or A == "LEFT" then -- a standing dock: beside it, the tooltip's foot (or head) level with the button's
		local up = G == "UP"
		py = up and bb or bt
		if A == "RIGHT" then point, px = (up and "BOTTOM" or "TOP") .. "LEFT", er + gap
		else point, px = (up and "BOTTOM" or "TOP") .. "RIGHT", el - gap end
	else -- a lying dock: above (or under) it, the tooltip's side lined up with the button's
		local right = G == "RIGHT"
		px = right and bl or br
		if A == "UP" then point, py = "BOTTOM" .. (right and "LEFT" or "RIGHT"), et + gap
		else point, py = "TOP" .. (right and "LEFT" or "RIGHT"), eb - gap end
	end
	GameTooltip:ClearAllPoints()
	GameTooltip:SetPoint(point, UIParent, "BOTTOMLEFT", px / ts, py / ts)
	return true
end

-- Our tooltips go where the game puts its own (bottom right, or where you moved it), not over the dock and the screen;
-- by default a bit left of it (Settings: db.tipPos), or next to the button. A dock elsewhere on the screen: next to it
-- (Dock.tipBeside).
local function tipOwner(b)
	local where = db and db.tipPos or "left"
	if where == "button" or not GameTooltip_SetDefaultAnchor then
		-- over the button, clear of its drawer's tab (the totem bar's: on the slot's top edge while the mouse is on it)
		local g, D = b.group, b.dockAt or dock
		local tab = g and b.kind == "main" and g.toggle and g.toggle.edgeOn and D and D.away == "UP"
		GameTooltip:SetOwner(b, "ANCHOR_TOPRIGHT", 0, tab and 12 or 0)
		return
	end
	GameTooltip_SetDefaultAnchor(GameTooltip, b)
	if Dock.tipBeside(b) then return end
	local shift = (where == "left" and 200) or (where == "left2" and 400) or nil
	local p, rel, rp, x, y = GameTooltip:GetPoint(1)
	if shift and p then
		GameTooltip:ClearAllPoints()
		GameTooltip:SetPoint(p, rel, rp, (tonumber(x) or 0) - shift, tonumber(y) or 0)
	end
end

-- On a slot whose drawer holds n more: how to open it
local function cornerHint(n)
	tipLine(Dock.arrowName() .. L(" ya da Shift + üzerine gel: çekmeceyi aç (", ", or Shift + hover: open the drawer (")
		.. n .. ")", 0.7, 0.7, 0.7)
end

-- On the dock's own buttons (not in drawers): how to move the dock D (each dock has its own lock)
local function moveHint(D)
	if (D and D.cfg or db).locked then
		tipLine(L("Alt + sağ tık: menü", "Alt + right click: the menu"), 0.5, 0.5, 0.5)
	else
		tipLine(L("Alt + sürükle: dock'u taşı · Alt + sağ tık: menü", "Alt + drag: move the dock · Alt + right click: the menu"), 0.5, 0.5, 0.5)
	end
	if Dock.dockCount() > 1 then
		tipLine(L("Shift + Alt + sağ tık: bu rafı sonraki dock'a taşı", "Shift + Alt + right click: move this shelf to the next dock"), 0.5, 0.5, 0.5)
	end
end

local function drawerTip(b, g)
	GameTooltip:AddLine(T(L("Çekmece: ", "Drawer: ") .. title(g.key)), 1, 0.82, 0)
	if g.key == "trinket" then
		local id = Core.equippedTrinket(g.slot)
		local state, r, gg, bb = trinketState(g.slot)
		GameTooltip:AddDoubleLine((id and Core.itemInfo(id)) or T(L("Yuva ", "Slot ") .. g.slot), T(state), 1, 1, 1, r, gg, bb)
		tipLine(L("Çantandaki trinketler: tıkladığın bu yuvaya takılır, kullanılmaz.",
			"The trinkets in your bags: the one you click goes in this slot, it is not used."), 0.7, 0.7, 0.7)
	elseif g.key == "food" then
		tipLine(L("Buff veren yemek: ", "Buff food: ") .. total(g))
		local left = wellFedLeft()
		if left then
			tipLine(Core.wellFedName() .. ": " .. (left == math.huge and "+" or Parser.fmtTime(left)), 0.4, 1, 0.4)
		else
			tipLine(Core.wellFedName() .. L(" üstünde değil", ": not on you"), 1, 0.6, 0.2)
		end
	elseif g.key == "weapon" then
		local mh, oh = weaponEnchants()
		tipLine(L("Sağ el: ", "Main hand: ") .. (mh and Parser.fmtTime(mh) or L("yok", "none")), mh and 0.4 or 1, mh and 1 or 0.6, mh and 0.4 or 0.2)
		tipLine(L("Sol el: ", "Off hand: ") .. (oh and Parser.fmtTime(oh) or L("yok", "none")), oh and 0.4 or 1, oh and 1 or 0.6, oh and 0.4 or 0.2)
	elseif g.key == "bandage" then
		tipLine(L("Bandaj, panzehir, turnike: ", "Bandages, Anti-Venoms, tourniquets: ") .. total(g))
	elseif g.key == "prof" then
		tipLine(L("Bildiğin meslek: ", "Professions you know: ") .. total(g))
	elseif g.key == "spell" then
		tipLine(L("Barda biri, çekmecede diğeri (menzilli / yakın)", "One on the dock, the other in the drawer (ranged / melee)"))

	elseif g.key == "strike" or g.key == "guard" then
		tipLine(title(g.key) .. ": " .. total(g) .. L(" büyü", " spells"))
		tipLine(L("Sınıfının büyüleri kendiliğinden gelir. Başkası için büyü kitabından dock'a sürükle: hasar verenler saldırıya, "
			.. "kalkan ve korumalar buraya.", "Your class's spells come by themselves. For another, drag it from your spellbook onto "
			.. "the dock: damage goes to offense, shields and wards to protection."), 0.7, 0.7, 0.7)
	elseif g.key == "class" then
		tipLine(title(g.key) .. ": " .. total(g) .. L(" çeşit", " kinds"))
		local id = b.extraItem and b.extraItem()
		if id then tipLine((Core.itemInfo(id) or "?") .. ": " .. Core.count(id), 0.8, 0.6, 1) end
	elseif g.key == "heal" or g.key == "mana" or g.key == "bomb" then
		tipLine(title(g.key) .. ": " .. total(g) .. L(" çeşit", " kinds"))
	elseif g.key == "water" then
		tipLine(L("Su ve üretilmiş yemek: ", "Water and conjured food: ") .. total(g) .. L(" çeşit", " kinds"))
		if Core.bestConjure(ns.CONJURE_WATER) then
			tipLine(L("Ctrl + sol tık: su üret · Ctrl + sağ tık: yemek üret", "Ctrl + left click: conjure water · Ctrl + right click: food"), 0.6, 0.8, 1)
		end
		local p = manaPercent()
		if p then tipLine(L("Mana: %", "Mana: ") .. math.floor(p * 100 + 0.5) .. L("", "%"), 0.5, 0.7, 1) end
		local left = drinkLeft()
		if left then tipLine(L("İçiyorsun: ", "Drinking: ") .. Parser.fmtTime(left), 0.4, 1, 0.4) end
		tipLine(L("Savaş dışında mana yarının altındaysa parlar.", "Glows out of combat while your mana is below half."), 0.7, 0.7, 0.7)
	elseif g.key == "petfood" then
		local h = petHappiness()
		if h == nil then
			tipLine(L("Petin yanında değil", "Your pet is not out"), 1, 0.6, 0.2)
		else
			local name = UnitName and UnitName("pet")
			if secret(name) then name = nil end
			local moods = { { L("mutsuz", "unhappy"), 1, 0.3, 0.3 }, { L("memnun", "content"), 1, 0.82, 0 }, { L("mutlu", "happy"), 0.4, 1, 0.4 } }
			local m = moods[h]
			GameTooltip:AddDoubleLine(T(name or L("Pet", "Pet")), m and T(m[1]) or "", 1, 1, 1, m and m[2] or 1, m and m[3] or 1, m and m[4] or 1)
			local eats = (C_PetInfo and C_PetInfo.GetPetFoodTypes) or GetPetFoodTypes
			if eats then
				local ok, a, b2, c2, d2, e2, f2 = pcall(eats)
				local diet = ok and (type(a) == "table" and a or { a, b2, c2, d2, e2, f2 }) or {} -- (C_PetInfo's: one table)
				local words = {}
				for _, w in ipairs(diet) do if type(w) == "string" and not secret(w) then words[#words + 1] = w end end
				if #words > 0 then tipLine(L("Yediği: ", "Eats: ") .. table.concat(words, ", "), 0.8, 0.8, 0.8) end
			end
		end
		tipLine(L("Petin yemediği yemek çekmeceden kendiliğinden çıkar.", "Food your pet refuses leaves the drawer by itself."), 0.7, 0.7, 0.7)
	end
	tipLine(b.pop:IsShown() and L("Tıkla: kapat", "Click: close") or L("Tıkla: aç", "Click: open"))
	tipLine(closeHint(), 0.7, 0.7, 0.7)
end

local function itemHints(b, g, e)
	local key = g and g.key
	if b.kind == "quest" then
		tipLine(L("Görev eşyası · Sol tık: kullan", "Quest item · Left click: use"), 1, 0.82, 0)
		tipLine(L("Çantana yenisi gelince burada çıkar; görev alıp götürünce kaybolur.",
			"A new one shows here when it comes into your bags, and goes when the quest takes it."), 0.7, 0.7, 0.7)
		tipLine(L("Shift + sürükle: başka bir görev eşyasıyla yer değiştir", "Shift + drag: swap places with another quest item"), 0.7, 0.7, 0.7)
		if not db.locked then tipLine(L("Alt + sürükle: görev barını taşı", "Alt + drag: move the quest bar"), 0.5, 0.5, 0.5) end
	elseif b.kind == "fav" then
		tipLine(L("Sol tık: kullan", "Left click: use"))
		tipLine(b.pinned and L("Senin eklediğin eşya", "Pinned by you") or L("En çok kullandıklarından öğrenildi", "Learned from your most used items"), 0.7, 0.7, 0.7)
		tipLine(L("Sağ tık: dock'a eşya ekle", "Right click: add an item to the dock"), 0.7, 0.7, 0.7)
		tipLine(L("Shift + sağ tık: dock'tan çıkar", "Shift + right click: take it off the dock"), 0.7, 0.7, 0.7)
		tipLine(L("Shift + sürükle: başka bir eşyayla yer değiştir", "Shift + drag: swap places with another item"), 0.7, 0.7, 0.7)
	elseif b.kind == "next" then
		local s, missing = nextScroll()
		tipLine(L("Her basışta eksik olan bir sonraki scroll'u kullanır.", "Each press uses the next scroll whose buff is missing."))
		if s then
			tipLine(L("Sıradaki: ", "Next: ") .. s.name .. "  (" .. missing .. L(" eksik)", " missing)"))
		else
			tipLine(L("Bütün scroll buff'ları üstünde.", "Every scroll buff is on you."), 0.4, 1, 0.4)
		end
	elseif key == "trinket" and e and e.bagTrinket then
		Dock.bagTrinketTip(e, g.slot)
		tipLine(L("Shift + sürükle: çekmecedeki başka bir trinketle yer değiştir", "Shift + drag: swap places with another trinket in the drawer"), 0.7, 0.7, 0.7)
	elseif key == "trinket" then
		tipLine(L("Sol tık: kullan", "Left click: use"))
		if #Core.bagTrinkets() > 0 then
			tipLine(L("Sağ tık: bu yuvaya başka bir trinket seç", "Right click: choose another trinket for this slot"))
			cornerHint(#g.current)
		else
			tipLine(L("Çantanda takılacak başka trinket yok", "No other trinkets in your bags"), 0.7, 0.7, 0.7)
		end
		local p = e and e.slot and Core.pending(e.slot)
		if p then tipLine(L("Savaş bitince takılacak: ", "Equips after combat: ") .. (Core.itemInfo(p) or p), 1, 0.6, 0.2) end
	elseif key == "scroll" and b.kind == "main" and b.spellID then -- Comprehend Scroll
		tipLine(L("Sol tık: Comprehend Scroll (çözülmemiş bir scroll'u okur)", "Left click: Comprehend Scroll (reads an undeciphered scroll)"))
		tipLine(L("Üzerine gel: scroll'ların açılır; önce atak ve polymorph, sonra silah buff'ları, en sonda teleport",
			"Hover: your scrolls open; attack and polymorph first, then weapon buffs, teleports last"), 0.7, 0.7, 0.7)
		tipLine(Dock.arrowName() .. L(": listeyi açık tut / kapat", ": keep the list open / close it"), 0.7, 0.7, 0.7)
	elseif key == "scroll" then
		if b.kind == "main" then
			tipLine(L("En çok kullandığın scroll", "Your most used scroll"), 1, 0.82, 0)
			tipLine(Dock.arrowName() .. L(": bütün scroll'ları aç / kapat", ": open / close all scrolls"), 0.7, 0.7, 0.7)
		end
		if e and e.item and Core.scrollKind(e.item) == 2 then -- a weapon buff: straight onto the weapon
			Dock.weaponHint()
		else
			tipLine(L("Sol tık: kendine · Sağ tık: hedefine", "Left click: yourself · Right click: your target"))
		end
		if b.kind == "main" then
			tipLine(L("Bir scroll'u buraya Shift + sürükle: barda o dursun", "Shift + drag a scroll here: it stays on the dock"), 0.7, 0.7, 0.7)
		else
			orderHint()
		end
		local left = e and e.item and buffLeft(e.item)
		if left then tipLine(L("Buff üstünde: ", "Buff on you: ") .. (left == math.huge and "+" or Parser.fmtTime(left)), 0.4, 1, 0.4) end
	elseif key == "spell" then
		if b.kind == "main" then tipLine(L("Yakın dövüş ve menzilli atak", "Melee and ranged attack"), 1, 0.82, 0) end
		tipLine(L("Sol tık: aç / kapat", "Left click: start / stop"))
		if b.kind ~= "main" then tipLine(L("Sağ tık: dock'a koy", "Right click: put it on the dock")) end
		if b.kind == "main" and #g.current > 0 then cornerHint(#g.current) end
		tipLine(L("Shift + sürükle: ikisinin yerini değiştir", "Shift + drag: swap the two"), 0.7, 0.7, 0.7)
	elseif key == "strike" or key == "guard" then
		if e and e.upkeep then
			tipLine(L("Bu buff üstünde yok: tıkla, at", "This buff is not on you: click to cast it"), 1, 0.82, 0)
		end
		if b.kind ~= "main" then tipLine(L("Sağ tık: dock'a koy", "Right click: put it on the dock")) end
		tipLine(L("Sol tık: kullan", "Left click: cast"))
		tipLine(L("Shift + sağ tık: çekmeceden çıkar", "Shift + right click: take it out of the drawer"), 0.7, 0.7, 0.7)
		if b.kind == "main" and #g.current > 0 then
			cornerHint(#g.current)
		end
		orderHint()
		tipLine(L("Sınıfının büyüleri kendiliğinden gelir; başkası için büyü kitabından dock'a sürükle",
			"Your class's spells come by themselves; for another, drag it from your spellbook onto the dock"), 0.7, 0.7, 0.7)
	elseif key == "mount" then
		if b.kind == "main" then
			tipLine(L("Sabit binek", "Fixed mount"), 1, 0.82, 0)
		else
			tipLine(L("Sağ tık: sabit binek yap", "Right click: make it the fixed mount"))
		end
		if e then tipLine(L("Sol tık: bin", "Left click: mount")) end
		tipLine(L("Shift + sağ tık: çekmeceden çıkar", "Shift + right click: take it out of the drawer"), 0.7, 0.7, 0.7)
		tipLine(L("Shift + sürükle: başka bir binekle yer değiştir", "Shift + drag: swap places with another mount"), 0.7, 0.7, 0.7)
		tipLine(L("Binek eklemek: büyü kitabından ya da çantandan bu rafa sürükle", "To add a mount: drag it here from your spellbook or bags"), 0.7, 0.7, 0.7)
		if Core.ridingLevel() == 0 then
			tipLine(L("Riding yeteneğin yok: binek yuvası kapalı (40. seviyede bir Riding Instructor öğretir)",
				"No riding skill: the mount slot is off (a Riding Instructor teaches it at level 40)"), 1, 0.3, 0.3)
		elseif (Core.unridable or 0) > 0 then
			tipLine(L("Riding yeteneğinin yetmediği binek: ", "Mounts your riding is not enough for: ") .. Core.unridable
				.. L(" (gizli)", " (hidden)"), 1, 0.6, 0.2)
		end
	elseif key == "companion" then
		if b.kind == "main" then
			tipLine(L("Sabit süs peti", "Fixed companion pet"), 1, 0.82, 0)
		else
			tipLine(L("Sağ tık: sabit süs peti yap", "Right click: make it the fixed pet"))
		end
		if e then tipLine(L("Sol tık: çağır / gönder", "Left click: summon / dismiss")) end
		tipLine(L("Shift + sağ tık: çekmeceden çıkar", "Shift + right click: take it out of the drawer"), 0.7, 0.7, 0.7)
		orderHint()
		tipLine(L("Süs peti eklemek: çantandan ya da büyü kitabından bu rafa sürükle", "To add a pet: drag it here from your bags or spellbook"), 0.7, 0.7, 0.7)
	elseif key == "heal" then
		if e and e.spell then
			tipLine(L("Sol tık: yarat (çantanda Healthstone yok)", "Left click: create it (no healthstone in your bags)"))
		else
			tipLine(L("Sol tık: kullan", "Left click: use"))
		end
		if Core.bestConjure(ns.HEALTHSTONE.spells) then
			tipLine(L("Ctrl + tık: Healthstone yarat", "Ctrl + click: create a healthstone"), 0.6, 0.8, 1)
		end
	elseif key == "mana" then
		local gem = Core.bestConjure(ns.CONJURE_GEM)
		if e and e.spell then
			tipLine(L("Sol tık: üret (bu taş çantanda yok)", "Left click: conjure (this gem is not in your bags)"))
		else
			tipLine(L("Sol tık: kullan", "Left click: use"))
		end
		if gem then tipLine(L("Ctrl + sol tık: ", "Ctrl + left click: ") .. (Core.spellName(gem) or "?"), 0.6, 0.8, 1) end
	elseif key == "bomb" then
		tipLine(L("Sol tık: at (yere nişan al)", "Left click: throw (aim at the ground)"))
	elseif key == "food" then
		tipLine(L("Sol tık: ye", "Left click: eat"))
	elseif key == "water" then
		if e and e.spell then
			tipLine(L("Sol tık: su üret (çantada su yok)", "Left click: conjure water (none in your bags)"))
		elseif e and e.item and Core.isConjuredFood(e.item) then
			tipLine(L("Sol tık: ye", "Left click: eat"))
		else
			tipLine(L("Sol tık: iç", "Left click: drink"))
		end
		local cw, cf = Core.bestConjure(ns.CONJURE_WATER), Core.bestConjure(ns.CONJURE_FOOD)
		if cw then tipLine(L("Ctrl + sol tık: su üret (en yüksek rütbe)", "Ctrl + left click: conjure water (highest rank)"), 0.6, 0.8, 1) end
		if cf then tipLine(L("Ctrl + sağ tık: yemek üret (en yüksek rütbe)", "Ctrl + right click: conjure food (highest rank)"), 0.6, 0.8, 1) end
	elseif key == "petfood" then
		tipLine(L("Sol tık: petine yedir (Feed Pet)", "Left click: feed it to your pet (Feed Pet)"))
		tipLine(L("Petin yemezse bu yemek çekmeceden çıkar.", "If your pet refuses it, it leaves the drawer."), 0.7, 0.7, 0.7)
	elseif key == "weapon" then
		Dock.weaponHint()
	elseif key == "class" then
		if e and e.reagent then
			tipLine(L("Büyülerinin kullandığı reagent: sadece sayısı", "A reagent your spells use: only its count"), 0.7, 0.7, 0.7)
		elseif e and e.spell then
			tipLine(L("Sol tık: yarat (çantanda yok)", "Left click: create it (none in your bags)"))
		else
			tipLine(L("Sol tık: kullan", "Left click: use"))
			local maker = e and e.item and Core.makerOf(e.item)
			if maker then tipLine(L("Ctrl + tık: yenisini yarat", "Ctrl + click: create a new one"), 0.6, 0.8, 1) end
		end
		local id = b.kind == "main" and b.extraItem and b.extraItem()
		if id and not (e and e.item == id) then tipLine((Core.itemInfo(id) or "?") .. ": " .. Core.count(id), 0.8, 0.6, 1) end
	elseif key == "bandage" then
		if e and e.cure then
			tipLine(e.cure == "poison" and L("Zehirlendin: bu onu kaldırır", "You are poisoned: this takes it off")
				or e.cure == "bleed" and L("Kanaman var: bu onu durdurur", "You are bleeding: this stops it")
				or L("Hastalık kaptın: bu onu kaldırır", "You have a disease: this takes it off"), 1, 0.82, 0)
		end
		tipLine(L("Sol tık: kendine · Sağ tık: hedefine", "Left click: yourself · Right click: your target"))
	elseif key == "prof" then
		tipLine(L("Sol tık: meslek penceresini aç (ya da kullan)", "Left click: open its window (or use it)"))
	end
	if DRAWERS[key] and key ~= "trinket" and key ~= "spell" and key ~= "strike" and key ~= "guard" then
		if b.kind == "main" and #g.current > 0 then
			cornerHint(#g.current)
		end
		orderHint()
	end
	local on = b:GetParent()
	if on and on.dockNo then moveHint(on) end
end

-- A spell's rank at the top right of its tooltip, grey, as the game's action bars show it ("Rank 8"): the dock's
-- tooltip (SetSpellByID) leaves it out. Numbered ranks only (not a profession's "Journeyman").
function Dock.tipRank(id)
	local s = ns.Ranks.subtext(id)
	local ok, numbered = pcall(string.match, s or "", "%d")
	if not (ok and numbered) then return end
	local right = _G[(GameTooltip:GetName() or "GameTooltip") .. "TextRight1"]
	if not (right and right.SetText) then return end
	right:SetText(s)
	right:SetTextColor(0.5, 0.5, 0.5)
	right:Show()
end

showTip = function(b)
	local g = b.group
	tipOwner(b)
	if b.corner and DRAWERS[g.key] then
		drawerTip(b, g)
		GameTooltip:Show()
		return
	end
	if b.corner then
		GameTooltip:AddLine(T(title(g.key)), 1, 0.82, 0)
		local n = g.key == "scroll" and #currentScrolls or #g.current
		tipLine(b.pop:IsShown() and L("Tıkla: kapat", "Click: close") or (L("Tıkla: hepsini aç (", "Click: open all (") .. n .. ")"))
		if g.autoClose then tipLine(closeHint(), 0.7, 0.7, 0.7) end
		GameTooltip:Show()
		return
	end
	if b == iconButton or b.emptyOf then -- the minimized dock's icon, or the one on a dock with nothing on it
		local n = b.emptyOf and b.emptyOf.dockNo
		GameTooltip:AddLine(n and ("Docks Forever · Dock " .. n) or "Docks Forever", 1, 0.82, 0)
		if ((b.emptyOf or dock).cfg or db).collapsed then
			tipLine(L("Sol tık: dock'u büyüt", "Left click: restore the dock"))
		else
			tipLine(L("Bu dock boş. Tıkla: raflardan birini buraya taşı", "This dock is empty. Click: move a shelf here"))
		end
		tipLine(L("Sağ tık: menü", "Right click: menu"))
		if not ((b.emptyOf or dock).cfg or db).locked then tipLine(L("Sürükle: dock'u taşı", "Drag: move the dock"), 0.7, 0.7, 0.7) end
		GameTooltip:Show()
		return
	end
	local e = b.shownEntry or b.entry
	-- No "Equipped" comparison tooltips beside ours: a trinket on the dock IS the equipped one, so the game would show
	-- it again next to itself (bag items still compare in the bags). This is the game's own
	-- switch (TooltipUtil.ShouldDoItemComparison); the game turns it off again when the tooltip hides.
	GameTooltip.suppressAutomaticCompareItem = true
	if e and e.slot then
		if Core.equippedTrinket(e.slot) then
			GameTooltip:SetInventoryItem("player", e.slot)
		else
			tipLine(L("Boş trinket yuvası", "Empty trinket slot"), 0.7, 0.7, 0.7)
		end
	elseif e and e.item then
		local where = ns.bag[e.item]
		if where and GameTooltip.SetBagItem then
			GameTooltip:SetBagItem(where.bag, where.slot)
		elseif GameTooltip.SetItemByID then
			GameTooltip:SetItemByID(e.item)
		else
			GameTooltip:SetHyperlink("item:" .. e.item)
		end
	elseif e and e.spell then
		if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(e.spell) else tipLine(Core.spellName(e.spell) or "?") end
		Dock.tipRank(e.spell)
	end
	-- the compare key (Shift, which also moves buttons here) still asks for them: close them
	if TooltipComparisonManager and TooltipComparisonManager.Clear then
		pcall(TooltipComparisonManager.Clear, TooltipComparisonManager, GameTooltip)
	elseif GameTooltip_HideShoppingTooltips then
		pcall(GameTooltip_HideShoppingTooltips, GameTooltip)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Docks Forever", 1, 0.82, 0)
	itemHints(b, g, e)
	if e and e.item and g and g.key ~= "mount" and g.key ~= "companion" then tipLine(L("Kullanım: ", "Used: ") .. (db.uses[e.item] or 0) .. L(" kez", " times"), 0.75, 0.75, 0.75) end
	GameTooltip:Show()
end

-- ---------------------------------------------------------------------------------------------
-- The menus: their frame and buttons

local function menuFrame(name)
	local f = CreateFrame("Frame", name, UIParent, BD)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	panel(f, true)
	-- the title: gold, larger, with a shadow and a thin gold line under it (cut short with "..." if too long)
	f.title = text(f, 14, 1, 0.82, 0, nil, "LEFT", FONT)
	f.title:SetShadowOffset(1, -1)
	f.title:SetShadowColor(0, 0, 0, 1)
	f.title:SetWordWrap(false)
	f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
	f.title:SetPoint("RIGHT", f, "RIGHT", -10, 0)
	f.titleLine = f:CreateTexture(nil, "ARTWORK")
	f.titleLine:SetColorTexture(1, 0.82, 0.35, 0.4)
	f.titleLine:SetHeight(1)
	f.titleLine:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -28)
	f.titleLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -28)
	f:Hide()
	tinsert(UISpecialFrames, name)
	return f
end

local function menuButton(name, parent, size, onClick, hint)
	local b = makeButton(name, parent, nil, size)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self)
		tipOwner(self)
		local where = ns.bag[self.itemID]
		if where and GameTooltip.SetBagItem then
			GameTooltip:SetBagItem(where.bag, where.slot)
		elseif GameTooltip.SetItemByID then
			GameTooltip:SetItemByID(self.itemID)
		end
		GameTooltip:AddLine(" ")
		hint(self)
		GameTooltip:Show()
	end)
	return b
end

-- How wide a menu must be for its whole title (10 px each side), and never narrower than 120.
function Dock.titleRoom(f)
	local t, w = f.title, nil
	if t.GetUnboundedStringWidth then w = t:GetUnboundedStringWidth() elseif t.GetStringWidth then w = t:GetStringWidth() end
	return math.max(120, (type(w) == "number" and w or 0) + 20)
end

-- Lays menu buttons out in rows under the title; returns the menu's size (as wide as the title or the buttons need).
local function menuGrid(f, list, buttons, make, per)
	local size = 32
	for i, id in ipairs(list) do
		local b = buttons[i]
		if not b then
			b = make(i, size)
			buttons[i] = b
		end
		b.itemID = id
		local _, _, _, icon = Core.itemInfo(id)
		b.icon:SetTexture(icon or QUESTION)
		b.count:SetText(Core.count(id))
		local s, d, e = 0, 0, 0
		if Core.itemCooldown then s, d, e = Core.itemCooldown(id) end
		setCooldown(b, s, d, e)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + ((i - 1) % per) * (size + 6), -34 - math.floor((i - 1) / per) * (size + 6))
		b:Show()
	end
	for i = #list + 1, #buttons do buttons[i]:Hide() end
	local cols = math.max(1, math.min(per, #list))
	local rows = #list > 0 and math.ceil(#list / per) or 0
	return math.max(Dock.titleRoom(f), 20 + cols * (size + 6) - 6), 40 + rows * (size + 6)
end

-- One of the dock's menus at a time (the add menu, the dock's menu, the Settings window): they
-- open in the same place and would cover each other.
local function closeMenus(keep)
	if addMenu and addMenu ~= keep then addMenu:Hide() end
	if gearMenu and gearMenu ~= keep then gearMenu:Hide() end
	if options and options ~= keep then options:Hide() end
end

-- A short message where the game puts its own ("Not enough mana"): for a click that has nothing to do.
local function sayOnScreen(s)
	if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(T(s), 1, 0.82, 0) end
end

-- A right click on a trinket slot with nothing to put in it: its drawer stays closed, so say why.
function Dock.noTrinkets()
	if #Core.bagTrinkets() == 0 then sayOnScreen(L("Çantanda takılacak başka trinket yok", "No other trinkets in your bags")) end
end

-- ---------------------------------------------------------------------------------------------
-- Add menu (right click on the dock): the usable items in your bags that the dock does not reach yet

-- what else adds to the dock and takes off it: in the tooltips (over the menu and its buttons), not a line in the menu
function Dock.addHint()
	return L("Eşya ya da büyü sürükleyip dock'a bırakmak da olur. Çıkarmak: Shift + sağ tık.",
		"Dragging an item or a spell onto the dock works too. Remove: Shift + right click.")
end

local function refreshAddMenu()
	if not addMenu then return end
	local list = Core.addable(favIds)
	while #list > 24 do table.remove(list) end
	setText(addMenu.title, #list > 0 and L("Sık kullanılanlara ekle", "Add to frequent items")
		or L("Çantanda eklenecek eşya yok", "Nothing in your bags to add"))
	local w, h = menuGrid(addMenu, list, addButtons, function(i, size)
		return menuButton("DocksForeverAddItem" .. i, addMenu, size, function(self)
			Core.pin(self.itemID)
			addMenu:Hide()
			Dock.relayout()
		end, function(self)
			tipLine(L("Tıkla: dock'a ekle", "Click: add to the dock"), 1, 0.82, 0)
			tipLine(L("Kullanım: ", "Used: ") .. (db.uses[self.itemID] or 0) .. L(" kez", " times"), 0.75, 0.75, 0.75)
			tipLine(Dock.addHint(), 0.6, 0.6, 0.6)
		end)
	end, 6)
	addMenu:SetSize(w, h)
end

-- owner: what was clicked (it opens next to that one's dock)
function Dock.toggleAddMenu(owner)
	if not addMenu then
		addMenu = menuFrame("DocksForeverAddMenu")
		addMenu:EnableMouse(true)
		addMenu:SetScript("OnEnter", function(self)
			tipOwner(self)
			tipLine(Dock.addHint(), 1, 0.82, 0)
			GameTooltip:Show()
		end)
		addMenu:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	if addMenu:IsShown() then
		addMenu:Hide()
		return
	end
	closeMenus(addMenu)
	refreshAddMenu()
	local D = Dock.dockOf(owner)
	useDock(D)
	anchorPop(addMenu, D, 4, 0)
	useDock(dock)
	addMenu:Show()
end

-- The dock f sits on (a dock, a button on it, its cover or its icon); the main dock otherwise.
function Dock.dockOf(f)
	if f and f.dockNo then return f end
	local D = f and (f.emptyOf or f.dockAt or f.bar or (f.GetParent and f:GetParent()))
	return (D and D.dockNo) and D or dock
end

-- ---------------------------------------------------------------------------------------------
-- Layout (out of combat)

-- Group names and dividers: each dock has its own.
local function getLabel(D, i)
	local pool = D.labels
	if not pool[i] then
		pool[i] = text(D, 10, 1, 0.82, 0, nil, "CENTER", FONT, GameFontNormalSmall)
		if pool[i].SetWordWrap then pool[i]:SetWordWrap(false) end
	end
	return pool[i]
end

local function getDivider(D, i)
	local pool = D.dividers
	if not pool[i] then
		pool[i] = D:CreateTexture(nil, "ARTWORK")
	end
	colour(pool[i], theme().divider)
	return pool[i]
end

local SCROLL_UNITS = { unit1 = "player", unit2 = "target" }
-- A poison, stone or oil goes straight onto the weapon. A weapon in each hand: a left click on the left hand's (the off
-- hand), a right click on the right hand's (the main hand). One weapon (or a shield, an off hand item): every click on it.
Dock.WEAPON_TWO = { slot1 = 17, slot2 = 16 }
Dock.WEAPON_ONE = { slot1 = 16, slot2 = 16 }
function Dock.weaponSlots() return Core.offHandWeapon() and Dock.WEAPON_TWO or Dock.WEAPON_ONE end
function Dock.weaponHint()
	if Core.offHandWeapon() then
		tipLine(L("Sol tık: sol el silahına · Sağ tık: sağ el silahına", "Left click: off hand weapon · Right click: main hand weapon"))
	else
		tipLine(L("Tık: silahına", "Click: onto your weapon"))
	end
end
-- A scroll's clicks: a weapon buff (Imbue...) goes straight onto the weapon, as an oil from the weapon drawer does (no
-- cursor to pick the weapon with); the others on you (left) or your target (right).
function Dock.scrollOpts(s) return (s and s.kind == 2) and Dock.weaponSlots() or SCROLL_UNITS end

local function updateNext()
	local s = nextScroll()
	assign(nextButton, s and { item = s.id }, { unit1 = "player" })
end

-- A popup group's buttons: the entries on them. Where they sit is set once the dock is laid out (layoutColumn).
local function fillColumn(g, entries, opts)
	wipe(g.list)
	for i, b in ipairs(g.buttons) do
		b:Hide()
		assign(b, entries[i], opts)
		if entries[i] ~= nil then
			b:Show()
			shown[#shown + 1] = b
			g.list[#g.list + 1] = b
		end
	end
	g.count = #g.list
end

-- ---------------------------------------------------------------------------------------------
-- Trinkets: both slots side by side (or one under the other), each with a drawer of its own that holds the trinkets in
-- your bags. A click on the slot uses its trinket; a click in its drawer puts that one in the slot and closes the drawer.
-- Nothing in a drawer can be used, so choosing one never starts its cooldown.

-- The trinkets in the bags, in their order (db.trinketOrder: the worn ones keep their places in it too, so each comes
-- back to its own).
function Dock.trinketEntries()
	if type(db.trinketOrder) ~= "table" then db.trinketOrder = {} end
	local order, pos, have = db.trinketOrder, {}, {}
	for i, id in ipairs(order) do pos[id] = pos[id] or i end
	local function note(id) -- a new one goes after the others
		if not id then return end
		have[id] = true
		if not pos[id] then
			order[#order + 1] = id
			pos[id] = #order
		end
	end
	for _, slot in ipairs(ns.TRINKET_SLOTS) do note(Core.equippedTrinket(slot)) end
	local bags = Core.bagTrinkets()
	while #bags > ns.MAX_BAG_TRINKETS do table.remove(bags) end
	for _, id in ipairs(bags) do note(id) end
	table.sort(bags, function(a, b) return pos[a] < pos[b] end)
	local list = {}
	for i, id in ipairs(bags) do list[i] = { item = id, bagTrinket = true } end
	-- the list stays short: the oldest ones you no longer have go
	local i = 1
	while #order > 40 and i <= #order do
		if have[order[i]] then i = i + 1 else table.remove(order, i) end
	end
	return list
end

-- A click on a trinket in a slot's drawer: put on in that slot (in combat: after it). Not with Shift and the mouse on it
-- (that drags).
function Dock.trinketClick(b, button, down)
	if down or not (b.entry and b.entry.bagTrinket) then return end
	if IsShiftKeyDown() and b:IsVisible() and b:IsMouseOver() then return end
	if button == "LeftButton" or button == "RightButton" then Core.equip(b.entry.item, b.group.slot) end
end

function Dock.bagTrinketTip(e, slot)
	local id = Core.equippedTrinket(slot)
	tipLine(id and L("Tıkla: bu yuvaya tak (yerine: ", "Click: put it in this slot (in place of ") .. (Core.itemInfo(id) or ("item " .. id)) .. ")"
		or L("Tıkla: boş yuvaya tak", "Click: put it in the empty slot"), 1, 0.82, 0)
	if Core.itemSpell(e.item) then
		tipLine(L("Sadece takılır, kullanılmaz: kullanmak için dock'taki yuvaya tıkla.",
			"It is only put on, not used: to use it, click its slot on the dock."), 0.7, 0.7, 0.7)
	end
	if Core.pending(slot) == e.item then
		tipLine(L("Savaş bitince takılacak.", "Equips after combat."), 1, 0.6, 0.2)
	elseif InCombatLockdown() then
		tipLine(L("Savaştasın: savaş bitince takılır.", "In combat: equips after combat."), 1, 0.6, 0.2)
	end
end

-- Shift + drag in a trinket drawer (list: its buttons in the new order): they share out the places they had.
function Dock.saveTrinketOrder(list)
	local mine, new, n = {}, {}, 0
	for _, x in ipairs(list) do mine[x.entry.item] = true end
	for i, id in ipairs(db.trinketOrder) do
		if mine[id] and list[n + 1] then
			n = n + 1
			id = list[n].entry.item
		end
		new[i] = id
	end
	db.trinketOrder = new
end

-- The mark of a trinket you wear: the game's own for an equipped item on its action bars, a green border around the
-- icon. Here it sits between the icon and the button's frame, in every look, so the gold of a ready trinket stays
-- around it; over the cooldown, under the numbers and the key.
function Dock.wornMark(b)
	b.worn = b.over:CreateTexture(nil, "ARTWORK")
	local art = "UI-HUD-ActionBar-IconFrame-Border"
	if atlasExists(art) and setAtlas(b.worn, art) then
		b.wornArt = 0.85 -- how much of the art its border fills
	else
		b.worn:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		b.worn:SetBlendMode("ADD")
		b.wornArt = 0.55
	end
	b.worn:SetVertexColor(0.1, 1, 0.1, 0.9)
	b.worn:Hide()
	Dock.fitWorn(b)
end

-- At the size of the look (paintButton): just outside an icon that shows only its middle; on a full one inside its
-- edge, where the gold of a ready trinket is.
function Dock.fitWorn(b)
	local w = b:GetSize() or SIZE
	local line = (b.windowed and Dock.ICON_WINDOW * 1.13 or 0.87) * w
	b.worn:ClearAllPoints()
	b.worn:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.worn:SetSize(line / b.wornArt, line / b.wornArt)
end

-- A trinket just put on (from a dock, the character window, a gear set...): its icon in one of the game's own frames and
-- its name, in the middle of the screen for a few seconds (db.trinketSplash, Settings > Warnings); both at once: side by
-- side. One that only went to the other slot is not new. Nothing secure, and the mouse goes through it.
do
	local STAY, FADE, WIDE = 2.5, 0.5, 270 -- seconds, seconds, pixels for each one
	-- The frames are the game's extra action button art (Spell Forever puts a buff's icon in them too): for each item
	-- quality a few in its color, one of them by chance. { file ID, how far it reaches below its middle, `new`: not in
	-- Classic Era }
	local ART = 288 / 256 -- how large they are drawn; their files are 256 x 128
	local FRAMES = {
		{ { 4861475, 47, new = true }, { 4880072, 44, new = true }, { 1016659, 47 }, { 629738, 50 } }, -- white storm, air, blades, keg
		{ { 1466424, 53 }, { 629203, 39 }, { 1589183, 52 } }, -- fel, Emerald Dream, soul cage
		{ { 4861473, 49, new = true }, { 1016656, 60 }, { 4880074, 37, new = true }, { 796702, 51 }, { 774879, 48 } }, -- blue storm, mage crystal, water, spirits, gears
		{ { 4861474, 49, new = true }, { 629202, 37 }, { 5907243, 41, new = true }, { 1016654, 58 } }, -- violet storm, twilight, web, hearthstone
		{ { 1016651, 55 }, { 4880073, 42, new = true }, { 629198, 42 }, { 4861476, 49, new = true }, { 629480, 43 }, { 1016655, 50 } }, -- golden burst, fire, light, golden storm, stars, wolves
	}
	local lastFrame = {} -- [quality] = the one shown last
	local worn = {}        -- [slot] = the trinket's item ID at the last look
	local quiet = 0        -- until then (login, a loading screen) the game may still be loading what you wear
	local queued = false
	local splash, cells = nil, {}

	local function cell(i)
		local c = CreateFrame("Frame", nil, splash)
		c:SetSize(256 * ART, 128 * ART)
		c.icon = c:CreateTexture(nil, "BORDER") -- behind the hole, which is at the same place in all of the frames
		c.icon:SetPoint("CENTER", c, "CENTER", 1.5 * ART, -1.5 * ART)
		c.icon:SetSize(49 * ART, 49 * ART)
		c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		c.art = c:CreateTexture(nil, "ARTWORK")
		c.art:SetAllPoints()
		local file = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont() -- (its letters in any language)
		c.name = text(c, 18, 1, 1, 1, "OUTLINE", "CENTER", type(file) == "string" and file or FONT)
		c.name:SetWidth(WIDE - 10)
		cells[i] = c
		return c
	end

	-- One of the quality's frames this client has, but not the last one again (so two at once differ too).
	local function frameFor(quality)
		local q = math.max(1, math.min(quality or 1, #FRAMES))
		local era, can = select(4, GetBuildInfo()) < 16000, {}
		for _, f in ipairs(FRAMES[q]) do
			if f ~= lastFrame[q] and not (era and f.new) then can[#can + 1] = f end
		end
		lastFrame[q] = can[math.random(#can)]
		return lastFrame[q]
	end

	function Dock.showWorn(ids)
		if not splash then
			splash = CreateFrame("Frame", "DocksForeverTrinketSplash", UIParent)
			splash.cells = cells
			splash:SetSize(256 * ART, 128 * ART)
			splash:SetPoint("CENTER", UIParent, "CENTER", 0, 130) -- (over your character, not on it)
			splash:SetFrameStrata("HIGH")
			splash:EnableMouse(false)
			splash:Hide()
			splash:SetScript("OnUpdate", function(self, dt)
				self.age = self.age + (dt or 0)
				if self.age >= STAY + FADE then
					self:Hide()
				elseif self.age > STAY then
					self:SetAlpha(1 - (self.age - STAY) / FADE)
				end
			end)
		end
		for i = 1, math.max(#ids, #cells) do
			local c, id = cells[i] or cell(i), ids[i]
			c:SetShown(id ~= nil)
			if id then
				local name, quality, _, icon = Core.itemInfo(id)
				local q = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
				local r, g, b = q and q.r or 1, q and q.g or 1, q and q.b or 1
				c:ClearAllPoints()
				c:SetPoint("CENTER", splash, "CENTER", (i - (#ids + 1) / 2) * WIDE, 0)
				c.icon:SetTexture(icon or QUESTION)
				local frame = frameFor(quality)
				c.art:SetTexture(frame[1])
				c.name:ClearAllPoints()
				c.name:SetPoint("TOP", c, "CENTER", 0, -frame[2] * ART - 6)
				c.name:SetTextColor(r, g, b)
				setText(c.name, name or "")
			end
		end
		splash.age = 0
		splash:SetAlpha(1)
		splash:Show()
	end

	-- What you wear now, with nothing said about it: at login and after a loading screen.
	function Dock.noteWorn()
		for _, slot in ipairs(ns.TRINKET_SLOTS) do worn[slot] = Core.equippedTrinket(slot) end
		quiet = GetTime() + 3
	end

	-- Something you wear changed. A moment later (a gear set changes both trinkets one after the other): the new ones.
	function Dock.wornChanged(changed)
		if queued or (changed and changed ~= ns.TRINKET_SLOTS[1] and changed ~= ns.TRINKET_SLOTS[2]) then return end
		queued = true
		C_Timer.After(0.1, function()
			queued = false
			local before, new = {}, {}
			for _, id in pairs(worn) do before[id] = true end
			for _, slot in ipairs(ns.TRINKET_SLOTS) do
				local id = Core.equippedTrinket(slot)
				worn[slot] = id
				if id and not before[id] then new[#new + 1] = id end
			end
			if #new > 0 and db.trinketSplash and GetTime() >= quiet then Dock.showWorn(new) end
		end)
	end
end

-- Are the trinkets on another dock than the main one? Is no other shelf on it?
function Dock.trinketsApart() return Dock.homeOf("trinket") > 1 end
function Dock.trinketsAlone()
	local at = Dock.homeOf("trinket")
	if at == 1 then return false end
	for _, key in ipairs(Dock.SHELVES) do
		if key ~= "trinket" and Dock.homeOf(key) == at then return false end
	end
	return true
end

-- Settings > Drawers: the trinkets on a dock of their own. On: a new dock next to the main one; off: back on the main
-- dock (theirs goes when nothing else is on it).
function Dock.setTrinketDock(on)
	if InCombatLockdown() then
		sayOnScreen(L("Savaştayken olmaz", "Not in combat"))
		return
	end
	local at = Dock.homeOf("trinket")
	if on and at == 1 then
		if Dock.dockCount() >= Dock.MAX_DOCKS then
			Core.Print(L("En fazla " .. Dock.MAX_DOCKS .. " dock olur: önce birini kaldır.", "Up to " .. Dock.MAX_DOCKS .. " docks: remove one first."))
			return
		end
		if type(db.extra) ~= "table" then db.extra = {} end
		db.extra[#db.extra + 1] = {}
		if type(db.home) ~= "table" then db.home = {} end
		db.home.trinket = Dock.dockCount()
		Dock.place()
		Dock.relayout() -- (its size)
		Dock.placeBeside(db.home.trinket)
		Core.Print(L("Trinketlerin artık kendi dock'unda: Alt + sürükle ile taşı. Alt alta dizmek ya da ana dock'a geri almak: Ayarlar > Çekmeceler.",
			"Your trinkets are on a dock of their own now: Alt + drag moves it. One under the other, or back on the main dock: Settings > Drawers."))
	elseif not on and at > 1 then
		if Dock.trinketsAlone() then
			Dock.removeDock(at)
		else
			db.home.trinket = nil
			Dock.relayout()
		end
	end
end

-- Dock n next to the main dock, on the same foot line: right of it, else left of it, where it fits on the screen and
-- covers no other bar of ours. Else it stays where a new dock goes (the middle of the screen).
function Dock.placeBeside(n)
	local D = docks[n]
	local l, r, b = Dock.snapRect(dock)
	local dl, dr, dbot, dtop = Dock.snapRect(D)
	local W = UIParent:GetWidth()
	if not (l and dl and type(W) == "number") then return end
	local w, h, gap = dr - dl, dtop - dbot, 8
	local others = { Dock.questBar }
	for _, o in ipairs(docks) do if o ~= D then others[#others + 1] = o end end
	for _, x in ipairs({ r + gap, l - gap - w }) do
		local free = x >= 0 and x + w <= W
		for _, o in ipairs(others) do
			local ol, orr, ob, ot = Dock.snapRect(o)
			if ol and o:IsShown() and x < orr and x + w > ol and b < ot and b + h > ob then free = false end
		end
		if free then
			Dock.setPos(n, { "BOTTOMLEFT", "BOTTOMLEFT", x, b })
			Dock.placeAgain()
			return
		end
	end
end

-- Once for each character, when it has a trinket: they get their own dock (0.4.0; before, they shared one slot of the
-- main dock). A few seconds after login: what you wear and the Edit Mode layout are known then.
function Dock.trinketsMoveOut()
	if db.trinketsMoved or InCombatLockdown() then return end
	local any = #Core.bagTrinkets() > 0
	for _, slot in ipairs(ns.TRINKET_SLOTS) do any = any or Core.equippedTrinket(slot) ~= nil end
	if not any then return end
	db.trinketsMoved = true
	if db.showTrinkets and not Dock.trinketsApart() and Dock.dockCount() < Dock.MAX_DOCKS then Dock.setTrinketDock(true) end
end

-- A drawer's buttons away from the dock, in lines of PER_LINE. Returns how many.
local function layoutColumn(g)
	local list = {}
	for _, b in ipairs(g.list) do list[#list + 1] = b end
	local n = #list
	for i, b in ipairs(list) do cell(g.pop, b, (i - 1) % PER_LINE, math.floor((i - 1) / PER_LINE)) end
	sizePop(g.pop, math.max(1, math.min(n, PER_LINE)), math.max(1, math.ceil(n / PER_LINE)))
	return n
end

-- The scroll list's buttons, then "next missing scroll".
local function fillScrollRow(g)
	local n = 0
	wipe(g.list)
	for i, b in ipairs(g.buttons) do
		local s = currentScrolls[i]
		b:Hide()
		assign(b, s and { item = s.id }, Dock.scrollOpts(s))
		if s then
			b:Show()
			shown[#shown + 1] = b
			g.list[#g.list + 1] = b
			n = i
		end
	end
	g.count = n
	nextButton:Hide()
	updateNext()
	if #Dock.buffScrolls() > 1 then
		nextButton:Show()
		shown[#shown + 1] = nextButton
	end
end

-- The scroll list: one line along the dock, then "next missing scroll". Returns how many.
local function layoutScrollRow(g)
	local n, extra = g.count or 0, 0
	for i = 1, n do cell(g.pop, g.buttons[i], 0, i - 1) end
	if nextButton:IsShown() then
		cell(g.pop, nextButton, 0, n, 4)
		n, extra = n + 1, 4
	end
	sizePop(g.pop, 1, math.max(1, n), extra)
	return n
end

local function items(list)
	local out = {}
	for i, id in ipairs(list) do out[i] = { item = id } end
	return out
end

-- The order you set (Shift + drag) first, the rest after them as they came. keyOf: what is saved for an entry.
local function ordered(key, list, keyOf)
	local saved = db.order[key]
	if type(saved) ~= "table" or #saved == 0 then return list end
	local rank, pos, out = {}, {}, {}
	for i, k in ipairs(saved) do rank[k] = rank[k] or i end
	for i, x in ipairs(list) do pos[x], out[i] = i, x end
	table.sort(out, function(a, b)
		local ra = rank[keyOf and keyOf(a) or a] or (10000 + pos[a])
		local rb = rank[keyOf and keyOf(b) or b] or (10000 + pos[b])
		return ra < rb
	end)
	return out
end

-- The scroll list: its groups in order (Core.scrollKind: attack and crowd control, weapon buffs, the rest, teleports
-- last); in each, the order you set (Shift + drag), then the most used (every rank of a kind counts), then by name.
function Dock.sortScrolls(list)
	local pos = {}
	for i, f in ipairs(type(db.order.scroll) == "table" and db.order.scroll or {}) do pos[f] = pos[f] or i end
	local function uses(s) return (db.scrollUses[s.family] or 0) * 100000 + (db.uses[s.id] or 0) end
	table.sort(list, function(a, b)
		local ka, kb = a.kind or 3, b.kind or 3
		if ka ~= kb then return ka < kb end
		local pa, pb = pos[a.family] or math.huge, pos[b.family] or math.huge
		if pa ~= pb then return pa < pb end
		local ua, ub = uses(a), uses(b)
		if ua ~= ub then return ua > ub end
		return a.family < b.family
	end)
	return list
end

-- Where a drawer's order is saved. The food drawer's is one per class (the settings are shared by every character, and
-- a mage wants other food first than a warrior).
function Dock.orderKey(key)
	if key == "food" then return "food:" .. tostring(Core.playerClass() or "") end
	return key
end

-- A drawer's order: a new item goes before the first one that is worse (Core.RANKS; of its own kind, where the drawer has
-- kinds), so the best one is on the dock; at the end when none is. After that it keeps its place: only Shift + drag moves
-- it. (Items not in the bags keep their places for when they come back; the oldest of them go once the list is long.) One
-- the game has not loaded (not in the bags) is not known to be worse; a new one with no rank yet (its text is late) is
-- shown after the others and gets its place once it has one. Mana: a mage's gems always before the potions.
local function fixedOrder(key, list)
	local rankOf, firstOf = Core.RANKS[key], key == "mana" and Core.isManaGem or nil
	local byId = key == "class" -- (their ranks are known without the game's data)
	key = Dock.orderKey(key)
	local saved = db.order[key]
	if type(saved) ~= "table" then
		saved = {}
		db.order[key] = saved
	end
	local have, known, unranked = {}, {}, {}
	for _, id in ipairs(list) do have[id] = true end
	for _, id in ipairs(saved) do known[id] = true end
	for _, id in ipairs(list) do
		if not known[id] then
			local at, r, kind = #saved + 1, nil, nil
			if rankOf then r, kind = rankOf(id) end
			if rankOf and not r then
				unranked[#unranked + 1] = id
			else
				for i, s in ipairs(rankOf and saved or {}) do
					local other, itsKind
					if byId or Core.itemInfo(s) then other, itsKind = rankOf(s) end
					if other and itsKind == kind and other < r then at = i break end
				end
				table.insert(saved, at, id)
				known[id] = true
			end
		end
	end
	for i = #saved, 1, -1 do
		if #saved <= 40 then break end
		if not have[saved[i]] then table.remove(saved, i) end
	end
	local out, rest, high = {}, {}, {} -- (high: of a higher level than yours, last until you can use them)
	for _, id in ipairs(saved) do
		if have[id] then
			local to = Core.tooHigh(id) and high or (firstOf and not firstOf(id)) and rest or out
			to[#to + 1] = id
		end
	end
	for _, id in ipairs(rest) do out[#out + 1] = id end
	for _, id in ipairs(unranked) do out[#out + 1] = id end
	for _, id in ipairs(high) do out[#out + 1] = id end
	return out
end

local function without(list, main)
	local out = {}
	for _, e in ipairs(list) do
		if e ~= main then out[#out + 1] = e end
	end
	return out
end

-- How many docks: the main one and the ones you added (up to MAX_DOCKS in all).
Dock.MAX_DOCKS = 4
function Dock.dockCount() return 1 + (type(db.extra) == "table" and #db.extra or 0) end

-- A frame for each dock, each with its settings (cfg): db itself for the main dock, db.extra[n - 1] for dock n (its
-- pos, vertical, rows). A frame whose dock was removed keeps no settings and stays hidden. Out of combat.
function Dock.syncDocks()
	local extra = type(db.extra) == "table" and db.extra or {}
	dock.cfg = db
	for n = 2, math.max(#docks, 1 + #extra) do
		local C = type(extra[n - 1]) == "table" and extra[n - 1] or nil
		if C and C.scale == nil then C.scale = db.scale or 1 end -- its own size from now on: the main dock's
		if C and not docks[n] then Dock.makeDock(n) end
		if docks[n] then docks[n].cfg = C end
	end
end

function Dock.showDocks()
	local off = not db.showTrinkets and Dock.trinketsAlone() and Dock.homeOf("trinket") -- (turned off, and nothing else on it)
	for n, D in ipairs(docks) do
		if D.cfg and not db.dockHidden and n ~= off then D:Show() else D:Hide() end
	end
end

-- Each character's own places of the bars (db.places[character]): pos (the main dock), questPos (the quest bar) and
-- extra[n - 1] (dock n), and layouts[name] the same for one of the game's Edit Mode layouts (a bar never moved while
-- that layout was in use sits at its place outside of it). A character seen for the first time starts where the bars
-- were before 0.2.4, when every character shared one place (db.pos, db.questPos, db.extra[n - 1].pos).
-- A place is { point, relativePoint, x, y } with x and y in UIParent's units, so a bar stays on the same spot of the
-- screen at every size (db.placeUnits = 2). Before 0.2.7 they were in the bar's own (scaled) units: Dock.convertPlaces.
function Dock.copyPos(p)
	if type(p) == "table" and p[1] then return { p[1], p[2], p[3], p[4] } end
end

-- The old places, in the bars' own units at the size of that time, turned once into UIParent's (at the size now: the
-- one they sit at on the screen).
function Dock.convertPlaces()
	if db.placeUnits == 2 then return end
	local s = Dock.scale()
	local function conv(p)
		if type(p) == "table" and p[1] then p[3], p[4] = (tonumber(p[3]) or 0) * s, (tonumber(p[4]) or 0) * s end
	end
	conv(db.pos)
	conv(db.questPos)
	for _, C in ipairs(type(db.extra) == "table" and db.extra or {}) do
		if type(C) == "table" then conv(C.pos) end
	end
	for _, P in pairs(type(db.places) == "table" and db.places or {}) do
		if type(P) == "table" then
			conv(P.pos)
			conv(P.questPos)
			for _, p in pairs(type(P.extra) == "table" and P.extra or {}) do conv(p) end
		end
	end
	db.placeUnits = 2
end

function Dock.places()
	if type(db.places) ~= "table" then db.places = {} end
	local key = Core.charKey()
	local P = db.places[key]
	if type(P) ~= "table" then
		P = { pos = Dock.copyPos(db.pos), questPos = Dock.copyPos(db.questPos), extra = {} }
		for i, C in ipairs(type(db.extra) == "table" and db.extra or {}) do
			P.extra[i] = Dock.copyPos(type(C) == "table" and C.pos)
		end
		db.places[key] = P
	end
	if type(P.extra) ~= "table" then P.extra = {} end
	return P
end

-- n: a dock's number, or "quest" (the quest bar); T: a character's places or one layout's of them
function Dock.posIn(T, n)
	if type(T) ~= "table" then return end
	if n == "quest" then return T.questPos elseif n == 1 then return T.pos end
	return type(T.extra) == "table" and T.extra[n - 1] or nil
end

-- The game's Edit Mode layout in use (LibEditMode has its name once the game has loaded the layouts), or nil.
function Dock.layoutName()
	local lem = ns.LibEditMode
	if not (lem and lem.GetActiveLayoutName) then return end
	local ok, name = pcall(lem.GetActiveLayoutName, lem)
	if ok and type(name) == "string" and name ~= "" then return name end
end

-- layout: an Edit Mode layout's name (when not given: the one in use)
function Dock.posOf(n, layout)
	local P = Dock.places()
	layout = layout or Dock.layoutName()
	local p = layout and type(P.layouts) == "table" and Dock.posIn(P.layouts[layout], n)
	return p or Dock.posIn(P, n)
end

function Dock.setPos(n, p, layout)
	local P = Dock.places()
	layout = layout or Dock.layoutName()
	local T = P
	if layout then
		if type(P.layouts) ~= "table" then P.layouts = {} end
		if type(P.layouts[layout]) ~= "table" then P.layouts[layout] = {} end
		T = P.layouts[layout]
	end
	if n == "quest" then
		T.questPos = p
	elseif n == 1 then
		T.pos = p
	else
		if type(T.extra) ~= "table" then T.extra = {} end
		T.extra[n - 1] = p
	end
end

-- The places in layout from (an Edit Mode layout made, renamed or deleted): copied to layout to (copy), or moved there
-- (to nil: dropped). An account's layout: every character's (each has its own settings, DocksForeverDB.chars); one that
-- is only this character's (own): only its own, another character may have a layout of that name too. Nothing takes the
-- place of one another character has; nor does a copy of this one's, unless the layout is surely new (fresh: what is
-- there is a leftover).
function Dock.layoutPlaces(from, to, copy, own, fresh)
	if type(from) ~= "string" or from == to then return end
	local mine = Dock.places()
	local function change(P)
		local T = type(P) == "table" and type(P.layouts) == "table" and P.layouts[from]
		if type(T) ~= "table" then return end
		if not copy then
			P.layouts[from] = nil
			if to and (P == mine or P.layouts[to] == nil) then P.layouts[to] = T end
		elseif to and (P.layouts[to] == nil or (fresh and P == mine)) then
			local C = { pos = Dock.copyPos(T.pos), questPos = Dock.copyPos(T.questPos), extra = {} }
			for i, p in pairs(type(T.extra) == "table" and T.extra or {}) do C.extra[i] = Dock.copyPos(p) end
			P.layouts[to] = C
		end
	end
	change(mine)
	if own then return end
	local root = type(DocksForeverDB) == "table" and DocksForeverDB.chars
	for _, S in pairs(type(root) == "table" and root or { db }) do
		for _, P in pairs(type(S) == "table" and type(S.places) == "table" and S.places or {}) do
			if P ~= mine then change(P) end
		end
	end
end

-- A bar's first place (until you move it): point and offsets in UIParent's units
function Dock.firstPlace(n)
	if n == "quest" then return "BOTTOM", 0, 240 elseif n == 1 then return "BOTTOM", 0, 170 end
	return "CENTER", 0, 100 - 60 * n -- a new dock: in the middle, the next under it
end

-- bar (dock n, or the quest bar: "quest") at its place, at scale s. Edit Mode's Reset Position puts it back at its
-- first place, which the game sets in the bar's own units (bar.lemDefault: the table given to LibEditMode).
function Dock.setPlace(bar, n, s)
	local p = Dock.posOf(n)
	bar:ClearAllPoints()
	if type(p) == "table" and p[1] then
		bar:SetPoint(p[1], UIParent, p[2] or p[1], (tonumber(p[3]) or 0) / s, (tonumber(p[4]) or 0) / s)
	else
		local point, x, y = Dock.firstPlace(n)
		bar:SetPoint(point, UIParent, point, x / s, y / s)
	end
	local d = bar.lemDefault
	if d then
		local point, x, y = Dock.firstPlace(n)
		d.point, d.x, d.y = point, x / s, y / s
	end
	bar.placedAt = s -- a new size places it again (Dock.relayout)
end

function Dock.place()
	if not dock then return end
	if InCombatLockdown() then dirty = true return end
	Dock.syncDocks()
	for n, D in ipairs(docks) do
		if D.cfg then Dock.setPlace(D, n, Dock.scale(D)) end
	end
	if Dock.placeQuest then Dock.placeQuest() end
end

-- The bars' places changed under them: put there, and laid out again when a dock's drawers open the other way now.
function Dock.placeAgain()
	Dock.place()
	for _, D in ipairs(docks) do
		local a, g = computeDirs(D)
		if D.cfg and (a ~= D.away or g ~= D.screenGrow) then
			Dock.relayout()
			return
		end
	end
end

-- Puts every bar of this character back in its first place, in every Edit Mode layout (the other characters' stay
-- where they are).
function Dock.resetPlaces()
	local P = Dock.places()
	P.pos, P.questPos, P.extra, P.layouts = nil, nil, {}, nil
	Dock.placeAgain()
end

-- The shelves in their order on a dock (also the menu's list of which dock each one sits on).
Dock.SHELVES = { "trinket", "favs", "spell", "strike", "guard", "heal", "bandage", "mana", "food", "water", "petfood",
	"weapon", "class", "bomb", "mount", "companion", "scroll", "prof" }

-- The dock a shelf sits on: the one you chose in the menu (db.home), the main dock (1) when none or that dock is gone.
function Dock.homeOf(key)
	local at = type(db.home) == "table" and tonumber(db.home[key])
	if not at or at < 2 or at > Dock.dockCount() then return 1 end
	return math.floor(at)
end

-- A bar's size: a share of the game's action bar buttons, 50% to 100% in steps of 5%, never bigger than them. The whole
-- dock scales, its frame and ornaments with it, as the game's UI scale does. Each bar has its own (its Edit Mode box;
-- Settings > General and /docks scale: the main dock's), the scale itself (1: 36 px buttons): db.scale the main dock's,
-- db.extra[n - 1].scale dock n's, db.questScale the quest bar's. A dock added later, or one from before each had its
-- own, starts at the main dock's size (Dock.syncDocks), the quest bar too (Dock.build). The biggest is the action bar
-- buttons' size on the screen (their own scale and the bar's included).
function Dock.maxScale()
	local b, ui = _G.ActionButton1, UIParent
	if b and b.GetWidth and b.GetEffectiveScale and ui and ui.GetEffectiveScale then
		local ok, w, es, us = pcall(function() return b:GetWidth(), b:GetEffectiveScale(), ui:GetEffectiveScale() end)
		if ok and type(w) == "number" and type(es) == "number" and type(us) == "number" and w > 0 and es > 0 and us > 0 then
			return w * es / us / SIZE
		end
	end
	return 1
end

-- bar: a dock (its frame), "quest" (the quest bar, or its frame), or nil (the main dock). The settings holding its size.
function Dock.sizeHolder(bar)
	if bar == "quest" or (bar ~= nil and bar == Dock.questBar) then return nil, "questScale" end
	return type(bar) == "table" and bar.cfg or db, "scale"
end

function Dock.scale(bar)
	local C, key = Dock.sizeHolder(bar)
	return math.min(tonumber(C and C[key] or db[key]) or tonumber(db.scale) or 1, Dock.maxScale())
end

function Dock.sizeShare(bar) return math.floor(Dock.scale(bar) / Dock.maxScale() * 20 + 0.5) / 20 end

function Dock.setSize(share, bar)
	if InCombatLockdown() then return end
	share = math.max(0.5, math.min(1, math.floor(share * 20 + 0.5) / 20))
	local C, key = Dock.sizeHolder(bar)
	;(C or db)[key] = share * Dock.maxScale()
	Dock.relayout()
end

function Dock.sizeName(bar)
	return L("Boyut: %", "Size: ") .. math.floor(Dock.sizeShare(bar) * 100 + 0.5) .. L("", "%")
end

function Dock.relayout()
	if not dock then return end
	if InCombatLockdown() then
		dirty = true
		Dock.update()
		return
	end
	-- something of the docks is being dragged: a layout hides and shows the buttons, and a hidden one never tells that
	-- the drag ended. It waits for the mouse button (Dock.dragDone).
	if Dock.dragging and IsMouseButtonDown and IsMouseButtonDown("LeftButton") then
		Dock.layoutWaits = true
		return
	end
	Dock.dragging, Dock.layoutWaits = nil, nil
	dirty = false
	readBuffs()
	Dock.syncDocks()
	-- a new size: the bars' offsets are in UIParent's units, so they are set again (the same spots on the screen)
	local moved = Dock.questBar and Dock.questBar.placedAt ~= Dock.scale("quest")
	for _, D in ipairs(docks) do
		if D.cfg and D.placedAt ~= Dock.scale(D) then moved = true end
	end
	if moved then Dock.place() end
	for _, D in ipairs(docks) do
		D:SetScale(Dock.scale(D))
		D.away, D.screenGrow = computeDirs(D)
		for _, l in pairs(D.labels) do l:Hide() end
		for _, d in pairs(D.dividers) do
			d:Hide()
			if d.art then for _, t in ipairs(d.art) do t:Hide() end end
		end
		if D.empty then D.empty:Hide() end
	end
	useDock(dock)
	wipe(shown)
	wipe(favIds)
	for _, t in ipairs(toggles) do t:Hide() end
	for _, b in ipairs(favButtons) do b:Hide() end
	for _, g in pairs(G) do
		if g.main then g.main:Hide() end
		g.allowed, g.cornerOn = false, false
	end
	iconButton:Hide()

	-- What is on every button. Also when minimized or hidden: a key binding clicks a hidden button.
	local favs = db.showFavs and Core.favs() or {}
	for i, b in ipairs(favButtons) do
		local f = favs[i]
		b.pinned = f and f.pinned or nil
		assign(b, f and { item = f.id })
		if f then favIds[f.id] = true end
	end

	-- the attack drawer: the first attack on the dock, the other (ranged or melee) in its drawer
	local attacks = Core.attacks()
	assign(G.spell.main, attacks[1] and { spell = attacks[1] })
	G.spell.current = attacks[2] and { { spell = attacks[2] } } or {}
	fillColumn(G.spell, G.spell.current)

	-- the spell drawers: the first spell on the dock, the rest in the drawer
	for _, g in ipairs({ G.strike, G.guard }) do
		local entries = {}
		if db.showSpells then
			for _, id in ipairs(Core.spellDrawer(g.key)) do
				if Core.spellName(id) and #entries <= ns.MAX_DRAWER then entries[#entries + 1] = { spell = id } end
			end
		end
		if g == G.guard then -- a buff your class keeps on itself is not on you: it goes on the slot, glowing (for now)
			local ids = {}
			for _, e in ipairs(entries) do ids[#ids + 1] = e.spell end
			Dock.upkeepShown = Dock.missingUpkeep(ids)
			for i, e in ipairs(entries) do
				if e.spell == Dock.upkeepShown then
					table.remove(entries, i)
					table.insert(entries, 1, { spell = e.spell, upkeep = true })
					break
				end
			end
		end
		assign(g.main, entries[1])
		g.current = without(entries, entries[1])
		fillColumn(g, g.current)
	end

	-- the professions drawer: the first one you know on the dock (in your Shift + drag order), the others in the drawer
	do
		local profs = db.showProfs and ordered("prof", Core.professions(), function(e) return e.prof end) or {}
		assign(G.prof.main, profs[1])
		G.prof.current = without(profs, profs[1])
		fillColumn(G.prof, G.prof.current)
	end

	-- a drawer: its first item (in its fixed order) on the dock, the rest in the drawer
	-- conjure: a list of a mage's conjure spells for what is not in the bags, each after the items, faded (refreshButton),
	-- made with a click. With no items they are on the dock.
	local function drawer(g, show, list, opts, conjure, extra)
		local entries = show and items(fixedOrder(g.key, list)) or {}
		if show and type(conjure) == "table" then
			for _, id in ipairs(conjure) do entries[#entries + 1] = { spell = id, conjure = true } end
		end
		if show and type(extra) == "table" then
			for _, e in ipairs(extra) do entries[#entries + 1] = e end
		end
		assign(g.main, entries[1], opts)
		g.current = without(entries, entries[1])
		fillColumn(g, g.current, opts)
	end
	-- Mages: Ctrl + click conjures, the highest rank you know. Water drawer (water and conjured food): Ctrl + left
	-- click water, Ctrl + right click food. Mana drawer: Ctrl + left click your best mana gem.
	local cWater, cFood, cGem = Core.bestConjure(ns.CONJURE_WATER), Core.bestConjure(ns.CONJURE_FOOD), Core.bestConjure(ns.CONJURE_GEM)
	-- the heal drawer: a warlock's Create Healthstone waits in it while no healthstone is in the bags
	local cStone = Core.bestConjure(ns.HEALTHSTONE.spells)
	drawer(G.heal, db.showHeal, Core.healPotions(), nil, (cStone and not Core.haveAny(ns.HEALTHSTONE.items)) and { cStone } or nil)
	-- bandages: left click on you, right click on your target. While you have a poison, a bleeding or a disease on you, what
	-- takes it off is on the slot, glowing (for now: your order stays).
	do
		local g, entries = G.bandage, db.showBandage and items(fixedOrder("bandage", Core.bandages())) or {}
		Dock.cureShown = Dock.cureNow()
		for i, e in ipairs(entries) do
			if e.item == Dock.cureShown then
				e.cure = ns.CURE_OF[e.item]
				table.insert(entries, 1, table.remove(entries, i))
				break
			end
		end
		assign(g.main, entries[1], SCROLL_UNITS)
		g.current = without(entries, entries[1])
		fillColumn(g, g.current, SCROLL_UNITS)
	end
	-- the mana drawer: a mage's gems first (one that comes goes on top), then potions. The gem of your best Conjure Mana
	-- spell, while it is not in the bags: after them, faded, a click makes it (on the dock when there is no potion either).
	do
		local potions, missing = Core.manaPotions(), {}
		if cGem then
			local want, have = ns.GEM_ITEM[cGem], false
			if want then
				have = Core.count(want) > 0
			else
				for _, id in ipairs(potions) do if Core.isManaGem(id) then have = true end end
			end
			if not have then missing[1] = cGem end
		end
		drawer(G.mana, db.showMana and Core.usesMana(), potions, nil, missing)
	end
	drawer(G.bomb, db.showBombs, Core.explosives())
	local foods = Core.foods()
	bestFood = fixedOrder("food", foods)[1]
	drawer(G.food, db.showFood, foods)
	-- the water drawer (water and a mage's conjured food): the conjure spell of what is not in the bags goes in it, so a
	-- click makes it. No water: Conjure Water (with nothing at all, on the dock). No conjured food: Conjure Food.
	do
		local waters, missing, hasWater, hasFood = Core.waters(), {}, false, false
		for _, id in ipairs(waters) do
			if Core.isConjuredFood(id) then hasFood = true else hasWater = true end
		end
		if cWater and not hasWater then missing[#missing + 1] = cWater end
		if cFood and not hasFood then missing[#missing + 1] = cFood end
		drawer(G.water, db.showWater and Core.usesMana(), waters, nil, missing)
	end
	local function conjureKeys(g, left, right)
		local function set(b)
			Dock.ctrlCast(b, 1, left)
			Dock.ctrlCast(b, 2, right)
		end
		set(g.main)
		for _, b in ipairs(g.buttons) do set(b) end
	end
	conjureKeys(G.water, cWater, cFood)
	conjureKeys(G.mana, cGem, nil)
	conjureKeys(G.heal, cStone, nil)
	-- the class drawer: the items of your class you use, the create spells of the ones not in the bags (faded), then
	-- the reagents (their count). Ctrl + click on a stone makes a new one.
	do
		local use, make, reagents, countOf = Core.classItems()
		local extra = {}
		for _, id in ipairs(reagents) do extra[#extra + 1] = { item = id, reagent = true } end
		drawer(G.class, db.showClass, use, nil, make, extra)
		Dock.classCount = countOf
		local all = { G.class.main }
		for _, b in ipairs(G.class.buttons) do all[#all + 1] = b end
		for _, b in ipairs(all) do
			local maker = b.entry and b.entry.item and not b.entry.reagent and Core.makerOf(b.entry.item)
			Dock.ctrlCast(b, 1, maker)
		end
	end
	drawer(G.petfood, db.showPetFood and Core.isHunter(), Core.petFoods(), { feed = true })
	drawer(G.weapon, db.showWeapon, Core.weaponBuffs(), Dock.weaponSlots())

	-- trinkets: each slot on the dock, the ones in your bags in the drawer of each
	local bagTrinkets = Dock.trinketEntries()
	for _, g in ipairs({ G.trinket, G.trinket2 }) do
		assign(g.main, { slot = g.slot })
		g.current = bagTrinkets
		fillColumn(g, bagTrinkets)
	end
	assign(Dock.trinketKey, { slot = Dock.useTrinketSlot() })

	local mounts = db.showMounts and Core.mounts() or {}
	Core.mountsLaid(mounts)
	local mainMount = Core.mainMount(mounts)
	assign(G.mount.main, mainMount)
	G.mount.current = without(mounts, mainMount)
	fillColumn(G.mount, G.mount.current)

	local pets = db.showCompanions and Core.collection("companion") or {}
	local mainPet = Core.collectionMain("companion", pets)
	assign(G.companion.main, mainPet)
	G.companion.current = without(pets, mainPet)
	fillColumn(G.companion, G.companion.current)

	currentScrolls = Dock.sortScrolls(Core.scrolls())
	while #currentScrolls > ns.MAX_SCROLLS do table.remove(currentScrolls) end
	-- a mage who knows Comprehend Scroll: it stays on the slot, and a hover over it opens the scrolls
	local comprehend = Core.spellKnown(ns.COMPREHEND_SCROLL) and ns.COMPREHEND_SCROLL or nil
	G.scroll.hover = comprehend ~= nil
	if comprehend then
		assign(G.scroll.main, { spell = comprehend })
	else
		local mainScroll = Core.mostUsedScroll(currentScrolls)
		assign(G.scroll.main, mainScroll and { item = mainScroll.id }, Dock.scrollOpts(mainScroll))
	end
	fillScrollRow(G.scroll)

	-- Which dock each shelf sits on: the one you chose in the menu (Dock.homeOf; the main dock when none). A shelf (its
	-- secure buttons) sits on one dock only, and stays there: each dock is minimized, restored and laid out on its own.
	local seqs = {}
	for i = 1, #docks do seqs[i] = {} end
	local function group(i, key, list)
		local seq = seqs[i]
		if seq and #list > 0 then seq[#seq + 1] = { key = key, list = list } end
	end
	-- alwaysToggle: the arrow shows with nothing else in the drawer; allowEmpty: the shelf shows with nothing on it (the
	-- mount: drag one in). The scroll shelf shows only with something on it: a mage's Comprehend Scroll or a scroll in
	-- the bags; so not for other classes with no scrolls (an empty slot there was a red question mark).
	local function shelf(g, show, alwaysToggle, allowEmpty)
		if not (show and (g.main.entry or allowEmpty)) then return {} end
		g.cornerOn = alwaysToggle or #g.current > 0
		return { g.main }
	end
	local function trinkets(show) -- both slots
		local list = shelf(G.trinket, show)
		list[#list + 1] = shelf(G.trinket2, show)[1]
		return list
	end

	local SHOW = { spell = "showSpells", mount = "showMounts", companion = "showCompanions" }
	for di, D in ipairs(docks) do
		if D.cfg and D.cfg.collapsed then
			-- minimized: its toolbox (from its own shelves), up to 3 buttons (the attack drawer, a drawer's slot with
			-- its drawer arrow, your mount...), each only when it has something; or the addon icon that restores it
			for _, key in ipairs(Dock.miniKeys(D)) do
				if G[key] and G[key].main then group(di, key, key == "trinket" and trinkets(true) or shelf(G[key], true, key == "scroll")) end
			end
		elseif D.cfg then
			for _, key in ipairs(Dock.SHELVES) do
				if Dock.homeOf(key) == di then
					if key == "favs" then
						local list = {}
						for i, b in ipairs(favButtons) do
							if favs[i] then list[#list + 1] = b end
						end
						group(di, key, list)
					elseif key == "trinket" then
						group(di, key, trinkets(db.showTrinkets))
					else
						group(di, key, shelf(G[key], not SHOW[key] or db[SHOW[key]], key == "scroll", key == "mount"))
					end
				end
			end
		end
	end

	-- Where they sit on each dock. One line (rows 1): the groups in order along its axis, a divider between groups.
	-- More lines (rows; columns when vertical): an even grid in reading order, the groups whose drawer holds something
	-- first so they take the top row (see below).
	local step = SIZE + GAP
	for di, D in ipairs(docks) do
		if D.cfg then
			docks.cur = D
			local C, seq = D.cfg, seqs[di]
			local mini = C.collapsed and true or false
			local vert, lh = C.vertical and true or false, labelH(C)
			-- nothing on it: the addon icon (minimized: it restores the dock; else its menu)
			if #seq == 0 then seq[1] = { list = { di == 1 and iconButton or D.empty }, quiet = true } end
			local want = mini and 1 or Dock.rows(C)
			local len, lines = 0, 1
			-- b of group s at x, y on this dock. line: its row (its column when vertical); at: how far along that line.
			local function place(b, s, line, at, x, y)
				b.at, b.line, b.dockAt = at, line, D
				if b:GetParent() ~= D then b:SetParent(D) end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", D, "TOPLEFT", x, -y)
				b:Show()
				if not s.quiet then shown[#shown + 1] = b end
				if b.group and (b.isToggle or b.kind == "main") then b.group.allowed = true end
			end
			if want > 1 then
				-- An even grid in reading order (left to right, then the next row down), the same gap both ways, so
				-- every button sits in line with the others (no dividers, no names). The groups whose drawer holds
				-- something come first and take the top row; then the rest. Each kind keeps its order.
				local cells = {}
				for pass = 1, 2 do
					for _, s in ipairs(seq) do
						local g = s.key and G[s.key]
						local full = (g and g.cornerOn and (g.count or 0) > 0) and true or false
						if full == (pass == 1) then
							for _, b in ipairs(s.list) do cells[#cells + 1] = { b = b, s = s } end
						end
					end
				end
				local n = math.max(1, #cells)
				local across = vert and math.min(want, n) or math.ceil(n / want) -- buttons in a row on screen
				local down = math.ceil(n / across)                                -- rows on screen
				for i, c in ipairs(cells) do
					local r, col = math.floor((i - 1) / across), (i - 1) % across
					local x, y = PAD + col * step, PAD + r * step
					if vert then place(c.b, c.s, col, y, x, y) else place(c.b, c.s, r, x, x, y) end
				end
				lines = vert and across or down
				len = PAD * 2 + (vert and down or across) * step - GAP
			else
				-- One line: a divider between groups (not in the minimized toolbox); on a horizontal dock their names
				-- over them.
				local pos, divs = PAD, 0
				for i, s in ipairs(seq) do
					if i > 1 and not mini then
						pos = pos - GAP + GROUP_GAP / 2
						divs = divs + 1
						local d = getDivider(D, divs)
						d:ClearAllPoints()
						if vert then
							d:SetPoint("TOPLEFT", D, "TOPLEFT", PAD, -pos)
							d:SetSize(SIZE, 1)
						else
							d:SetPoint("TOPLEFT", D, "TOPLEFT", pos, -(PAD - 1))
							d:SetSize(1, lh + SIZE)
						end
						d:Show()
						ns.Skins.divider(D, d, vert, theme()) -- the action bars' own divider, for a look that has it
						pos = pos + 1 + GROUP_GAP / 2
					end
					local start = pos
					for _, b in ipairs(s.list) do
						if vert then place(b, s, 0, pos, PAD, pos) else place(b, s, 0, pos, pos, PAD + lh) end
						pos = pos + step
					end
					if lh > 0 and s.key then
						local stop = pos - GAP
						-- the name centred over its group, up to 3 px into the gap on each side; longer: cut with ".."
						local lab, room = getLabel(D, i), stop - start + 6
						Dock.fitText(lab, title(s.key), room)
						lab:ClearAllPoints()
						lab:SetPoint("TOP", D, "TOPLEFT", (start + stop) / 2, -(PAD - 1))
						lab:SetWidth(room + 4)
						lab:Show()
					end
				end
				len = pos - GAP + PAD
			end
			D.lineCount, D.len, D.vert = lines, len, vert
			local thick = PAD * 2 + lines * (lh + SIZE) + (lines - 1) * LINE_GAP
			if vert then D:SetSize(thick, len) else D:SetSize(len, thick) end
			D.noBrackets = (vert or mini) and true or false -- the corner brackets: on the long dock only
			paintPanel(D)
		end
	end

	-- a shelf's drawer button: on its main button's corner. It and the drawer belong to the dock the slot sits on.
	for _, g in pairs(G) do
		local D = g.main.dockAt or dock
		if g.toggle:GetParent() ~= D then g.toggle:SetParent(D) end
		if g.pop:GetParent() ~= D then
			g.pop:SetParent(D)
			g.pop:SetFrameStrata(STRATA)
			g.pop:SetFrameLevel((D:GetFrameLevel() or 1) + 10)
			ns.Skins.level(g.pop)
		end
		local on = g.main and g.cornerOn and g.main:IsShown()
		-- the totem bar's tab: shown while the mouse is on its slot (else always, on the corner)
		g.toggle.edgeOn = (on and db.drawerArrow == "edge") and true or false
		if g.toggle:GetAttribute("_onclick") then g.toggle:SetAttribute("edge", g.toggle.edgeOn) end
		if on then
			Dock.placeToggle(g.toggle, g.main, D.away or away)
			g.toggle:SetFrameLevel((g.main:GetFrameLevel() or 1) + 8)
			if g.toggle.edgeOn then Dock.edgeShow(g.toggle) else g.toggle:Show() end
		end
		setPeek(g.toggle, on and (g.autoClose or g.hover) and (g.count or 0) > 0)
		if g.toggle:GetAttribute("_onclick") then g.toggle:SetAttribute("hover", g.hover and true or false) end
	end

	-- the popups: next to their slot, growing over its dock toward the dock's middle (a slot on the right half of the
	-- dock opens to the left); open only while their group is on a dock and has something in it
	for _, g in pairs(G) do
		local slot = g.main or g.toggle
		local D = slot.dockAt or dock
		useDock(D)
		local beyond = (slot.at or 0) + SIZE / 2 > (D.len or 0) / 2
		if D.vert then g.grow = beyond and "UP" or "DOWN" else g.grow = beyond and "LEFT" or "RIGHT" end
		grow = g.grow
		local n = (g == G.scroll) and layoutScrollRow(g) or layoutColumn(g)
		anchorPop(g.pop, slot, edgeGap(slot) + 3, POP_PAD)
		local t = g.toggle
		t.ready = g.allowed and n > 0
		if t:GetAttribute("_onclick") then t:SetAttribute("ready", t.ready) end
		if not t.ready then
			g.pop:Hide()
		elseif t.autoHide and SecureHandlerExecute and g.pop:IsShown() then
			local pinned, over = t:GetAttribute("pinned"), g.pop:IsMouseOver()
			-- (one a hover opened, the mouse gone: the game is closing it already)
			if pinned or over or slot:IsMouseOver() then SecureHandlerExecute(t, ns.SNIPPETS.rehover) end
			if pinned and not over then Dock.closeUntouched(g.pop) end
		end
	end
	useDock(dock)
	Dock.layoutQuest()
	if G.scroll.allowed and (G.scroll.count or 0) > 0 then
		local pop, other = G.scroll.pop, false -- (a list opened by a hover stays while the mouse is on it or its slot)
		for _, t in ipairs(toggles) do other = other or (t.pop ~= pop and t.pop:IsShown()) end -- (one open at a time)
		if db.scrollsOpen and not other then pop:Show()
		elseif not (pop:IsShown() and (pop:IsMouseOver() or G.scroll.main:IsMouseOver())) then pop:Hide() end
	end
	G.scroll.wasOpen = G.scroll.pop:IsShown() and true or false
	local st = G.scroll.toggle -- (the secure side's "kept open by its arrow")
	if st:GetAttribute("_onclick") and not InCombatLockdown() then st:SetAttribute("pinned", db.scrollsOpen and true or false) end
	updateArrows()

	Dock.updateCover()
	Dock.showDocks()
	Dock.updateKeys(true)
	Dock.update()
	Core.textsLaid()
	if addMenu and addMenu:IsShown() then refreshAddMenu() end
	if gearMenu and gearMenu:IsShown() and Dock.refreshMenu then Dock.refreshMenu() end
end

-- A drag ended: the layout that waited for it.
function Dock.dragDone()
	Dock.dragging = nil
	if Dock.layoutWaits then Dock.relayout() end
end

function Dock.update()
	if not dock then return end
	Dock.updateDue = nil
	for _, b in ipairs(shown) do
		if not Dock.unseen(b) then refreshButton(b) end
	end
	Dock.cureFace()
end

-- For the events: several of them come in one frame (a cast: cooldowns, a buff, the bags), the buttons are refreshed
-- once, on the next one.
function Dock.updateSoon()
	if Dock.updateDue then return end
	Dock.updateDue = true
	C_Timer.After(0, function()
		if not Dock.updateDue then return end -- (done meanwhile: a layout)
		local ok, err = pcall(Dock.update)
		if not ok then Core.report("update", err) end
	end)
end

function Dock.onAura()
	readBuffs()
	if dock and not InCombatLockdown() then
		updateNext()
		if Dock.upkeepChanged() or Dock.cureNow() ~= Dock.cureShown then
			Dock.relayout()
			return
		end
	end
	Dock.updateSoon()
end

-- Is another buff of yours missing (or none now) than the one the protection drawer's slot shows?
function Dock.upkeepChanged()
	if not (db and db.showSpells and G.guard) or aurasHidden() then return false end -- (hidden: nobody knows yet)
	local ids = {}
	for _, id in ipairs(Core.spellDrawer("guard")) do
		if Core.spellName(id) and #ids <= ns.MAX_DRAWER then ids[#ids + 1] = id end
	end
	return Dock.missingUpkeep(ids) ~= Dock.upkeepShown
end

function Dock.afterCombat()
	Dock.fightOver()
	for _, g in pairs(G) do
		if g.pop.closeAfterCombat then g.pop:Hide() end
	end
	if dirty then
		Dock.place()
		Dock.relayout()
	else
		Dock.onAura() -- (buffs that came and went in the fight, hidden then)
		updateArrows()
		for _, g in pairs(G) do Dock.edgeShow(g.toggle) end
	end
	C_Timer.After(0.5, function() -- (the game may still hide them at this moment)
		if not InCombatLockdown() then Dock.onAura() end
	end)
	if escFrame and not escFrame:IsShown() then -- an Esc in the fight took it: Esc closes the open ones again
		for _, t in ipairs(toggles) do
			if t.pop:IsShown() then escFrame:Show() break end
		end
	end
end

function Dock.isDirty() return dirty end

-- laidOut: from a layout. The keys' labels are read once then; after that they change only with UPDATE_BINDINGS.
function Dock.updateKeys(laidOut)
	if not dock then return end
	if not (laidOut and Dock.keysRead) then
		Dock.keysRead = true
		for _, b in ipairs(allButtons) do
			local name = b:GetName()
			local k = name and GetBindingKey and GetBindingKey("CLICK " .. name .. ":LeftButton")
			b.key:SetText(Parser.shortKey(k))
		end
	end
	if Dock.keysFrame and Dock.keysFrame:IsShown() then Dock.keysFrame.refresh() end
end

local function outOfCombat()
	if InCombatLockdown() then
		Core.Print(L("Savaşta dock değiştirilemez; savaştan sonra tekrar dene.", "The dock cannot change in combat; try again after combat."))
		return false
	end
	return true
end

-- Every dock (the ones you added too).
function Dock.setHidden(hide)
	if not outOfCombat() then return end
	db.dockHidden = hide and true or nil
	Dock.showDocks()
	Dock.update()
end

-- D: which dock (the main one when not given).
function Dock.setVertical(on, D)
	if not outOfCombat() then return end
	local C = D and D.cfg or db
	C.vertical = on and true or false
	Dock.relayout()
end

function Dock.setCollapsed(on, D)
	if not outOfCombat() then return end
	local C = D and D.cfg or db
	C.collapsed = on and true or false
	Dock.relayout()
end

-- Lines of buttons on a dock (C: its settings; the main dock's when not given): 1 to 4 rows (columns when vertical).
-- More lines, a shorter dock.
function Dock.rows(C)
	C = C or db
	return math.max(1, math.min(4, math.floor(tonumber(C.rows) or 1)))
end

-- n: 1 to 4; nil: the next one (1, 2, 3, 4, 1...). D: which dock (the main one when not given).
function Dock.setRows(n, D)
	if not outOfCombat() then return end
	local C = D and D.cfg or db
	n = tonumber(n) or (Dock.rows(C) % 4 + 1)
	C.rows = math.max(1, math.min(4, math.floor(n)))
	Dock.relayout()
end

local function rowsName(C)
	C = C or db
	return (C.vertical and L("Sütun: ", "Columns: ") or L("Satır: ", "Rows: ")) .. Dock.rows(C)
end

-- More docks: each with the shelves you put on it once (its menu: Shelves; a shelf sits on one dock only), its own
-- place, rows, direction, minimized or not and toolbox. A new one starts empty in the middle of the screen.
function Dock.addDock()
	if not outOfCombat() then return end
	if type(db.extra) ~= "table" then db.extra = {} end
	if Dock.dockCount() >= Dock.MAX_DOCKS then return end
	db.extra[#db.extra + 1] = {}
	local n = Dock.dockCount()
	Dock.place()
	Dock.relayout()
	Core.Print(L("Dock " .. n .. " eklendi (ekranın ortasında; Alt + sürükle: taşı). Raflarını menüden seç: bir raf tek bir dock'ta durur. Her dock'un satırı, yönü ve simge hali kendinin.",
		"Dock " .. n .. " added (in the middle of the screen; Alt + drag: move it). Pick its shelves in the menu: a shelf sits on one dock only. Each dock has its own rows, direction and minimized state."))
	if docks[n] then Dock.toggleMenu(docks[n], "shelves") end
end

-- Dock n goes; its shelves go back to the main dock (the docks after it move up one).
function Dock.removeDock(n)
	if not outOfCombat() then return end
	if not (n and n >= 2 and type(db.extra) == "table" and db.extra[n - 1]) then return end
	table.remove(db.extra, n - 1)
	if type(db.places) == "table" then -- every character's places of the docks after it move up one too (and in every layout)
		local function shift(T)
			if type(T) == "table" and type(T.extra) == "table" then
				for i = n - 1, Dock.MAX_DOCKS - 1 do T.extra[i] = T.extra[i + 1] end
			end
		end
		for _, P in pairs(db.places) do
			shift(P)
			if type(P) == "table" and type(P.layouts) == "table" then
				for _, T in pairs(P.layouts) do shift(T) end
			end
		end
	end
	if type(db.home) == "table" then
		for key, at in pairs(db.home) do
			if at == n then
				db.home[key] = nil
			elseif type(at) == "number" and at > n then
				db.home[key] = at - 1
			end
		end
	end
	if #db.extra == 0 then db.extra = nil end
	Dock.place()
	Dock.relayout()
end

-- Puts a shelf on dock `at` (1: the main dock).
function Dock.setHome(key, at)
	if not outOfCombat() then return end
	at = math.floor(tonumber(at) or 1)
	if type(db.home) ~= "table" then db.home = {} end
	db.home[key] = (at > 1 and at <= Dock.dockCount()) and at or nil
	Dock.relayout()
end

-- Shift + Alt + right click over a shelf (on its dock's cover, which takes the mouse while Alt is down): that shelf
-- goes to the next dock. True when the click was over a shelf of dock D.
function Dock.moveShelfUnder(D)
	for _, key in ipairs(Dock.SHELVES) do
		local list = key == "favs" and favButtons or { G[key] and G[key].main }
		if key == "trinket" then list[2] = G.trinket2.main end
		for _, b in ipairs(list) do
			if b:IsShown() and b.dockAt == D and b:IsMouseOver() then
				local count = Dock.dockCount()
				if count < 2 then
					sayOnScreen(L("Rafı taşımak için önce yeni bir dock ekle (menü: Yeni dock ekle)", "To move a shelf, add another dock first (menu: Add a dock)"))
					return true
				end
				local at = Dock.homeOf(key) % count + 1
				Dock.setHome(key, at)
				if Dock.homeOf(key) == at then
					sayOnScreen(Dock.shelfName(key) .. " → " .. (at == 1 and L("Ana dock", "Main dock") or ("Dock " .. at)))
				end
				return true
			end
		end
	end
	return false
end

-- What the minimized dock can hold, a toolbox: up to 3 of these, in the order you ticked them (Settings): that group's
-- slot on the dock, with its drawer arrow. The saved keys shot / melee (the two attack buttons before) mean "spell".
local MINI = {
	{ "spell", "Atak çekmecesi", "Attack drawer" }, { "trinket", "Trinket", "Trinket" },
	{ "strike", "Saldırı büyüsü", "Offense spell" }, { "guard", "Koruma büyüsü", "Defense spell" }, { "heal", "Heal", "Heal" }, { "bandage", "Bandaj", "Bandage" },
	{ "mana", "Mana pot", "Mana potion" }, { "food", "Yemek", "Food" }, { "water", "Su / yemek", "Water / food" },
	{ "petfood", "Pet yemeği", "Pet food" }, { "weapon", "Zehir / silah", "Poison / weapon" }, { "class", "Sınıf eşyaları", "Class items" },
	{ "bomb", "Bomba", "Explosive" }, { "mount", "Binek", "Mount" }, { "companion", "Süs peti", "Companion" },
	{ "scroll", "Scroll", "Scroll" }, { "prof", "Meslek", "Professions" },
}
local MINI_MAX = 3
local MINI_DEFAULT = { "spell", "heal", "mount" }
local MINI_OK = {}
for _, m in ipairs(MINI) do MINI_OK[m[1]] = true end

-- A shelf's name in the menus and messages.
function Dock.shelfName(key)
	if key == "favs" then return L("Sık kullanılanlar", "Frequent items") end
	for _, m in ipairs(MINI) do
		if m[1] == key then return L(m[2], m[3]) end
	end
	return key
end

-- Dock D's toolbox (the main dock when not given): only its own shelves (a shelf on another dock is not on it). Not
-- chosen yet: the main dock's default (attack, heal, mount); another dock's first three shelves.
function Dock.miniKeys(D)
	D = D or dock
	local n, C = D.dockNo or 1, D.cfg or db
	local saved = type(C.miniKeys) == "table" and C.miniKeys or (n == 1 and MINI_DEFAULT) or Dock.SHELVES
	local out, seen = {}, {}
	for _, k in ipairs(saved) do
		if k == "shot" or k == "melee" then k = "spell" end -- the two attacks became one drawer
		if MINI_OK[k] and not seen[k] and #out < MINI_MAX and Dock.homeOf(k) == n then out[#out + 1], seen[k] = k, true end
	end
	return out
end

function Dock.inMini(key, D)
	for _, k in ipairs(Dock.miniKeys(D)) do
		if k == key then return true end
	end
	return false
end

-- Puts key in dock D's toolbox (at the end) or takes it out. Refused past MINI_MAX, and for a shelf on another dock.
function Dock.setMini(key, on, D)
	D = D or dock
	local out = {}
	for _, k in ipairs(Dock.miniKeys(D)) do
		if k ~= key then out[#out + 1] = k end
	end
	if on and MINI_OK[key] and Dock.homeOf(key) == (D.dockNo or 1) then
		if #out >= MINI_MAX then
			Core.Print(L("Simge halinde en fazla 3 buton olur: önce birini kaldır.", "Up to 3 buttons on the minimized dock: take one off first."))
		else
			out[#out + 1] = key
		end
	end
	local C = D.cfg or db
	C.miniKeys = out
	Dock.relayout()
end

local function repaint()
	for _, f in ipairs(panels) do paintPanel(f) end
	for _, b in ipairs(painted) do paintButton(b) end
	for _, D in ipairs(docks) do
		for _, d in pairs(D.dividers) do
			colour(d, theme().divider)
			if d:IsShown() then ns.Skins.divider(D, d, d.vert, theme()) end
		end
	end
end

-- "forever", "bronze" or "navy"; anything else switches to the next one. Looks only: works in combat too.
function Dock.setTheme(name)
	local key = ns.Skins.find(name)
	if key and ns.Skins.ok(key) then
		db.theme = key
	elseif name == nil then -- the next look this client has
		local list = ns.Skins.available()
		local cur = theme().key
		for i, s in ipairs(list) do
			if s.key == cur then
				db.theme = list[i % #list + 1].key
				break
			end
		end
	else
		Core.Print(L("Böyle bir görünüm yok (ya da bu oyunda çizimi yok): ", "No such look (or this client lacks its art): ") .. tostring(name))
		return
	end
	repaint()
	if options and options.refreshLooks then options.refreshLooks() end
end

-- The game's frames are laid out once the world is entered: look for its slot frame again.
function Dock.refreshSkin()
	skin = nil
	ns.Skins.forget()
	if dock then repaint() end
end

local function themeName(s)
	s = s or theme()
	return L(s.name[1], s.name[2])
end
Dock.themeName = themeName

-- /docks doku: which slot frame the dock copied, and what the bag bar's slot is made of (to match a client's UI).
function Dock.skinReport()
	local out = { L("Tema: ", "Theme: ") .. themeName() .. " (" .. theme().key .. ")" }
	local names = {}
	for _, k in ipairs(ns.Skins.available()) do names[#names + 1] = k.key end
	out[#out + 1] = L("Bu oyundaki görünümler: ", "Looks in this client: ") .. table.concat(names, ", ")
	for _, k in ipairs(ns.Skins.LIST) do -- the ones left out, and the first piece of art the game did not give
		if not ns.Skins.ok(k) then
			out[#out + 1] = L("Çizimi yok: ", "No art: ") .. k.key .. " (" .. tostring(ns.Skins.missing(k)) .. ")"
		end
	end
	local s = findSkin()
	out[#out + 1] = s and (L("Yuva çerçevesi: ", "Slot frame: ") .. s.atlas .. " (" .. s.source .. ")")
		or L("Yuva çerçevesi: oyunda bulunamadı, kendi bronz çerçevesini çiziyor", "Slot frame: not found in the game, drawing its own bronze frame")
	out[#out + 1] = L("Forever çerçevesi (heavybronze): ", "Forever frame (heavybronze): ") .. (hasHeavy() and L("var", "found") or L("yok", "not found"))
	local function num(v) return type(v) == "number" and string.format("%.0f", v) or "?" end
	for _, name in ipairs({ "CharacterBag0Slot", "MainMenuBarBackpackButton", "ActionButton1" }) do
		local src = _G[name]
		if src and src.GetRegions then
			local bw, bh = src:GetSize()
			out[#out + 1] = name .. " " .. num(bw) .. "x" .. num(bh) .. ":"
			local regions = { src:GetRegions() }
			local n = 0
			for _, r in ipairs(regions) do
				if n < 8 and r.GetObjectType and r:GetObjectType() == "Texture" and r:IsShown() then
					local atlas = r.GetAtlas and r:GetAtlas()
					local w, h = r:GetSize()
					out[#out + 1] = "   " .. tostring((r.GetDrawLayer and r:GetDrawLayer()) or "") .. " " .. (atlas and ("atlas " .. atlas)
						or ("file " .. tostring(r:GetTexture()))) .. " " .. num(w) .. "x" .. num(h)
					n = n + 1
				end
			end
		end
	end
	return out
end

-- What the cursor holds: "item", id | "spell", id, isMount | nil.
local function cursorThing()
	local kind, a, b, c = GetCursorInfo()
	if kind == "item" and a then return "item", a end
	if kind == "spell" then
		local id = c
		if not id and a and GetSpellBookItemInfo then
			local ok, _, sid = pcall(GetSpellBookItemInfo, a, b)
			if ok then id = sid end
		end
		if not id and a and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
			local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, a, b)
			if ok and type(info) == "table" then id = info.spellID or info.actionID end
		end
		if id then return "spell", id end
	elseif kind == "mount" and C_MountJournal then
		for _, fn in ipairs({ C_MountJournal.GetMountInfoByID or false, C_MountJournal.GetDisplayedMountInfo or false }) do
			if fn then
				local ok, _, sid = pcall(fn, a)
				if ok and type(sid) == "number" then return "spell", sid, "mount" end
			end
		end
	elseif kind == "companion" and (b == "MOUNT" or b == "CRITTER") and GetCompanionInfo then
		local ok, _, _, sid = pcall(GetCompanionInfo, b, a)
		if ok and type(sid) == "number" then return "spell", sid, b == "MOUNT" and "mount" or "companion" end
	end
end

-- Something dropped on the dock. On the mount or pet shelf (target "mount" / "companion"; main: on the one on the
-- dock, it takes its place), or a mount or pet anywhere: it goes on its shelf. Else an item is pinned and a spell goes
-- on the spell shelf.
function Dock.dropCursor(target, main)
	local kind, id, from = cursorThing()
	if not kind then return end
	ClearCursor()
	local into = (target == "mount" or target == "companion") and target or from
	if not into and not target then
		if kind == "spell" then
			into = (Core.isMountSpell(id) and "mount") or (Core.isCompanionSpell(id) and "companion") or nil
		else
			into = (Core.isMountItem(id) and "mount") or (Core.isCompanionItem(id) and "companion") or nil
		end
	end
	if into then
		Core.addToCollection(into, kind == "spell" and { spell = id } or { item = id }, main)
	elseif kind == "item" then
		Core.pin(id)
	elseif Core.isAttack(id) then
		Core.Print(L("Atak çekmecesinde yakın dövüş ve menzilli atak kendiliğinden var.", "The attack drawer has your melee and ranged attack by itself."))
	else
		Core.addToSpellDrawer((target == "strike" or target == "guard") and target or Core.spellKind(id), id)
	end
	Dock.relayout()
end
local function drop() Dock.dropCursor() end

-- WoW Forever's spellbook makes a spell glow when it is on no action bar (Blizzard_PlayerSpells, SpellBookItemMixin:
-- UpdateActionBarAnim, from C_ActionBar.FindSpellActionButtons). The dock's buttons are not action slots, so a spell on
-- a dock glowed as if it were nowhere. After the book decides, the glow stops for a spell on a dock: a post-hook that
-- writes nothing on the book's item, so casting from the book stays untainted. The book's tooltip line ("not on your
-- action bars") stays. Classic Era's spellbook has no such glow.
function Dock.dockSpellNames()
	local now = GetTime()
	if Dock.spellNames and Dock.spellNamesAt == now then return Dock.spellNames end -- once a frame
	local names = {}
	local function add(id)
		local n = id and Core.spellName(id)
		if type(n) == "string" then names[n] = true end
	end
	for _, g in pairs(G) do
		if g.main and g.main.entry then add(g.main.entry.spell) end
		for _, b in ipairs(g.buttons or {}) do
			if b.entry then add(b.entry.spell) end
		end
	end
	if Core.usesMana() then -- a mage's conjures: Ctrl + click on the water and mana drawers
		if db.showWater then
			add(Core.bestConjure(ns.CONJURE_WATER))
			add(Core.bestConjure(ns.CONJURE_FOOD))
		end
		if db.showMana then add(Core.bestConjure(ns.CONJURE_GEM)) end
	end
	Dock.spellNames, Dock.spellNamesAt = names, now
	return names
end

function Dock.hookSpellBook()
	if Dock.bookHooked or not hooksecurefunc or type(SpellBookItemMixin) ~= "table"
		or type(SpellBookItemMixin.UpdateActionBarAnim) ~= "function" then return end
	Dock.bookHooked = true
	local function after(item)
		local hl = item and item.Button and item.Button.ActionBarHighlight
		local info = item and item.spellBookItemInfo
		if not (hl and hl.Anim and info and hl.Anim:IsPlaying()) then return end
		local ok, n = pcall(Core.spellName, info.actionID)
		if ok and type(n) == "string" and not secret(n) and Dock.dockSpellNames()[n] then hl.Anim:Stop() end
	end
	hooksecurefunc(SpellBookItemMixin, "UpdateActionBarAnim", after)
	-- the book's items copy the mixin when they are made: the ones made before this got the function without the hook
	local book = PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame
	local paged = book and book.PagedSpellsFrame
	if paged and paged.EnumerateFrames then
		pcall(function()
			for a, b in paged:EnumerateFrames() do
				local item = type(b) == "table" and b or a
				if type(item) == "table" and item.UpdateActionBarAnim then hooksecurefunc(item, "UpdateActionBarAnim", after) end
			end
		end)
	end
end

-- ---------------------------------------------------------------------------------------------
-- The dock's menu (Alt + right click on the dock, or right click on the minimized icon)

-- The rows of the menu of the dock in gearMenu.dockAt. Page "shelves": which dock each shelf sits on (a click moves
-- it to the next dock). Page "mini": this dock's toolbox when minimized (a click puts a shelf in or takes it out).
local function menuRows()
	local D = gearMenu.dockAt or dock
	local C, n, count = D.cfg or db, D.dockNo or 1, Dock.dockCount()
	local function dockName(i) return i == 1 and L("Ana dock", "Main dock") or ("Dock " .. i) end
	local shelfName = Dock.shelfName
	local back = { L("< Geri", "< Back"), function() gearMenu.page = nil end, true }
	if gearMenu.page == "shelves" then
		local list = { back }
		for _, key in ipairs(Dock.SHELVES) do
			local at = Dock.homeOf(key)
			list[#list + 1] = { (at == n and "|cff66ff66" or "|cffbbbbbb") .. shelfName(key) .. ": " .. dockName(at) .. "|r",
				function() Dock.setHome(key, at % count + 1) end, true }
		end
		return list
	end
	if gearMenu.page == "looks" then -- every look this client has the art of; a click puts it on
		local list = { back }
		local cur = theme().key
		for _, sk in ipairs(ns.Skins.available()) do
			list[#list + 1] = { (sk.key == cur and "|cff66ff66" or "|cffffffff") .. themeName(sk) .. "|r  |cff999999" .. L(sk.from[1], sk.from[2]) .. "|r",
				function() Dock.setTheme(sk.key) end, true }
		end
		return list
	end
	if gearMenu.page == "mini" then
		local list = { back }
		for _, key in ipairs(Dock.SHELVES) do
			if key ~= "favs" and Dock.homeOf(key) == n then
				local on = Dock.inMini(key, D)
				list[#list + 1] = { (on and "|cff66ff66" or "|cffbbbbbb") .. shelfName(key) .. (on and L(": simgede", ": on it") or "") .. "|r",
					function() Dock.setMini(key, not on, D) end, true }
			end
		end
		if #list == 1 then
			list[2] = { "|cff999999" .. L("Bu dock'ta raf yok", "No shelves on this dock") .. "|r", function() end, true }
		end
		return list
	end
	local list = {
		{ L("Eşya ekle...", "Add an item..."), function() Dock.toggleAddMenu(D) end },
		{ C.vertical and L("Yatay yap", "Make it horizontal") or L("Dikey yap", "Make it vertical"), function() Dock.setVertical(not C.vertical, D) end },
		{ rowsName(C) .. L("  (tıkla: değiştir)", "  (click: change)"), function() Dock.setRows(nil, D) end, true },
	}
	local function add(label, fn, keep) list[#list + 1] = { label, fn, keep } end
	add(C.collapsed and L("Dock'u büyüt", "Restore the dock") or L("Simge haline küçült", "Minimize"), function() Dock.setCollapsed(not C.collapsed, D) end)
	add(L("Simgede görünenler...", "On it when minimized..."), function() gearMenu.page = "mini" end, true)
	if count > 1 then add(L("Raflar: hangisi hangi dock'ta...", "Shelves: which dock..."), function() gearMenu.page = "shelves" end, true) end
	if n > 1 then
		add(L("Bu dock'u kaldır", "Remove this dock"), function() Dock.removeDock(n) end)
	elseif count < Dock.MAX_DOCKS then
		add(L("Yeni dock ekle", "Add a dock"), function() Dock.addDock() end)
	end
	add(L("Görünüm: ", "Look: ") .. themeName() .. "...", function() gearMenu.page = "looks" end, true)
	-- this dock's own lock (the main dock's also holds the quest bar)
	add(C.locked and L("Konum kilidini aç", "Unlock the position") or L("Konumu kilitle", "Lock the position"), function() C.locked = not C.locked; Dock.relayout() end, true)
	add(L("Ayarlar", "Settings"), function() Dock.toggleOptions() end)
	return list
end

local function refreshMenu()
	local list = menuRows()
	local n = gearMenu.dockAt and gearMenu.dockAt.dockNo or 1
	local name = n == 1 and "Docks Forever" or ("Docks Forever · Dock " .. n)
	if gearMenu.page == "shelves" then name = L("Raflar · tıkla: taşı", "Shelves · click: move") end
	if gearMenu.page == "mini" then name = L("Simgede görünenler (en fazla 3)", "When minimized (up to 3)") end
	if gearMenu.page == "looks" then name = L("Görünüm · tıkla: uygula", "Look · click: put it on") end
	setText(gearMenu.title, name)
	local w = 108 -- the rows' width: the longest one's (the menu: 12 px more)
	for i, it in ipairs(list) do
		local r = gearMenu.rows[i]
		if not r then
			r = CreateFrame("Button", nil, gearMenu)
			r:SetSize(176, 20)
			r:SetPoint("TOPLEFT", gearMenu, "TOPLEFT", 6, -33 - (i - 1) * 20)
			r:RegisterForClicks("LeftButtonUp")
			r.text = text(r, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
			r.text:SetPoint("LEFT", r, "LEFT", 6, 0)
			local hl = r:CreateTexture(nil, "HIGHLIGHT")
			hl:SetColorTexture(1, 0.82, 0.35, 0.18)
			hl:SetAllPoints()
			r:SetScript("OnClick", function(self)
				if not self.keep then gearMenu:Hide() end
				self.fn()
				if self.keep and gearMenu:IsShown() then refreshMenu() end
			end)
			gearMenu.rows[i] = r
		end
		setText(r.text, it[1])
		r.fn, r.keep = it[2], it[3]
		r:Show()
		local tw = r.text.GetStringWidth and r.text:GetStringWidth()
		if type(tw) == "number" then w = math.max(w, tw + 16) end
	end
	for i = #list + 1, #gearMenu.rows do gearMenu.rows[i]:Hide() end
	w = math.max(w, Dock.titleRoom(gearMenu) - 12)
	for i = 1, #list do gearMenu.rows[i]:SetWidth(w) end
	gearMenu:SetSize(w + 12, 41 + #list * 20)
end
Dock.refreshMenu = refreshMenu

-- owner: what was clicked (the menu is that one's dock's); page "shelves": open on which dock each shelf sits on.
function Dock.toggleMenu(owner, page)
	if not gearMenu then
		gearMenu = menuFrame("DocksForeverMenu")
		gearMenu.rows = {}
	end
	local D = Dock.dockOf(owner)
	if gearMenu:IsShown() and gearMenu.dockAt == D and gearMenu.page == page then
		gearMenu:Hide()
		return
	end
	closeMenus(gearMenu)
	gearMenu.dockAt, gearMenu.page = D, page
	refreshMenu()
	useDock(D)
	anchorPop(gearMenu, owner or D, 4, 0)
	useDock(dock)
	gearMenu:Show()
end

-- ---------------------------------------------------------------------------------------------
-- Settings > Keys: for each drawer a key for its slot on the dock (it uses what is on it) and one that opens / closes
-- the drawer, written into the game's own key bindings (the same ones as Esc > Key Bindings > Docks Forever). Click a
-- key button, then press a key (with Shift, Ctrl or Alt if you like) or a mouse button; Esc: cancel; right click:
-- clear. A key the game uses for something else is asked about first.

Dock.MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
	LMETA = true, RMETA = true, UNKNOWN = true } -- not a key by themselves
Dock.MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

-- A key with the modifiers held, as the game writes it: ALT-CTRL-SHIFT-F.
function Dock.keyChord(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

-- Gives key to the command cmd (its other keys let go of it: one key per role here; no key: it has none) and saves
-- the game's key bindings. Not in combat.
function Dock.bindKey(cmd, key)
	if InCombatLockdown() then return false end
	for _, k in ipairs({ GetBindingKey(cmd) }) do SetBinding(k) end
	if key then SetBinding(key, cmd) end
	if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
	return true
end

-- The name of a key, as the game shows it ("-": none).
function Dock.keyText(key)
	if not key or key == "" then return "-" end
	local s = GetBindingText and GetBindingText(key)
	return (type(s) == "string" and s ~= "") and s or key
end

-- The Look tab, on the page f: every look this client has the art of, in two columns (its name, and the era its art
-- comes from under it); a click puts it on.
function Dock.buildLooksPage(f)
	local head = text(f, 12, 1, 0.82, 0, nil, "LEFT", FONT, GameFontNormal)
	head:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -2)
	head:SetWidth(330)
	setText(head, L("Görünüm: oyunun kendi çizimleri, her dönemden", "Look: the game's own art, from every era"))
	-- the ornaments (end caps, gryphons): on the header's line
	local decor = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	decor:SetSize(24, 24)
	decor:SetPoint("TOPLEFT", f, "TOPLEFT", 340, 3)
	local decorName = text(f, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
	decorName:SetPoint("LEFT", decor, "RIGHT", 2, 1)
	setText(decorName, L("Süslemeler: uçlar, grifonlar", "Ornaments: end caps, gryphons"))
	decor:SetScript("OnClick", function(self)
		db.decor = self:GetChecked() and true or false
		Dock.refreshSkin()
	end)
	f.decor = decor
	local ROW, COL = 30, 280
	local hint = text(f, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	hint:SetWidth(540)
	setText(hint, L("Çizimi bu oyunda olmayan görünümler listede yok. Dock'un menüsünden de seçilir: Alt + sağ tık > Görünüm.",
		"Looks whose art this client lacks are not listed. Also in the dock's menu: Alt + right click > Look."))
	f.radios = {}
	-- a row for each look this client can draw (made again when that list changes: art the game gave late)
	local function fill(list)
		for _, rb in ipairs(f.radios) do rb:Hide(); rb.name:Hide(); rb.from:Hide() end
		local half = math.ceil(#list / 2)
		for i, s in ipairs(list) do
			local rb = f.radios[i]
			if not rb then
				local ok
				ok, rb = pcall(CreateFrame, "CheckButton", nil, f, "UIRadioButtonTemplate")
				if not ok or not rb then rb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate") end
				rb:SetSize(18, 18)
				rb.name = text(f, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
				rb.name:SetPoint("TOPLEFT", rb, "TOPRIGHT", 4, 1)
				rb.name:SetWidth(COL - 30)
				rb.from = text(f, 10, 0.62, 0.62, 0.62, nil, "LEFT", FONT, GameFontDisableSmall)
				rb.from:SetPoint("TOPLEFT", rb.name, "BOTTOMLEFT", 0, -2)
				rb.from:SetWidth(COL - 30)
				if rb.from.SetWordWrap then rb.from:SetWordWrap(false) end
				rb:SetScript("OnClick", function(self)
					Dock.setTheme(self.key)
					f.refresh()
				end)
				f.radios[i] = rb
			end
			local col, row = i > half and 1 or 0, (i > half and i - half or i) - 1
			rb:ClearAllPoints()
			rb:SetPoint("TOPLEFT", f, "TOPLEFT", col * COL + 4, -24 - row * ROW)
			setText(rb.name, themeName(s))
			setText(rb.from, L(s.from[1], s.from[2]))
			rb.key = s.key
			rb:Show(); rb.name:Show(); rb.from:Show()
		end
		hint:ClearAllPoints()
		hint:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -28 - half * ROW)
		f.count = #list
	end
	f.refresh = function()
		local list = ns.Skins.available()
		if #list ~= f.count then fill(list) end
		local cur = theme().key
		f.decor:SetChecked(db.decor ~= false)
		for i, rb in ipairs(f.radios) do
			rb:SetChecked(i <= f.count and rb.key == cur)
			if rb.name.SetTextColor then
				if rb.key == cur then rb.name:SetTextColor(1, 0.82, 0) else rb.name:SetTextColor(1, 1, 1) end
			end
		end
	end
	f.refresh()
end

-- The Keys tab, on the page f (it takes the keyboard while one of its buttons waits for a key).
function Dock.buildKeysPage(f)
	local ROW = 21
	local rows = ns.KEY_ROWS
	for c, s in ipairs({ L("Dock'taki", "On the dock"), L("Çekmeceyi aç", "Open the drawer") }) do
		local h = text(f, 12, 1, 0.82, 0, nil, "CENTER", FONT, GameFontNormal)
		h:SetPoint("TOP", f, "TOPLEFT", 245 + (c - 1) * 158, -2)
		setText(h, s)
	end

	f.buttons = {}
	local waiting -- the key button waiting for a key
	function f.refresh()
		for _, b in ipairs(f.buttons) do
			if b == waiting then
				b:SetText(T(L("Bir tuşa bas...", "Press a key...")))
			else
				b:SetText(Dock.keyText((GetBindingKey(b.cmd))))
			end
		end
	end
	local function stop()
		waiting = nil
		f:EnableKeyboard(false)
		f.refresh()
	end
	local function noCombat()
		if not InCombatLockdown() then return true end
		Core.Print(L("Savaşta tuş atanamaz; savaştan sonra tekrar dene.", "Keys cannot change in combat; try again after combat."))
		return false
	end
	-- the key pressed for the waiting button: asked first when the game uses it for something else
	local function take(key)
		local b = waiting
		stop()
		if not b or not noCombat() then return end
		local was = GetBindingAction and GetBindingAction(key) or ""
		if type(was) == "string" and was ~= "" and was ~= b.cmd then
			local name = _G["BINDING_NAME_" .. was] or was
			StaticPopup_Show("DOCKSFOREVER_BIND", T(Dock.keyText(key) .. L(" şu an şunun için: ", " is now for: ") .. name
				.. L("\nBunun yerine " .. (_G["BINDING_NAME_" .. b.cmd] or "") .. " olsun mu?",
					"\nUse it for " .. (_G["BINDING_NAME_" .. b.cmd] or "") .. " instead?")), nil, { cmd = b.cmd, key = key })
		else
			Dock.bindKey(b.cmd, key)
		end
		f.refresh()
	end
	f:SetScript("OnKeyDown", function(_, key)
		if not waiting or Dock.MODIFIER_KEYS[key] then return end
		if key == "ESCAPE" then stop() return end
		take(Dock.keyChord(key))
	end)
	f:HookScript("OnHide", stop)
	StaticPopupDialogs.DOCKSFOREVER_BIND = {
		text = "%s", button1 = YES or "Yes", button2 = NO or "No",
		OnAccept = function(_, data)
			if data then Dock.bindKey(data.cmd, data.key) end
			if f:IsShown() then f.refresh() end
		end,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}

	local function keyTip(b)
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(_G["BINDING_NAME_" .. b.cmd] or b.cmd, 1, 0.82, 0)
		tipLine(L("Tıkla, sonra bir tuşa bas (Shift, Ctrl, Alt ile de olur)", "Click, then press a key (with Shift, Ctrl or Alt too)"))
		tipLine(L("Sağ tık: tuşu sil · Esc: vazgeç", "Right click: clear the key · Esc: cancel"), 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end
	for i, row in ipairs(rows) do
		local y = -22 - (i - 1) * ROW
		local lab = text(f, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
		lab:SetPoint("TOPLEFT", f, "TOPLEFT", 4, y - 4)
		if row[1] == "weapon" then
			setText(lab, isRogue() and L("Zehir", "Poison") or L("Silah (taş, yağ)", "Weapon (stones, oils)"))
		else
			setText(lab, L(row[3], row[4]))
		end
		local main, drawer = ns.keyCommands(row)
		for c, cmd in ipairs({ main, drawer }) do
			local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
			b:SetSize(150, 20)
			b:SetPoint("TOPLEFT", f, "TOPLEFT", 170 + (c - 1) * 158, y)
			b:RegisterForClicks("AnyUp")
			b.cmd = cmd
			b:SetScript("OnClick", function(self, button)
				if waiting == self then -- a mouse button for it (middle, 4, 5); another click: cancel
					if Dock.MOUSE_KEYS[button] then take(Dock.keyChord(Dock.MOUSE_KEYS[button])) else stop() end
					return
				end
				if not noCombat() then return end
				if button == "RightButton" then
					stop()
					Dock.bindKey(self.cmd, nil)
					f.refresh()
				elseif button == "LeftButton" then
					waiting = self
					f:EnableKeyboard(true)
					f.refresh()
				end
			end)
			b:SetScript("OnEnter", keyTip)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			f.buttons[#f.buttons + 1] = b
		end
	end
	local hint = text(f, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	hint:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -22 - #rows * ROW - 6)
	hint:SetWidth(550) -- (one line: the rows take nearly the whole page)
	setText(hint, L("Görev eşyaları, sık kullanılanlar ve scroll'lar: Esc > Tuş Atamaları > Docks Forever.",
		"Quest items, frequent items and scrolls: Esc > Key Bindings > Docks Forever."))
	Dock.keysFrame = f
end

-- ---------------------------------------------------------------------------------------------
-- Settings window: the Forever addons' own window (Portal, Translate and Spell Forever): the game's portrait frame
-- with the logo and the version in its title, an inset, and the game's tabs over it (plain buttons where the tab
-- template is missing). Tabs: General, Drawers, Minimized, Warnings, Keys.

local function buildOptions()
	local W, H = 610, 540 -- wide enough for the six tabs, tall enough for every look
	local INSET_X, INSET_TOP, INSET_BOTTOM, PAD = 12, 86, 14, 10
	options = CreateFrame("Frame", "DocksForeverOptions", UIParent)
	options:SetSize(W, H)
	options:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	options:SetFrameStrata("DIALOG")
	options:SetToplevel(true)
	options:SetMovable(true)
	options:EnableMouse(true)
	options:SetClampedToScreen(true)
	options:Hide()

	-- the game's portrait frame (else our own panel, with the title on top)
	local title = "Docks Forever v" .. ns.VERSION
	local ok, content = pcall(CreateFrame, "Frame", nil, options, "PortraitFrameTemplateNoCloseButton")
	local portrait = ok and content and true or false
	if portrait then
		content:SetAllPoints(options)
		if content.SetTitle then content:SetTitle(title) end
		if content.SetPortraitToAsset then pcall(content.SetPortraitToAsset, content, ADDON_ICON) end
	else
		content = CreateFrame("Frame", nil, options, BD)
		content:SetAllPoints(options)
		panel(content, true)
		local heading = text(content, 14, 1, 0.82, 0, nil, "CENTER", FONT, GameFontNormalLarge)
		heading:SetPoint("TOP", content, "TOP", 0, -10)
		heading:SetText(title)
	end
	-- dragged by its title bar
	local drag = CreateFrame("Frame", nil, options)
	drag:SetPoint("TOPLEFT", options, "TOPLEFT", 60, 0)
	drag:SetPoint("TOPRIGHT", options, "TOPRIGHT", -30, 0)
	drag:SetHeight(28)
	drag:SetFrameLevel(content:GetFrameLevel() + 5)
	drag:EnableMouse(true)
	drag:RegisterForDrag("LeftButton")
	drag:SetScript("OnDragStart", function() options:StartMoving() end)
	drag:SetScript("OnDragStop", function() options:StopMovingOrSizing() end)
	-- the close button, over the frame's border pieces (the portrait frame draws its title bar on high levels)
	local top = CreateFrame("Frame", nil, options)
	top:SetAllPoints(options)
	top:SetFrameLevel(content:GetFrameLevel() + 6)
	local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
	close:ClearAllPoints()
	if portrait then
		close:SetSize(19, 19)
		close:SetPoint("TOPRIGHT", options, "TOPRIGHT", -4, -1)
	else
		close:SetPoint("TOPRIGHT", options, "TOPRIGHT", -5, -5)
	end
	close:SetScript("OnClick", function() options:Hide() end)
	local function highest(f, best)
		best = math.max(best or 0, f:GetFrameLevel())
		if f.GetChildren then
			for _, child in ipairs({ f:GetChildren() }) do best = highest(child, best) end
		end
		return best
	end
	local function raise()
		local level = highest(content) + 5
		top:SetFrameLevel(level)
		close:SetFrameLevel(level + 2)
	end

	local okInset, inset = pcall(CreateFrame, "Frame", nil, content, "InsetFrameTemplate")
	if not (okInset and inset) then
		inset = CreateFrame("Frame", nil, content)
		local bg = inset:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 0.5)
	end
	inset:SetPoint("TOPLEFT", content, "TOPLEFT", INSET_X, -INSET_TOP)
	inset:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -INSET_X, INSET_BOTTOM)

	local refreshAll -- (below: every control of every tab)
	local titles = { L("Genel", "General"), L("Çekmeceler", "Drawers"), L("Simge hali", "Minimized"),
		L("Uyarılar", "Warnings"), L("Tuşlar", "Keys"), L("Görünüm", "Look") }
	local pages = {}
	for i = 1, #titles do
		local page = CreateFrame("Frame", i == 5 and "DocksForeverKeys" or nil, inset)
		page:SetPoint("TOPLEFT", inset, "TOPLEFT", PAD, -PAD)
		page:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -PAD, PAD)
		page:SetScript("OnShow", function()
			options.tab = i
			if refreshAll then refreshAll() end
		end)
		pages[i] = page
	end
	options.pages, options.KEYS, options.LOOKS = pages, 5, 6

	options.checks = {}
	-- a sub option (indented under its own) is greyed out while that one is off
	options.subs = {} -- buttons that follow a check: { button, key }, greyed out while db[key] is off
	local function refreshChecks()
		for _, cb in ipairs(options.checks) do
			local ticked = db[cb.key]
			if cb.get then ticked = cb.get() end
			cb:SetChecked(ticked and true or false)
			if cb.sub then
				local on = db[cb.sub] and (not cb.when or cb.when()) and true or false
				if on then cb:Enable() else cb:Disable() end
				cb.label:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
			end
		end
		for _, s in ipairs(options.subs) do
			if db[s[2]] then s[1]:Enable() else s[1]:Disable() end
		end
	end
	options.refreshChecks = refreshChecks
	-- c: { key, label, sub = the key it belongs under (indented, greyed out while that one is off, or when() is false) };
	-- get, set: how it is read and changed, when it is not db[key]
	local function makeCheck(parent, c, x, y)
		local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
		cb:SetSize(26, 26)
		cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x + (c.sub and 16 or 0), y)
		local lab = text(parent, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
		lab:SetPoint("LEFT", cb, "RIGHT", 2, 1)
		setText(lab, c[2])
		cb.key, cb.sub, cb.label = c[1], c.sub, lab
		cb.get, cb.set, cb.when = c.get, c.set, c.when
		if c.tip then -- what it needs from you, under its name
			cb:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(T(c[2]), 1, 0.82, 0)
				GameTooltip:AddLine(T(c.tip), 1, 1, 1, true)
				GameTooltip:Show()
			end)
			cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
		cb:SetScript("OnClick", function(self)
			local on = self:GetChecked() and true or false
			if self.key == "minimap" then
				ns.MinimapButton.show(on)
			elseif self.key == "vertical" then
				Dock.setVertical(on)
			elseif self.key == "collapsed" then
				Dock.setCollapsed(on)
			elseif self.set then
				self.set(on)
			elseif self.key:find("^auto") then
				db[self.key] = on
				if on and ns.Ranks then ns.Ranks.queue() end -- the action bars: brought up to date at once
			else
				db[self.key] = on
				if self.key ~= "locked" and self.key ~= "fedWarn" and self.key ~= "restWarn" and self.key ~= "trinketSplash" then
					Dock.relayout()
				end
			end
			if on and (self.key == "autoSpells" or self.key == "showSpells") then Core.queueScan() end -- your class's spells come
			refreshChecks() -- a change refused in combat unticks again; a sub option follows its own
			if options.rowsButton then options.rowsButton:SetText(T(rowsName())) end -- rows / columns
		end)
		options.checks[#options.checks + 1] = cb
		return cb
	end
	-- a button that steps db[key] through steps (name(value): its text); sub: greyed out while db[sub] is off; after:
	-- called after each change
	local function cycleButton(parent, x, yy, w, key, steps, name, tipTitle, tip1, tip2, sub, after)
		local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		b:SetSize(w, 22)
		b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, yy)
		b.refresh = function() b:SetText(T(name(db[key]))) end
		b:SetScript("OnClick", function()
			local now, nextOne = db[key], steps[1]
			for i, v in ipairs(steps) do
				if v == now then nextOne = steps[i % #steps + 1] end
			end
			db[key] = nextOne
			b.refresh()
			if after then after() end
			if GameTooltip:IsOwned(b) then b:GetScript("OnEnter")(b) end
		end)
		b:SetScript("OnEnter", function()
			GameTooltip:SetOwner(b, "ANCHOR_TOPRIGHT")
			GameTooltip:AddLine(T(tipTitle), 1, 0.82, 0)
			tipLine(tip1)
			tipLine(tip2, 0.7, 0.7, 0.7)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b.refresh()
		if sub then options.subs[#options.subs + 1] = { b, sub } end
		return b
	end
	options.cycleButton = cycleButton
	local function plainButton(parent, x, y, w, onClick)
		local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		b:SetSize(w, 22)
		b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		b:SetScript("OnClick", onClick)
		return b
	end

	-- General: the dock itself
	local g = pages[1]
	local general = {
		{ "locked", L("Konumu kilitle", "Lock the position") },
		{ "vertical", L("Dikey dock", "Vertical dock") },
		{ "collapsed", L("Simge haline küçült", "Minimize (toolbox)") },
		{ "labels", L("Grup adlarını göster", "Show group names") },
		{ "rankWheel", L("Alt + tekerlek: büyü rütbesi", "Alt + wheel: spell rank") },
		{ "minimap", L("Minimap düğmesini göster", "Show the minimap button") },
	}
	for i, c in ipairs(general) do makeCheck(g, c, 0, -(i - 1) * 24) end
	-- the game's action bars kept up to date (Ranks.lua), in a second column
	local barsHead = text(g, 12, 1, 0.82, 0, nil, "LEFT", FONT, GameFontNormal)
	barsHead:SetPoint("TOPLEFT", g, "TOPLEFT", 296, -4)
	setText(barsHead, L("Aksiyon barlarında kendiliğinden:", "On the action bars, by itself:"))
	local bars = {
		{ "autoRanks", L("Yeni büyü rütbesi", "A new spell rank") },
		{ "autoFood", L("En iyi yemek", "The best food") },
		{ "autoWater", L("En iyi su", "The best water") },
		{ "autoHeal", L("En iyi heal pot", "The best healing potion") },
		{ "autoMana", L("En iyi mana pot", "The best mana potion") },
	}
	for i, c in ipairs(bars) do makeCheck(g, c, 290, -18 - (i - 1) * 22) end
	local y = -#general * 24 - 14
	local sizeLabel = text(g, 12, 1, 0.82, 0, nil, "LEFT", FONT, GameFontNormal)
	sizeLabel:SetPoint("TOPLEFT", g, "TOPLEFT", 4, y - 5)
	-- 5% steps of the game's action bar buttons, up to their size
	for i, s in ipairs({ { "-", -0.05 }, { "+", 0.05 } }) do
		local b = plainButton(g, 70 + i * 32, y, 28, function()
			Dock.setSize(Dock.sizeShare() + s[2])
			setText(sizeLabel, Dock.sizeName())
		end)
		b:SetText(s[1])
		b:SetScript("OnEnter", function()
			GameTooltip:SetOwner(b, "ANCHOR_TOPRIGHT")
			GameTooltip:AddLine(T(Dock.sizeName()), 1, 0.82, 0)
			tipLine(L("Ana dock'un boyutu, oyunun aksiyon barı butonlarına göre: en büyük %100, onlar kadar. Çerçeve ve süsler de birlikte küçülür.",
				"The main dock's size, of the game's action bar buttons: at most 100%, as big as them. The frame and the ornaments scale with it."), 1, 1, 1)
			tipLine(L("Her dock'un ve görev barının kendi boyutu: oyunun Düzen Modu'nda kutusuna tıkla.",
				"Each dock and the quest bar have their own size: click its box in the game's Edit Mode."), 0.7, 0.7, 0.7)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	options.themeButton = plainButton(g, 172, y, 150, function() options.selectTab(options.LOOKS) end)
	local reset = plainButton(g, 330, y, 150, function()
		Dock.resetPlaces()
		Dock.relayout()
	end)
	reset:SetText(T(L("Konumu sıfırla", "Reset position")))
	-- lines of buttons: 1 to 4 rows (columns when vertical)
	options.rowsButton = plainButton(g, 172, y - 28, 150, function(self)
		Dock.setRows()
		self:SetText(T(rowsName()))
	end)
	local rowsHint = text(g, 11, 0.7, 0.7, 0.7, nil, "RIGHT", FONT, GameFontDisableSmall)
	rowsHint:SetPoint("RIGHT", options.rowsButton, "LEFT", -8, 0)
	setText(rowsHint, L("Dizilim (daha kısa dock):", "Layout (a shorter dock):"))
	-- where the dock's tooltips show: left of the game's own spot (bottom right) by default
	local TIP_NAMES = { game = { "oyunun yeri", "game's spot" }, left = { "biraz solda", "a bit left" },
		left2 = { "daha solda", "more left" }, button = { "yanında", "by the button" } }
	options.tipButton = cycleButton(g, 330, y - 28, 150, "tipPos", { "game", "left", "left2", "button" }, function(v)
		local n = TIP_NAMES[v] or TIP_NAMES.left
		return L("İpucu: ", "Tooltip: ") .. L(n[1], n[2])
	end, L("Dock'un ipuçları", "The dock's tooltips"),
		L("Oyunun ipucu yerine (sağ alt) göre nerede çıksın. Ekranın başka bir yerindeki dock'un ipuçları dock'un yanında çıkar.",
			"Where they show, from the game's own tooltip spot (bottom right). A dock elsewhere on the screen shows them next to it."),
		L("Tıkla: değiştir", "Click: change"))
	-- the interface language: Turkish or English (not chosen: the game client's); the dock is built once, so /reload
	options.langButton = cycleButton(g, 0, y - 56, 164, "lang", { "tr", "en" }, function(v)
		v = v or ns.lang
		return (v == "tr" and "Dil: Türkçe" or "Language: English") .. (v ~= ns.lang and " (/reload)" or "")
	end, "Dil / Language", L("Arayüzün dili: Türkçe ya da İngilizce. /reload ile uygulanır.", "The interface language: Turkish or English. Applies after /reload."),
		L("Tıkla: değiştir", "Click: change"))
	-- the drawer arrow: on the slot's corner, or the totem bar's tab (on the edge its drawer opens on, on hover)
	options.arrowButton = cycleButton(g, 172, y - 56, 308, "drawerArrow", { "corner", "edge" }, function(v)
		return v == "edge" and L("Çekmece oku: totem bar gibi", "Drawer arrow: like the totem bar")
			or L("Çekmece oku: köşede", "Drawer arrow: on the corner")
	end, L("Çekmece oku", "Drawer arrow"),
		L("Köşede: yuvanın sol üst köşesinde küçük bir ok, hep görünür. Totem bar gibi: fare yuvanın üstündeyken, çekmecenin açıldığı kenarda oyunun totem barındaki oklu sekme çıkar.",
			"On the corner: a small arrow on the slot's top left corner, always shown. Like the totem bar: while the mouse is on the slot, the game's totem bar tab with its arrow shows on the edge where the drawer opens."),
		L("Tıkla: değiştir", "Click: change"), nil, function() Dock.relayout() end)
	local hint = text(g, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	hint:SetPoint("TOPLEFT", g, "TOPLEFT", 4, y - 96)
	hint:SetWidth(476)
	setText(hint, L("Eklemek için: dock'a sağ tıkla, ya da bir eşyayı, büyüyü veya bineği dock'a sürükle. Çıkarmak için: Shift + sağ tık. "
		.. "Sıra: Shift + sürükle. Taşımak: Alt'a basılı tutup dock'u sürükle (Alt + sağ tık: menü) ya da Düzen Modu'nda sürükle. "
		.. "Tuşlar: Tuşlar sekmesi ya da Esc > Tuş Atamaları > Docks Forever.",
		"Add: right click the dock, or drag an item, a spell or a mount onto it. Remove: Shift + right click. "
		.. "Order: Shift + drag. Move: hold Alt and drag the dock (Alt + right click: menu), or drag it in Edit Mode. "
		.. "Keys: the Keys tab, or Esc > Key Bindings > Docks Forever."))

	-- Drawers: which shelves and drawers the dock has
	local d = pages[2]
	local columns = {
		{
			{ "showTrinkets", L("Trinketler (iki yuva)", "Trinkets (both slots)"),
				tip = L("Takılı iki trinket, her biri kendi çekmecesiyle. Yuvaya sol tık kullanır; sağ tık ya da çekmece oku "
					.. "çantandaki trinketleri açar. Oradan seçtiğin sadece takılır, kullanılmaz.",
					"The two trinkets you wear, each with its own drawer. Left click on a slot uses it; right click or the drawer "
					.. "arrow opens the trinkets in your bags. The one you choose there is only put on, never used.") },
			{ "trinketDock", L("Kendi dock'unda", "On a dock of their own"), sub = "showTrinkets",
				get = Dock.trinketsApart, set = Dock.setTrinketDock },
			{ "trinketVertical", L("Alt alta (dikey)", "One under the other (vertical)"), sub = "showTrinkets", when = Dock.trinketsApart,
				get = function() return Dock.trinketsApart() and db.extra[Dock.homeOf("trinket") - 1].vertical end,
				set = function(on) Dock.setVertical(on, docks[Dock.homeOf("trinket")]) end },
			{ "showFavs", L("Sık kullanılanlar rafı", "Frequent items shelf") },
			-- under the shelf it belongs to: the shelf also takes the items you use most by itself (else only yours)
			{ "autoLearn", L("Çok kullandıklarımı da ekle", "Also add my most used"), sub = "showFavs" },
			{ "showSpells", L("Atak ve büyü çekmeceleri", "Attack shelf and spell drawers") },
			{ "autoSpells", L("Sınıf büyülerim kendiliğinden gelsin", "My class's spells come by themselves"), sub = "showSpells",
				tip = L("Bildiğin koruma ve buff büyüleri koruma çekmecesine, hasar verenler saldırı çekmecesine kendiliğinden gelir, "
					.. "en yüksek rank'ıyla. Çıkardığın (Shift + sağ tık) geri gelmez. Sınıfının buff'ı (Demon Armor, Ice Armor, "
					.. "Inner Fire...) üstünde değilken koruma yuvası onu gösterir ve parlar.",
					"The protection and buff spells you know come into the protection drawer, the damage spells into the offense "
					.. "drawer, at their highest rank. One you take out (Shift + right click) stays out. While your class's own "
					.. "buff (Demon Armor, Ice Armor, Inner Fire...) is not on you, the protection slot shows it and glows.") },
			{ "showMounts", L("Binek rafı", "Mount shelf") },
			{ "showCompanions", L("Süs peti rafı", "Companion pet shelf") },
			{ "scrollsOpen", L("Bütün scroll'lar açık", "All scrolls open") },
			{ "showQuest", L("Görev eşyası barı (ayrı)", "Quest item bar (its own)"),
				tip = L("Seçtiğin görevin kullanılan eşyaları. Görevi seç: WoW Forever'da görev listesinde göreve sağ tıklayıp "
					.. "Focus'u seç ya da haritada göreve tıkla; Classic Era'da görev defterinde seç (Questie varsa onun listesinde "
					.. "odaklamak da olur). Bir görev eşyasını kullanmak da görevini seçer. Görev seçili değilse bar görünmez.",
					"The usable items of the quest you pick. Pick the quest: on WoW Forever right click it in the quest tracker "
					.. "and choose Focus, or click it on the map; on Classic Era select it in the quest log (with Questie, "
					.. "focusing it in Questie's tracker works too). Using a quest item picks its quest too. No quest picked: no bar.") },
		},
		{
			{ "showHeal", L("Heal çekmecesi (pot, Healthstone)", "Heal drawer (potions, healthstones)") },
			{ "showBandage", L("Bandaj çekmecesi", "Bandage drawer") },
			{ "showMana", L("Mana pot çekmecesi", "Mana potion drawer") },
			{ "showFood", L("Yemek çekmecesi", "Food drawer") },
			{ "showWater", L("Su / yemek çekmecesi", "Water / food drawer") },
			{ "showPetFood", L("Pet yemeği (hunter)", "Pet food (hunters)") },
			{ "showWeapon", isRogue() and L("Zehir çekmecesi", "Poison drawer") or L("Silah çekmecesi (taş, yağ)", "Weapon drawer (stones, oils)"),
				tip = L("Doğrudan silahına sürülür. İki elinde silah varsa sol tık sol el silahına, sağ tık sağ el silahına.",
					"Straight onto your weapon. With a weapon in each hand, a left click puts it on the off hand, a right click on the main hand.") },
			{ "showClass", L("Sınıf çekmecesi", "Class drawer"),
				tip = L("Sınıfının kendi eşyaları: warlock'un Soulstone, Spellstone ve Firestone'u (yoksa yaratma büyüsü; "
					.. "Ctrl + tık yenisini yaratır) ve Soul Shard sayısı; diğer sınıfların reagent'ları (Ankh, Arcane Powder, "
					.. "mumlar, tohumlar, sembol).",
					"Your class's own items: a warlock's Soulstone, Spellstone and Firestone (none: its create spell; Ctrl + click "
					.. "makes a new one) and the Soul Shard count; the other classes' reagents (Ankh, Arcane Powder, candles, "
					.. "seeds, symbols).") },
			{ "showBombs", L("Bomba çekmecesi", "Explosives drawer") },
			{ "showProfs", L("Meslek çekmecesi", "Professions drawer") },
		},
	}
	for col, list in ipairs(columns) do
		for i, c in ipairs(list) do makeCheck(d, c, (col - 1) * 248, -(i - 1) * 24) end
	end

	-- Minimized: the minimized dock's toolbox: tick up to 3 (they show in the order you tick them)
	local m = pages[3]
	local miniTitle = text(m, 12, 1, 0.82, 0, nil, "LEFT", FONT, GameFontNormal)
	miniTitle:SetPoint("TOPLEFT", m, "TOPLEFT", 4, 0)
	setText(miniTitle, L("Simge halinde görünenler (en fazla 3, işaretleme sırasıyla):", "On the minimized dock (up to 3, in the order you tick them):"))
	-- (the main dock's; another dock's toolbox is in its own menu)
	options.minis = {}
	for i, mi in ipairs(MINI) do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local cb = CreateFrame("CheckButton", nil, m, "UICheckButtonTemplate")
		cb:SetSize(24, 24)
		cb:SetPoint("TOPLEFT", m, "TOPLEFT", col * 165, -20 - row * 24)
		local lab = text(m, 12, 1, 1, 1, nil, "LEFT", FONT, GameFontHighlight)
		lab:SetPoint("LEFT", cb, "RIGHT", 1, 1)
		setText(lab, L(mi[2], mi[3]))
		cb.key, cb.label = mi[1], lab
		cb:SetScript("OnClick", function(self)
			Dock.setMini(self.key, self:GetChecked() and true or false)
			options.refreshMinis() -- a 4th is refused: unticks
		end)
		-- a shelf on another dock: greyed out here (that dock's menu picks its own toolbox)
		cb:SetScript("OnEnter", function(self)
			local at = Dock.homeOf(self.key)
			if at == 1 then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local at_ = at == 2 and "'de" or "'te" -- Dock 2'de, Dock 3'te
			tipLine(L("Bu raf Dock " .. at .. at_ .. ": onun menüsünden seç (Simgede görünenler)",
				"This shelf is on Dock " .. at .. ": pick it in that dock's menu (When minimized)"))
			GameTooltip:Show()
		end)
		cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
		options.minis[#options.minis + 1] = cb
	end
	-- the main dock's toolbox: its own shelves only
	function options.refreshMinis()
		for _, c in ipairs(options.minis) do
			local mine = Dock.homeOf(c.key) == 1
			c:SetChecked(Dock.inMini(c.key))
			if mine then c:Enable() else c:Disable() end
			c.label:SetTextColor(mine and 1 or 0.5, mine and 1 or 0.5, mine and 1 or 0.5)
		end
	end
	local miniHint = text(m, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	miniHint:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -20 - math.ceil(#MINI / 3) * 24 - 10)
	miniHint:SetWidth(476)
	setText(miniHint, L("Küçültmek: Genel sekmesinde Simge haline küçült, ya da /docks mini. Eklediğin bir dock'un simgede görünenleri: o dock'un menüsünde (Alt + sağ tık).",
		"Minimize: Minimize (toolbox) on the General tab, or /docks mini. A dock you added: its own menu (Alt + right click) picks its toolbox."))

	-- Warnings: the Well Fed warning (how many minutes before it ends, how often while it is missing), the sleeping
	-- bag's Well-Rested (how often while it is missing; 3 minutes before it ends: always) and the trinket just put on
	local w = pages[4]
	makeCheck(w, { "fedWarn", L("Yemek buff'ı uyarısı", "Well Fed warning") }, 0, 0)
	local fedTitle = L("Yemek buff'ı uyarısı", "Well Fed warning")
	options.fedBefore = cycleButton(w, 196, -2, 136, "fedWarnBefore", { 0, 1, 2, 5 }, function(mins)
		mins = mins or 0
		return mins > 0 and L("Önceden: ", "Before: ") .. mins .. L(" dk", " min") or L("Önceden: yok", "Before: none")
	end, fedTitle, L("Bitmeden kaç dakika önce uyarsın", "How many minutes before it ends to warn"),
		L("Bittiğinde de uyarır. Tıkla: değiştir", "It warns when it ends too. Click: change"), "fedWarn")
	options.fedRepeat = cycleButton(w, 340, -2, 140, "fedRepeat", { 0, 2, 5, 10 }, function(mins)
		mins = mins or 0
		return mins > 0 and L("Tekrar: ", "Repeat: ") .. mins .. L(" dk", " min") or L("Tekrar: yok", "Repeat: off")
	end, fedTitle, L("Buff yokken kaç dakikada bir hatırlatsın", "How often to remind you while it is missing"),
		L("Çantanda buff yemeği varsa ve savaşta değilsen. Tıkla: değiştir", "When buff food is in your bags, out of combat. Click: change"),
		"fedWarn")
	local fedHint = text(w, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	fedHint:SetPoint("TOPLEFT", w, "TOPLEFT", 30, -28)
	fedHint:SetWidth(450)
	setText(fedHint, L("Yemek buff'ı bitmeden ve bittiğinde uyarır; buff yokken, çantanda buff yemeği varsa hatırlatır.",
		"Warns before Well Fed ends and when it ends; while it is missing, reminds you when buff food is in your bags."))
	makeCheck(w, { "restWarn", L("Uyku tulumu uyarısı", "Sleeping bag warning") }, 0, -64)
	options.restRepeat = cycleButton(w, 340, -66, 140, "restRepeat", { 0, 2, 5, 10 }, function(mins)
		mins = mins or 0
		return mins > 0 and L("Tekrar: ", "Repeat: ") .. mins .. L(" dk", " min") or L("Tekrar: yok", "Repeat: off")
	end, L("Uyku tulumu uyarısı", "Sleeping bag warning"),
		L("Well-Rested yokken kaç dakikada bir hatırlatsın", "How often to remind you while Well-Rested is missing"),
		L("Çantanda uyku tulumu varsa, hazırsa ve savaşta değilsen. Bitmeden 3 dk önce ve bittiğinde de uyarır. Tıkla: değiştir",
			"When the sleeping bag is in your bags and ready, out of combat. It also warns 3 min before it ends and when it ends. Click: change"),
		"restWarn")
	local restHint = text(w, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	restHint:SetPoint("TOPLEFT", w, "TOPLEFT", 30, -92)
	restHint:SetWidth(450)
	setText(restHint, L("Uyku tulumu (Cozy Sleeping Bag) hazırken Well-Rested yoksa hatırlatır; bitmeden 3 dk önce ve bittiğinde uyarır.",
		"While the sleeping bag (Cozy Sleeping Bag) is ready and Well-Rested is missing, reminds you; warns 3 min before it ends and when it ends."))

	makeCheck(w, { "trinketSplash", L("Takılan trinketi göster", "Show the trinket you put on") }, 0, -128)
	local wornHint = text(w, 11, 0.7, 0.7, 0.7, nil, "LEFT", FONT, GameFontDisableSmall)
	wornHint:SetPoint("TOPLEFT", w, "TOPLEFT", 30, -156)
	wornHint:SetWidth(450)
	setText(wornHint, L("Trinket değişince yenisinin simgesi ve adı birkaç saniye ekranın ortasında görünür.",
		"When a trinket changes, the new one's icon and name show in the middle of the screen for a few seconds."))

	-- Keys
	Dock.buildKeysPage(pages[5])
	-- Look
	Dock.buildLooksPage(pages[6])
	options.refreshLooks = function()
		pages[6].refresh()
		options.themeButton:SetText(T(L("Görünüm: ", "Look: ") .. themeName()))
	end

	refreshAll = function()
		refreshChecks()
		options.refreshMinis()
		options.fedBefore.refresh()
		options.fedRepeat.refresh()
		options.restRepeat.refresh()
		options.tipButton.refresh()
		options.langButton.refresh()
		options.arrowButton.refresh()
		setText(sizeLabel, Dock.sizeName())
		options.themeButton:SetText(T(L("Görünüm: ", "Look: ") .. themeName()))
		options.rowsButton:SetText(T(rowsName()))
		pages[5].refresh()
		pages[6].refresh()
	end

	-- the tabs: the game's (as Portal Forever), else plain buttons over the inset
	local defs = {}
	for i, page in ipairs(pages) do defs[i] = { title = titles[i], page = page } end
	local tabsOk = TabSystemMixin and TabSystemOwnerMixin and Mixin and pcall(function()
		local tabs = CreateFrame("Frame", nil, inset, "TabSystemTemplate")
		tabs.tabTemplate = "TabSystemTopButtonTemplate"
		TabSystemMixin.OnLoad(tabs)
		tabs:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 18, 0)
		inset.TabSystem = tabs
		Mixin(inset, TabSystemOwnerMixin)
		TabSystemOwnerMixin.OnLoad(inset)
		inset:SetTabSystem(tabs)
		local ids = {}
		for i, def in ipairs(defs) do ids[i] = inset:AddNamedTab(T(def.title), def.page) end
		inset:SetTab(ids[1])
		options.selectTab = function(i) inset:SetTab(ids[i]) end
	end)
	if not tabsOk then
		if inset.TabSystem then inset.TabSystem:Hide() end
		local function choose(i)
			for j, def in ipairs(defs) do
				def.page:SetShown(j == i)
				if def.button then def.button:SetAlpha(j == i and 1 or 0.65) end
			end
		end
		for i, def in ipairs(defs) do
			local b = plainButton(top, 0, 0, 92, function() choose(i) end)
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 8 + (i - 1) * 96, 3)
			b:SetText(T(def.title))
			def.button = b
		end
		choose(1)
		options.selectTab = choose
	end

	options:SetScript("OnShow", function()
		closeMenus(options) -- not under (or over) the dock's menus
		raise()
		refreshAll()
	end)
	tinsert(UISpecialFrames, "DocksForeverOptions")
end

function Dock.toggleOptions()
	if not options then buildOptions() end
	if options:IsShown() then options:Hide() else options:Show() end
end

-- The boxes again, after a setting changed outside the window (the minimap button hides itself on Shift + click).
function Dock.refreshOptions()
	if options then options.refreshChecks() end
end

-- Settings on its Keys tab (/docks tus); again: closes it.
function Dock.toggleKeys()
	if not options then buildOptions() end
	if options:IsShown() and options.tab == options.KEYS then
		options:Hide()
		return
	end
	options:Show()
	options.selectTab(options.KEYS)
end

function DocksForever_OnAddonCompartmentClick() Dock.toggleOptions() end

-- ---------------------------------------------------------------------------------------------
-- Build (at login)

-- Moving leaves nothing on screen (the dock, and the quest bar the same way). Hold Alt and a cover over the whole dock takes the mouse (the buttons under it get
-- no clicks while Alt is down): drag it to move the dock, right click it for the menu. It follows the dock's size, so
-- the minimized dock moves the same way. In the game's Edit Mode the game's own box moves it (LibEditMode: below);
-- without the library the cover shows there, tinted with the addon's name, and drags without Alt. Never in combat:
-- the dock holds secure buttons, so the game does not let it move then. Locked, the dock does not move (Alt + right
-- click still opens the menu; Edit Mode still moves it).

local covers = {} -- one per bar that moves: the dock's (cover) and the quest bar's

-- bar: a dock or the quest bar; its place is saved for this character (Dock.setPos)
local function startMove(bar)
	if InCombatLockdown() or ((bar.cfg or db).locked and not editMode) then return end -- its own lock (a dock's)
	bar:SetMovable(true) -- Edit Mode (LibEditMode) leaves a bar it had selected unmovable when it closes
	bar:StartMoving()
	bar.moving, Dock.dragging = true, true
end

local function stopMove(bar)
	if not bar.moving then return end
	bar.moving, Dock.dragging = nil, nil
	bar:StopMovingOrSizing()
	if bar.SetUserPlaced then bar:SetUserPlaced(false) end -- the place lives in the saved variables, not the game's layout file
	local p, _, rel, x, y = bar:GetPoint()
	local s = bar:GetScale() or 1 -- under UIParent: its offsets times its scale are UIParent's units
	Dock.setPos(bar.dockNo or "quest", { p, rel, (x or 0) * s, (y or 0) * s })
	Dock.relayout() -- the popups may open the other way now
	Dock.updateCover()
end

-- f drags bar (the dock when not given): a cover, or the addon icon
local function draggable(f, bar)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function() startMove(bar or dock) end)
	f:SetScript("OnDragStop", function() stopMove(bar or dock) end)
end

-- Out of combat: in Edit Mode, or while Alt is down. Also while its bar moves (letting go of Alt mid-drag must not
-- drop the drag). In Edit Mode a bar the game's Edit Mode box moves (LibEditMode: bar.lem) has no cover.
function Dock.updateCover()
	for _, c in ipairs(covers) do
		local own = editMode and not c.bar.lem
		local on = c.bar.moving or (not (editMode and c.bar.lem) and not InCombatLockdown() and (editMode or IsAltKeyDown()))
		c.tint:SetShown(own and true or false)
		c.name:SetShown(own and true or false)
		if on then c:Show() else c:Hide() end
	end
end

-- A cover over bar: label in Edit Mode and on its tooltip, moveTip what dragging it does.
local function buildCover(bar, name, label, moveTip)
	local c = CreateFrame("Button", name, bar)
	c.bar = bar
	c:SetAllPoints(bar)
	c:SetFrameLevel((bar:GetFrameLevel() or 1) + 50) -- over every button and drawer arrow on it
	c:RegisterForClicks("RightButtonUp")
	draggable(c, bar)
	local hl = c:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.82, 0.35, 0.14)
	c.tint = c:CreateTexture(nil, "ARTWORK")
	c.tint:SetAllPoints()
	c.tint:SetColorTexture(0.25, 0.55, 1, 0.3)
	c.name = text(c, 12, 1, 1, 1, "OUTLINE", "CENTER", FONT, GameFontHighlight)
	c.name:SetPoint("CENTER", c, "CENTER", 0, 0)
	c.name:SetText(T(label))
	c:SetScript("OnClick", function(self)
		if IsShiftKeyDown() and bar.dockNo and Dock.moveShelfUnder(bar) then return end -- Shift + Alt: the shelf moves
		Dock.toggleMenu(self)
	end)
	c:SetScript("OnEnter", function(self)
		tipOwner(self)
		GameTooltip:AddLine(T(label), 1, 0.82, 0)
		if (bar.cfg or db).locked and not editMode then
			tipLine(L("Konumu kilitli (menüden açılır)", "The position is locked (unlock it in the menu)"), 1, 0.6, 0.2)
		else
			tipLine(moveTip)
		end
		tipLine(L("Sağ tık: menü", "Right click: the menu"))
		if bar.dockNo and Dock.dockCount() > 1 then
			tipLine(L("Shift + sağ tık bir rafın üstünde: rafı sonraki dock'a taşı", "Shift + right click over a shelf: move it to the next dock"), 0.7, 0.7, 0.7)
		end
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	c:SetScript("OnHide", function(self)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
	-- Alt let go while the game was not in front (Alt + Tab): the key-up never came, so check while the cover is up
	c:SetScript("OnUpdate", function(self)
		if bar.moving and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stopMove(bar) end -- (its end never came)
		if not bar.moving and (InCombatLockdown() or not (editMode or IsAltKeyDown())) then self:Hide() end
	end)
	c:Hide()
	covers[#covers + 1] = c
	return c
end

-- The dock's cover also watches Alt, Shift, combat and Edit Mode for every cover.
local function watchMoves(c)
	c:RegisterEvent("MODIFIER_STATE_CHANGED")
	c:RegisterEvent("PLAYER_REGEN_DISABLED")
	c:RegisterEvent("PLAYER_REGEN_ENABLED")
	c:SetScript("OnEvent", function(self, event, key, down)
		if event == "PLAYER_REGEN_DISABLED" then -- the last moment a bar may still stop moving
			for _, o in ipairs(covers) do
				stopMove(o.bar)
				o:Hide()
			end
			return
		end
		Dock.updateCover()
		if event == "MODIFIER_STATE_CHANGED" and (key == "LSHIFT" or key == "RSHIFT") and down == 1 then
			-- Shift pressed with the mouse already over a slot: its drawer opens (out of combat)
			for _, g in pairs(G) do
				if g.toggle and g.toggle.peek and g.main:IsVisible() and g.main:IsMouseOver() then
					peek(g)
					break
				end
			end
		end
	end)
	if EventRegistry and EventRegistry.RegisterCallback then -- Edit Mode (Classic Era 1.15.9+, WoW Forever)
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			editMode = true
			Dock.updateCover()
			Dock.editModeChanged()
		end, c)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			editMode = false
			for _, o in ipairs(covers) do stopMove(o.bar) end
			Dock.updateCover()
			Dock.editModeChanged()
		end, c)
	end
end

-- The game's Edit Mode, through LibEditMode (libs\LibEditMode, its own license): each bar shows there in the game's
-- blue box with its name, like the game's bars. Drag it to move it (saved for this character and that layout:
-- Dock.onEditMoved); click it for a box with its own size, Reset Position and the addon's settings. Never in
-- combat (the library refuses, the size waits). Without the library (or on a client where it fails) the cover does it.
function Dock.editModeAdd(bar, n, name)
	local lem = ns.LibEditMode
	if bar.lem or not (lem and lem.AddFrame and lem.SettingType and EditModeManagerFrame) then return end
	local point, x, y = Dock.firstPlace(n)
	local s = Dock.scale(n == "quest" and "quest" or bar)
	bar.lemDefault = { point = point, x = x / s, y = y / s } -- kept at the scale in use (Dock.setPlace)
	local ok, err = pcall(function()
		lem:AddFrame(bar, Dock.onEditMoved, bar.lemDefault, T(name))
		bar.lem = true
		lem:AddFrameSettings(bar, Dock.editSettings(n == "quest" and "quest" or bar))
		lem:AddFrameSettingsButtons(bar, { {
			text = T(L("Docks Forever ayarları", "Docks Forever settings")),
			click = function() Dock.toggleOptions() end,
		} })
		Dock.snapWire(bar)
	end)
	if not ok and Core and Core.report then Core.report("Edit Mode", err) end
end

-- Moved in Edit Mode (also by Reset Position): point, x and y are in the bar's own units, as the game sets them.
function Dock.onEditMoved(bar, layout, point, x, y)
	if type(point) ~= "string" then return end
	local s = bar:GetScale() or 1
	Dock.setPos(bar.dockNo or "quest", { point, point, (x or 0) * s, (y or 0) * s }, layout)
	Dock.relayout() -- the popups may open the other way now
end

-- Snapping in Edit Mode, as the game's own frames snap (EditModeMagnetismManager; LibEditMode has none): with Edit
-- Mode's Snap option on, a bar dropped within 8 px of the screen's edges or middle, a line of the game's grid, or the
-- box of another frame (the game's, the other docks', another addon's) lines up with it: a corner to a corner first,
-- then edge to edge. While it is dragged the game's red line shows where. Only read from the game's frames and
-- tables, never written (Edit Mode stays free of taint), so the game's frames do not snap to the docks.
Dock.SNAP_RANGE = 8 -- screen pixels, the game's

-- A frame's box in UIParent's units: left, right, bottom, top; nil while it has no size.
function Dock.snapRect(f)
	local ok, l, r, b, t = pcall(function()
		local e, u = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
		local s = (type(e) == "number" and type(u) == "number" and u > 0) and e / u or f:GetScale() or 1
		local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
		if not (l and r and b and t) or r - l <= 0 or t - b <= 0 then return end
		return l * s, r * s, b * s, t * s
	end)
	if ok and l then return l, r, b, t end
end

-- Edit Mode's Snap option (on where the game has none).
function Dock.snapOn()
	local E = EditModeManagerFrame
	if not (E and E.IsSnapEnabled) then return true end
	local ok, on = pcall(E.IsSnapEnabled, E)
	return not ok or on == true
end

-- The boxes a bar snaps to: the ones the game snaps its own frames to, and every LibEditMode box on screen (the other
-- docks, the quest bar, another addon's).
function Dock.snapTargets(bar)
	local list, seen = {}, { [bar] = true }
	local function add(f, box)
		if type(f) ~= "table" or type(box) ~= "table" or seen[f] then return end
		seen[f] = true
		local ok, shown = pcall(box.IsVisible, box)
		if ok and shown then list[#list + 1] = box end
	end
	local MM = EditModeMagnetismManager
	if type(MM) == "table" and type(MM.magneticFrames) == "table" then
		for f in pairs(MM.magneticFrames) do add(f, type(f) == "table" and f.Selection or f) end
	end
	local libs = { ns.LibEditMode }
	if LibStub then
		local ok, shared = pcall(LibStub, "LibEditMode", true)
		if ok and type(shared) == "table" and shared ~= libs[1] then libs[2] = shared end
	end
	for _, lib in ipairs(libs) do
		if type(lib.frameSelections) == "table" then
			for f, box in pairs(lib.frameSelections) do add(f, box) end
		end
	end
	return list
end

-- Where bar snaps to from where it is now: the move (x, y, in UIParent's units) and the lines that show it
-- ({ x = } a line up and down, { y = } across), or nil. The game's rules (EditModeMagnetismManager:GetMagneticFrameInfos).
function Dock.snapFind(bar)
	local lem = ns.LibEditMode
	local L, R, B, T = Dock.snapRect(lem and lem.frameSelections and lem.frameSelections[bar] or bar)
	if not L then return end
	local u = tonumber((UIParent:GetEffectiveScale())) or 1
	local range = Dock.SNAP_RANGE / (u > 0 and u or 1)
	local CX, CY = (L + R) / 2, (B + T) / 2
	local W, H = UIParent:GetSize()
	if not (W and H) then return end
	local function near(best, d, at, frame)
		if math.abs(d) <= range and (not best or math.abs(d) < best.d) then
			return { d = math.abs(d), move = d, at = at, frame = frame }
		end
		return best
	end
	local h, v, hFrame, vFrame -- the nearest across (x) and up or down (y): the screen or the grid, then a frame's box
	for _, c in ipairs({ { L, 0 }, { R, W }, { CX, W / 2 }, { L, W / 2 }, { R, W / 2 } }) do h = near(h, c[2] - c[1], c[2]) end
	for _, c in ipairs({ { B, 0 }, { T, H }, { CY, H / 2 }, { B, H / 2 }, { T, H / 2 } }) do v = near(v, c[2] - c[1], c[2]) end
	local grid = type(EditModeMagnetismManager) == "table" and EditModeMagnetismManager.magneticGridLines
	if type(grid) == "table" then -- the game's grid, while it shows
		for _, x in pairs(type(grid.vertical) == "table" and grid.vertical or {}) do
			if type(x) == "number" then for _, s in ipairs({ L, R, CX }) do h = near(h, x - s, x) end end
		end
		for _, y in pairs(type(grid.horizontal) == "table" and grid.horizontal or {}) do
			if type(y) == "number" then for _, s in ipairs({ B, T, CY }) do v = near(v, y - s, y) end end
		end
	end
	for _, f in ipairs(Dock.snapTargets(bar)) do
		local l, r, b, t = Dock.snapRect(f)
		if l then
			if T >= b and B <= t then -- level with it: beside it
				if R < l then hFrame = near(hFrame, l - R, l, f) elseif L > r then hFrame = near(hFrame, r - L, r, f) end
			end
			if R >= l and L <= r then -- in line with it: over or under it
				if B > t then vFrame = near(vFrame, t - B, t, f) elseif T < b then vFrame = near(vFrame, b - T, b, f) end
			end
		end
	end
	-- a corner on a corner of the nearest box (not the opposite corner)
	local function corner(c)
		local l, r, b, t = Dock.snapRect(c.frame)
		if not l then return end
		local mine = { TOPLEFT = { L, T }, TOPRIGHT = { R, T }, BOTTOMLEFT = { L, B }, BOTTOMRIGHT = { R, B } }
		local theirs = { TOPLEFT = { l, t }, TOPRIGHT = { r, t }, BOTTOMLEFT = { l, b }, BOTTOMRIGHT = { r, b } }
		local opposite = { TOPLEFT = "BOTTOMRIGHT", TOPRIGHT = "BOTTOMLEFT", BOTTOMLEFT = "TOPRIGHT", BOTTOMRIGHT = "TOPLEFT" }
		local best
		for a, p in pairs(mine) do
			for z, q in pairs(theirs) do
				local dx, dy = q[1] - p[1], q[2] - p[2]
				local d = dx * dx + dy * dy
				if opposite[a] ~= z and d <= 2 * range * range and (not best or d < best.d) then
					best = { d = d, x = dx, y = dy, at = q }
				end
			end
		end
		return best
	end
	local c1, c2 = hFrame and corner(hFrame), vFrame and corner(vFrame)
	local c = c1 and (not c2 or c1.d < c2.d) and c1 or c2
	if c then return c.x, c.y, { { x = c.at[1] }, { y = c.at[2] } } end
	local hb = hFrame and (not h or hFrame.d < h.d) and hFrame or h
	local vb = vFrame and (not v or vFrame.d < v.d) and vFrame or v
	if hb and vb and not hb.frame and not vb.frame then -- the screen or the grid both ways: both
		return hb.move, vb.move, { { x = hb.at }, { y = vb.at } }
	end
	if hb and (not vb or hb.d < vb.d) then return hb.move, 0, { { x = hb.at } } end
	if vb then return 0, vb.move, { { y = vb.at } } end
end

-- Dropped: the bar moves onto the spot it snaps to (out of combat, with Snap on).
function Dock.snapDrop(bar)
	if InCombatLockdown() or not Dock.snapOn() then return end
	local dx, dy = Dock.snapFind(bar)
	if not dx or (dx == 0 and dy == 0) then return end
	local l, b = bar:GetLeft(), bar:GetBottom()
	if not (l and b) then return end
	local e, u = bar:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local s = (type(e) == "number" and type(u) == "number" and u > 0) and e / u or bar:GetScale() or 1
	bar:ClearAllPoints()
	bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l + dx / s, b + dy / s)
end

-- The red lines while a bar is dragged (bar), as the game's (MagnetismPreviewLineTemplate); nil hides them.
function Dock.snapPreview(bar)
	local F = Dock.snapLines
	Dock.snapDragging = bar
	if not bar then
		if F then F:Hide() end
		return
	end
	if not Dock.snapOn() then return end
	if not F then
		F = CreateFrame("Frame", nil, UIParent)
		F:SetAllPoints(UIParent)
		F:SetFrameStrata("DIALOG")
		F:EnableMouse(false)
		for _, k in ipairs({ "x", "y" }) do
			F[k] = F:CreateTexture(nil, "OVERLAY")
			F[k]:SetColorTexture(1, 0, 0, 1)
		end
		F:SetScript("OnUpdate", Dock.snapTick)
		Dock.snapLines = F
	end
	F:Show()
	Dock.snapTick(F)
end

function Dock.snapTick(F)
	local bar = Dock.snapDragging
	if not bar or InCombatLockdown() or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then
		Dock.snapPreview(nil)
		return
	end
	local _, _, lines = Dock.snapFind(bar)
	local u = tonumber((UIParent:GetEffectiveScale())) or 1
	local th = 1.5 / (u > 0 and u or 1) -- the game's: 1.5 screen pixels
	F.x:Hide()
	F.y:Hide()
	for _, line in ipairs(lines or {}) do
		local tex = line.x and F.x or F.y
		tex:ClearAllPoints()
		if line.x then
			tex:SetPoint("TOP", F, "TOPLEFT", line.x, 0)
			tex:SetPoint("BOTTOM", F, "BOTTOMLEFT", line.x, 0)
			tex:SetWidth(th)
		else
			tex:SetPoint("LEFT", F, "BOTTOMLEFT", 0, line.y)
			tex:SetPoint("RIGHT", F, "BOTTOMRIGHT", 0, line.y)
			tex:SetHeight(th)
		end
		tex:Show()
	end
end

-- The bar's Edit Mode box: the lines while it is dragged, the snap when it is dropped (before LibEditMode saves the
-- place: its own drop handler then reads the snapped spot).
function Dock.snapWire(bar)
	local sel = ns.LibEditMode.frameSelections[bar]
	if not sel or sel.dfSnap then return end
	sel.dfSnap = true
	local start, stop = sel:GetScript("OnDragStart"), sel:GetScript("OnDragStop")
	sel:SetScript("OnDragStart", function(self, ...)
		if start then start(self, ...) end
		if not InCombatLockdown() then Dock.snapPreview(bar) end
	end)
	sel:SetScript("OnDragStop", function(self, ...)
		Dock.snapPreview(nil)
		if not InCombatLockdown() then
			bar:StopMovingOrSizing()
			Dock.snapDrop(bar)
		end
		if stop then return stop(self, ...) end
	end)
	sel:HookScript("OnEvent", function() Dock.snapPreview(nil) end) -- combat: the library stops the drag
end

-- The settings in a bar's Edit Mode box: its own size (bar: a dock's frame, or "quest").
function Dock.editSettings(bar)
	local first = math.max(50, math.min(100, math.floor(1 / Dock.maxScale() * 20 + 0.5) * 5)) -- 36 px buttons
	return { {
		kind = ns.LibEditMode.SettingType.Slider,
		name = T(L("Boyut", "Size")),
		desc = T(bar == "quest" and L("Görev barının boyutu, oyunun aksiyon barı butonlarına göre",
			"The quest bar's size, as a share of the game's action bar buttons")
			or L("Bu dock'un boyutu, oyunun aksiyon barı butonlarına göre (diğerleri kendi boyutunda kalır)",
			"This dock's size, as a share of the game's action bar buttons (the others keep theirs)")),
		default = first,
		minValue = 50,
		maxValue = 100,
		valueStep = 5,
		formatter = function(v)
			v = math.floor((tonumber(v) or 0) + 0.5)
			return L("%" .. v, v .. "%")
		end,
		get = function() return math.floor(Dock.sizeShare(bar) * 100 + 0.5) end,
		set = function(_, v) Dock.setSize((tonumber(v) or 100) / 100, bar) end,
		disabled = function() return InCombatLockdown() end,
	} }
end

-- Once, at login: a new Edit Mode layout in use puts the bars at their places in it; one made from another (or from
-- a preset) starts with that one's places, a renamed one keeps them, a deleted one's go.
-- What the library says of a new layout is not enough: it names the last one in the list, but the game puts an account's
-- new layout before the characters' own ones; and it knows the source only of "Copy layout" ("New layout", and Save on
-- a preset, copy the one in use). While its callbacks run it still holds the list from before (layoutCache).
function Dock.editModeHooks()
	local lem = ns.LibEditMode
	if Dock.lemHooked or not (lem and lem.RegisterCallback and EditModeManagerFrame) then return end
	Dock.lemHooked = true
	local function now()
		local ok, info = pcall(C_EditMode.GetLayouts)
		return ok and type(info) == "table" and type(info.layouts) == "table" and info.layouts or {}
	end
	local function before() return type(lem.layoutCache) == "table" and lem.layoutCache or {} end
	local function find(list, name)
		for _, l in ipairs(list) do if l.layoutName == name then return l end end
	end
	local character = Enum and Enum.EditModeLayoutType and Enum.EditModeLayoutType.Character
	local function ownOne(l) return character ~= nil and l ~= nil and l.layoutType == character end
	local ok, err = pcall(function()
		lem:RegisterCallback("layout", function() Dock.placeAgain() end)
		lem:RegisterCallback("create", function(name, _, source)
			local was, is, fresh = before(), now(), nil
			for _, l in ipairs(is) do
				if not find(was, l.layoutName) then
					if fresh then fresh = nil break end -- (more than one: the list had not loaded)
					fresh = l.layoutName
				end
			end
			-- a preset copied: the game's name for it is in its language, the library's in English
			if source and not find(was, source) then
				source = source == LAYOUT_STYLE_MODERN and "Modern" or source == LAYOUT_STYLE_CLASSIC and "Classic"
					or source == LAYOUT_STYLE_GAMEPAD and "Gamepad" or source
			end
			source, name = source or Dock.layoutName(), fresh or name
			Dock.layoutPlaces(source, name, true, ownOne(find(is, name)) or ownOne(find(was, source)), fresh ~= nil)
			Dock.placeAgain() -- it may be in use already
		end)
		lem:RegisterCallback("rename", function(old, new) Dock.layoutPlaces(old, new, false, ownOne(find(now(), new))) end)
		lem:RegisterCallback("delete", function(name) Dock.layoutPlaces(name, nil, false, ownOne(find(before(), name))) end)
	end)
	if not ok and Core and Core.report then Core.report("Edit Mode", err) end
end

-- Edit Mode opened or closed: the drawers close (as with Esc), and the quest bar shows there even with no quest item,
-- to be moved (Dock.layoutQuest).
function Dock.editModeChanged()
	if not editMode then Dock.snapPreview(nil) end
	if InCombatLockdown() then
		dirty = true -- (the quest bar's layout waits for the end of the fight)
		return
	end
	if editMode and escFrame and escFrame:IsShown() then escFrame:Hide() end
	if Dock.questBar and Dock.questBar.lem then Dock.relayout() end
end

-- ---------------------------------------------------------------------------------------------
-- Order: Shift + drag a button onto another of its kind and they swap places: frequent items, and in every drawer its
-- items (onto the one on the dock: it goes on the dock). The scroll list: Shift + drag a scroll onto the scroll on
-- the dock and it stays there. Out of combat.

-- (inside a function of its own: the file's main chunk is near Lua's limit of 200 locals)
local orderable = (function()
	local dragFrom, dragIcon

	local function orderButtons(kind)
		local out = {}
		if kind == "fav" then
			for _, b in ipairs(favButtons) do
				if b.itemID then out[#out + 1] = b end
			end
		elseif kind == "quest" then
			for _, b in ipairs(Dock.questButtons or {}) do
				if b.itemID and b:IsShown() then out[#out + 1] = b end
			end
		else
			local g = G[kind]
			-- (the scroll list holds the dock's scroll too; a trinket slot is not one of its drawer's)
			if kind ~= "scroll" and g.main.entry and not g.slot then out[#out + 1] = g.main end
			for _, b in ipairs(g.list) do out[#out + 1] = b end
		end
		return out
	end

	local function scrollOf(b)
		for _, s in ipairs(currentScrolls) do
			if s.id == b.itemID then return s end
		end
	end

	local function swapOrder(a, b)
		local list = orderButtons(a.reorder)
		local ia, ib
		for i, x in ipairs(list) do
			if x == a then ia = i end
			if x == b then ib = i end
		end
		if not (ia and ib) then return end
		list[ia], list[ib] = list[ib], list[ia]
		if a.reorder == "fav" then
			local ids, seen = {}, {}
			for i, x in ipairs(list) do
				ids[i], seen[x.itemID] = x.itemID, true
				db.hidden[x.itemID] = nil
			end
			for _, id in ipairs(db.pinned) do
				if not seen[id] then ids[#ids + 1] = id end
			end
			db.pinned = ids -- the order you set stays (they stay on the dock until you take one off)
		elseif a.reorder == "mount" or a.reorder == "companion" then
			local keys = {}
			for i, x in ipairs(list) do keys[i] = Core.mountKey(x.entry) end
			Core.setCollectionOrder(a.reorder, keys)
		elseif a.reorder == "spell" then
			db.rangedFirst = list[1].spellID ~= ns.ATTACK
		elseif a.reorder == "strike" or a.reorder == "guard" then
			local ids, seen = {}, {}
			for i, x in ipairs(list) do ids[i], seen[x.spellID] = x.spellID, true end
			for _, id in ipairs(Core.spellDrawer(a.reorder)) do
				if not seen[id] then ids[#ids + 1] = id end
			end
			Core.setSpellDrawer(a.reorder, ids)
		elseif a.group and a.group.slot then
			Dock.saveTrinketOrder(list)
		elseif a.reorder == "scroll" then
			local kinds = {}
			for _, x in ipairs(list) do
				local s = scrollOf(x)
				if s then kinds[#kinds + 1] = s.family end
			end
			db.order.scroll = kinds
		elseif a.reorder == "prof" then -- saved by each profession's first rank, whatever rank you reach
			local keys, seen = {}, {}
			for _, x in ipairs(list) do
				local k = x.entry and x.entry.prof
				if k then keys[#keys + 1], seen[k] = k, true end
			end
			for _, k in ipairs(db.order.prof or {}) do
				if not seen[k] then keys[#keys + 1] = k end
			end
			db.order.prof = keys
		else -- a drawer of items: potions, food, water, pet food, poisons, bandages, explosives
			local ids, seen = {}, {}
			for _, x in ipairs(list) do -- (a conjure spell in the water drawer has no item: it keeps its place, last)
				if x.itemID and (x == a or x == b or not Core.tooHigh(x.itemID)) then ids[#ids + 1], seen[x.itemID] = x.itemID, true end
			end
			local key = Dock.orderKey(a.reorder)
			for i, id in ipairs(db.order[key] or {}) do
				-- (one above your level is shown last only for now: it keeps the place it had)
				if not seen[id] then table.insert(ids, Core.tooHigh(id) and math.min(i, #ids + 1) or #ids + 1, id) end
			end
			db.order[key] = ids
		end
		Core.log("order " .. a.reorder)
		Dock.relayout()
	end

	local function startOrderDrag(b)
		if not IsShiftKeyDown() or InCombatLockdown() or not b.entry then return end
		dragFrom, Dock.dragging = b, true
		if not dragIcon then
			dragIcon = CreateFrame("Frame", nil, UIParent)
			dragIcon:SetSize(SIZE, SIZE)
			dragIcon:SetFrameStrata("TOOLTIP")
			dragIcon:SetAlpha(0.75)
			dragIcon.tex = dragIcon:CreateTexture(nil, "ARTWORK")
			dragIcon.tex:SetAllPoints()
			dragIcon:SetScript("OnUpdate", function(self, dt)
				-- let go, and the drag's end never came (the drawer it started in closed meanwhile)
				self.up = IsMouseButtonDown and not IsMouseButtonDown("LeftButton") and self.up + (dt or 0) or 0
				if self.up > 0.2 then
					dragFrom = nil
					self:Hide()
					Dock.dragDone()
					return
				end
				local x, y = GetCursorPosition()
				local s = UIParent:GetEffectiveScale()
				self:ClearAllPoints()
				self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
			end)
		end
		dragIcon.tex:SetTexture(b.icon:GetTexture())
		dragIcon.up = 0
		dragIcon:Show()
	end

	-- b dropped on another button of its kind: they swap places
	local function dropOrder(b)
		if InCombatLockdown() then return end
		local main = G.scroll.main
		if b.reorder == "scroll" and main.itemID and main:IsVisible() and main:IsMouseOver() then
			local s = scrollOf(b)
			if s then
				db.mainScroll = s.family
				Dock.relayout()
			end
			return
		end
		for _, t in ipairs(orderButtons(b.reorder)) do
			if t ~= b and t:IsVisible() and t:IsMouseOver() then
				swapOrder(b, t)
				return
			end
		end
	end

	local function stopOrderDrag(b)
		if dragFrom ~= b then return end
		dragFrom, Dock.dragging = nil, nil
		if dragIcon then dragIcon:Hide() end
		dropOrder(b)
		Dock.dragDone()
	end

	local function orderable(b, kind)
		b.reorder = kind
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", startOrderDrag)
		b:SetScript("OnDragStop", stopOrderDrag)
		-- Shift + click does not use it (Shift is for moving it): the game's "do nothing" action type (ATTRIBUTE_NOOP, "")
		b:SetAttribute("shift-type1", ATTRIBUTE_NOOP or "")
	end
	return orderable
end)()

-- ---------------------------------------------------------------------------------------------
-- The quest item bar: away from the dock, where you put it (Alt + drag or Edit Mode, like the dock; locked with it).
-- The items of the quest you picked (WoW Forever: the focused one; Classic Era: the one selected in the quest log:
-- Core.pickedQuestItems), side by side, each used with one click. It shows only while that quest has one, so it takes
-- no room otherwise. Laid out with the dock (relayout), out of combat: a quest picked in combat waits for its end.

;(function()
	local MAX = 12
	local bar, label

	function Dock.placeQuest()
		if not bar or InCombatLockdown() then return end
		local s = Dock.scale("quest")
		bar:SetScale(s)
		Dock.setPlace(bar, "quest", s) -- first: over the dock's first place
	end

	function Dock.layoutQuest()
		if not bar then return end
		local picked = db.showQuest and Core.pickedQuestItems() or {}
		Core.questLaid(picked)
		local list = items(fixedOrder("quest", picked))
		local lh = db.labels and LABEL_H or 0
		for i, b in ipairs(bar.buttons) do
			local e = list[i]
			assign(b, e)
			b:Hide()
			if e then
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", bar, "TOPLEFT", PAD + (i - 1) * (SIZE + GAP), -(PAD + lh))
				b:Show()
				shown[#shown + 1] = b
			end
		end
		local n = math.min(#list, MAX)
		if n == 0 and not (editMode and bar.lem) then -- in Edit Mode it shows empty, to be moved
			bar:Hide()
			return
		end
		bar:SetScale(Dock.scale("quest"))
		bar:SetSize(PAD * 2 + math.max(n, 1) * (SIZE + GAP) - GAP, PAD * 2 + lh + SIZE)
		label:SetShown(lh > 0)
		bar:Show()
	end

	function Dock.buildQuest()
		bar = CreateFrame("Frame", "DocksForeverQuestBar", UIParent, BD)
		bar:SetFrameStrata(STRATA)
		bar:SetFrameLevel(LEVEL)
		bar:SetMovable(true)
		bar:SetClampedToScreen(true)
		if bar.SetDontSavePosition then bar:SetDontSavePosition(true) end
		bar:EnableMouse(true)
		bar.skinPad = PAD
		panel(bar)
		label = text(bar, 10, 1, 0.82, 0, nil, "LEFT", FONT, GameFontNormalSmall)
		label:SetPoint("TOPLEFT", bar, "TOPLEFT", PAD, -(PAD - 1))
		setText(label, title("quest"))
		bar.buttons = {}
		for i = 1, MAX do
			local b = makeButton("DocksForeverQuest" .. i, bar, true)
			b.kind = "quest"
			orderable(b, "quest")
			bar.buttons[i] = b
		end
		Dock.questButtons, Dock.questBar = bar.buttons, bar
		buildCover(bar, "DocksForeverQuestMover", L("Docks Forever · Görev", "Docks Forever · Quest"),
			L("Sürükle: görev barını taşı", "Drag: move the quest bar"))
		Dock.editModeAdd(bar, "quest", L("Docks Forever · Görev", "Docks Forever · Quest"))
		bar:Hide()
		Dock.placeQuest()
	end
end)()

-- A dock's frame: 1 the main dock (DocksForeverDock), 2 to 4 the ones you add (DocksForeverDock2...). Out of combat.
function Dock.makeDock(n)
	if docks[n] then return docks[n] end
	local D = CreateFrame("Frame", n == 1 and "DocksForeverDock" or ("DocksForeverDock" .. n), UIParent, BD)
	D.dockNo = n
	D:SetFrameStrata(STRATA)
	D:SetFrameLevel(LEVEL)
	D:SetMovable(true)
	D:SetClampedToScreen(true)
	if D.SetDontSavePosition then D:SetDontSavePosition(true) end -- placed from the saved variables only
	D:EnableMouse(true)
	D:SetScript("OnReceiveDrag", drop)
	D:SetScript("OnMouseUp", function(self, button)
		if GetCursorInfo() then
			Dock.dropCursor()
		elseif button == "RightButton" then
			Dock.toggleAddMenu(self)
		end
	end)
	D.brackets, D.skinPad = true, PAD
	D.labels, D.dividers = n == 1 and labels or {}, n == 1 and dividers or {}
	panel(D)
	D.cover = buildCover(D, n == 1 and "DocksForeverMover" or ("DocksForeverMover" .. n),
		n == 1 and "Docks Forever" or ("Docks Forever · Dock " .. n), L("Sürükle: dock'u taşı", "Drag: move the dock"))
	Dock.editModeAdd(D, n, n == 1 and "Docks Forever" or ("Docks Forever · Dock " .. n))
	if n > 1 then
		-- nothing on it: the addon icon; a click opens its menu on the shelves, to move one here (minimized: restores it)
		local e = makeButton(nil, D, nil)
		e.icon:SetTexture(ADDON_ICON)
		e.emptyOf = D
		draggable(e, D)
		e:SetScript("OnClick", function(self, button)
			if button == "RightButton" then
				Dock.toggleMenu(self)
			elseif D.cfg and D.cfg.collapsed then
				Dock.setCollapsed(false, D)
			else
				Dock.toggleMenu(self, "shelves")
			end
		end)
		e:Hide()
		D.empty = e
		D:Hide()
	end
	docks[n] = D
	return D
end

function Dock.build(savedDb)
	db, Core = savedDb, ns.Core
	Dock.convertPlaces()
	-- once: until 0.4.2 a better item went last in its drawer; these orders start again, the best first
	if not db.bestFirst then
		db.order.heal, db.order.mana, db.order.water = nil, nil, nil
		db.bestFirst = true
	end
	if not db.allBestFirst then -- the other drawers the same
		local order = db.order
		order.bandage, order.bomb, order.petfood, order.weapon, order.class = nil, nil, nil, nil, nil
		for key in pairs(order) do
			if key:find("^food") then order[key] = nil end -- (one per class: Dock.orderKey)
		end
		db.allBestFirst = true
	end
	Dock.noteWorn()
	if db.questScale == nil then db.questScale = db.scale or 1 end -- the quest bar's own size: the main dock's at first
	dock = Dock.makeDock(1)
	cover = dock.cover
	watchMoves(cover)
	Dock.buildQuest()
	-- the Well Fed and sleeping bag warnings: once a second, whether or not the dock shows
	local fedClock, fedWait = CreateFrame("Frame"), 0
	fedClock:SetScript("OnUpdate", function(_, elapsed)
		fedWait = fedWait + (elapsed or 0)
		if fedWait < 1 then return end
		fedWait = 0
		Dock.checkFed()
		Dock.checkRested()
	end)
	-- the spellbook's "not on an action bar" glow: not for the spells on a dock (the book's addon loads when first opened)
	do
		local watch = CreateFrame("Frame")
		watch:RegisterEvent("ADDON_LOADED")
		watch:SetScript("OnEvent", function(self)
			Dock.hookSpellBook()
			if Dock.bookHooked then self:UnregisterEvent("ADDON_LOADED") end
		end)
		Dock.hookSpellBook()
	end

	-- Esc closes the open drawers (out of combat: in combat the game closes them 15 seconds after the mouse leaves)
	escFrame = CreateFrame("Frame", "DocksForeverEsc", UIParent)
	escFrame:Hide()
	escFrame:SetScript("OnHide", function()
		if InCombatLockdown() then return end
		for _, t in ipairs(toggles) do
			if t.pop:IsShown() then
				t.pop:Hide()
				if t.group == G.scroll then db.scrollsOpen = false end
			end
		end
	end)
	tinsert(UISpecialFrames, "DocksForeverEsc")

	-- trinkets: a button for each slot (it uses whatever trinket is in it), each with a drawer of the ones in your bags
	-- (a click puts one in that slot: Dock.trinketClick). Their names are the ones key bindings already know.
	for i, slot in ipairs(ns.TRINKET_SLOTS) do
		local key = i == 1 and "trinket" or "trinket2"
		local g = makeGroup(key, i == 1 and "Trinket" or "Trinket2", "drawer", true, ns.MAX_BAG_TRINKETS, function(n)
			return "DocksForeverTrinket" .. (i == 1 and "" or "2") .. "Bag" .. n
		end, "DocksForeverTrinket" .. slot)
		g.key, g.slot = "trinket", slot -- (key: for its name and tooltips, the same for both)
		g.main.emptyIcon = EMPTY_TRINKET
		g.main.glows = function(e) return e ~= nil and trinketReady(e.slot) == true end
		g.main.pending = function(e) return e and Core.pending(e.slot) end
		g.main:SetAttribute("shift-type1", ATTRIBUTE_NOOP or "") -- (Shift + click uses nothing, as everywhere on the dock)
		Dock.wornMark(g.main)
		for _, b in ipairs(g.buttons) do
			b.pending = function(e) return e and Core.pending(slot) == e.item and slot or nil end
			b:SetAttribute("useOnKeyDown", false) -- on release: pressed, the drawer would close before the release puts it on
			orderable(b, key)
			b:HookScript("OnClick", Dock.trinketClick)
		end
	end
	Dock.trinketKey = makeButton("DocksForeverTrinketMain", dock, true) -- never shown: only for its key (Dock.useTrinketSlot)
	Dock.trinketKey:Hide()

	-- frequent items. One that gives a buff shows its time: buff food Well Fed's, an elixir or a scroll its own.
	local function favBuff(e)
		if not (e and e.item) then return nil end
		if Core.isBuffFood(e.item) then return wellFedLeft() end
		return buffLeft(e.item)
	end
	for i = 1, ns.MAX_FAVS do
		local b = makeButton("DocksForeverFav" .. i, dock, true)
		b.kind = "fav"
		b.buffLeft = favBuff
		orderable(b, "fav")
		b:SetScript("OnReceiveDrag", drop)
		b:HookScript("OnClick", function(self, button, down)
			if down or button ~= "RightButton" then return end
			if IsShiftKeyDown() then
				Core.unpin(self.itemID)
				Dock.relayout()
			else
				Dock.toggleAddMenu(self)
			end
		end)
		favButtons[i] = b
	end

	-- the attack drawer; its one drawer button keeps the name the "Second attack" key binding clicks
	local spg = makeGroup("spell", "Spell", "drawer", true, 1, function() return "DocksForeverSpell2" end)
	orderable(spg.main, "spell")
	orderable(spg.buttons[1], "spell")
	for _, key in ipairs({ "strike", "guard" }) do
		local g = makeGroup(key, key == "strike" and "Strike" or "Guard", "drawer", true, ns.MAX_DRAWER)
		orderable(g.main, key)
		for _, b in ipairs(g.buttons) do orderable(b, key) end
		local function spellBuff(e) return e and e.spell and timeLeftOf(e.spell) end
		g.main.buffLeft = spellBuff
		for _, b in ipairs(g.buttons) do b.buffLeft = spellBuff end
		g.main:SetScript("OnReceiveDrag", function() Dock.dropCursor(key) end)
		g.toggle:SetScript("OnReceiveDrag", function() Dock.dropCursor(key) end)
		for _, b in ipairs(g.buttons) do b:SetScript("OnReceiveDrag", function() Dock.dropCursor(key) end) end
	end

	local NAMES = { heal = "Heal", mana = "Mana", bomb = "Bomb", food = "Food", water = "Water", petfood = "PetFood",
		weapon = "Weapon", bandage = "Bandage", prof = "Prof", class = "Class" }
	for _, key in ipairs({ "heal", "mana", "bomb", "food", "water", "petfood", "weapon", "class", "bandage", "prof" }) do
		local g = makeGroup(key, NAMES[key], "drawer", true, key == "bandage" and ns.MAX_BANDAGES or ns.MAX_DRAWER)
		orderable(g.main, key)
		for _, b in ipairs(g.buttons) do orderable(b, key) end
	end
	G.food.main.buffLeft = function() return wellFedLeft() end
	G.weapon.main.buffLeft = function() return (weaponEnchants()) end
	do -- the class drawer's slot: the count of its reagent (Soul Shards) at the bottom left, in the shards' purple
		local b = G.class.main
		b.extra = text(b.over, 10, 0.85, 0.6, 1, "OUTLINE", "LEFT", NUM_FONT)
		b.extra:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 3, 3)
		b.extraItem = function() return Dock.classCount end
	end
	G.guard.main.glows = function(e) return e ~= nil and e.upkeep == true end -- a buff of yours is missing
	G.bandage.main.glows = function(e) return e ~= nil and e.cure ~= nil end -- what it takes off is on you
	G.water.main.buffLeft = function() return drinkLeft() end
	G.water.main.glows, G.water.main.liveGlow = manaLow, true
	G.petfood.main.glows, G.petfood.main.liveGlow = petUnhappy, true
	-- the food it was fed: the game's answer (eaten, or "Your pet doesn't like that food") is matched to it
	local function noteFeed(self, button)
		if Dock.usesIt(self, button) then Core.noteFeed(self.itemID) end
	end
	G.petfood.main:HookScript("OnClick", noteFeed)
	for _, b in ipairs(G.petfood.buttons) do b:HookScript("OnClick", noteFeed) end

	-- mounts: the fixed one on the dock, the others in the drawer, which ends in a + slot to drop new ones on
	local mg = makeGroup("mount", "Mount", "shelf", true, ns.MAX_DRAWER)
	mg.main.noCount = true
	mg.main.emptyIcon = MOUNT_ICON
	for _, b in ipairs(mg.buttons) do b.noCount = true end
	orderable(mg.main, "mount")
	for _, b in ipairs(mg.buttons) do orderable(b, "mount") end
	-- a mount or pet dropped on its shelf (on the one on the dock: it takes its place)
	local function shelfDrop(g)
		g.main:SetScript("OnReceiveDrag", function() Dock.dropCursor(g.key, true) end)
		g.toggle:SetScript("OnReceiveDrag", function() Dock.dropCursor(g.key) end)
		for _, b in ipairs(g.buttons) do b:SetScript("OnReceiveDrag", function() Dock.dropCursor(g.key) end) end
	end
	shelfDrop(mg)

	-- companion pets: like the mounts
	local cg = makeGroup("companion", "Companion", "shelf", true, ns.MAX_DRAWER)
	cg.main.noCount = true
	cg.main.emptyIcon = PET_ICON
	for _, b in ipairs(cg.buttons) do b.noCount = true end
	orderable(cg.main, "companion")
	for _, b in ipairs(cg.buttons) do orderable(b, "companion") end
	shelfDrop(cg)

	-- scrolls: the most used one on the dock; the arrow opens all of them (it stays open until you close it)
	local sg = makeGroup("scroll", "Scroll", "shelf", false, ns.MAX_SCROLLS)
	sg.toggle.onToggle = function()
		db.scrollsOpen = sg.pop:IsShown() and true or false
		Dock.update()
	end
	-- a hover over the slot while it holds Comprehend Scroll (sg.hover, set by relayout) opens the scroll list, which
	-- closes a second after the mouse leaves (the arrow keeps it open): the game's secure wrapper, in combat too
	local secureHover = sg.toggle:GetAttribute("_onclick") and SecureHandlerWrapScript and true or false
	if secureHover then
		sg.toggle:SetFrameRef("main", sg.main)
		SecureHandlerWrapScript(sg.main, "OnEnter", sg.toggle, ns.SNIPPETS.peek)
	end
	sg.main:HookScript("OnEnter", function()
		if not secureHover and sg.hover then peek(sg) end
	end)
	-- ...and closes it ourselves out of combat: the game's hover driver measures the list when it opens and lets go of
	-- it, never to hide it, when the list is not where it measured (a list not laid out since login measures nothing).
	-- Another dock button closes it at once (Dock.leaveScrolls, SNIPPETS.unpeek); this watcher, a second after the
	-- mouse leaves for anywhere else. Its own frame on UIParent (always shown: a child of the list would hide with it).
	-- The arrow (db.scrollsOpen) keeps the list open.
	local watch = CreateFrame("Frame", "DocksForeverScrollWatch", UIParent)
	watch:SetSize(1, 1)
	watch:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
	watch:Show()
	Dock.scrollWatch = watch
	watch:SetScript("OnUpdate", function(_, dt)
		if not sg.pop:IsShown() or db.scrollsOpen or InCombatLockdown() then sg.away = nil return end
		if sg.pop:IsMouseOver() or sg.main:IsMouseOver() or sg.toggle:IsMouseOver() then sg.away = 0 return end
		sg.away = (sg.away or 0) + (dt or 0)
		if sg.away >= DRAWER_PEEK then
			sg.away = nil
			sg.pop:Hide()
		end
	end)
	local function scrollBuff(e) return e and e.item and buffLeft(e.item) end
	sg.main.buffLeft = scrollBuff
	for _, b in ipairs(sg.buttons) do
		b.buffLeft = scrollBuff
		orderable(b, "scroll")
	end
	nextButton = makeButton("DocksForeverNextScroll", sg.pop, true)
	nextButton.kind, nextButton.drawerPop = "next", sg.pop
	nextButton.represent = function()
		local s = nextScroll() or currentScrolls[1]
		return s and { item = s.id }
	end
	local arrow = text(nextButton.over, 12, 1, 0.82, 0, "OUTLINE", "LEFT", FONT)
	arrow:SetPoint("TOPLEFT", nextButton, "TOPLEFT", 3, -2)
	arrow:SetText(">>")

	-- minimized without a spell: the addon icon restores the dock (with nothing on it, not minimized: its menu)
	iconButton = makeButton("DocksForeverIcon", dock, nil)
	iconButton.icon:SetTexture(ADDON_ICON)
	draggable(iconButton)
	iconButton:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			Dock.toggleMenu(self)
		elseif db.collapsed then
			Dock.setCollapsed(false)
		else -- every shelf is on another dock
			Dock.toggleMenu(self, Dock.dockCount() > 1 and "shelves" or nil)
		end
	end)

	linkToggles()
	Dock.wrapUnpeek()
	Dock.place()
	Dock.relayout()
	Dock.editModeHooks()
	C_Timer.After(3, Dock.trinketsMoveOut)
	C_Timer.NewTicker(0.25, function()
		local ok, err = pcall(tick)
		if not ok then Core.report("tick", err) end
	end)

end

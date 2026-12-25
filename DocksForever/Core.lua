local ADDON, ns = ...

-- Logic: saved settings, the bag scan, learning which items you use, trinket swaps, events and slash commands.
local Core = {}
ns.Core = Core

local T, L, secret = ns.T, ns.L, ns.secret
local Parser = ns.Parser
local db

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Docks Forever|r: " .. T(tostring(msg)))
end
Core.Print = Print
ns.Print = Print -- (MinimapButton.lua)

-- The action log (/docks log): what the addon did, so a block in a screenshot can be traced.
local function log(msg)
	if not db then return end
	db.log[#db.log + 1] = date("%H:%M:%S") .. " " .. tostring(msg)
	while #db.log > 200 do table.remove(db.log, 1) end
end
Core.log = log

local function copyDefaults(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			copyDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Game API with fallbacks (WoW Forever and Classic Era differ)

local C = C_Container
local numSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
local itemIdAt = (C and C.GetContainerItemID) or GetContainerItemID
Core.itemCooldown = (C and C.GetItemCooldown) or GetItemCooldown

local function slotCount(bag, slot)
	if C and C.GetContainerItemInfo then
		local ok, info = pcall(C.GetContainerItemInfo, bag, slot)
		if ok and type(info) == "table" then return info.stackCount or 1 end
	end
	if GetContainerItemInfo then
		local ok, _, count = pcall(GetContainerItemInfo, bag, slot)
		if ok and count then return count end
	end
	return 1
end

local getItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)

-- GetItemInfoInstant's returns in a table, or nil. WoW Forever has only C_Item.GetItemInfoInstant: the old global is
-- gone there (looked up on each call).
local function itemInstant(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if not (id and fn) then return nil end
	local r = { pcall(fn, id) }
	if r[1] then return r end
end

-- name, quality, equipLoc, icon, link (any of them nil while the game has not loaded the item yet)
function Core.itemInfo(id)
	if not id then return nil end
	local name, link, quality, equipLoc, icon
	if getItemInfo then
		local _
		name, link, quality, _, _, _, _, _, equipLoc, icon = getItemInfo(id)
	end
	if not icon or not equipLoc then
		local r = itemInstant(id)
		if r then equipLoc, icon = equipLoc or r[5], icon or r[6] end
	end
	return name, quality, equipLoc, icon, link
end

-- The item's class and subclass IDs (9 recipe, 12 quest, 15/5 mount, 15/2 companion, 2 weapon), or nil.
function Core.itemClass(id)
	local r = itemInstant(id)
	if r and r[7] then return r[7], r[8] end
	if getItemInfo and id then
		r = { pcall(getItemInfo, id) }
		if r[1] and r[13] then return r[13], r[14] end
	end
end

-- The Use: spell of an item: name, spellID. Every drawer asks it of every item in the bags, so it is kept: for good once
-- there is one, "none" until the next scan (the game may not have loaded the item yet).
local getItemSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
local useOf = {} -- [itemID] = { name, spellID }, {} for none
function Core.itemSpell(id)
	if not (id and getItemSpell) then return nil end
	local use = useOf[id]
	if use then return use[1], use[2] end
	local ok, name, spellID = pcall(getItemSpell, id)
	if not ok then return nil end
	useOf[id] = { name, spellID }
	return name, spellID
end

local function isGear(equipLoc)
	return type(equipLoc) == "string" and equipLoc ~= "" and not equipLoc:find("NON_EQUIP")
end

function Core.equippedTrinket(slot)
	return GetInventoryItemID and GetInventoryItemID("player", slot) or nil
end

-- ---------------------------------------------------------------------------------------------
-- Bags

ns.bag = {}      -- [itemID] = { bag =, slot = (the first stack), count = (all stacks) }
ns.bagOrder = {} -- item IDs in bag order
-- Spell -> items ({ [itemID] = true }), for learning: the cast tells which item was used. Several items may share one
-- spell (about 20 foods cast the same "Food"): see onSpell.
local spellItems, spellNameItems = {}, {}

local function learnSpell(id)
	local name, spellID = Core.itemSpell(id)
	local function note(t, k)
		if not k then return end
		t[k] = t[k] or {}
		t[k][id] = true
	end
	note(spellItems, spellID)
	note(spellNameItems, name)
end

-- How many uses of an item are left in the bags (the charges of an oil counted).
local function usesLeft(id)
	local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
	if fn then
		local ok, n = pcall(fn, id, false, true)
		if ok and not secret(n) and type(n) == "number" then return n end
	end
	return ns.bag[id] and ns.bag[id].count or 0
end
local bagBefore, scannedAt = {}, 0 -- the bags as the scan before the last one saw them, and when the last one was

function Core.scan()
	local bag, order = {}, {}
	if numSlots and itemIdAt then
		for b = 0, NUM_BAG_SLOTS or 4 do
			local okN, n = pcall(numSlots, b)
			for s = 1, (okN and n) or 0 do
				local id = itemIdAt(b, s)
				if id then
					local e = bag[id]
					if e then
						e.count = e.count + slotCount(b, s)
					else
						bag[id] = { bag = b, slot = s, count = slotCount(b, s) }
						order[#order + 1] = id
					end
				end
			end
		end
	end
	bagBefore, scannedAt = ns.bag, GetTime()
	ns.bag, ns.bagOrder = bag, order
	for id, use in pairs(useOf) do
		if not use[1] then useOf[id] = nil end
	end
	for _, id in ipairs(order) do
		learnSpell(id)
		if useOf[id] and useOf[id][1] then bag[id].uses = usesLeft(id) end
	end
	for _, slot in ipairs(ns.TRINKET_SLOTS) do
		local id = Core.equippedTrinket(slot)
		if id then learnSpell(id) end
	end
end

function Core.count(id)
	if GetItemCount then return GetItemCount(id) or 0 end
	return ns.bag[id] and ns.bag[id].count or 0
end

-- What an item is (a buff food, a bandage...) never changes, and a layout asks it of every item in the bags, many times:
-- the answer is kept once the item's Use: spell is known and its text is whole (gear needs no text). Not an answer given
-- without a name the game had not loaded yet (guesses: how many there were).
local tipCache = {}
local kindOf, guesses = {}, 0 -- kindOf[itemID][test] = true / false
local function remembered(test)
	return function(id)
		local kinds = id and kindOf[id]
		if kinds and kinds[test] ~= nil then return kinds[test] end
		local before = guesses
		local is = test(id) and true or false
		local use = id and useOf[id]
		if not (use and use[1]) or guesses ~= before then return is end
		if tipCache[id] == nil then
			local name, _, loc = Core.itemInfo(id)
			if not (name and isGear(loc)) then return is end
		end
		kindOf[id] = kindOf[id] or {}
		kindOf[id][test] = is
		return is
	end
end

-- A scroll: "scroll" in its name and a Use: spell; not a quest item (Scroll of Myzrael: the quest item bar has it).
Core.isScroll = remembered(function(id)
	local name = Core.itemInfo(id)
	return name ~= nil and Parser.scrollFamily(name) ~= nil and Core.itemSpell(id) ~= nil and not Core.isQuestItem(id)
end)

-- The scroll shelf: one per family, the highest rank in the bags (no quest items).
function Core.scrolls()
	local items = {}
	for _, id in ipairs(ns.bagOrder) do
		local name = Core.itemInfo(id)
		if name and Core.itemSpell(id) and not Core.isQuestItem(id) then
			items[#items + 1] = { id = id, name = name, count = ns.bag[id].count }
		end
	end
	local out = Parser.bestScrolls(items)
	for _, s in ipairs(out) do
		s.kind = Core.scrollKind(s.id)
		s.buff = s.kind == 3 and Core.scrollBuffs(s.id)
	end
	return out
end

-- The scroll the dock keeps when the scroll list is closed: the kind you put there (Shift + drag), else the kind you
-- used most (every rank counts), then the item used most, then the first on the shelf.
function Core.mostUsedScroll(list)
	for _, s in ipairs(list or {}) do
		if db.mainScroll and s.family == db.mainScroll then return s end -- the one you put there
	end
	local best, bestN
	for _, s in ipairs(list or {}) do
		local n = (db.scrollUses[s.family] or 0) * 100000 + (db.uses[s.id] or 0)
		if not best or n > bestN then best, bestN = s, n end
	end
	return best
end

-- Trinkets in the bags (for the trinket drawers), with a Use: spell first.
function Core.bagTrinkets()
	local active, passive = {}, {}
	for _, id in ipairs(ns.bagOrder) do
		local _, _, loc = Core.itemInfo(id)
		if loc == "INVTYPE_TRINKET" then
			local list = Core.itemSpell(id) and active or passive
			list[#list + 1] = id
		end
	end
	for _, id in ipairs(passive) do active[#active + 1] = id end
	return active
end

-- Most used first; equal uses keep the bag order.
local function sortByUse(list)
	local pos = {}
	for i, id in ipairs(list) do pos[id] = i end
	table.sort(list, function(a, b)
		local ua, ub = db.uses[a] or 0, db.uses[b] or 0
		if ua ~= ub then return ua > ub end
		return pos[a] < pos[b]
	end)
	return list
end

-- ---------------------------------------------------------------------------------------------
-- What goes in the drawers. Items are told apart by their tooltips, read once per item; the words come from the game
-- where it has them (the Well Fed buff, "Weapon", the First Aid spell), with English as the fallback.

local scanTip
local function tooltipLines(id)
	local out = {}
	if C_TooltipInfo and C_TooltipInfo.GetItemByID then
		local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
		if ok and type(data) == "table" and type(data.lines) == "table" then
			for _, line in ipairs(data.lines) do
				if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
			end
		end
		if #out > 0 then return out end
	end
	-- older clients: a hidden tooltip, read line by line
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "DocksForeverScanTip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
	pcall(scanTip.SetHyperlink, scanTip, "item:" .. id)
	for i = 1, (scanTip:NumLines() or 0) do
		local fs = _G["DocksForeverScanTipTextLeft" .. i]
		local s = fs and fs:GetText()
		if type(s) == "string" then out[#out + 1] = s end
	end
	scanTip:Hide()
	return out
end

-- tipCache[itemID] = the tooltip in lower case, kept once it is whole. The game sends an item's text a moment after it
-- is first asked for: a text read too early (no "Use:" line yet) is not kept. Every 2 seconds only the late ones are read
-- again, and the docks are laid out once one has more to say (Core.readLate), whatever asked for it: a layout after a
-- fight too. Some never have one (a key, a bijou: their Use: says nothing): after LATE_READS it is kept as it is, until
-- the next loading screen (Core.askAgain). Reads, not seconds: a long loading screen does not use them up.
local LATE_READS = 5
local lateReads = {} -- [item ID, or "s" .. spell ID] = how many times it was read again
local waiting = {}   -- [the same] = what there was of it then (false: nothing): the ones still awaited
local lateTimer = false
local barsDue = false -- a text came to a layout of its own: the game's action bars are to be looked at too
local function late(key, text)
	if (lateReads[key] or 0) >= LATE_READS then return false end
	if waiting[key] == nil then waiting[key] = text or false end
	if not lateTimer then
		lateTimer = true
		C_Timer.After(2, function() Core.readLate() end)
	end
	return true
end
local USE_WORD = (type(ITEM_SPELL_TRIGGER_ONUSE) == "string" and ITEM_SPELL_TRIGGER_ONUSE or "Use:"):lower()
local RETRIEVING = type(RETRIEVING_ITEM_INFO) == "string" and RETRIEVING_ITEM_INFO:lower() or nil
function Core.tipText(id)
	local t = tipCache[id]
	if t then return t end
	if not Core.itemInfo(id) then
		late(id)
		return nil
	end
	local lines = tooltipLines(id)
	if #lines < 2 and late(id) then return nil end
	t = table.concat(lines, "\n"):lower()
	if ((RETRIEVING and t:find(RETRIEVING, 1, true)) or (Core.itemSpell(id) and not t:find(USE_WORD, 1, true)))
		and late(id, t) then
		return t
	end
	tipCache[id] = t
	return t
end

-- A spell's tooltip in lower case (mount spells dragged from the spellbook are told apart by it). nil while the game
-- has not loaded the spell's description (its first lines alone would put it in the wrong drawer).
local spellTipCache = {}
function Core.spellText(id)
	if not id then return nil end
	local t = spellTipCache[id]
	if t then return t end
	local whole = true
	if C_Spell and C_Spell.IsSpellDataCached then
		local ok, loaded = pcall(C_Spell.IsSpellDataCached, id)
		if ok and loaded == false then
			whole = false
			if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
			if late("s" .. id) then return nil end
		end
	end
	local out = {}
	if C_TooltipInfo and C_TooltipInfo.GetSpellByID then
		local ok, data = pcall(C_TooltipInfo.GetSpellByID, id)
		if ok and type(data) == "table" and type(data.lines) == "table" then
			for _, line in ipairs(data.lines) do
				if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
			end
		end
	end
	if #out == 0 then
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "DocksForeverScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
		if scanTip.SetSpellByID then pcall(scanTip.SetSpellByID, scanTip, id) else pcall(scanTip.SetHyperlink, scanTip, "spell:" .. id) end
		for i = 1, (scanTip:NumLines() or 0) do
			local fs = _G["DocksForeverScanTipTextLeft" .. i]
			local s = fs and fs:GetText()
			if type(s) == "string" then out[#out + 1] = s end
		end
		scanTip:Hide()
	end
	if #out == 0 then return nil end
	t = table.concat(out, "\n"):lower()
	if whole and t ~= "" then spellTipCache[id] = t end
	return t
end

-- The texts that were late, read again: one that says more now is on its way to the docks.
function Core.readLate()
	lateTimer = false
	local list, news = waiting, false
	waiting = {}
	for key, was in pairs(list) do
		local t
		lateReads[key] = (lateReads[key] or 0) + 1
		if type(key) == "number" then
			t = Core.tipText(key)
			if t and t ~= was and Core.matters(key) then news = true end
		else
			t = Core.spellText(tonumber(key:sub(2)))
			if not t or t == "" then late(key) else news = true end
		end
	end
	if news then
		Core.queueScan()
	elseif barsDue then
		ns.Ranks.queue()
	end
	barsDue = false
end

-- A layout has read them: the ones that are whole are no longer awaited. (The look over the action bars, part of a scan,
-- may have been before: it comes with the timer, or with the next scan.)
function Core.textsLaid()
	for key in pairs(waiting) do
		if tipCache[key] or (type(key) == "string" and spellTipCache[tonumber(key:sub(2))]) then
			waiting[key], barsDue = nil, true
		end
	end
end

-- After a loading screen: the texts given up on are asked for once more.
function Core.askAgain()
	local news = false
	for key, n in pairs(lateReads) do
		if n >= LATE_READS then
			lateReads[key] = nil
			if type(key) == "number" and Core.itemNews(key) and Core.matters(key) then news = true end
		end
	end
	if news then Core.queueScan() end
end

-- The game sent an item's data again: is anything new in it (its Use: spell, its text)?
function Core.itemNews(id)
	local t, use = tipCache[id], useOf[id]
	tipCache[id], useOf[id], kindOf[id], lateReads[id] = nil, nil, nil, nil
	local name, spell = Core.itemSpell(id)
	local now = name and Core.tipText(id) or nil
	return t == nil or now ~= t or not use or use[1] ~= name or use[2] ~= spell
end

-- "rideable", or "mount" as a word ("amount" is not one)
local function speaksOfMount(t)
	return type(t) == "string" and (t:find("rideable", 1, true) ~= nil or t:find("%f[%a]mount%f[%A]") ~= nil)
end

local function tipHas(id, ...)
	local t = Core.tipText(id)
	if not t then return false end
	for i = 1, select("#", ...) do
		local w = select(i, ...)
		if type(w) == "string" and w ~= "" and t:find(w:lower(), 1, true) then return true end
	end
	return false
end

-- The scroll list's groups, in this order (WoW Forever's mage scrolls): 1 attack and crowd control (Cryoblast,
-- Polymorph, Confuse Beast, Rebuke Elemental), 2 weapon buffs (Imbue ...), 3 the rest (stat buffs, familiars,
-- Evocation...), 4 teleports (Liminal Passage), last. From the name and the Use: text (before it loads: the name).
function Core.scrollKind(id)
	local name = (Core.itemInfo(id) or ""):lower()
	local t = Core.tipText(id) or ""
	local at = t:find(USE_WORD, 1, true)
	local use = at and t:sub(at) or ""
	local function has(s, ...)
		for i = 1, select("#", ...) do
			if s:find((select(i, ...)), 1, true) then return true end
		end
		return false
	end
	if has(name, "teleport", "portal", "passage") or has(use, "teleport") then return 4 end
	if has(name, "imbue") or has(use, "imbue", "weapon") then return 2 end
	if has(name, "polymorph", "confuse", "rebuke", "cryoblast") or has(use, " damage", "polymorph", "bewitch") then return 1 end
	return 3
end

-- A scroll that leaves a buff on you for a while ("Increases Agility by 17 for 30 min.", a familiar for 1 hour): the
-- next missing scroll key uses these. Not Khadgar's Unlocking (opens a lock) or Minor Evocation (mana over 4 sec).
-- Before its text loads: yes (it is read again once it does).
function Core.scrollBuffs(id)
	local t = Core.tipText(id)
	if not t then return true end
	local at = t:find(USE_WORD, 1, true)
	local use = at and t:sub(at) or t
	return use:find("increas", 1, true) ~= nil or use:find("for %d+ min") ~= nil or use:find("for %d+ hour") ~= nil
		or use:find("for 1 hour", 1, true) ~= nil
end

-- Spells (any client)
function Core.spellName(id)
	if not id then return nil end
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and n then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok and n then return n end
	end
end

function Core.spellIcon(id)
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, t = pcall(C_Spell.GetSpellTexture, id)
		if ok and t then return t end
	end
	if GetSpellTexture then
		local ok, t = pcall(GetSpellTexture, id)
		if ok and t then return t end
	end
	if GetSpellInfo then
		local ok, _, _, t = pcall(GetSpellInfo, id)
		if ok then return t end
	end
end

-- start, duration, enabled (any of them may be a value the game hides in combat)
function Core.spellCooldown(id)
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, id)
		if ok and type(info) == "table" and not secret(info) then return info.startTime, info.duration, info.isEnabled end
	end
	if GetSpellCooldown then
		local ok, s, d, e = pcall(GetSpellCooldown, id)
		if ok then return s, d, e end
	end
end

-- A spell's cooldown as the game's duration object (WoW Forever), the global cooldown left out: what a cooldown frame
-- takes from an addon while the numbers are hidden (SetCooldownFromDurationObject). nil on clients without it.
function Core.spellCooldownDuration(id)
	if not (C_Spell and C_Spell.GetSpellCooldownDuration) then return nil end
	local ok, d = pcall(C_Spell.GetSpellCooldownDuration, id, true)
	if ok and d ~= nil then return d end
end

function Core.spellKnown(id)
	local checks = { IsSpellKnown, IsPlayerSpell, C_SpellBook and C_SpellBook.IsSpellKnown }
	for _, fn in pairs(checks) do
		local ok, known = pcall(fn, id)
		if ok and known == true then return true end
	end
	return false
end

-- The name of Well Fed: the one seen on you (Dock's buff reading notes it), else the game's name of the spell.
-- Two of them can be on you, each with its own name: a name is news only the first time.
local wellFed, seenFed
local fedNames = {} -- [name seen on you] = true
function Core.noteWellFed(n)
	if type(n) ~= "string" or n == "" or n == seenFed then return end
	local news = not fedNames[n] and n ~= Core.wellFedName()
	seenFed, fedNames[n] = n, true
	if news then -- which food gives it is told by this name: asked again
		kindOf = {}
		Core.queueScan()
	end
end
function Core.wellFedName()
	if seenFed then return seenFed end
	if not wellFed then
		local n = Core.spellName(ns.WELL_FED_SPELL)
		if type(n) == "string" and n ~= "" then wellFed = n else guesses = guesses + 1 end
	end
	return wellFed or "Well Fed"
end

-- An item you can use from the bags, that is not gear and not a recipe. A recipe's text holds the text of what it
-- makes: a cooking recipe says "well fed", one for an oil names weapons. Known by its class, or by "Use: Teaches you".
local TEACHES = USE_WORD .. " teaches you"
local usable = remembered(function(id)
	if not Core.itemSpell(id) then return false end
	local _, _, loc = Core.itemInfo(id)
	if isGear(loc) then return false end
	if Core.itemClass(id) == 9 or tipHas(id, TEACHES) then return false end
	return true
end)

-- An item whose Use: is the spell spellID (Drink, Food), by the name the game gives it in its own language.
local function spellIs(id, spellID, english)
	local spell = Core.itemSpell(id)
	if not spell then return false end
	local name = Core.spellName(spellID)
	if not name then guesses = guesses + 1 end
	return spell == name or spell == english
end

-- Food that makes you Well Fed, or food that "also increases" a stat for a while (Blessed Sunfruit, Runn Tum Tuber
-- Surprise: their buff has another name).
Core.isBuffFood = remembered(function(id)
	if not usable(id) then return false end
	if tipHas(id, Core.wellFedName(), "well fed") then return true end
	for n in pairs(fedNames) do
		if tipHas(id, n) then return true end
	end
	return spellIs(id, ns.FOOD_SPELL, "Food") and tipHas(id, "also increases")
end)

-- How good a buff food is for your class (higher first; 0: nothing your class wants, or the text is not here yet): its
-- best stat for the class (ns.FOOD_WEIGHTS) first, then the sum of all of them (Stamina and Spirit beats Spirit alone),
-- then how much it gives (12 Stamina beats 4).
-- Read from its Use: line on, not from the name or a quest line above it.
function Core.foodRank(id, class)
	local weights = ns.FOOD_WEIGHTS[class or Core.playerClass() or ""]
	local t = weights and Core.tipText(id)
	if not t then return 0 end
	local use = t:find(USE_WORD, 1, true)
	if use then t = t:sub(use) end
	local best, sum = 0, 0
	for stat, words in pairs(ns.FOOD_STATS) do
		local w = weights[stat]
		if w then
			for _, word in ipairs(words) do
				if t:find(word, 1, true) then
					best, sum = math.max(best, w), sum + w
					break
				end
			end
		end
	end
	local gives = tonumber(t:match("gain (%d+)") or t:match(" by (%d+)") or t:match(" by up to (%d+)")) or 0
	return best * 100 + sum + (best > 0 and math.min(gives, 999) / 1000 or 0)
end

-- Numbers in tooltips ("1050", "1,050").
local NUM = "[%d,%.]+"

-- Healing potions and healthstones: "Restores 1050 to 1750 health", "Instantly restores 1200 life". Food says "over".
Core.isHealPotion = remembered(function(id)
	if not usable(id) or Core.isBuffFood(id) then return false end
	local t = Core.tipText(id)
	if not t then return false end
	return (t:find("restores " .. NUM .. " to " .. NUM .. " health") or t:find("restores " .. NUM .. " to " .. NUM .. " life")
		or t:find("instantly restores " .. NUM .. " health") or t:find("instantly restores " .. NUM .. " life")) ~= nil
end)

-- Mana potions, mana gems and runes: "Restores 1350 to 2250 mana". Water says "over".
Core.isManaPotion = remembered(function(id)
	if not usable(id) or Core.isBuffFood(id) then return false end
	local t = Core.tipText(id)
	if not t then return false end
	return (t:find("restores " .. NUM .. " to " .. NUM .. " mana") or t:find("instantly restores " .. NUM .. " mana")) ~= nil
end)

-- A mage's mana gem: conjured, and it restores mana. Gems go before mana potions in the mana drawer.
function Core.isManaGem(id)
	return Core.isManaPotion(id) and tipHas(id, ITEM_CONJURED, "conjured item")
end

-- An item a spell made ("Conjured Item"): a healthstone, a mana gem, conjured water and food.
function Core.isConjured(id)
	return tipHas(id, ITEM_CONJURED, "conjured item")
end

-- Engineering explosives: "Inflicts 300 to 500 Fire damage ... in a 3 yard radius", or a charge that "explodes".
Core.isExplosive = remembered(function(id)
	if not usable(id) then return false end
	local t = Core.tipText(id)
	if not t then return false end
	if t:find("inflicts " .. NUM .. " to " .. NUM .. " %a* ?damage") and (t:find("radius", 1, true) or t:find("yard", 1, true)) then
		return true
	end
	return t:find("explodes", 1, true) ~= nil
end)

-- Poisons, sharpening stones, weightstones, oils: a Use: that names a weapon.
Core.isWeaponBuff = remembered(function(id)
	return usable(id) and not Core.isScroll(id) and not Core.isBuffFood(id) and tipHas(id, WEAPON, "weapon")
end)

-- A weapon in the off hand: you fight with two (rogues; warriors and hunters too, from level 20), so a poison or a stone
-- goes on either. Not a shield or an off hand item (a book, an orb): nothing goes on those.
function Core.offHandWeapon()
	local id = GetInventoryItemID and GetInventoryItemID("player", 17)
	if secret(id) or not id then return false end
	local _, _, loc = Core.itemInfo(id)
	return loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
end

-- Quest items you click to use in a quest: a quest item (the item class Quest, or "Quest Item" in its text) with a
-- Use:. Not the ones you only hand in, not an item that begins a quest, not a Craftsman's Writ (a crafting order).
-- Not gear.
Core.isQuestItem = remembered(function(id)
	if not Core.itemSpell(id) then return false end
	local _, _, loc = Core.itemInfo(id)
	if isGear(loc) then return false end
	if tipHas(id, ITEM_STARTS_QUEST, "this item begins a quest", "craftsman's writ", "pending crafting order") then
		return false
	end
	if Core.itemClass(id) == 12 then return true end
	return tipHas(id, ITEM_BIND_QUEST, "quest item")
end)

-- Bandages: their Use: spell is First Aid (spell 746 gives the name in the client's language).
Core.isBandage = remembered(function(id)
	if not usable(id) then return false end
	local spell = Core.itemSpell(id)
	local firstAid = Core.spellName(746)
	if not firstAid then guesses = guesses + 1 end
	return (spell ~= nil and spell == firstAid) or tipHas(id, "bandage")
end)

-- Mount items: the Mount item class, one you put on the mount shelf, or a tooltip that speaks of a rideable mount.
local mountItem = remembered(function(id)
	if not Core.itemSpell(id) then return false end
	local _, _, loc = Core.itemInfo(id)
	if isGear(loc) then return false end
	local classID, subID = Core.itemClass(id)
	if classID == 15 and subID == 5 then return true end
	return speaksOfMount(Core.tipText(id))
end)
function Core.isMountItem(id) return db.mountItems[id] and true or mountItem(id) end

-- An item you cannot use yet: a red line on its tooltip (a level, a riding skill, a reputation it requires).
function Core.redRequirement(id)
	local function red(r, g, b)
		return type(r) == "number" and type(g) == "number" and type(b) == "number" and r > 0.9 and g < 0.3 and b < 0.3
	end
	if C_TooltipInfo and C_TooltipInfo.GetItemByID then
		local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
		if ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 0 then
			for _, line in ipairs(data.lines) do
				local c = line.leftColor
				if type(c) == "table" and not secret(c.r) and red(c.r, c.g, c.b) then return true end
			end
			return false
		end
	end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "DocksForeverScanTip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
	pcall(scanTip.SetHyperlink, scanTip, "item:" .. id)
	local found = false
	for i = 1, (scanTip:NumLines() or 0) do
		local fs = _G["DocksForeverScanTipTextLeft" .. i]
		if fs and fs.GetTextColor and red(fs:GetTextColor()) then found = true end
	end
	scanTip:Hide()
	return found
end

-- Your riding: 2 Journeyman (or better), 1 Apprentice, 0 none (ns.RIDING_SPELLS; Classic Era also its riding skill
-- line, 75 / 150). Seen mounted once this session: at least 1 (a riding skill this list does not know).
function Core.ridingLevel()
	local best = 0
	for id, lvl in pairs(ns.RIDING_SPELLS) do
		if lvl > best and Core.spellKnown(id) then best = lvl end
	end
	if best < 2 and GetNumSkillLines and GetSkillLineInfo then
		local okN, n = pcall(GetNumSkillLines)
		for i = 1, (okN and type(n) == "number") and n or 0 do
			local ok, name, header, _, rank = pcall(GetSkillLineInfo, i)
			if ok and not header and type(name) == "string" and type(rank) == "number" then
				local low = name:lower()
				if low:find("riding", 1, true) or low:find("piloting", 1, true) or low:find("horsemanship", 1, true) then
					local lvl = rank >= 150 and 2 or (rank >= 75 and 1 or 0)
					if lvl > best then best = lvl end
				end
			end
		end
	end
	if IsMounted then
		local ok, m = pcall(IsMounted)
		if ok and m == true then Core.sawMounted = true end
	end
	if best == 0 and Core.sawMounted then best = 1 end
	return best
end

-- Where (or when) no mount can be used, whatever your riding: the mount journal calls every one unusable there.
local function noMountHere()
	for _, fn in ipairs({ IsIndoors or false, IsSwimming or false, IsFalling or false, UnitOnTaxi or false,
		UnitIsDeadOrGhost or false, UnitAffectingCombat or false, InCombatLockdown or false }) do
		if fn then
			local ok, yes = pcall(fn, "player")
			if ok and not secret(yes) and yes then return true end
		end
	end
	return false
end

-- A mount your riding lets you ride. An item: the game shows what it needs in red (a level, a riding skill, a
-- reputation), in the client's own language. A spell (the collection): a class mount always; any other needs riding,
-- and the mount journal must not call it unusable (riding skill, faction), where you stand aside: indoors and the like it
-- is what it was when last seen outside, with the riding you have now; never seen: it shows, until you are outside
-- (Core.mountsNow).
local rideable = {} -- [mount ID] = true: usable once, this session
function Core.canRide(e)
	if not e then return false end
	if e.item then return not Core.redRequirement(e.item) end
	for _, s in ipairs(ns.CLASS_MOUNTS) do
		if s == e.spell then return true end
	end
	if Core.ridingLevel() == 0 then return false end
	if C_MountJournal and C_MountJournal.GetMountFromSpell and C_MountJournal.GetMountInfoByID then
		local ok, mid = pcall(C_MountJournal.GetMountFromSpell, e.spell)
		if ok and mid and not secret(mid) then
			local ok2, _, _, _, _, usable = pcall(C_MountJournal.GetMountInfoByID, mid)
			if not ok2 or secret(usable) then usable = nil end
			if usable == false and C_MountJournal.GetMountUsabilityByID then -- (the same, but for being indoors)
				local ok3, outside = pcall(C_MountJournal.GetMountUsabilityByID, mid, false)
				if ok3 and not secret(outside) and outside then usable = true end
			end
			if usable then
				rideable[mid], db.mountNo[mid] = true, nil
			elseif usable == false and not rideable[mid] then
				Core.mountsUnsure = true
				if not noMountHere() then db.mountNo[mid] = Core.ridingLevel() end
				return db.mountNo[mid] ~= Core.ridingLevel()
			end
		end
	end
	return true
end

-- Mounts and companion pets are both collections: a shelf of { item = id } or { spell = id } entries, saved under
-- these keys of the settings.
local COLLECTIONS = {
	mount = { spells = "mountSpells", items = "mountItems", hidden = "hiddenMounts", main = "mainMount",
		order = "mountOrder", show = "showMounts", added = { "Binek rafına eklendi: ", "Added to the mount shelf: " },
		removed = { "Binek çekmeceden çıkarıldı (geri getirmek: rafa tekrar sürükle ya da /docks unhide)",
			"Mount taken out of the drawer (undo: drag it onto the shelf again, or /docks unhide)" } },
	companion = { spells = "companionSpells", items = "companionItems", hidden = "hiddenCompanions",
		main = "mainCompanion", order = "companionOrder", show = "showCompanions",
		added = { "Süs peti rafına eklendi: ", "Added to the companion pet shelf: " },
		removed = { "Süs peti çekmeceden çıkarıldı (geri getirmek: rafa tekrar sürükle ya da /docks unhide)",
			"Companion pet taken out of the drawer (undo: drag it onto the shelf again, or /docks unhide)" } },
}

-- The spells this character dragged onto a collection's shelf (saved per character: another one may not know them).
function Core.mySpells(kind)
	local list = db[COLLECTIONS[kind].spells]
	local key = Core.charKey()
	if type(list[key]) ~= "table" then list[key] = {} end
	return list[key]
end
function Core.myMountSpells() return Core.mySpells("mount") end

-- Mount spells: class mounts, the ones you put on the shelf, the mount journal, or a tooltip about a mount.
function Core.isMountSpell(id)
	if not id then return false end
	for _, s in ipairs(ns.CLASS_MOUNTS) do if s == id then return true end end
	for _, s in ipairs(Core.myMountSpells()) do if s == id then return true end end
	if C_MountJournal and C_MountJournal.GetMountFromSpell then
		local ok, mid = pcall(C_MountJournal.GetMountFromSpell, id)
		if ok and mid and not secret(mid) then return true end
	end
	return speaksOfMount(Core.spellText(id))
end

-- "Right Click to summon and dismiss your cat": a companion pet (a mount says "rideable").
local function speaksOfCompanion(t)
	return type(t) == "string" and not speaksOfMount(t)
		and (t:find("summon and dismiss", 1, true) ~= nil or t:find("summons and dismisses", 1, true) ~= nil)
end

-- Companion pet items: the Companion Pets item class, one you put on the shelf, or a tooltip that summons a pet.
local companionItem = remembered(function(id)
	if not Core.itemSpell(id) then return false end
	local _, _, loc = Core.itemInfo(id)
	if isGear(loc) then return false end
	local classID, subID = Core.itemClass(id)
	if classID == 15 and subID == 2 then return true end
	return speaksOfCompanion(Core.tipText(id))
end)
function Core.isCompanionItem(id)
	if db.companionItems[id] then return true end
	return companionItem(id) and not Core.isMountItem(id)
end

-- The companion pets of the game's own list (clients with one).
local function companionJournal()
	local out = {}
	if not (GetNumCompanions and GetCompanionInfo) then return out end
	local ok, n = pcall(GetNumCompanions, "CRITTER")
	for i = 1, (ok and type(n) == "number" and not secret(n)) and n or 0 do
		local ok2, _, _, sid = pcall(GetCompanionInfo, "CRITTER", i)
		if ok2 and type(sid) == "number" and not secret(sid) then out[#out + 1] = sid end
	end
	return out
end

-- Companion pet spells: the ones you put on the shelf, the game's list, or a tooltip that summons a pet.
function Core.isCompanionSpell(id)
	if not id then return false end
	for _, s in ipairs(Core.mySpells("companion")) do if s == id then return true end end
	for _, s in ipairs(companionJournal()) do if s == id then return true end end
	return speaksOfCompanion(Core.spellText(id))
end

function Core.playerClass()
	if not UnitClass then return nil end
	local _, class = UnitClass("player")
	return class
end

-- Water is for every class with mana (all but warriors and rogues).
function Core.usesMana()
	local class = Core.playerClass()
	return class ~= "WARRIOR" and class ~= "ROGUE"
end

function Core.isHunter() return Core.playerClass() == "HUNTER" end

-- The item's Use: spell is the game's Drink (water) or Food (in the client's language).
-- Water: its Use: is Drink (and it is not a buff food).
Core.isWater = remembered(function(id)
	return usable(id) and spellIs(id, ns.DRINK_SPELL, "Drink") and not Core.isBuffFood(id)
end)

-- Food a mage conjured: plain food (no buff) whose tooltip says "Conjured Item". It goes with the water.
function Core.isConjuredFood(id)
	return usable(id) and spellIs(id, ns.FOOD_SPELL, "Food") and not Core.isBuffFood(id)
		and tipHas(id, ITEM_CONJURED, "conjured item")
end

-- The highest rank (the best gem) of a conjure spell you know, from a list lowest first; nil if none.
function Core.bestConjure(list)
	for i = #list, 1, -1 do
		if Core.spellKnown(list[i]) then return list[i] end
	end
end

-- The professions you know (ns.PROFESSIONS order): { spell = its highest rank you know, prof = its first rank (the
-- key its place is saved by, the same whatever rank you reach) }.
function Core.professions()
	local out = {}
	for _, ranks in ipairs(ns.PROFESSIONS) do
		local id = Core.bestConjure(ranks) -- (the highest rank known, as for a mage's conjures)
		if id then out[#out + 1] = { spell = id, prof = ranks[1] } end
	end
	return out
end

-- Pet food: plain food (its Use: is Food; buff food stays in the food drawer).
Core.isPetFood = remembered(function(id)
	return usable(id) and spellIs(id, ns.FOOD_SPELL, "Food") and not Core.isBuffFood(id)
end)

-- The required level of an item (better water needs a higher level).
function Core.itemMinLevel(id)
	if not getItemInfo then return 0 end
	local ok, _, _, _, _, minLevel = pcall(getItemInfo, id)
	return ok and type(minLevel) == "number" and minLevel or 0
end

-- An item of a higher level than yours, or a bandage or an explosive that asks for more First Aid or Engineering than you
-- have: the game refuses it.
function Core.tooHigh(id)
	if (Core.isBandage(id) or Core.isExplosive(id)) and Core.redRequirement(id) then return true end
	local level = UnitLevel and UnitLevel("player")
	if secret(level) or type(level) ~= "number" or level <= 0 then return false end
	return Core.itemMinLevel(id) > level
end

-- Is an item of a list in the bags (or worn: a Firestone, a Spellstone in the off hand)?
function Core.haveAny(list)
	for _, id in ipairs(list or {}) do
		if Core.count(id) > 0 then return true end
		local worn = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
		if worn then
			local ok, on = pcall(worn, id)
			if ok and on == true then return true end
		end
	end
	return false
end

-- An item of your class's own (ns.CLASS_ITEMS): "use" or "reagent"; nil for any other.
function Core.classItemKind(id)
	local c = ns.CLASS_ITEMS[Core.playerClass() or ""]
	if not c then return nil end
	for _, x in ipairs(c.use or {}) do if x == id then return "use" end end
	for _, x in ipairs(c.reagents or {}) do if x == id then return "reagent" end end
	return nil
end

-- The class drawer: your class's items in the bags that you use, the create spells (their highest rank you know) of
-- what is not in the bags, and the reagents in the bags; and the reagent whose count the slot shows, when you have it.
function Core.classItems()
	local c = ns.CLASS_ITEMS[Core.playerClass() or ""]
	local use, make, reagents = {}, {}, {}
	if not c then return use, make, reagents, nil end
	for _, id in ipairs(c.use or {}) do
		if Core.count(id) > 0 then use[#use + 1] = id end
	end
	for _, m in ipairs(c.make or {}) do
		local spell = Core.bestConjure(m.spells)
		if spell and not Core.haveAny(m.items) then make[#make + 1] = spell end
	end
	for _, id in ipairs(c.reagents or {}) do
		if Core.count(id) > 0 then reagents[#reagents + 1] = id end
	end
	return use, make, reagents, (c.count and Core.count(c.count) > 0) and c.count or nil
end

-- The create spell (the highest rank you know) of a class item: Ctrl + click on it makes a new one. Healthstones too.
function Core.makerOf(id)
	local c = ns.CLASS_ITEMS[Core.playerClass() or ""]
	local lists = { ns.HEALTHSTONE }
	for _, m in ipairs(c and c.make or {}) do lists[#lists + 1] = m end
	for _, m in ipairs(lists) do
		for _, x in ipairs(m.items) do
			if x == id then return Core.bestConjure(m.spells) end
		end
	end
	return nil
end

-- In a drawer (so not among the frequent items and not offered in the add menu).
function Core.inDrawer(id)
	return (db.showQuest and Core.isQuestItem(id)) or (db.showFood and Core.isBuffFood(id)) or (db.showWeapon and Core.isWeaponBuff(id))
		or (db.showBandage and (Core.isBandage(id) or ns.CURE_OF[id])) or (db.showMounts and Core.isMountItem(id))
		or (db.showCompanions and Core.isCompanionItem(id))
		or (db.showHeal and Core.isHealPotion(id)) or (db.showMana and Core.usesMana() and Core.isManaPotion(id))
		or (db.showBombs and Core.isExplosive(id))
		or (db.showWater and Core.usesMana() and (Core.isWater(id) or Core.isConjuredFood(id)))
		or (db.showPetFood and Core.isHunter() and Core.isPetFood(id))
		or (db.showClass and Core.classItemKind(id) ~= nil) or false
end

-- Can this item be on a dock? One with a Use:, a trinket, your class's own (a reagent), a mount or a pet you dragged in.
-- (One the game has not loaded is asked again when it has.)
function Core.matters(id)
	if Core.itemSpell(id) or Core.classItemKind(id) or db.mountItems[id] or db.companionItems[id] then return true end
	local name, _, loc = Core.itemInfo(id)
	if not name then late(id) end
	return loc == "INVTYPE_TRINKET"
end

local function bagList(test, max)
	local out = {}
	for _, id in ipairs(ns.bagOrder) do
		if test(id) then out[#out + 1] = id end
	end
	sortByUse(out)
	while #out > max do table.remove(out) end
	return out
end

-- The food drawer: every buff food in the bags, most used first.
function Core.foods() return bagList(Core.isBuffFood, ns.MAX_DRAWER) end

-- The bandage drawer: bandages, and what First Aid makes against a poison, a bleeding and a disease.
function Core.bandages()
	return bagList(function(id) return Core.isBandage(id) or ns.CURE_OF[id] ~= nil end, ns.MAX_BANDAGES)
end

-- The best one in your bags for a kind (ns.CURE_KINDS) that you can use (your level, your First Aid); nil: none.
function Core.cureFor(kind)
	for _, id in ipairs(ns.CURES[kind]) do
		if ns.bag[id] and Core.count(id) > 0 and not Core.tooHigh(id) and not Core.redRequirement(id) then return id end
	end
end

-- The quest item bar: the quest items you use, most used first.
function Core.questItems() return bagList(Core.isQuestItem, ns.MAX_DRAWER) end

local function questLogIndexById(id)
	if not id or id <= 0 then return nil end
	local QL = C_QuestLog
	if QL and QL.GetLogIndexForQuestID then
		local okIdx, idx = pcall(QL.GetLogIndexForQuestID, id)
		if okIdx and not secret(idx) and type(idx) == "number" and idx > 0 then return idx end
		return nil
	end
	local numEntries = _G.GetNumQuestLogEntries
	if type(numEntries) == "function" and GetQuestLogTitle then
		local okN, n = pcall(numEntries)
		if okN and not secret(n) and type(n) == "number" then
			for i = 1, n do
				local okT, _, _, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
				if okT and not isHeader and qid == id then return i end
			end
		end
	end
	return nil
end

local function questieFocusedQuestId()
	local q = _G.Questie
	if type(q) == "table" and type(q.db) == "table" and type(q.db.char) == "table" then
		local tf = q.db.char.TrackerFocus
		if not secret(tf) and type(tf) == "number" and tf > 0 then return tf end
	end
	return nil
end

-- The quest you picked: on WoW Forever the focused one (the game's arrow points to it: C_SuperTrack, or Questie
-- Tracker focus); on Classic Era, Questie Tracker focus else the one selected in the quest log.
function Core.pickedQuest()
	local ST = C_SuperTrack
	local hasSuperTrack = ST and ST.GetSuperTrackedQuestID
	if hasSuperTrack then
		local ok, id = pcall(ST.GetSuperTrackedQuestID)
		if ok and not secret(id) and type(id) == "number" and id > 0 then
			local idx = questLogIndexById(id)
			if idx then return idx, id end
		end
	end
	local qf = questieFocusedQuestId()
	if qf then
		local idx = questLogIndexById(qf)
		if idx then return idx, qf end
	end
	if hasSuperTrack then return end
	local idx = GetQuestLogSelection and GetQuestLogSelection()
	if secret(idx) or type(idx) ~= "number" or idx <= 0 or not GetQuestLogTitle then return end
	local _, _, _, isHeader, _, _, _, id = GetQuestLogTitle(idx)
	if isHeader then return end
	return idx, id
end

-- What the quest log says about quest idx (id), in lower case: its title and objectives.
local function questLines(idx, id)
	local parts = {}
	local function add(v) if type(v) == "string" and not secret(v) then parts[#parts + 1] = v end end
	local QL = C_QuestLog
	if GetQuestLogTitle then pcall(function() add((GetQuestLogTitle(idx))) end) end
	if id and QL and QL.GetTitleForQuestID then pcall(function() add(QL.GetTitleForQuestID(id)) end) end
	if id and QL and QL.GetQuestObjectives then
		pcall(function()
			for _, o in ipairs(QL.GetQuestObjectives(id) or {}) do add(type(o) == "table" and o.text) end
		end)
	elseif GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
		pcall(function()
			for i = 1, GetNumQuestLeaderBoards(idx) or 0 do add((GetQuestLogLeaderBoard(i, idx))) end
		end)
	end
	return table.concat(parts, "\n"):lower()
end

-- Its text, in lower case ("" when it cannot be read now). The game may give the text of the quest selected in its log
-- whatever idx says: this one is selected for the moment of reading, but not in combat or with the map open. A quest's
-- text does not change, so it is read once.
Core.questTexts = {} -- [quest ID] = its text
local readingQuest = false -- our own selecting, not yours
local function questText(idx, id)
	if id and Core.questTexts[id] then return Core.questTexts[id] end
	if not GetQuestLogQuestText then return "" end
	local QL = C_QuestLog
	local get, set, key
	if id and QL and QL.SetSelectedQuest and QL.GetSelectedQuest then
		get, set, key = QL.GetSelectedQuest, QL.SetSelectedQuest, id
	elseif GetQuestLogSelection and SelectQuestLogEntry then
		get, set, key = GetQuestLogSelection, SelectQuestLogEntry, idx
	end
	local parts = {}
	local function read()
		local text, objectives = GetQuestLogQuestText(idx)
		for _, v in ipairs({ text or "", objectives or "" }) do
			if type(v) == "string" and not secret(v) then parts[#parts + 1] = v end
		end
	end
	pcall(function()
		local wm = _G.WorldMapFrame
		local mapOpen = wm and wm.IsShown and wm:IsShown()
		local prev = get and get()
		if not get or prev == key then
			read()
		elseif not InCombatLockdown() and not mapOpen then
			readingQuest = true
			set(key)
			read()
			set(prev or 0) -- (0: none was selected)
		else
			Core.textWaits = true -- read when the fight is over or the map closes (Core.textsNow)
		end
	end)
	readingQuest = false
	local text = table.concat(parts, "\n"):lower()
	if id and text:find("%S") then Core.questTexts[id] = text end
	return text
end

-- Usable (clickable Use:) item linked to a quest in Questie's database (never passive turn-in drops, gear, or quest starters).
local function isUsableQuestDbItem(item)
	if type(item) ~= "number" or item <= 0 or Core.count(item) <= 0 then return false end
	if not Core.itemSpell(item) then return false end
	local _, _, loc = Core.itemInfo(item)
	if isGear(loc) then return false end
	if tipHas(item, ITEM_STARTS_QUEST, "this item begins a quest", "craftsman's writ", "pending crafting order") then
		return false
	end
	return true
end

-- Optional runtime interop with Questie DB (finds Classic/Vanilla quest items like Horn of Hatetalon that
-- Blizzard's GetQuestLogSpecialItemInfo does not populate and whose name may not appear in objective lines).
-- wanted: which items to look at.
local function addQuestieDbQuestItems(id, add, wanted)
	if not id or id <= 0 then return end
	local loader = _G.QuestieLoader
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return end
	local okDB, QDB = pcall(loader.ImportModule, loader, "QuestieDB")
	if not okDB or type(QDB) ~= "table" or type(QDB.QueryQuestSingle) ~= "function" then return end

	local function tryItem(iid)
		if wanted(iid) then add(iid) end
	end

	local okS, srcId = pcall(QDB.QueryQuestSingle, id, "sourceItemId")
	if okS and type(srcId) == "number" then tryItem(srcId) end

	local okR, reqItems = pcall(QDB.QueryQuestSingle, id, "requiredSourceItems")
	if okR and type(reqItems) == "table" then
		for _, iid in pairs(reqItems) do tryItem(iid) end
	end

	local okO, objs = pcall(QDB.QueryQuestSingle, id, "objectives")
	if okO and type(objs) == "table" and type(objs[3]) == "table" then
		for _, entry in ipairs(objs[3]) do
			if type(entry) == "table" and type(entry[1]) == "number" then tryItem(entry[1]) end
		end
	end
end

-- The item the game gives quest idx (the button by it in the game's quest tracker), or nil.
local function specialItem(idx)
	if not GetQuestLogSpecialItemInfo then return nil end
	local ok, link = pcall(GetQuestLogSpecialItemInfo, idx)
	if ok and not secret(link) and type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
end

-- An item's name in lower case, to look for in a quest's words; nil while the game has not loaded it.
local function nameInWords(item)
	local name = Core.itemInfo(item)
	if secret(name) or type(name) ~= "string" or name == "" then return nil end
	return name:lower()
end

-- The quest bar holds the items of the quest you picked (Core.pickedQuest): the one the game gives it (the button by
-- it in the game's quest tracker: GetQuestLogSpecialItemInfo), optional Questie DB usable items (sourceItemId /
-- requiredSourceItems), then the quest items in your bags whose name the quest's text gives. None picked: hides.
function Core.pickedQuestItems()
	local idx, id = Core.pickedQuest()
	if not idx then return {} end
	local out, seen = {}, {}
	local function add(item)
		if item and not seen[item] and Core.count(item) > 0 then
			seen[item] = true
			out[#out + 1] = item
		end
	end
	add(specialItem(idx))
	addQuestieDbQuestItems(id, add, isUsableQuestDbItem)
	local words = questLines(idx, id) .. "\n" .. questText(idx, id)
	for _, item in ipairs(Core.questItems()) do
		local name = nameInWords(item)
		if name and words:find(name, 1, true) then add(item) end
	end
	return out
end

-- Another quest picked (or its items changed): the quest bar is laid out again, once, when what it holds changes
-- (Core.questLaid: what the last layout put on it). Nothing to do while the bar is off.
local pickedKey, pickQueued
function Core.questLaid(list) pickedKey = table.concat(list, ",") end
function Core.questPicked()
	if pickQueued or readingQuest or not (db and db.showQuest) then return end
	pickQueued = true
	C_Timer.After(0.1, function()
		pickQueued = false
		if not db.showQuest then return end
		Core.textWaits = nil
		local key = table.concat(Core.pickedQuestItems(), ",")
		if key == pickedKey then return end
		pickedKey = key
		ns.Dock.relayout()
	end)
end

-- A fight ended or the map closed: a quest text that could not be read then.
function Core.textsNow()
	if Core.textWaits then Core.questPicked() end
end

-- The quests in your log: { idx =, id = } each.
local function questLog()
	local out = {}
	local QL = C_QuestLog
	local count = (QL and QL.GetNumQuestLogEntries) or GetNumQuestLogEntries
	local okN, n = pcall(count or function() return 0 end)
	for i = 1, (okN and not secret(n) and type(n) == "number") and n or 0 do
		local id
		if QL and QL.GetInfo then
			local ok, q = pcall(QL.GetInfo, i)
			if ok and type(q) == "table" and not q.isHeader and not q.isHidden then id = q.questID end
		elseif GetQuestLogTitle then
			local ok, _, _, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
			if ok and not isHeader then id = qid end
		end
		if not secret(id) and type(id) == "number" and id > 0 then out[#out + 1] = { idx = i, id = id } end
	end
	return out
end

-- The quest in your log a quest item is used for ({ idx =, id = }), or nil: the picked one when it has to do with it;
-- else the first one the game or Questie ties it to, or whose title or objectives name it, or whose text does.
local function questOf(item)
	local name = nameInWords(item)
	local tests = {
		function(q)
			local found = specialItem(q.idx) == item
			addQuestieDbQuestItems(q.id, function() found = true end, function(x) return x == item end)
			return found
		end,
		function(q) return name and questLines(q.idx, q.id):find(name, 1, true) end,
		function(q) return name and questText(q.idx, q.id):find(name, 1, true) end,
	}
	local quests = questLog()
	local _, picked = Core.pickedQuest()
	for _, q in ipairs(quests) do
		for _, test in ipairs(tests) do
			if q.id == picked and test(q) then return q end
		end
	end
	for _, test in ipairs(tests) do
		for _, q in ipairs(quests) do
			if test(q) then return q end
		end
	end
end

-- Makes quest q the picked one: the game's focus (WoW Forever), or the one selected in the quest log (Classic Era).
-- Questie's own focus moves along when it is on another quest (one it cannot focus: it lets go of the old one).
local function pickQuest(q)
	local loader = _G.QuestieLoader
	if questieFocusedQuestId() and type(loader) == "table" then
		pcall(function()
			local TU, tracker = loader:ImportModule("TrackerUtils"), loader:ImportModule("QuestieTracker")
			if not TU:FocusQuest(q.id) then
				TU:UnFocus()
				pcall(function() loader:ImportModule("MapIconVisibility").ToggleQuestNotes(true) end) -- (the others on the map again)
			end
			tracker:Update()
		end)
	end
	local ST = C_SuperTrack
	if ST and ST.SetSuperTrackedQuestID then
		pcall(ST.SetSuperTrackedQuestID, q.id)
	elseif SelectQuestLogEntry then
		pcall(SelectQuestLogEntry, q.idx)
	end
	Core.questPicked()
end

-- You used a quest item (in the bags, on an action bar, anywhere): its quest is picked, so the quest bar shows the
-- item. In combat it waits for the end of it, as the bar does (called again then, with no item).
local usedInCombat
function Core.questItemUsed(item)
	item = item or usedInCombat
	if not (item and db.showQuest and Core.isQuestItem(item)) then return end -- (not food a quest speaks of)
	usedInCombat = InCombatLockdown() and item or nil
	if usedInCombat then return end
	local _, picked = Core.pickedQuest()
	local q = questOf(item)
	if not q or q.id == picked then return end
	log("quest item " .. item .. ": quest " .. q.id .. " picked")
	pickQuest(q)
end

-- Items that pass test, the highest required level first (the best one; those you cannot use yet last), then bag order.
local function bestFirst(test)
	local out = {}
	for _, id in ipairs(ns.bagOrder) do
		if test(id) then out[#out + 1] = id end
	end
	local pos, lvl = {}, {}
	for i, id in ipairs(out) do pos[id], lvl[id] = i, Core.tooHigh(id) and -1 or Core.itemMinLevel(id) end
	table.sort(out, function(a, b)
		if lvl[a] ~= lvl[b] then return lvl[a] > lvl[b] end
		return pos[a] < pos[b]
	end)
	while #out > ns.MAX_DRAWER do table.remove(out) end
	return out
end
-- The water drawer: water (the best first), then the food a mage conjured (the best first): both in one drawer.
function Core.waters()
	local out = bestFirst(Core.isWater)
	for _, id in ipairs(bestFirst(Core.isConjuredFood)) do
		if #out < ns.MAX_DRAWER then out[#out + 1] = id end
	end
	return out
end
function Core.healPotions() return bestFirst(Core.isHealPotion) end
function Core.manaPotions() return bestFirst(Core.isManaPotion) end

-- How good a new one is for its drawer's order (higher first; Dock's fixedOrder). A healing or mana potion: what it gives
-- back, the middle of "1050 to 1750" (a Whipper Root Tuber needs the level of a Major Healing Potion and heals less than
-- it). 0 while its text is not here.
function Core.restored(id)
	local t = Core.tipText(id) or ""
	local function num(s) return s and tonumber((s:gsub("[,%.]", ""))) end
	local low, high = t:match("restores (" .. NUM .. ") to (" .. NUM .. ") ")
	low = num(low or t:match("instantly restores (" .. NUM .. ") "))
	return low and (low + (num(high) or low)) / 2 or 0
end
-- The water drawer: every water before the conjured food, each by its required level.
function Core.waterRank(id)
	return Core.itemMinLevel(id) + (Core.isConjuredFood(id) and 0 or 1000)
end
-- The bandage drawer: a bandage by what it heals, the biggest number of its Use: line ("Heals 378 damage over 7 sec.", so in
-- every language); every one before the Anti-Venoms. nil while its text is not here: it is a bandage by its spell already.
function Core.bandageRank(id)
	if ns.CURE_OF[id] then return 0 end
	local t, heals = Core.tipText(id) or "", 0
	local use = t:find(USE_WORD, 1, true)
	for n in (use and t:match("[^\n]*", use) or ""):gmatch("%d[%d,%.]*") do
		heals = math.max(heals, tonumber((n:gsub("[,%.]", ""))) or 0)
	end
	if heals == 0 and not tipCache[id] then return nil end
	return 1 + heals
end
-- An explosive: by its damage, the middle of "300 to 500". One that hurts you too (a Goblin Sapper Charge) after them all:
-- it does not come onto the dock by itself.
function Core.explosiveRank(id)
	local t = Core.tipText(id) or ""
	if t:find("damage to you", 1, true) then return 0 end
	local low, high = t:match("(" .. NUM .. ") to (" .. NUM .. ") %a* ?damage")
	low, high = tonumber(((low or ""):gsub("[,%.]", ""))), tonumber(((high or ""):gsub("[,%.]", "")))
	return 1 + ((low or 0) + (high or 0)) / 2
end
-- A poison, an oil or a stone: by its level, then its rank, among those of its kind.
function Core.weaponRank(id)
	local name = Core.itemInfo(id)
	local _, rank = Parser.rankFamily(name)
	return Core.itemMinLevel(id) * 100 + (rank or 0), Parser.weaponKind(name)
end
-- An item of your class: a stone by its place among the ranks its create spell makes; any other is a kind of its own.
function Core.classRank(id)
	for _, m in ipairs((ns.CLASS_ITEMS[Core.playerClass() or ""] or {}).make or {}) do
		for rank, x in ipairs(m.items) do
			if x == id then return rank, m end
		end
	end
	return 0, id
end
-- [drawer] = how good an item is there: higher first; nil: not known yet. A second value: its kind, it is compared with
-- the ones of that kind only (an Instant Poison is no better than a Crippling one). Dock's fixedOrder.
Core.RANKS = { food = Core.foodRank, heal = Core.restored, mana = Core.restored, water = Core.waterRank, bandage = Core.bandageRank,
	bomb = Core.explosiveRank, petfood = Core.itemMinLevel, weapon = Core.weaponRank, class = Core.classRank }
function Core.explosives() return bestFirst(Core.isExplosive) end

-- The pet's family ("Wolf", "Cat"...): what a pet eats depends on it.
function Core.petFamily()
	local f = UnitCreatureFamily and UnitCreatureFamily("pet")
	if secret(f) or type(f) ~= "string" or f == "" then return "pet" end
	return f
end

-- The pet food drawer: plain food your pet has not refused, the one it ate last first, then most used.
function Core.petFoods()
	local refused = db.petRefused[Core.petFamily()] or {}
	local out = {}
	local level = UnitLevel and UnitLevel("pet")
	if secret(level) or type(level) ~= "number" then level = nil end
	for _, id in ipairs(ns.bagOrder) do
		local no = refused[id] -- (a number: too low a food for a pet of that level; a younger one may eat it)
		if type(no) == "number" then no = not level or level >= no end
		if Core.isPetFood(id) and not no then out[#out + 1] = id end
	end
	sortByUse(out)
	for i, id in ipairs(out) do
		if id == db.lastPetFood and i > 1 then
			table.remove(out, i)
			table.insert(out, 1, id)
			break
		end
	end
	while #out > ns.MAX_DRAWER do table.remove(out) end
	return out
end

-- Feeding: a pet food button notes the food; the game then says the pet ate it (Feed Pet succeeded) or refused it.
local feeding
function Core.noteFeed(id)
	if id then feeding = { id = id, at = GetTime() } end
end
local function feedingItem()
	if feeding and GetTime() - feeding.at < 4 then return feeding.id end
end

function Core.fedPet()
	local id = feedingItem()
	feeding = nil
	if not id then return end
	db.lastPetFood = id
	db.uses[id] = (db.uses[id] or 0) + 1
	log("fed pet " .. id)
end

local function onUiError(a, b)
	local msg = a
	if type(a) ~= "string" then msg = b end
	if secret(msg) or type(msg) ~= "string" then return end
	local id = feedingItem()
	if not id then return end
	if msg ~= SPELL_FAILED_WRONG_PET_FOOD and msg ~= SPELL_FAILED_FOOD_LOWLEVEL then return end
	feeding = nil
	local fam = Core.petFamily()
	db.petRefused[fam] = db.petRefused[fam] or {}
	local level = msg == SPELL_FAILED_FOOD_LOWLEVEL and UnitLevel and UnitLevel("pet")
	db.petRefused[fam][id] = not secret(level) and type(level) == "number" and level > 0 and level or true
	if db.lastPetFood == id then db.lastPetFood = nil end
	log("pet refused " .. id .. " (" .. fam .. ")")
	Print(L("Petin bunu yemiyor, çekmeceden çıkardım: ", "Your pet will not eat this; taken out of the drawer: ")
		.. (Core.itemInfo(id) or id) .. L(" (geri getirmek: /docks unhide)", " (undo: /docks unhide)"))
	ns.Dock.relayout()
end

-- The weapon drawer: one per kind, the highest rank (Instant Poison VI, not V), most used first.
function Core.weaponBuffs()
	local items = {}
	for _, id in ipairs(ns.bagOrder) do
		if Core.isWeaponBuff(id) then
			items[#items + 1] = { id = id, name = Core.itemInfo(id), count = ns.bag[id].count }
		end
	end
	local out = {}
	for _, e in ipairs(Parser.bestByFamily(items, Parser.rankFamily)) do out[#out + 1] = e.id end
	sortByUse(out)
	while #out > ns.MAX_DRAWER do table.remove(out) end
	return out
end

-- A collection's entries: the spells you dragged in, items in the bags, and the game's own list where the client has
-- one (mounts: class mounts, the mount journal with favourites first; pets: the companion list). The order you set
-- (Shift + drag) first; at most ns.MAX_DRAWER, without the ones you took out.
function Core.mountKey(e)
	if not e then return nil end
	return e.item and ("i" .. e.item) or ("s" .. tostring(e.spell))
end

local function mountJournal(all)
	if not (C_MountJournal and C_MountJournal.GetMountIDs) then return end
	local ok, ids = pcall(C_MountJournal.GetMountIDs)
	if not (ok and type(ids) == "table") then return end
	local favs, rest = {}, {}
	for _, mid in ipairs(ids) do
		local ok2, _, sid, _, _, _, _, fav, _, _, hide, collected = pcall(C_MountJournal.GetMountInfoByID, mid)
		if ok2 and collected and not hide and sid then
			local list = fav and favs or rest
			list[#list + 1] = { spell = sid }
		end
	end
	for _, e in ipairs(favs) do all[#all + 1] = e end
	for _, e in ipairs(rest) do all[#all + 1] = e end
end

function Core.collection(kind)
	local C = COLLECTIONS[kind]
	local all = {}
	for _, sid in ipairs(Core.mySpells(kind)) do
		if Core.spellName(sid) then all[#all + 1] = { spell = sid } end
	end
	local isItem = kind == "mount" and Core.isMountItem or Core.isCompanionItem
	for _, id in ipairs(ns.bagOrder) do
		if isItem(id) then all[#all + 1] = { item = id } end
	end
	if kind == "mount" then
		for _, sid in ipairs(ns.CLASS_MOUNTS) do
			if Core.spellKnown(sid) then all[#all + 1] = { spell = sid } end
		end
		mountJournal(all)
	else
		for _, sid in ipairs(companionJournal()) do all[#all + 1] = { spell = sid } end
	end
	local out, seen, hidden = {}, {}, db[C.hidden]
	if kind == "mount" then Core.unridable = 0 end
	for _, e in ipairs(all) do
		local k = Core.mountKey(e)
		if not seen[k] and not hidden[k] then
			seen[k] = true
			if kind ~= "mount" or Core.canRide(e) then -- (mounts: only the ones your riding lets you ride)
				out[#out + 1] = e
			else
				Core.unridable = Core.unridable + 1
			end
		end
	end
	local rank, pos = {}, {}
	for i, k in ipairs(db[C.order]) do rank[k] = rank[k] or i end
	for i, e in ipairs(out) do pos[e] = i end
	table.sort(out, function(a, b)
		local ra, rb = rank[Core.mountKey(a)] or (1000 + pos[a]), rank[Core.mountKey(b)] or (1000 + pos[b])
		return ra < rb
	end)
	while #out > ns.MAX_DRAWER do table.remove(out) end
	return out
end
function Core.mounts() return Core.collection("mount") end

-- The place changed (you went outside, landed, left the water): are the mounts you can ride still the ones the shelf
-- was laid out with (Core.mountsLaid)? Looked at a second later, and only while the game refuses one of them.
local laidMounts, mountsQueued
local function mountsKey(list)
	local keys = {}
	for i, e in ipairs(list) do keys[i] = tostring(Core.mountKey(e)) end
	return table.concat(keys, ",")
end
function Core.mountsLaid(list) laidMounts = mountsKey(list) end
function Core.mountsNow()
	if mountsQueued or not Core.mountsUnsure or not db.showMounts then return end
	mountsQueued = true
	C_Timer.After(1, function()
		mountsQueued = false
		if noMountHere() or not db.showMounts then return end
		Core.mountsUnsure = nil
		if mountsKey(Core.mounts()) ~= laidMounts then Core.queueScan() end
	end)
end

-- Something you dragged onto a collection's shelf (a spell from the spellbook or an item from the bags); a mount or
-- pet you took out comes back. main: it becomes the one on the dock.
function Core.addToCollection(kind, e, main)
	if not (e and (e.item or e.spell)) then return end
	local C = COLLECTIONS[kind]
	local k = Core.mountKey(e)
	db[C.hidden][k] = nil
	local name
	if e.spell then
		local have = false
		local mine = Core.mySpells(kind)
		for _, s in ipairs(mine) do if s == e.spell then have = true end end
		if not have then mine[#mine + 1] = e.spell end
		name = Core.spellName(e.spell)
	else
		db[C.items][e.item] = true
		name = Core.itemInfo(e.item)
	end
	db[C.show] = true
	if main then db[C.main] = k end
	log(kind .. " add " .. k)
	Print(L(C.added[1], C.added[2]) .. (name or k))
end
function Core.addMount(e, main) Core.addToCollection("mount", e, main) end

-- Shift + right click: out of the drawer (until you drag it in again, or /docks unhide).
function Core.hideInCollection(kind, e)
	local C = COLLECTIONS[kind]
	local k = Core.mountKey(e)
	if not k then return end
	db[C.hidden][k] = true
	if db[C.main] == k then db[C.main] = nil end
	Print(L(C.removed[1], C.removed[2]))
end

-- Right click in the drawer: the one on the dock.
function Core.setCollectionMain(kind, e) db[COLLECTIONS[kind].main] = Core.mountKey(e) end

-- Shift + drag: the order of the entries (keys); the first is the one on the dock.
function Core.setCollectionOrder(kind, keys)
	local C = COLLECTIONS[kind]
	db[C.order] = keys
	db[C.main] = keys[1]
end

-- The one on the dock: the one you chose, else the first.
function Core.collectionMain(kind, list)
	local want = db[COLLECTIONS[kind].main]
	for _, e in ipairs(list) do
		if Core.mountKey(e) == want then return e end
	end
	return list[1]
end
function Core.mainMount(list) return Core.collectionMain("mount", list) end

-- The attack drawer: melee Attack and your ranged attack, in that order unless the ranged one comes first (you put it
-- there with Shift + drag; by default for hunters and wand users).
function Core.rangedAttack()
	if Core.spellKnown(ns.AUTO_SHOT) then return ns.AUTO_SHOT end
	local id = GetInventoryItemID and GetInventoryItemID("player", 18)
	if id then
		local classID, subID = Core.itemClass(id)
		local sid = classID == 2 and ns.RANGED_BY_WEAPON[subID]
		if sid and Core.spellKnown(sid) then return sid end
	end
	for _, sid in ipairs(ns.RANGED_SPELLS) do
		if Core.spellKnown(sid) then return sid end
	end
end

function Core.attacks()
	local melee = Core.spellName(ns.ATTACK) and ns.ATTACK or nil
	local ranged = Core.rangedAttack()
	local rangedFirst = db.rangedFirst
	if rangedFirst == nil then rangedFirst = ranged == ns.AUTO_SHOT or ranged == 5019 end
	local out = {}
	if rangedFirst and ranged then out[#out + 1] = ranged end
	if melee then out[#out + 1] = melee end
	if not rangedFirst and ranged then out[#out + 1] = ranged end
	return out
end

function Core.isAttack(id)
	if id == ns.ATTACK or id == ns.AUTO_SHOT then return true end
	for _, s in ipairs(ns.RANGED_SPELLS) do if s == id then return true end end
	return false
end

-- The spell drawers: "guard" (shields, armors, wards, buffs, heals) and "strike" (spells that do damage). The spells
-- this character dragged in, in the order you set (the first is on the dock).
local function charKey()
	return Core.myKey or (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end
Core.charKey = charKey

function Core.spellDrawer(kind)
	local key = charKey()
	if type(db.spellDrawers[key]) ~= "table" then db.spellDrawers[key] = {} end
	local t = db.spellDrawers[key]
	if type(t[kind]) ~= "table" then t[kind] = {} end
	return t[kind]
end

function Core.setSpellDrawer(kind, ids)
	Core.spellDrawer(kind)
	db.spellDrawers[charKey()][kind] = ids
end

-- Which drawer a spell goes in, by its text: protection words first (a shield that hurts attackers is still a shield),
-- then damage; anything else (buffs, heals) is protection too.
-- (Whole words: "awards 1 combo point" is not a ward.)
local GUARD_WORDS = { "%f[%a]absorb", "%f[%a]shield", "%f[%a]armor", "%f[%a]wards?%f[%A]", "%f[%a]barrier", "%f[%a]protect",
	"%f[%a]immune", "%f[%a]invulnerab", "%f[%a]attackers%f[%A]", "reduces damage taken", "party member", "friendly target" }
function Core.spellKind(id)
	local t = Core.spellText(id) or ""
	for _, w in ipairs(GUARD_WORDS) do
		if t:find(w) then return "guard" end
	end
	if t:find("damage", 1, true) then return "strike" end
	return "guard"
end

function Core.addToSpellDrawer(kind, id, quiet)
	if not id then return end
	for _, k in ipairs({ "guard", "strike" }) do -- one drawer at a time
		local list = Core.spellDrawer(k)
		for i = #list, 1, -1 do
			if list[i] == id then table.remove(list, i) end
		end
	end
	local list = Core.spellDrawer(kind)
	list[#list + 1] = id
	local name = Core.spellName(id)
	if name and type(db.spellsSeen) == "table" then db.spellsSeen[name] = true end -- (the addon does not put it in again)
	db.showSpells = true
	log("spell add " .. kind .. " " .. id)
	if not quiet then
		Print((kind == "strike" and L("Saldırı çekmecesine eklendi: ", "Added to the offense drawer: ")
			or L("Koruma çekmecesine eklendi: ", "Added to the protection drawer: ")) .. (Core.spellName(id) or id))
	end
end

function Core.removeFromSpellDrawer(kind, id)
	local list = Core.spellDrawer(kind)
	for i = #list, 1, -1 do
		if list[i] == id then table.remove(list, i) end
	end
	log("spell remove " .. tostring(id))
	Print(L("Çekmeceden çıkarıldı: ", "Taken out of the drawer: ") .. (Core.spellName(id) or tostring(id)))
end

-- Right click in a spell drawer: it goes first (on the dock).
function Core.firstInSpellDrawer(kind, id)
	local list = Core.spellDrawer(kind)
	for i = #list, 1, -1 do
		if list[i] == id then table.remove(list, i) end
	end
	table.insert(list, 1, id)
end

-- Is a spell passive (a talent's bonus, a stance's effect): nothing to cast.
local function passiveSpell(index, id, book)
	if C_Spell and C_Spell.IsSpellPassive and id then
		local ok, p = pcall(C_Spell.IsSpellPassive, id)
		if ok and not secret(p) and p ~= nil then return p == true end
	end
	if IsPassiveSpell and index then
		local ok, p = pcall(IsPassiveSpell, index, book)
		if ok and not secret(p) then return p == true or p == 1 end
	end
	return false
end

-- The spells of your class in the spellbook (not the General tab, not passive): each name once, at its highest rank you
-- know, in the spellbook's order. WoW Forever's spellbook (C_SpellBook), else Classic Era's.
function Core.bookSpells()
	local out, seen = {}, {}
	local function add(id)
		if type(id) ~= "number" or secret(id) then return end
		local name = Core.spellName(id)
		if not name or seen[name] then return end
		seen[name] = true
		local top = ns.Ranks.topRank(name) or id
		if Core.spellKnown(top) then out[#out + 1] = top end
	end
	local B = C_SpellBook
	if B and B.GetNumSpellBookSkillLines and B.GetSpellBookSkillLineInfo and B.GetSpellBookItemInfo then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
		local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
		local okN, n = pcall(B.GetNumSpellBookSkillLines)
		for line = 2, (okN and type(n) == "number") and n or 0 do -- (1: General)
			local ok, info = pcall(B.GetSpellBookSkillLineInfo, line)
			if ok and type(info) == "table" and not info.shouldHide and not info.isGuild and not info.offSpecID then
				local off, num = tonumber(info.itemIndexOffset) or 0, tonumber(info.numSpellBookItems) or 0
				for i = off + 1, off + num do
					local ok2, item = pcall(B.GetSpellBookItemInfo, i, bank)
					local id = ok2 and type(item) == "table" and (item.spellID or item.actionID) or nil
					if id and item.itemType == spellType and not item.isPassive and not item.isOffSpec
						and not passiveSpell(nil, id) then
						add(id)
					end
				end
			end
		end
		if #out > 0 then return out end
	end
	if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
		local book = BOOKTYPE_SPELL or "spell"
		local okN, n = pcall(GetNumSpellTabs)
		for tab = 2, (okN and type(n) == "number") and n or 0 do
			local ok, _, _, off, num = pcall(GetSpellTabInfo, tab)
			if ok and type(off) == "number" and type(num) == "number" then
				for i = off + 1, off + num do
					local ok2, kind, id = pcall(GetSpellBookItemInfo, i, book)
					if ok2 and kind == "SPELL" and not passiveSpell(i, id, book) then add(id) end
				end
			end
		end
	end
	return out
end

-- Your class's spells come into the drawers by themselves (on login and when you learn one): the protection and buff
-- spells of ns.CLASS_GUARD into the protection drawer, the damage spells of your spellbook into the offense drawer;
-- each name once (db.spellsSeen): one you take out (Shift + right click) stays out. The ones the addon put there go
-- up to the new rank you learn (db.spellsAuto); one you dragged in keeps its rank. A drawer shows ns.MAX_DRAWER + 1
-- spells: once it is full, nothing more comes (until you take one out).
local notStrike = {}  -- [spell name] = true: its text says no damage (not asked again this session)
function Core.autoSpells()
	if not db or not db.showSpells or not db.autoSpells then return end
	if type(db.spellsSeen) ~= "table" then db.spellsSeen = {} end
	if type(db.spellsAuto) ~= "table" then db.spellsAuto = {} end
	local seen, auto = db.spellsSeen, db.spellsAuto
	local inDrawer = {}
	for _, kind in ipairs({ "guard", "strike" }) do
		local list = Core.spellDrawer(kind)
		for i, id in ipairs(list) do
			local name = Core.spellName(id)
			if name then
				inDrawer[name] = true
				if auto[name] == id then -- the addon's: up to the new rank (one you dragged in keeps its rank)
					local top = ns.Ranks.topRank(name)
					if top and top ~= id and Core.spellKnown(top) then list[i], auto[name] = top, top end
				end
			end
		end
	end
	local function put(kind, id, name)
		local list = Core.spellDrawer(kind)
		if #list > ns.MAX_DRAWER then return end
		list[#list + 1] = id
		seen[name], auto[name], inDrawer[name] = true, id, true
		log("spell auto " .. kind .. " " .. id)
	end
	local guardNames = {}
	for _, s in ipairs(ns.CLASS_GUARD[Core.playerClass() or ""] or {}) do
		local family = type(s) == "table" and s or { s }
		local pick
		for _, first in ipairs(family) do
			local name = Core.spellName(first)
			if name then
				guardNames[name] = true
				local top = ns.Ranks.topRank(name)
				if top and Core.spellKnown(top) then pick = { id = top, name = name } end -- (the newest known wins)
			end
		end
		if pick and not seen[pick.name] and not inDrawer[pick.name] then
			local older = false -- (Demon Skin in the drawer already: Demon Armor takes its place)
			for _, first in ipairs(family) do
				local name = Core.spellName(first)
				if name and name ~= pick.name and inDrawer[name] and auto[name] then older = auto[name] end
			end
			if older then
				for _, kind in ipairs({ "guard", "strike" }) do
					local list = Core.spellDrawer(kind)
					for i, id in ipairs(list) do
						if id == older then list[i] = pick.id end
					end
				end
				seen[pick.name], auto[pick.name], inDrawer[pick.name] = true, pick.id, true
			else
				put("guard", pick.id, pick.name)
			end
		end
	end
	for _, id in ipairs(Core.bookSpells()) do
		local name = Core.spellName(id)
		if name and not seen[name] and not inDrawer[name] and not guardNames[name] and not notStrike[name]
			and not Core.isAttack(id) then
			local text = Core.spellText(id)
			if not text or text == "" then
				late("s" .. id) -- (looked at again when its text is here)
			elseif Core.spellKind(id) == "strike" then
				put("strike", id, name)
			else
				notStrike[name] = true
			end
		end
	end
end

-- The old spell shelf (one list for every character) goes into this character's drawers once.
function Core.moveOldSpells()
	if type(db.spells) ~= "table" or #db.spells == 0 then return end
	for _, id in ipairs(db.spells) do
		if not Core.isAttack(id) and Core.spellKnown(id) then Core.addToSpellDrawer(Core.spellKind(id), id, true) end
	end
	db.spells = {}
end

-- The frequent items: the ones you pinned, then the ones you use most (in the bags, not gear, not a scroll on the
-- shelf, not in a drawer, not taken off). Entries: { id =, pinned = true|nil }.
function Core.favs()
	local out, seen = {}, {}
	for _, id in ipairs(db.pinned) do
		if not seen[id] then
			seen[id] = true
			out[#out + 1] = { id = id, pinned = true }
		end
	end
	if db.autoLearn then
		local learned = Parser.topUsed(db.uses, function(id)
			if seen[id] or db.hidden[id] or not ns.bag[id] then return false end
			local _, _, loc = Core.itemInfo(id)
			if isGear(loc) then return false end
			if Core.isScroll(id) then return false end -- scrolls have their own shelf
			if Core.inDrawer(id) then return false end -- and food, poisons, bandages, mounts their drawers
			return true
		end, db.autoCount, db.minUses)
		for _, id in ipairs(learned) do out[#out + 1] = { id = id } end
	end
	while #out > ns.MAX_FAVS do table.remove(out) end
	return out
end

-- What a layout makes of your things, as keys: it is done again only when one of them is another than the last time.
-- The bags (whatever their order) and what you wear: the trinkets, a weapon in the off hand, the ranged weapon's attack,
-- the stones a warlock has none of. Cloth, armor and the like are on no dock.
function Core.thingsKey()
	local ids = {}
	for _, id in ipairs(ns.bagOrder) do
		if Core.matters(id) then ids[#ids + 1] = id end
	end
	table.sort(ids)
	for _, slot in ipairs(ns.TRINKET_SLOTS) do ids[#ids + 1] = "t" .. tostring(Core.equippedTrinket(slot)) end
	ids[#ids + 1] = Core.offHandWeapon() and "two" or "one"
	for _, id in ipairs(Core.attacks()) do ids[#ids + 1] = "a" .. id end
	for _, id in ipairs((select(2, Core.classItems()))) do ids[#ids + 1] = "m" .. id end
	return table.concat(ids, ",")
end

-- Your spells: the ones in the drawers (and their highest rank: a lower one is cast by its rank), the professions, the
-- conjures, the mounts and pets.
function Core.spellsKey()
	local ids = {}
	local function add(id) ids[#ids + 1] = tostring(id) end
	for _, kind in ipairs({ "strike", "guard" }) do
		add(kind)
		for _, id in ipairs(Core.spellDrawer(kind)) do
			local name = Core.spellName(id)
			add(name and id)
			add(name and ns.Ranks.topRank(name))
			add(name and (ns.Ranks.lower(id))) -- (its rank's text may come later: SPELL_TEXT_UPDATE)
		end
	end
	for _, id in ipairs(Core.attacks()) do add(id) end
	for _, p in ipairs(Core.professions()) do add(p.spell) end
	for _, list in ipairs({ ns.CONJURE_WATER, ns.CONJURE_FOOD, ns.CONJURE_GEM, ns.HEALTHSTONE.spells }) do add(Core.bestConjure(list)) end
	for _, m in ipairs((ns.CLASS_ITEMS[Core.playerClass() or ""] or {}).make or {}) do add(Core.bestConjure(m.spells)) end
	add(Core.spellKnown(ns.COMPREHEND_SCROLL))
	for _, e in ipairs(db.showMounts and Core.mounts() or {}) do add(Core.mountKey(e)) end
	for _, e in ipairs(db.showCompanions and Core.collection("companion") or {}) do add(Core.mountKey(e)) end
	return table.concat(ids, ",")
end

-- What goes by how much you use it: the frequent items and (scrolls) the scroll list and the one on the dock.
local function usesKey(scrolls)
	local ids = {}
	for _, f in ipairs(Core.favs()) do ids[#ids + 1] = f.id end
	if scrolls then
		local list = ns.Dock.sortScrolls(Core.scrolls())
		local main = Core.mostUsedScroll(list)
		ids[#ids + 1] = "s" .. (main and main.id or 0)
		for _, s in ipairs(list) do ids[#ids + 1] = s.id end
	end
	return table.concat(ids, ",")
end

-- The add menu (right click on the dock): items in the bags you can use that the dock does not reach yet (not a
-- frequent item, not on the scroll shelf, not in a drawer, not gear), most used first.
function Core.addable(onDock)
	local out = {}
	for _, id in ipairs(ns.bagOrder) do
		if not onDock[id] and usable(id) and not Core.isScroll(id) and not Core.inDrawer(id) then
			out[#out + 1] = id
		end
	end
	return sortByUse(out)
end

function Core.pin(id)
	if not id then return end
	db.hidden[id] = nil
	for _, p in ipairs(db.pinned) do
		if p == id then return end
	end
	db.pinned[#db.pinned + 1] = id
	log("pin " .. id)
	Print(L("Dock'a eklendi: ", "Added to the dock: ") .. (Core.itemInfo(id) or ("item " .. id)))
end

-- Takes an item off the dock: unpinned, and kept off the learned list until /docks unhide.
function Core.unpin(id)
	if not id then return end
	for i = #db.pinned, 1, -1 do
		if db.pinned[i] == id then table.remove(db.pinned, i) end
	end
	db.hidden[id] = true
	log("unpin " .. id)
	Print(L("Dock'tan çıkarıldı: ", "Removed from the dock: ") .. (Core.itemInfo(id) or ("item " .. id))
		.. L(" (geri almak için sürükle bırak)", " (drag it back to undo)"))
end

-- ---------------------------------------------------------------------------------------------
-- Learning: every successful cast of an item's Use: spell counts one use of that item, wherever it was clicked.
-- What is eaten up is counted a moment later, when there is less of it: foods share their spells, and on WoW Forever a
-- buff food also casts the plain "Food" of others you only carry.

local function countUse(id)
	local family = Core.isScroll(id) and Parser.scrollFamily((Core.itemInfo(id)))
	local was = usesKey(family)
	db.uses[id] = (db.uses[id] or 0) + 1
	log("use " .. id .. " (" .. db.uses[id] .. ")")
	if family then db.scrollUses[family] = (db.scrollUses[family] or 0) + 1 end
	-- scrolls and frequent items go by use (a drawer keeps its order): laid out again at the next scan when their order
	-- is another now, at once when this one comes onto the dock
	if usesKey(family) ~= was then
		if db.autoLearn and db.uses[id] == db.minUses then ns.Dock.relayout() else Core.usesMoved = true end
	end
	ns.Dock.update()
	Core.questItemUsed(id)
end

local waitingCasts = {} -- the casts not counted yet: { the items each may have been = { id =, had = uses before } }
local lastCast = 0 -- their number: they are counted a second after the last one (the bags come late)
local function settleCasts()
	local list, gone, casts, any = waitingCasts, {}, {}, false
	waitingCasts = {}
	for _, items in ipairs(list) do
		for _, x in ipairs(items) do
			local less = x.had and x.had - usesLeft(x.id) or 0
			casts[x.id] = (casts[x.id] or 0) + 1
			if less > 0 then gone[x.id], any = math.max(gone[x.id] or 0, less), true end
		end
	end
	if any then
		for id, n in pairs(gone) do
			for _ = 1, math.min(n, casts[id]) do countUse(id) end
		end
	else -- nothing went (the bags come late): only a cast that can be one item alone
		for _, items in ipairs(list) do
			if #items == 1 and not items.byName then countUse(items[1].id) end
		end
	end
	if Core.usesMoved then Core.queueScan("things") end
end

local function onSpell(unit, _, spellID)
	if secret(spellID) or not spellID or not (secret(unit) or unit == "player") then return end
	local ids, byName = spellItems[spellID], false
	if not ids then -- (the cast of an item may have another ID than its Use: spell; not a spell of yours by that name)
		local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID))
			or (GetSpellInfo and GetSpellInfo(spellID))
		if secret(name) or not name or Core.spellKnown(spellID) then return end
		ids, byName = spellNameItems[name], true
	end
	local items, onYou = { byName = byName }, nil
	for id in pairs(ids or {}) do
		-- (read again just now: it may be gone from the bags already, so what there was before counts)
		local now, before = ns.bag[id], GetTime() - scannedAt < 0.4 and bagBefore[id] or nil
		local had = (now or before) and math.max(now and now.uses or 0, before and before.uses or 0) or nil
		local worn = false
		for _, slot in ipairs(ns.TRINKET_SLOTS) do worn = worn or Core.equippedTrinket(slot) == id end
		if had or worn then items[#items + 1] = { id = id, had = had } end
		if worn then onYou = id end
	end
	if onYou or (#items == 1 and Core.itemClass(items[1].id) ~= 0) then -- a trinket you wear, or not a consumable: at once
		countUse(onYou or items[1].id)
	elseif #items > 0 then
		waitingCasts[#waitingCasts + 1] = items
		lastCast = lastCast + 1
		local n = lastCast
		C_Timer.After(1, function() if n == lastCast then settleCasts() end end)
	end
end
Core.onSpell = onSpell

-- ---------------------------------------------------------------------------------------------
-- Trinket swaps. The game does not let anyone change a trinket in combat or while dead: the choice waits and is
-- equipped when that ends.

local pendingSwap = {} -- [slot] = itemID

function Core.pending(slot) return pendingSwap[slot] end

-- The game refuses a swap while you cast (nothing tells): looked at again a moment later, three tries in all, while
-- the slot still holds what it held and no other trinket was chosen for it. Any other refusal (its level, its "binds
-- when equipped" question) is yours to see, once.
local lastSwap = {} -- [slot] = itemID
local function checkSwap(id, slot, try)
	local was, casting = Core.equippedTrinket(slot), false
	lastSwap[slot] = id
	for _, fn in ipairs({ UnitCastingInfo or false, UnitChannelInfo or false }) do
		local ok, spell = pcall(fn or function() end, "player")
		if ok and (secret(spell) or spell) then casting = true end
	end
	if not casting then return end
	C_Timer.After(1.5, function()
		if try >= 3 or lastSwap[slot] ~= id or pendingSwap[slot] or not ns.bag[id] then return end
		for _, s in ipairs(ns.TRINKET_SLOTS) do
			if Core.equippedTrinket(s) == id then return end
		end
		if Core.equippedTrinket(slot) == was then Core.equip(id, slot, try + 1) end
	end)
end

function Core.equip(id, slot, try)
	if not (id and slot) then return end
	for s, x in pairs(pendingSwap) do -- chosen for the other slot before: it goes where you chose last
		if x == id and s ~= slot then pendingSwap[s] = nil end
	end
	if InCombatLockdown() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
		pendingSwap[slot] = id
		log("swap queued " .. id .. " -> " .. slot)
		Print(L("Savaş bitince takılacak: ", "Equips after combat: ") .. (Core.itemInfo(id) or id)
			.. L(" > yuva ", " > slot ") .. slot)
		ns.Dock.update()
		return
	end
	pendingSwap[slot] = nil
	log("equip " .. id .. " -> " .. slot)
	local byName = (C_Item and C_Item.EquipItemByName) or EquipItemByName
	checkSwap(id, slot, try or 1)
	local ok = byName and pcall(byName, id, slot)
	if not ok then
		local e = ns.bag[id]
		local pickup = (C and C.PickupContainerItem) or PickupContainerItem
		if e and pickup and PickupInventoryItem then
			pickup(e.bag, e.slot)
			PickupInventoryItem(slot)
			if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
		end
	end
end

function Core.applyPending()
	if InCombatLockdown() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
	for slot, id in pairs(pendingSwap) do Core.equip(id, slot) end
end

-- ---------------------------------------------------------------------------------------------
-- Events

local frame = CreateFrame("Frame")
local handlers = {}

-- unit: only that unit's event (a raid's auras and casts stay out).
local function on(event, fn, unit)
	handlers[event] = fn
	if unit and frame.RegisterUnitEvent and pcall(frame.RegisterUnitEvent, frame, event, unit) then return end
	pcall(frame.RegisterEvent, frame, event)
end

-- Is an event's unit you? (One the game hides from addons is: only yours come, see on.)
local function isYou(unit) return secret(unit) or unit == "player" end

-- An error is printed (and logged) once: an event that fires all the time must not flood the chat.
local reported = {}
function Core.report(where, err)
	local key = where .. tostring(err)
	if reported[key] then return end
	reported[key] = true
	log("error (" .. where .. "): " .. tostring(err))
	Print(L("Hata (", "Error (") .. where .. "): " .. tostring(err))
end

frame:SetScript("OnEvent", function(_, event, ...)
	local fn = handlers[event]
	if not fn then return end
	local ok, err = pcall(fn, ...)
	if not ok then Core.report(event, err) end
end)

-- Bags change in bursts: one scan and one layout a moment after the last change. The layout (and the look over the action
-- bars) is slow enough to drop frames, so it comes only when something on the docks changes. why: "things" (the bags,
-- what you wear) and "spells" (the spellbook): when Core.thingsKey / Core.spellsKey says another thing than at the last
-- one; else only the buttons are refreshed (other counts: loot onto a stack, a drink). No why: a layout, whatever they say.
local scanQueued
local layoutDue, spellsDue = true, false
local laidThings, laidSpells -- the keys at the last layout
local function queueScan(why)
	if why == "spells" then spellsDue = true elseif why ~= "things" then layoutDue = true end
	if scanQueued then return end
	scanQueued = true
	C_Timer.After(0.2, function()
		scanQueued = false
		Core.scan()
		local things = Core.thingsKey()
		local due, book = layoutDue or Core.usesMoved or things ~= laidThings, layoutDue or spellsDue
		layoutDue, spellsDue, Core.usesMoved = false, false, nil
		if due or book then Core.autoSpells() end -- your class's spells you know, into the drawers
		if book then
			local spells = Core.spellsKey()
			due, laidSpells = due or spells ~= laidSpells, spells
		end
		if due then
			laidThings = things
			ns.Dock.relayout()
		else
			ns.Dock.update()
		end
		if (due or book) and ns.Ranks and ns.Ranks.queue then -- the game's action bars, up to date
			barsDue = false
			ns.Ranks.queue()
		end
	end)
end
Core.queueScan = queueScan

-- The game sent an item's data: only for an item on the docks or in the bags (other addons ask for items all the time),
-- not when it has none (ok false: nothing new to read), nor when it says what we know.
local function onItemInfo(id, ok)
	if ok == false then return end
	if secret(id) or id == nil then queueScan() return end
	local onDock = false
	for _, slot in ipairs(ns.TRINKET_SLOTS) do onDock = onDock or Core.equippedTrinket(slot) == id end
	for _, p in ipairs(db.pinned) do onDock = onDock or p == id end
	if not (onDock or ns.bag[id]) then return end
	if Core.itemNews(id) and (onDock or Core.matters(id)) then queueScan() end
end

-- Each character has its own settings: DocksForeverDB.chars["Name-Realm"] (Core.findKey). The interface language
-- and the minimap button are the account's (Core.SHARED: kept in DocksForeverDB itself, read and written through the
-- character's settings). A character seen for
-- the first time starts with the defaults. The settings from before (one set for every character) stay with the
-- first character that logs in; every other one gets from them only what was already its own there: its spells in
-- the drawers, the mounts and companion pets it dragged in, its bars' places.
Core.SHARED = { lang = true, realLetters = true, minimap = true, minimapAngle = true }
Core.OWN = { "spellDrawers", "mountSpells", "companionSpells", "places" } -- [character] = ... in the old settings
function Core.profile(root, key)
	if type(root.chars) ~= "table" then
		local old = {}
		for k, v in pairs(root) do
			if not Core.SHARED[k] then old[k] = v end
		end
		for k in pairs(old) do root[k] = nil end
		root.chars = {}
		if next(old) ~= nil then
			root.chars[key] = old
			root.firstChar = key
		end
	end
	local p = root.chars[key]
	if type(p) ~= "table" then
		p = {}
		root.chars[key] = p
		local first = root.firstChar and root.chars[root.firstChar]
		if type(first) == "table" then -- what was already this character's in the old settings
			for _, k in ipairs(Core.OWN) do
				local mine = nil
				if type(first[k]) == "table" then mine = first[k][key] end
				if mine ~= nil then
					p[k] = { [key] = mine }
					first[k][key] = nil
				end
			end
		end
	end
	return setmetatable(p, {
		__index = function(_, k) if Core.SHARED[k] then return root[k] end end,
		__newindex = function(t, k, v) if Core.SHARED[k] then root[k] = v else rawset(t, k, v) end end,
	})
end

-- This character's key in the saved settings ("Name-Realm"), and its GUID. Which character has which key is kept in
-- DocksForeverDB.charKeys[GUID]: the settings are found again when the game does not give the realm's name (announced
-- for WoW Forever) or after a rename. Not kept yet and no realm: the one key there is for its name ("Name-..."), else
-- its GUID. A key that is another character's is never taken.
function Core.findKey(root)
	local function told(fn, unit)
		if not fn then return nil end
		local ok, v = pcall(fn, unit)
		if ok and not secret(v) and type(v) == "string" and v ~= "" then return v end
		return nil
	end
	local guid, name, realm = told(UnitGUID, "player"), told(UnitName, "player") or "?", told(GetRealmName)
	local keys = type(root.charKeys) == "table" and root.charKeys or {}
	if guid and type(keys[guid]) == "string" then return keys[guid], guid end
	local taken = {}
	for _, k in pairs(keys) do taken[k] = true end
	local key = name .. "-" .. (realm or "")
	if not realm then
		local known = {} -- every key something is saved under (in the settings from before too: Core.OWN)
		local function note(t)
			for k in pairs(type(t) == "table" and t or {}) do if type(k) == "string" then known[k] = true end end
		end
		local chars = type(root.chars) == "table" and root.chars or nil
		local old = chars and chars[root.firstChar or ""] or root
		note(chars)
		for _, k in ipairs(Core.OWN) do note(old[k]) end
		if not known[key] then
			local one, more
			for k in pairs(known) do
				if not taken[k] and k:sub(1, #name + 1) == name .. "-" then one, more = k, one end
			end
			key = one and not more and one or guid or key
		end
	end
	if taken[key] then key = guid or key end
	return key, guid
end

local function start()
	DocksForeverDB = type(DocksForeverDB) == "table" and DocksForeverDB or {}
	local root, key, guid = DocksForeverDB, Core.findKey(DocksForeverDB)
	db = Core.profile(root, key)
	Core.myKey = key
	if guid then
		if type(root.charKeys) ~= "table" then root.charKeys = {} end
		root.charKeys[guid] = key
	end
	copyDefaults(db, ns.DEFAULTS)
	db.caps = nil -- the gryphon end caps of 0.1.0 are gone
	Core.moveOldSpells()
	if (db.skin or 0) < 1 then -- WoW Forever's own look becomes the theme once (it can be changed back)
		db.theme = "forever"
		db.skin = 1
	end
	ns.db = db
	-- the interface language: the one you chose (/docks lang, Settings), else the game client's (Turkish on trTR)
	if db.lang ~= "tr" and db.lang ~= "en" then db.lang = nil end
	ns.lang = db.lang or ((GetLocale and GetLocale() == "trTR") and "tr" or "en")
	ns.realLetters = db.realLetters and true or false
	ns.setBindingNames()

	Core.scan()
	ns.Dock.build(db)
	ns.MinimapButton.build({ name = "DocksForeverMinimapButton", title = "Docks Forever", icon = ns.LOGO, db = db,
		angle = ns.DEFAULTS.minimapAngle, slash = "/docks minimap", open = ns.Dock.toggleOptions,
		changed = ns.Dock.refreshOptions })

	on("BAG_UPDATE", function() queueScan("things") end)
	on("PLAYER_EQUIPMENT_CHANGED", function(slot)
		queueScan("things")
		ns.Dock.wornChanged(slot)
	end)
	on("PLAYER_LEVEL_UP", function() queueScan() end) -- a mount you can ride now
	for _, event in ipairs({ "MOUNT_JOURNAL_USABILITY_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_CONTROL_GAINED" }) do
		on(event, Core.mountsNow)
	end
	on("GET_ITEM_INFO_RECEIVED", onItemInfo)
	on("BAG_UPDATE_COOLDOWN", ns.Dock.updateSoon)
	on("SPELL_UPDATE_COOLDOWN", ns.Dock.updateSoon)
	on("UNIT_AURA", function(unit) if isYou(unit) then ns.Dock.onAura() end end, "player")
	on("UNIT_SPELLCAST_SUCCEEDED", function(unit, guid, spellID)
		if isYou(unit) and not secret(spellID) and spellID == ns.FEED_PET then Core.fedPet() end
		onSpell(unit, guid, spellID)
	end, "player")
	on("UI_ERROR_MESSAGE", onUiError) -- "Your pet doesn't like that food."
	on("UNIT_PET", function(unit) if isYou(unit) and Core.isHunter() then queueScan() end end, "player") -- another pet eats other food
	on("UNIT_HAPPINESS", ns.Dock.updateSoon)
	on("PLAYER_ENTERING_WORLD", function()
		ns.Dock.refreshSkin() -- the game's frames are laid out now
		ns.Dock.noteWorn()
		Core.askAgain()
	end)
	on("PLAYER_REGEN_DISABLED", function()
		ns.Dock.fightStarts()
		ns.Dock.updateSoon()
	end)
	on("PLAYER_REGEN_ENABLED", function()
		Core.applyPending()
		ns.Dock.afterCombat()
		Core.questItemUsed() -- one used in combat
		Core.textsNow()
	end)
	if WorldMapFrame and WorldMapFrame.HookScript then WorldMapFrame:HookScript("OnHide", Core.textsNow) end
	on("SPELLS_CHANGED", function() queueScan("spells") end) -- (also a stance, a pet, a loading screen)
	on("SPELL_TEXT_UPDATE", function(id) -- a spell's rank is here: one in the offense and defense drawers is cast by it
		for _, kind in ipairs({ "strike", "guard" }) do
			for _, own in ipairs(Core.spellDrawer(kind)) do
				if secret(id) or own == id then queueScan("spells") return end
			end
		end
	end)
	on("UNIT_INVENTORY_CHANGED", function(unit) if isYou(unit) then ns.Dock.updateSoon() end end, "player") -- weapon enchants
	on("WEAPON_ENCHANT_CHANGED", ns.Dock.updateSoon)
	on("START_AUTOREPEAT_SPELL", ns.Dock.updateSoon)
	on("STOP_AUTOREPEAT_SPELL", ns.Dock.updateSoon)
	on("PLAYER_ENTER_COMBAT", ns.Dock.updateSoon) -- auto attack on
	on("PLAYER_LEAVE_COMBAT", ns.Dock.updateSoon)
	on("PLAYER_UNGHOST", Core.applyPending)
	on("PLAYER_ALIVE", Core.applyPending)
	on("UPDATE_BINDINGS", function() ns.Dock.updateKeys() end)
	-- the quest bar: the picked quest's items (WoW Forever: focused; Classic Era: Questie focus / selected in log)
	on("SUPER_TRACKING_CHANGED", Core.questPicked)
	on("QUEST_LOG_UPDATE", Core.questPicked)
	if hooksecurefunc and type(SelectQuestLogEntry) == "function" then hooksecurefunc("SelectQuestLogEntry", Core.questPicked) end
	local questieFocusHooked
	local function hookQuestieFocus()
		if questieFocusHooked or not hooksecurefunc then return end
		local loader = _G.QuestieLoader
		if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return end
		local okTU, TU = pcall(loader.ImportModule, loader, "TrackerUtils")
		if not okTU or type(TU) ~= "table" then return end
		questieFocusHooked = true
		if type(TU.FocusQuest) == "function" then hooksecurefunc(TU, "FocusQuest", Core.questPicked) end
		if type(TU.UnFocus) == "function" then hooksecurefunc(TU, "UnFocus", Core.questPicked) end
	end
	hookQuestieFocus()
	-- Questie finishes loading its DB asynchronously after login: retry once so a quest already focused on /reload appears
	C_Timer.After(1.5, function()
		hookQuestieFocus()
		Core.questPicked()
	end)
	local function blocked(event, addon, fn)
		if addon ~= ADDON then return end
		log("BLOCKED (" .. event .. "): " .. tostring(fn))
		Print(L("Oyun şu işlemi engelledi: ", "The game blocked this call: ") .. tostring(fn)
			.. L(" (/docks log ekran görüntüsünü at)", " (send a screenshot of /docks log)"))
	end
	on("ADDON_ACTION_BLOCKED", function(...) blocked("BLOCKED", ...) end)
	on("ADDON_ACTION_FORBIDDEN", function(...) blocked("FORBIDDEN", ...) end)
	log("login " .. ns.VERSION)
end
on("PLAYER_LOGIN", start)

-- ---------------------------------------------------------------------------------------------
-- Slash commands

local function help()
	Print(L("komutlar:", "commands:"))
	local lines = {
		{ "/docks", L("ayarlar penceresi", "settings window") },
		{ "/docks lock", L("yerini kilitle / aç (taşımak: Alt + sürükle)", "lock / unlock its position (to move it: Alt + drag)") },
		{ "/docks show | hide", L("dock'u göster / gizle", "show / hide the dock") },
		{ "/docks mini", L("dock'u küçült / büyüt", "minimize / restore the dock") },
		{ "/docks minimap", L("minimap düğmesini göster / gizle", "show / hide the minimap button") },
		{ "/docks dikey | yatay", L("dock dikey ya da yatay", "dock vertical or horizontal") },
		{ "/docks satir 1-4", L("buton dizilimi: 1-4 satır (dikeyde sütun)", "button layout: 1-4 rows (columns when vertical)") },
		{ "/docks tema forever | klasik | horde | tww | ...", L("görünüm (Ayarlar > Görünüm: hepsi)", "look (Settings > Look: all of them)") },
		{ "/docks doku", L("oyunun yuva dokusu bulundu mu", "whether the game's slot frame was found") },
		{ "/docks scale 1.2", L("boyut (0.5 - 2)", "size (0.5 - 2)") },
		{ "/docks reset", L("konumu sıfırla", "reset the position") },
		{ "/docks tus", L("tuşlar: çekmecelere ve dock'taki yuvalara tuş ata", "keys: give the drawers and the dock's slots a key") },
		{ "/docks top", L("en çok kullandıkların", "your most used items") },
		{ "/docks unhide", L("çıkardığın eşyaları, binekleri ve süs petlerini geri getir", "bring back the items, mounts and pets you took off") },
		{ "/docks lang tr | en", L("dil", "language") },
		{ "/docks log", L("son işlemler", "last actions") },
		{ "/docks buff", L("üstündeki buff'lar, yemek ve uyku tulumu buff'ı (görünmüyorsa)", "your buffs, Well Fed and Well-Rested (if one is not seen)") },
	}
	for _, l in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("  |cffffd100" .. l[1] .. "|r  " .. T(l[2])) end
end

SLASH_DOCKSFOREVER1 = "/docks"
SLASH_DOCKSFOREVER2 = "/plus"
SlashCmdList.DOCKSFOREVER = function(input)
	if not db then return end
	local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" or cmd == "ayar" or cmd == "options" then
		ns.Dock.toggleOptions()
	elseif cmd == "tus" or cmd == "tuslar" or cmd == "keys" then
		ns.Dock.toggleKeys()
	elseif cmd == "lock" or cmd == "kilit" then
		db.locked = not db.locked
		ns.Dock.relayout()
		Print(db.locked and L("Dock'un yeri kilitlendi.", "The dock's position is locked.")
			or L("Dock'un kilidi açıldı: Alt'a basılı tutup sürükle (ya da oyunun Düzen Modu'nda sürükle).",
				"The dock is unlocked: hold Alt and drag it (or drag it in the game's Edit Mode)."))
	elseif cmd == "show" or cmd == "goster" then
		ns.Dock.setHidden(false)
	elseif cmd == "hide" or cmd == "gizle" then
		ns.Dock.setHidden(true)
	elseif cmd == "scale" or cmd == "boyut" then -- a share of the action bar's buttons: 85 or 0.85
		local v = tonumber(rest)
		if v then ns.Dock.setSize(v > 2 and v / 100 or v) end
		Print(ns.Dock.sizeName())
	elseif cmd == "reset" then
		ns.Dock.resetPlaces()
	elseif cmd == "top" or cmd == "liste" then
		local top = Parser.topUsed(db.uses, function() return true end, 10, 1)
		if #top == 0 then Print(L("Henüz kullanım kaydı yok.", "No uses recorded yet.")) end
		for i, id in ipairs(top) do
			DEFAULT_CHAT_FRAME:AddMessage(string.format("  %d. %s  |cffaaaaaa%d|r", i, Core.itemInfo(id) or ("item " .. id), db.uses[id]))
		end
	elseif cmd == "unhide" then
		db.hidden = {}
		db.hiddenMounts = {}
		db.hiddenCompanions = {}
		db.petRefused = {}
		ns.Dock.relayout()
		Print(L("Çıkardığın eşyalar, binekler, süs petleri ve petin yemediği yemekler geri geldi.",
			"The items, mounts, companion pets and pet food you took off are back."))
	elseif cmd == "lang" or cmd == "dil" then
		if rest == "tr" or rest == "en" then
			db.lang = rest
			Print(rest == "tr" and "Dil: Türkçe. /reload ile uygulanır." or "Language: English. Applies after /reload.")
		end
	elseif cmd == "dikey" or cmd == "vertical" then
		ns.Dock.setVertical(true)
	elseif cmd == "yatay" or cmd == "horizontal" then
		ns.Dock.setVertical(false)
	elseif cmd == "mini" or cmd == "kucult" then
		ns.Dock.setCollapsed(not db.collapsed)
	elseif cmd == "minimap" then
		ns.MinimapButton.show(not db.minimap)
		ns.Dock.refreshOptions()
	elseif cmd == "satir" or cmd == "sutun" or cmd == "rows" or cmd == "columns" then
		ns.Dock.setRows(tonumber(rest))
		Print((db.vertical and L("Sütun: ", "Columns: ") or L("Satır: ", "Rows: ")) .. ns.Dock.rows())
	elseif cmd == "tema" or cmd == "theme" then
		ns.Dock.setTheme(rest ~= "" and rest or nil) -- a look by name (Skins.lua), or the next one
	elseif cmd == "doku" or cmd == "skin" then
		for _, line in ipairs(ns.Dock.skinReport()) do DEFAULT_CHAT_FRAME:AddMessage("  " .. T(line)) end
	elseif cmd == "harf" then
		db.realLetters = not db.realLetters
		Print(db.realLetters and L("Gerçek harfler (ş ğ ı): /reload", "Real Turkish letters (ş ğ ı): /reload")
			or L("Harfler s g i olarak yazılır: /reload", "Turkish letters written as s g i: /reload"))
	elseif cmd == "log" then
		local n = #db.log
		for i = math.max(1, n - 14), n do DEFAULT_CHAT_FRAME:AddMessage("  " .. db.log[i]) end
	elseif cmd == "buff" or cmd == "bufflar" or cmd == "buffs" then
		for _, line in ipairs(ns.Dock.buffReport()) do DEFAULT_CHAT_FRAME:AddMessage("  " .. T(line)) end
	else
		help()
	end
end

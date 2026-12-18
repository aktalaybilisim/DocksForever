local ADDON, ns = ...

-- The game's action bars: spell ranks with Alt + mouse wheel, and the bars kept up to date (new ranks, the best
-- food, water and potions; below).
--
-- Spell ranks on the game's action bars: with the mouse over an action button that holds a spell, Alt + mouse wheel
-- puts a lower rank of it there (wheel down) or a higher one (wheel up): a cheaper Frostbolt when mana runs low, rank 1
-- to stack a slow. Every class. Out of combat only (the game lets an addon change an action slot only then).
--
-- Alt + wheel is the addon's only while Alt is held over such a button (an override binding, set and cleared out of
-- combat), so the camera zoom and any Alt + wheel binding of yours work everywhere else.
local Ranks = {}
ns.Ranks = Ranks

local L = ns.L
Ranks.MAX_ID = 60000 -- the class spells' ranks are below this: a rank list is found by name among IDs 1..MAX_ID
Ranks.PIECE = 3000    -- how many of those IDs are looked at in one frame
Ranks.POLL = 0.1      -- while Alt is held: how often the button under the mouse is checked

local function db() return ns.db or {} end

local function message(text, r, g, b)
	if UIErrorsFrame and UIErrorsFrame.AddMessage then
		UIErrorsFrame:AddMessage(text, r or 1, g or 0.82, b or 0)
	elseif ns.Core and ns.Core.Print then
		ns.Core.Print(text)
	end
end

-- The frame under the mouse (GetMouseFoci on newer clients).
function Ranks.focus()
	if GetMouseFoci then
		local ok, list = pcall(GetMouseFoci)
		if ok and type(list) == "table" then return list[1] end
	end
	if GetMouseFocus then
		local ok, f = pcall(GetMouseFocus)
		if ok then return f end
	end
end

-- The action slot of an action button: the game's bars (button.action, its "action" attribute) and bar addons built
-- on LibActionButton (Bartender, ...: _state_type / _state_action). nil for anything else.
function Ranks.actionSlot(f)
	if type(f) ~= "table" then return nil end
	local slot = f.action
	if type(slot) ~= "number" and f._state_type == "action" then slot = f._state_action end
	if type(slot) ~= "number" and f.GetAttribute then
		local ok, a = pcall(f.GetAttribute, f, "action")
		if ok then slot = tonumber(a) end
	end
	if type(slot) == "number" and slot > 0 then return slot end
end

-- The spell on an action slot, or nil.
function Ranks.slotSpell(slot)
	local info = GetActionInfo or (C_ActionBar and C_ActionBar.GetActionInfo)
	if not (slot and info) then return nil end
	local ok, kind, id = pcall(info, slot)
	if ok and kind == "spell" and type(id) == "number" then return id end
end

local function subtext(id)
	local fn = (C_Spell and C_Spell.GetSpellSubtext) or GetSpellSubtext
	if not fn then return nil end
	local ok, s = pcall(fn, id)
	if ok and type(s) == "string" and s ~= "" then return s end
end
Ranks.subtext = subtext

-- The spell the game casts for a name you know: its highest rank (nil when the client does not say).
function Ranks.topRank(name)
	if not name then return nil end
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, name)
		if ok and type(info) == "table" and type(info.spellID) == "number" then return info.spellID end
	end
	if GetSpellInfo then
		local r = { pcall(GetSpellInfo, name) }
		if r[1] and type(r[8]) == "number" then return r[8] end
	end
end

-- A lower rank than the one the game casts by name (a Frostbolt (Rank 1) you put on the dock): what a button must
-- cast for it, "Frostbolt(Rank 1)", and its short label, "R1". nil for the highest rank (cast by name: it stays the
-- highest when you learn a new one) and for spells without ranks.
function Ranks.lower(id)
	local name = ns.Core.spellName(id)
	local top = Ranks.topRank(name)
	if not (name and top and top ~= id) then return nil end
	local s = subtext(id)
	local n = s and s:match("(%d+)")
	if not n then return nil end -- (only numbered ranks: "Rank 3", not a profession's "Journeyman")
	return name .. "(" .. s .. ")", "R" .. n
end

-- "Rank 3" (any language: its number) -> 3; nil without one.
function Ranks.rankOf(id)
	local s = subtext(id)
	return s and tonumber(s:match("(%d+)")) or nil
end

-- The spells of a name, known or not: which IDs they have never changes, so they are looked up once, for all the spells
-- on the action bars together. Going over every ID takes too long for one frame: a piece of them each frame, from when
-- Alt is held over a spell. The wheel turned before the end: that turn waits for it.
local idsOf = {} -- [spell name] = its IDs, lowest first
local pass       -- the look-up going on: { names = { [spell name] = its IDs so far }, at = the last ID, turn = the wheel's,
                 -- slot = the action slot it was turned over }
local function lookOn()
	local getName = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
	local names, last = pass.names, math.min(pass.at + Ranks.PIECE, Ranks.MAX_ID)
	for i = pass.at + 1, last do
		local ok, n = pcall(getName, i)
		local ids = ok and n and names[n]
		if ids then ids[#ids + 1] = i end
	end
	pass.at = last
	if last < Ranks.MAX_ID then
		C_Timer.After(0, lookOn)
		return
	end
	local turn, slot = pass.turn, pass.slot
	for n, ids in pairs(names) do idsOf[n] = ids end
	pass = nil
	if turn and Ranks.actionSlot(Ranks.focus()) == slot then Ranks.step(turn) end -- (not the spell the mouse is on by now)
end

-- Are the IDs of this spell's name here? If not, they are looked up.
function Ranks.ready(name)
	if idsOf[name] then return true end
	if not pass then
		pass = { names = { [name] = {} }, at = 0 }
		for slot = 1, Ranks.SLOTS do
			local n = ns.Core.spellName(Ranks.slotSpell(slot))
			if n and not idsOf[n] then pass.names[n] = {} end
		end
		lookOn()
	end
	return idsOf[name] ~= nil
end

-- Every rank of a spell you know, lowest first: the spells of the same name you know. nil while they are looked up.
function Ranks.ranksOf(id)
	local name = ns.Core.spellName(id)
	if not name or not Ranks.ready(name) then return nil end
	local list, seen = {}, false
	for _, i in ipairs(idsOf[name]) do
		if i == id or ns.Core.spellKnown(i) then -- (the one on the bar is known)
			list[#list + 1] = { id = i, rank = Ranks.rankOf(i) }
			if i == id then seen = true end
		end
	end
	if not seen then list[#list + 1] = { id = id, rank = Ranks.rankOf(id) } end
	table.sort(list, function(a, b)
		if a.rank and b.rank and a.rank ~= b.rank then return a.rank < b.rank end
		return a.id < b.id
	end)
	return list
end

-- One rank lower (dir -1) or higher (+1) on the action slot under the mouse.
function Ranks.step(dir)
	local slot = Ranks.actionSlot(Ranks.focus())
	local id = Ranks.slotSpell(slot)
	if not id then return end
	if InCombatLockdown() then
		message(L("Savaşta rütbe değiştirilemez.", "Ranks cannot change in combat."), 1, 0.3, 0.3)
		return
	end
	local list = Ranks.ranksOf(id)
	if not list and pass then pass.turn, pass.slot = dir, slot end
	local at
	for i, r in ipairs(list or {}) do
		if r.id == id then at = i end
	end
	if not at then return end
	local name = ns.Core.spellName(id) or ""
	local to = list[at + dir]
	if not to then
		if #list < 2 then
			message(name .. L(": tek rütbesini biliyorsun.", ": you know only one rank."))
		else
			message(name .. (dir < 0 and L(": en düşük rütbe.", ": the lowest rank.") or L(": en yüksek rütbe.", ": the highest rank.")))
		end
		return
	end
	local pickup = (C_Spell and C_Spell.PickupSpell) or PickupSpell
	local place = PlaceAction or (C_ActionBar and C_ActionBar.PlaceAction)
	if not (pickup and place) then return end
	ClearCursor()
	pcall(pickup, to.id)
	if GetCursorInfo and not GetCursorInfo() then
		message(name .. L(": bu rütbe alınamadı.", ": this rank could not be picked up."), 1, 0.3, 0.3)
		return
	end
	place(slot)
	ClearCursor() -- (the rank that was there comes onto the cursor)
	local s = subtext(to.id)
	message(name .. (s and (" (" .. s .. ")") or ""))
	local f = Ranks.focus()
	if f and GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(f) and f.GetScript then
		local enter = f:GetScript("OnEnter")
		if enter then pcall(enter, f) end -- the tooltip shows the new rank
	end
end

-- ---------------------------------------------------------------------------------------------
-- The game's action bars kept up to date (Settings > General, each on by default):
--   a spell you keep at its highest rank moves up when you learn a new rank (a lower rank you chose stays);
--   the food, water, healing potion and mana potion on them become the best one in your bags, when it is better than
--   yours (a higher required level, up to your own; buff food: the better one for your class) or when yours ran out.
-- A healthstone stays a healthstone and a mana gem a gem (their cooldowns are their own), buff food stays buff food.
-- Out of combat only (a change in combat waits for its end), and not while something is on the cursor.

Ranks.SLOTS = 180 -- the action slots looked at (WoW Forever's bars reach 180)
local tops = {}   -- [spell name] = the highest rank you knew at the last look
local pending, waiting = false, false

local function actionAt(slot)
	local info = GetActionInfo or (C_ActionBar and C_ActionBar.GetActionInfo)
	if not info then return nil end
	local ok, kind, id = pcall(info, slot)
	if ok and type(id) == "number" then return kind, id end
end

-- What a consumable on a bar is, and the setting that keeps it up to date (nil: not one of them).
function Ranks.itemKind(id)
	local C = ns.Core
	if C.isWater(id) then return "water", "autoWater" end
	if C.isHealPotion(id) then return C.isConjured(id) and "stone" or "heal", "autoHeal" end
	if C.isManaPotion(id) then return C.isManaGem(id) and "gem" or "mana", "autoMana" end
	if C.isBuffFood(id) then return "buff", "autoFood" end
	if C.isPetFood(id) then return "food", "autoFood" end -- (plain food: its Use: is Food, no buff)
end

local function worth(kind, id)
	if ns.Core.tooHigh(id) then return -1 end -- (the game refuses it: any you can use is better)
	if kind == "buff" then return ns.Core.foodRank(id) end
	return ns.Core.itemMinLevel(id)
end

-- The best item of a kind in the bags, and how good it is.
local function bestOf(kind)
	local best, bw
	for _, id in ipairs(ns.bagOrder or {}) do
		if ns.Core.count(id) > 0 and Ranks.itemKind(id) == kind and not ns.Core.tooHigh(id) then
			local w = worth(kind, id)
			if not best or w > bw then best, bw = id, w end
		end
	end
	return best, bw
end

-- what (a spell or an item, picked up by pick) onto an action slot; what was there is let go.
local function put(slot, pick, what)
	local place = PlaceAction or (C_ActionBar and C_ActionBar.PlaceAction)
	if not (pick and place) then return false end
	ClearCursor()
	pcall(pick, what)
	if not (GetCursorInfo and GetCursorInfo()) then return false end
	place(slot)
	ClearCursor()
	return true
end

-- One look over the action bars (after the bags or the spellbook changed: Core's scan calls it).
function Ranks.keepUp()
	if InCombatLockdown() then pending = true return end
	local d = db()
	local pickSpell = (C_Spell and C_Spell.PickupSpell) or PickupSpell
	local pickItem = (C_Item and C_Item.PickupItem) or PickupItem
	local done, said, bests, seen = {}, {}, {}, {}
	local function note(s)
		if s and not said[s] then said[s] = true; done[#done + 1] = s end
	end
	for slot = 1, Ranks.SLOTS do
		local kind, id = actionAt(slot)
		if kind == "spell" then
			local name = ns.Core.spellName(id)
			local top = name and Ranks.topRank(name)
			if top then
				local was = tops[name]
				if d.autoRanks ~= false and was and top ~= was and id == was then
					local new, old = Ranks.rankOf(top), Ranks.rankOf(was)
					if new and old and new > old and put(slot, pickSpell, top) then
						local s = subtext(top)
						note(name .. (s and (" (" .. s .. ")") or ""))
					end
				end
				seen[name] = top
			end
		elseif kind == "item" then
			local k, key = Ranks.itemKind(id)
			if k and d[key] ~= false then
				if not bests[k] then bests[k] = { bestOf(k) } end
				local best, bw = bests[k][1], bests[k][2]
				if best and best ~= id and (ns.Core.count(id) == 0 or bw > worth(k, id)) and put(slot, pickItem, best) then
					note((ns.Core.itemInfo(best)) or tostring(best))
				end
			end
		end
	end
	for name, top in pairs(seen) do tops[name] = top end
	if #done > 0 and ns.Core.Print then
		ns.Core.Print(L("Aksiyon barı güncellendi: ", "Action bars updated: ") .. table.concat(done, ", "))
	end
end

-- Look now, or once combat ends, or a moment after the cursor is let go.
function Ranks.queue()
	if waiting then return end
	if InCombatLockdown() then pending = true return end
	if GetCursorInfo and GetCursorInfo() then
		waiting = true
		C_Timer.After(1, function()
			waiting = false
			Ranks.queue()
		end)
		return
	end
	pending = false
	Ranks.keepUp()
end

-- The binding side: the wheel clicks these (plain buttons, run by an override binding).
local owner = CreateFrame("Frame", "DocksForeverRanks")
local up = CreateFrame("Button", "DocksForeverRankUp", owner)
local down = CreateFrame("Button", "DocksForeverRankDown", owner)
up:SetScript("OnClick", function() Ranks.step(1) end)
down:SetScript("OnClick", function() Ranks.step(-1) end)
Ranks.bound = false

local function bind(on)
	if on == Ranks.bound or InCombatLockdown() then return end
	if on then
		SetOverrideBindingClick(owner, true, "ALT-MOUSEWHEELUP", "DocksForeverRankUp")
		SetOverrideBindingClick(owner, true, "ALT-MOUSEWHEELDOWN", "DocksForeverRankDown")
	else
		ClearOverrideBindings(owner)
	end
	Ranks.bound = on
end

-- While Alt is held: bound over an action button with a spell, else not.
function Ranks.check()
	local spell = db().rankWheel ~= false and IsAltKeyDown() and Ranks.slotSpell(Ranks.actionSlot(Ranks.focus())) or nil
	local name = spell and not InCombatLockdown() and ns.Core.spellName(spell)
	if name then Ranks.ready(name) end -- (its ranks, ready for the wheel)
	bind(spell ~= nil)
end

local elapsed = 0
local function poll(_, dt)
	elapsed = elapsed + (dt or 0)
	if elapsed < Ranks.POLL then return end
	elapsed = 0
	Ranks.check()
	if not IsAltKeyDown() then owner:SetScript("OnUpdate", nil) end -- (Alt let go: unbound, no more polling)
end

owner:RegisterEvent("MODIFIER_STATE_CHANGED")
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event, key)
	if event == "PLAYER_REGEN_ENABLED" then
		if pending then Ranks.queue() end -- the action bars, after combat
	elseif event == "MODIFIER_STATE_CHANGED" then
		if key == "LALT" or key == "RALT" then
			Ranks.check()
			if IsAltKeyDown() and db().rankWheel ~= false then
				elapsed = 0
				owner:SetScript("OnUpdate", poll)
			end
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- combat starts: let go of Alt + wheel now (the bindings cannot change in combat)
		owner:SetScript("OnUpdate", nil)
		if Ranks.bound then
			ClearOverrideBindings(owner)
			Ranks.bound = false
		end
	end
end)

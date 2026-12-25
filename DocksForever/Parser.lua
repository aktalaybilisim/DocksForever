local ADDON, ns = ...

-- Pure rules with no game calls, so tools/test/unit_test.lua can check them.
local Parser = {}
ns.Parser = Parser

local ROMAN = { I = 1, II = 2, III = 3, IV = 4, V = 5, VI = 6, VII = 7, VIII = 8, IX = 9, X = 10 }

-- "Instant Poison VI" -> "Instant Poison", 6. No rank -> the whole name, 1.
function Parser.rankFamily(name)
	if type(name) ~= "string" or name == "" then return nil end
	local base, num = name:match("^(.-)%s+([IVX]+)$")
	if base and base ~= "" and ROMAN[num] then return base, ROMAN[num] end
	return name, 1
end

-- What a poison, an oil or a stone is, whatever its rank or quality: "Instant Poison VI" -> "Instant Poison", "Lesser
-- Wizard Oil" -> "Wizard Oil", "Dense Weightstone" -> "Weightstone".
local QUALITY = {}
for word in ("Minor Lesser Greater Superior Major Brilliant Rough Coarse Heavy Solid Dense"):gmatch("%a+") do QUALITY[word] = true end
function Parser.weaponKind(name)
	local base = Parser.rankFamily(name)
	local first, rest = (base or ""):match("^(%a+)%s+(.+)$")
	return QUALITY[first] and rest or base
end

-- "Scroll of Agility IV" -> "Scroll of Agility", 4. A scroll with no rank -> its whole name, 1. Not a scroll -> nil.
-- A scroll is any item with the word "scroll" in its name (the caller checks it has a Use: spell).
function Parser.scrollFamily(name)
	if type(name) ~= "string" or name == "" then return nil end
	if not (" " .. name:lower() .. " "):find("[^%a]scrolls?[^%a]") then return nil end
	return Parser.rankFamily(name)
end

-- One scroll per family: the highest rank you have (count > 0), families in name order.
-- items: list of { id =, name =, count = }. Returns the chosen entries with family and rank added.
function Parser.bestScrolls(items)
	return Parser.bestByFamily(items, Parser.scrollFamily)
end

-- The same for any family rule: family(name) -> family, rank (nil: not one of them).
function Parser.bestByFamily(items, family)
	local best = {}
	for _, it in ipairs(items or {}) do
		local fam, rank = family(it.name)
		if fam and (it.count or 0) > 0 then
			local cur = best[fam]
			if not cur or rank > cur.rank or (rank == cur.rank and it.id < cur.id) then
				best[fam] = { id = it.id, name = it.name, count = it.count, rank = rank, family = fam }
			end
		end
	end
	local out = {}
	for _, v in pairs(best) do out[#out + 1] = v end
	table.sort(out, function(a, b) return a.family < b.family end)
	return out
end

-- The first scroll whose buff is not on you and that you still have. active(s) -> true when its buff is on;
-- count(s) -> how many you have now (default s.count). Second value: how many scrolls are missing.
function Parser.nextScroll(scrolls, active, count)
	local first, missing = nil, 0
	for _, s in ipairs(scrolls or {}) do
		local n = count and count(s) or s.count or 0
		if n > 0 and not active(s) then
			missing = missing + 1
			first = first or s
		end
	end
	return first, missing
end

-- The learned items: IDs used at least minUses times that pass ok(id), most used first (ties: lower ID first, so the
-- order does not jump), at most n.
function Parser.topUsed(uses, ok, n, minUses)
	local list = {}
	for id, c in pairs(uses or {}) do
		id = tonumber(id)
		if id and type(c) == "number" and c >= (minUses or 1) and ok(id) then list[#list + 1] = { id = id, c = c } end
	end
	table.sort(list, function(a, b)
		if a.c ~= b.c then return a.c > b.c end
		return a.id < b.id
	end)
	local out = {}
	for i = 1, math.min(n or 0, #list) do out[i] = list[i].id end
	return out
end

-- A key binding as a short label for a button corner: "SHIFT-1" -> "S-1", "CTRL-NUMPAD3" -> "C-N3".
local KEYS = {
	{ "SHIFT%-", "S-" }, { "CTRL%-", "C-" }, { "ALT%-", "A-" }, { "META%-", "M-" },
	{ "NUMPAD", "N" }, { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" }, { "BUTTON", "M" },
	{ "SPACE", "Sp" }, { "PAGEUP", "PU" }, { "PAGEDOWN", "PD" }, { "INSERT", "Ins" }, { "DELETE", "Del" },
	{ "HOME", "Hm" }, { "BACKSPACE", "Bs" },
}
function Parser.shortKey(key)
	if type(key) ~= "string" or key == "" then return "" end
	local s = key:upper()
	for _, r in ipairs(KEYS) do s = s:gsub(r[1], r[2]) end
	return s
end

-- Seconds left as a short label: 2h, 38m, 4:12, 42.
function Parser.fmtTime(sec)
	if type(sec) ~= "number" or sec <= 0 then return "" end
	if sec >= 3600 then return math.ceil(sec / 3600) .. "h" end
	if sec >= 600 then return math.ceil(sec / 60) .. "m" end
	local t = math.ceil(sec)
	if t >= 60 then return string.format("%d:%02d", math.floor(t / 60), t % 60) end
	return tostring(t)
end

-- Unit tests of the pure parts (no game calls): load only those files and check cases. check.js runs this after the
-- syntax check; %DIR% is the addon folder.
local dir = "%DIR%"
local ns = {}
assert(loadfile(dir .. "/Parser.lua"))("DocksForever", ns)
local P = ns.Parser

local bad = 0
local function case(got, want, what)
	local ok = got == want
	if not ok then bad = bad + 1 end
	print(string.format("%s %-44s -> %s%s", ok and "ok  " or "FAIL", what, tostring(got),
		ok and "" or ("   (expected " .. tostring(want) .. ")")))
end

-- scroll families and ranks
local fam, rank = P.scrollFamily("Scroll of Agility IV")
case(fam, "Scroll of Agility", "family of Scroll of Agility IV")
case(rank, 4, "rank of Scroll of Agility IV")
fam, rank = P.scrollFamily("Scroll of Liminal Passage")
case(fam, "Scroll of Liminal Passage", "a scroll without a rank keeps its name")
case(rank, 1, "a scroll without a rank is rank 1")
case(P.scrollFamily("Major Healing Potion"), nil, "a potion is not a scroll")
case(P.scrollFamily("Scrollwork Pendant"), nil, "'Scrollwork' is not a scroll")
case(P.scrollFamily("Forgotten Scrolls"), "Forgotten Scrolls", "the plural counts")
case(select(2, P.scrollFamily("Scroll of Spirit VIII")), 8, "rank VIII")

-- best scroll per family
local best = P.bestScrolls({
	{ id = 4425, name = "Scroll of Agility III", count = 3 },
	{ id = 10309, name = "Scroll of Agility IV", count = 4 },
	{ id = 10310, name = "Scroll of Strength IV", count = 0 },
	{ id = 4426, name = "Scroll of Strength III", count = 2 },
	{ id = 13446, name = "Major Healing Potion", count = 9 },
})
case(#best, 2, "two families on the shelf")
case(best[1].id, 10309, "Agility: rank IV wins over III")
case(best[2].id, 4426, "Strength: IV is used up, III shows")

-- ranks of anything (poisons): the highest one per kind
fam, rank = P.rankFamily("Instant Poison VI")
case(fam, "Instant Poison", "family of Instant Poison VI")
case(rank, 6, "rank of Instant Poison VI")
case(select(1, P.rankFamily("Dense Sharpening Stone")), "Dense Sharpening Stone", "a stone without a rank keeps its name")
case(P.weaponKind("Dense Sharpening Stone"), "Sharpening Stone", "kind of a stone")
case(P.weaponKind("Heavy Weightstone"), "Weightstone", "kind of a weightstone")
case(P.weaponKind("Lesser Wizard Oil"), P.weaponKind("Wizard Oil"), "oils of one kind")
case(P.weaponKind("Shadow Oil"), "Shadow Oil", "an oil of its own kind")
case(P.weaponKind("Instant Poison VI"), "Instant Poison", "kind of a poison")
local poisons = P.bestByFamily({
	{ id = 8928, name = "Instant Poison VI", count = 10 },
	{ id = 8927, name = "Instant Poison V", count = 5 },
	{ id = 3776, name = "Crippling Poison II", count = 3 },
}, P.rankFamily)
case(#poisons, 2, "two poison kinds")
case(poisons[1].id, 3776, "Crippling first (name order)")
case(poisons[2].id, 8928, "Instant: VI wins over V")

-- next missing scroll
local active = { [10309] = true }
local nxt, missing = P.nextScroll(best, function(s) return active[s.id] end)
case(nxt and nxt.id, 4426, "next scroll skips the buff you have")
case(missing, 1, "one scroll missing")
nxt, missing = P.nextScroll(best, function() return true end)
case(nxt, nil, "no next scroll when every buff is on")
case(missing, 0, "nothing missing")

-- most used
local top = P.topUsed({ [1] = 5, [2] = 9, [3] = 2, [4] = 9, [5] = 7 }, function(id) return id ~= 5 end, 3, 3)
case(table.concat(top, ","), "2,4,1", "most used first, ties by ID, filter and minimum")

-- key labels and times
case(P.shortKey("SHIFT-1"), "S-1", "SHIFT-1")
case(P.shortKey("CTRL-NUMPAD3"), "C-N3", "CTRL-NUMPAD3")
case(P.shortKey(nil), "", "no key")
case(P.fmtTime(42.2), "43", "42.2 s")
case(P.fmtTime(252), "4:12", "252 s")
case(P.fmtTime(60), "1:00", "60 s")
case(P.fmtTime(2280), "38m", "38 min")
case(P.fmtTime(3600), "1h", "1 hour")
case(P.fmtTime(0), "", "zero")

print(bad == 0 and "ALL UNIT CASES PASS" or (bad .. " UNIT CASE(S) FAILED"))
if bad > 0 then error("unit cases failed") end

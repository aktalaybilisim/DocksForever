local ADDON, ns = ...

-- The dock's looks: each one is a WoW era's own art, taken from the game itself (atlases and texture files the client
-- ships; nothing is copied into the addon). A look whose art this client lacks is not offered: WoW Forever has the art
-- of every expansion, Classic Era only some of it. Dock.lua paints the panels, buttons and dividers with them
-- (Settings > Görünüm, the dock's menu, /docks tema).
--
-- A look:
--   key, name = { tr, en }, from = { tr, en }: its name and the era its art comes from
--   panel, edge, rim, rimLow, slot, divider, bevel, shade: colours (the parts drawn by hand, and the fallback)
--   heavy: WoW Forever's own frame (heavybronze, drawn by Dock.lua)
--   button: "slot" (the bag bar's slot frame, copied from the game), "bar" (the action bars' icon frame), "classic"
--           (the old quick slot frame); none: a rim drawn in the look's colours
--   bar: the action bars' own dividers between the groups; split: one piece of art between them instead
--   frame: the border, drawn in a child frame at `scale` (the game's large art made small enough for a 52 px dock),
--          reaching `out` px past the panel's edge (negative: inside it). One of:
--     sliced = atlas                 one atlas that nine-slices itself
--     nine = { tl, tr, bl, br, top, bottom, left, right, x, y }: corners and tiled edges (a missing one is the top
--            left corner / the top or left edge, mirrored), corners moved x, y px outward
--     backdrop = { edge, size, bg, inset }: an old-style backdrop (texture files)
--     strip = a bar made of a strip with end caps (the pet battle and vehicle bars; see drawStrip)
--     alt = another frame for a client without this one
--     bg = { atlas | file, inset, colour }: the background, tiled (colour: a tint over it)
local Skins = {}
ns.Skins = Skins

local DIALOG = "Interface\\DialogFrame\\"

local function atlasInfo(name)
	if type(name) ~= "string" or not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
	local ok, info = pcall(C_Texture.GetAtlasInfo, name)
	return ok and info or nil
end
Skins.atlasInfo = atlasInfo

-- A texture file: missing only when the game says so (GetFileIDFromPath gives nil, or a negative id: a path it does
-- not know); without that API, assume it is there.
local function hasFile(path)
	if not GetFileIDFromPath then return true end
	local ok, id = pcall(GetFileIDFromPath, path)
	return not (ok and (id == nil or (type(id) == "number" and id < 0)))
end
Skins.hasFile = hasFile

-- The game's frames of each era (a corner and two tiles, mirrored into the others, like its NineSliceLayouts).
local function kit(corner, top, left, bg, x)
	return { tl = corner, top = top, left = left, x = x or 0, y = x or 0 }, bg
end
local HORDE, HORDE_BG = kit("HordeFrame-Corner-TopLeft", "_HordeFrameTile-Top", "!HordeFrameTile-Left", "UI-Frame-Horde-BackgroundTile", 6)
local ALLIANCE, ALLIANCE_BG = kit("AllianceFrameCorner-TopLeft", "_AllianceFrameTile-Top", "!AllianceFrameTile-Left",
	"UI-Frame-Alliance-BackgroundTile", 6)
local MARINE, MARINE_BG = kit("UI-Frame-Marine-Corner", "_UI-Frame-Marine-TileTop", "!UI-Frame-Marine-TileLeft",
	"UI-Frame-Marine-BackgroundTile", 6)
MARINE.tr, MARINE.bl, MARINE.br = "UI-Frame-Marine-CornerTopRight", "UI-Frame-Marine-CornerBottomLeft", "UI-Frame-Marine-CornerBottomRight"
MARINE.bottom, MARINE.right = "_UI-Frame-Marine-TileBottom", "!UI-Frame-Marine-TileRight"
local STONE, STONE_BG = kit("StoneFrameCorner-TopLeft", "_StoneFrameTile-Top", "!StoneFrameTile-Left", "ClassHall_StoneFrame-BackgroundTile")
local WOOD, WOOD_BG = kit("Garr_WoodFrameCorner", "_Garr_WoodFrameTile-Top", "!Garr_WoodFrameTile-Left", "Garr_WoodFrame-BackgroundTile")
-- Four corners and four edges of their own: prefix-CornerTopLeft..., _prefix-EdgeTop / EdgeBottom (Tile..., edge = "Tile"),
-- !prefix-EdgeLeft / EdgeRight.
local function full(prefix, x, edge)
	edge = edge or "Edge"
	return { tl = prefix .. "-CornerTopLeft", tr = prefix .. "-CornerTopRight", bl = prefix .. "-CornerBottomLeft",
		br = prefix .. "-CornerBottomRight", top = "_" .. prefix .. "-" .. edge .. "Top",
		bottom = "_" .. prefix .. "-" .. edge .. "Bottom", left = "!" .. prefix .. "-" .. edge .. "Left",
		right = "!" .. prefix .. "-" .. edge .. "Right", x = x or 0, y = x or 0 }
end
-- Measured in the art (its own pixels): band = the edge's opaque band, from its outer to its inner side (columns of
-- the left edge); crop = how far a corner's ornament reaches from its tip (see Skins.FIT)
local function measured(n, band, crop)
	n.band, n.crop = band, crop
	return n
end
HORDE.band, HORDE.crop = { 4, 26 }, 92
ALLIANCE.band, ALLIANCE.crop = { 4, 26 }, 36
MARINE.band, MARINE.crop = { 4, 26 }, 137
STONE.band, WOOD.band = { 0, 24 }, { 0, 24 }
local function covenant(name) return full(name .. "-NineSlice") end
local ORIBOS = measured(full("UI-Frame-Oribos", 6, "Tile"), { 4, 26 }, 64)
local ACHIEVEMENT = measured(full("achievement-wood-nineslice"), { 5, 24 })
-- The action bar's frame drawn from its pieces (a client without the one-piece frame: Classic Era)
local HUD = full("ui-hud-actionbar-frame-nineslice")

-- The bars made of a strip (sizes in their art's pixels; see drawStrip).
local OLD_BAR = "Interface\\MainMenuBar\\UI-MainMenuBar-Dwarf"
-- the old main bar: its plain stone strip (stretched, it has no seam to tile) with the stone pillar that stood
-- between the micro menu and the bags at each end and between the groups
local OLD_PILLAR = { file = OLD_BAR, coords = { 18 / 256, 38 / 256, 85 / 256, 128 / 256 }, w = 20, h = 43, reach = 8 }
local OLD_STRIP = { h = 43, bg = { file = OLD_BAR, coords = { 100 / 256, 1, 85 / 256, 128 / 256 } },
	side = { file = OLD_BAR, coords = OLD_PILLAR.coords, w = 20, h = 43 } }
-- and with its gryphons (Blizzard's: 128 px, 28 px over the bar's end, 3 px under it; here as large as they stood by
-- 36 px buttons)
local GRYPHON_STRIP = { h = OLD_STRIP.h, bg = OLD_STRIP.bg, side = OLD_STRIP.side,
	cap = { file = "Interface\\MainMenuBar\\UI-MainMenuBar-EndCap-Dwarf", coords = { 0, 1, 0, 1 }, w = 128, h = 128,
		out = 100, y = -3, left = true, scale = 36 / 43, layer = "OVERLAY" } }
local VEHICLE = "Interface\\Vehicles\\UI-Vehicles-Endcap"
local ORGANIC = "Interface\\Vehicles\\UI-Vehicles-Elements-Organic"
-- the pet battle bar as Blizzard drew it (Blizzard_PetBattleUI's BottomFrame): its buttons (52 px) centred on the
-- strip's row 79 in their dark band (78 px); the dock is that band, the leather and its stone lip reach above it, its
-- red stone lip closes it 7.5 px under it (the strip is 124 px)
local PET_STRIP = { h = 75, above = 41.5, below = 7.5, bg = { atlas = "_BattleBar-Mid" },
	band = { mid = "_BattleBar-ButtonBGMid", cap = "BattleBar-ButtonBG-EndCap", capW = 24, h = 78, inset = 4 },
	-- its ends (not ornaments: they close the strip): the tusked posts, whole, from the strip's top, 50 px out
	cap = { atlas = "BattleBar-EndCap", w = 127, h = 125, out = 50, top = true, keep = true } }
local VEHICLE_STRIP = { h = 85, bg = { file = VEHICLE, coords = { 0, 1, 0.68359375, 1 }, tile = 256 },
	top = { file = "Interface\\Vehicles\\UI-Vehicle-Frame-Border", coords = { 0, 1, 0, 1 }, tile = 64, h = 16, y = 11 },
	bottom = { file = "Interface\\Vehicles\\UI-Vehicle-Frame-Border", coords = { 0, 1, 0, 1 }, tile = 64, h = 16, y = 3 },
	side = { file = VEHICLE, coords = { 0.50390625, 0.59765625, 0.30859375, 0.68359375 }, w = 24, h = 96 },
	cap = { file = VEHICLE, coords = { 0, 0.55078125, 0, 0.2890625 }, w = 141, h = 74, out = 140, left = true, under = true, scale = 0.75 } }
local ORGANIC_STRIP = { h = 85, bg = { file = ORGANIC, coords = { 0, 1, 0.68359375, 1 }, tile = 256 },
	top = { file = "Interface\\Vehicles\\UI-Vehicle-Frame-Border-Organic", coords = { 0, 1, 0, 1 }, tile = 473 / 8.3125, h = 16, y = 10 },
	side = { file = ORGANIC, coords = { 0.93359375, 1, 0.3515625, 0.6796875 }, w = 17, h = 84 },
	cap = { file = "Interface\\Vehicles\\UI-Vehicles-Endcap-Organic-bottle", coords = { 0, 0.4453125, 0, 1 }, w = 114, h = 128,
		out = 90, y = -15, left = true, under = true, scale = 0.75 } }

-- a strip look's frame on any other panel (a menu, a drawer, a dock of several rows or standing upright): a tooltip's
-- frame in the look's colours
local PLAIN = { backdrop = { edge = "Interface\\Tooltips\\UI-Tooltip-Border", size = 16,
	bg = "Interface\\Tooltips\\UI-Tooltip-Background", inset = 4 } }

local BIG = 0.16 -- the expansions' large frames (166 px corners): about 27 px corners on the dock

Skins.LIST = {
	{ key = "forever", name = { "Forever", "Forever" }, from = { "WoW Forever'ın kendi arayüzü", "WoW Forever's own UI" },
		panel = { 0.09, 0.063, 0.04, 0.94 }, edge = { 0.6, 0.45, 0.26, 1 },
		bevel = { outer = { 0, 0, 0, 0.9 }, light = { 0.86, 0.7, 0.44, 1 }, dark = { 0.46, 0.33, 0.18, 1 },
			inner = { 0.2, 0.13, 0.07, 1 } },
		shade = { 0.38, 0.26, 0.15 },
		rim = { 0.66, 0.5, 0.29 }, rimLow = { 0.34, 0.23, 0.12 },
		slot = { 0.06, 0.045, 0.03 }, divider = { 0.62, 0.47, 0.27, 0.45 },
		button = "slot", heavy = true },
	{ key = "bar", name = { "Aksiyon barı", "Action bar" }, from = { "Oyunun kendi aksiyon barı", "The game's own action bar" },
		panel = { 0.04, 0.04, 0.04, 0.85 }, edge = { 0.5, 0.42, 0.3, 1 }, rim = { 0.5, 0.42, 0.3 },
		slot = { 0.05, 0.05, 0.05 }, divider = { 0.55, 0.47, 0.33, 0.5 },
		button = "bar", bar = true,
		frame = { sliced = "UI-HUD-ActionBar-Frame", scale = 0.8, out = -2,
			alt = { nine = HUD, scale = 0.8, out = -2 } } },
	{ key = "classic", name = { "Klasik", "Classic" }, from = { "Vanilla (2004): diyalog penceresi", "Vanilla (2004): the dialog box" },
		panel = { 1, 1, 1, 1 }, edge = { 1, 1, 1, 1 }, rim = { 0.55, 0.55, 0.55 },
		slot = { 0.04, 0.04, 0.04 }, divider = { 0.7, 0.7, 0.7, 0.4 },
		button = "classic",
		frame = { backdrop = { edge = DIALOG .. "UI-DialogBox-Border", size = 16, bg = DIALOG .. "UI-DialogBox-Background-Dark",
			inset = 4, band = { 4.5, 12, 32 } }, out = 2 } },
	{ key = "gold", name = { "Klasik altın", "Classic gold" }, from = { "Vanilla (2004): altın çerçeve", "Vanilla (2004): the gold frame" },
		panel = { 1, 1, 1, 1 }, edge = { 1, 1, 1, 1 }, rim = { 0.75, 0.6, 0.25 },
		slot = { 0.04, 0.035, 0.02 }, divider = { 0.85, 0.68, 0.25, 0.45 },
		button = "classic",
		frame = { backdrop = { edge = DIALOG .. "UI-DialogBox-Gold-Border", size = 16, bg = DIALOG .. "UI-DialogBox-Background-Dark",
			inset = 4, band = { 4.5, 12, 32 } }, out = 2 } },
	{ key = "tooltip", name = { "Klasik ipucu", "Classic tooltip" }, from = { "Vanilla (2004): ipucu kutusu", "Vanilla (2004): the tooltip" },
		panel = { 0.09, 0.09, 0.19, 0.92 }, edge = { 1, 1, 1, 1 }, rim = { 0.5, 0.5, 0.6 },
		slot = { 0.03, 0.03, 0.08 }, divider = { 0.6, 0.6, 0.75, 0.4 },
		button = "classic",
		frame = { backdrop = { edge = "Interface\\Tooltips\\UI-Tooltip-Border", size = 16, bg = "Interface\\Tooltips\\UI-Tooltip-Background",
			inset = 4, band = { 2, 5, 16 } }, out = 2 } },
	{ key = "oldbar", name = { "Eski ana bar", "Old main bar" }, from = { "Vanilla (2004): cüce ana barı", "Vanilla (2004): the dwarven main bar" },
		panel = { 0.07, 0.066, 0.06, 0.96 }, edge = { 0.5, 0.48, 0.44, 1 }, rim = { 0.5, 0.48, 0.44 },
		slot = { 0.05, 0.05, 0.05 }, divider = { 0.55, 0.53, 0.5, 0.45 },
		button = "socket", split = OLD_PILLAR,
		frame = { strip = OLD_STRIP } },
	{ key = "gryphon", name = { "Grifonlu ana bar", "Main bar with gryphons" }, from = { "Vanilla (2004): cüce ana barı, grifonlarıyla", "Vanilla (2004): the dwarven main bar, with its gryphons" },
		panel = { 0.07, 0.066, 0.06, 0.96 }, edge = { 0.5, 0.48, 0.44, 1 }, rim = { 0.5, 0.48, 0.44 },
		slot = { 0.05, 0.05, 0.05 }, divider = { 0.55, 0.53, 0.5, 0.45 },
		button = "socket", split = OLD_PILLAR,
		frame = { strip = GRYPHON_STRIP } },
	{ key = "wrath", name = { "Başarım ahşabı", "Achievement wood" }, from = { "Wrath of the Lich King: başarımlar", "Wrath of the Lich King: achievements" },
		panel = { 0.12, 0.08, 0.05, 0.95 }, edge = { 0.6, 0.45, 0.26, 1 }, rim = { 0.6, 0.45, 0.26 },
		slot = { 0.06, 0.04, 0.02 }, divider = { 0.7, 0.52, 0.3, 0.45 },
		button = "classic",
		frame = { nine = ACHIEVEMENT, scale = 0.3, out = 3,
			bg = { colour = { 0.1, 0.07, 0.04, 0.95 }, inset = 6 },
			alt = { backdrop = { edge = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder", size = 32,
				bg = DIALOG .. "UI-DialogBox-Background-Dark", inset = 8 }, out = 4 } } },
	{ key = "vehicle", name = { "Kuşatma aracı", "Siege vehicle" }, from = { "Wrath of the Lich King: araç barı", "Wrath of the Lich King: the vehicle bar" },
		panel = { 0.08, 0.08, 0.09, 0.95 }, edge = { 0.55, 0.55, 0.58, 1 }, rim = { 0.55, 0.55, 0.58 },
		slot = { 0.04, 0.04, 0.05 }, divider = { 0.6, 0.6, 0.62, 0.45 },
		button = "classic", split = { file = VEHICLE, coords = { 0.50390625, 0.59765625, 0.30859375, 0.68359375 }, w = 24, h = 96 },
		frame = { strip = VEHICLE_STRIP, scale = 0.6 } },
	{ key = "organic", name = { "Doğal araç", "Natural vehicle" }, from = { "Wrath of the Lich King: canlı araç barı", "Wrath of the Lich King: the natural vehicle bar" },
		panel = { 0.1, 0.07, 0.05, 0.95 }, edge = { 0.55, 0.42, 0.28, 1 }, rim = { 0.55, 0.42, 0.28 },
		slot = { 0.05, 0.035, 0.02 }, divider = { 0.6, 0.45, 0.3, 0.45 },
		button = "classic", split = { file = ORGANIC, coords = { 0.93359375, 1, 0.3515625, 0.6796875 }, w = 17, h = 84 },
		frame = { strip = ORGANIC_STRIP, scale = 0.6 } },
	{ key = "petbattle", name = { "Evcil hayvan savaşı", "Pet battle" }, from = { "Mists of Pandaria: pet savaşı barı", "Mists of Pandaria: the pet battle bar" },
		panel = { 0.12, 0.04, 0.03, 0.95 }, edge = { 0.6, 0.45, 0.25, 1 }, rim = { 0.6, 0.45, 0.25 },
		slot = { 0.06, 0.02, 0.02 }, divider = { 0.65, 0.5, 0.3, 0.45 },
		button = "bar", split = { atlas = "BattleBar-ButtonBG-Divider", w = 27, h = 81, reach = 10 },
		frame = { strip = PET_STRIP, scale = 0.42 } },
	{ key = "draenor", name = { "Garnizon", "Garrison" }, from = { "Warlords of Draenor: garnizon", "Warlords of Draenor: the garrison" },
		panel = { 0.12, 0.08, 0.05, 0.95 }, edge = { 0.55, 0.4, 0.24, 1 }, rim = { 0.55, 0.4, 0.24 },
		slot = { 0.06, 0.04, 0.02 }, divider = { 0.62, 0.45, 0.26, 0.5 },
		button = "bar", bar = true,
		frame = { nine = WOOD, scale = 0.4, out = 3, bg = { atlas = WOOD_BG, inset = 6 } } },
	{ key = "legion", name = { "Sınıf salonu", "Class hall" }, from = { "Legion: sınıf salonu taşı", "Legion: the class hall stone" },
		panel = { 0.08, 0.08, 0.08, 0.95 }, edge = { 0.55, 0.55, 0.55, 1 }, rim = { 0.55, 0.55, 0.55 },
		slot = { 0.04, 0.04, 0.04 }, divider = { 0.65, 0.65, 0.65, 0.45 },
		button = "bar", bar = true,
		frame = { nine = STONE, scale = 0.4, out = 3, bg = { atlas = STONE_BG, inset = 6 } } },
	{ key = "horde", name = { "Horde", "Horde" }, from = { "Battle for Azeroth: savaş masası", "Battle for Azeroth: the war table" },
		panel = { 0.1, 0.04, 0.03, 0.95 }, edge = { 0.6, 0.25, 0.15, 1 }, rim = { 0.6, 0.3, 0.2 },
		slot = { 0.06, 0.02, 0.02 }, divider = { 0.7, 0.35, 0.2, 0.5 },
		button = "bar", bar = true,
		frame = { nine = HORDE, scale = BIG, out = 2, bg = { atlas = HORDE_BG, inset = 4 }, deco = { kind = "wyvern" } } },
	{ key = "alliance", name = { "Alliance", "Alliance" }, from = { "Battle for Azeroth: savaş masası", "Battle for Azeroth: the war table" },
		panel = { 0.04, 0.06, 0.12, 0.95 }, edge = { 0.75, 0.6, 0.3, 1 }, rim = { 0.6, 0.5, 0.3 },
		slot = { 0.02, 0.03, 0.07 }, divider = { 0.75, 0.6, 0.3, 0.45 },
		button = "bar", bar = true,
		frame = { nine = ALLIANCE, scale = BIG, out = 2, bg = { atlas = ALLIANCE_BG, inset = 4 }, deco = { kind = "gryphon" } } },
	{ key = "kultiras", name = { "Kul Tiras", "Kul Tiras" }, from = { "Battle for Azeroth: Kul Tiras donanması", "Battle for Azeroth: the Kul Tiran navy" },
		panel = { 0.05, 0.08, 0.1, 0.95 }, edge = { 0.6, 0.5, 0.3, 1 }, rim = { 0.55, 0.47, 0.3 },
		slot = { 0.02, 0.04, 0.05 }, divider = { 0.65, 0.55, 0.35, 0.45 },
		button = "bar", bar = true,
		frame = { nine = MARINE, scale = BIG, out = 2, bg = { atlas = MARINE_BG, inset = 4 } } },
	{ key = "azerite", name = { "Azerite", "Azerite" }, from = { "Battle for Azeroth: Azerite ipucu", "Battle for Azeroth: the Azerite tooltip" },
		panel = { 0.06, 0.05, 0.08, 0.95 }, edge = { 0.75, 0.6, 0.35, 1 }, rim = { 0.65, 0.52, 0.35 },
		slot = { 0.03, 0.02, 0.05 }, divider = { 0.75, 0.6, 0.35, 0.45 },
		button = "bar", bar = true,
		frame = { nine = measured(full("tooltip-azerite-nineslice"), { 3, 9 }, 18), scale = 0.6, out = 3,
			bg = { atlas = "tooltip-azerite-nineslice-center", inset = 6 } } },
	{ key = "corrupted", name = { "Yozlaşma", "Corruption" }, from = { "Battle for Azeroth: N'Zoth'un yozlaşması", "Battle for Azeroth: N'Zoth's corruption" },
		panel = { 0.05, 0.03, 0.07, 0.95 }, edge = { 0.6, 0.35, 0.75, 1 }, rim = { 0.55, 0.35, 0.7 },
		slot = { 0.03, 0.01, 0.04 }, divider = { 0.6, 0.35, 0.75, 0.45 },
		button = "bar", bar = true,
		frame = { nine = measured(full("tooltip-corrupted-nineslice"), { 3, 9 }, 18), scale = 0.6, out = 3,
			bg = { atlas = "tooltip-corrupted-nineslice-center", inset = 6 } } },
	{ key = "oribos", name = { "Oribos", "Oribos" }, from = { "Shadowlands: Oribos", "Shadowlands: Oribos" },
		panel = { 0.05, 0.06, 0.08, 0.95 }, edge = { 0.7, 0.62, 0.45, 1 }, rim = { 0.6, 0.55, 0.42 },
		slot = { 0.03, 0.03, 0.04 }, divider = { 0.7, 0.62, 0.45, 0.45 },
		button = "bar", bar = true,
		frame = { nine = ORIBOS, scale = BIG, out = 2, bg = { atlas = "UI-Frame-Oribos-BackgroundTile", inset = 4 } } },
	{ key = "venthyr", name = { "Venthyr", "Venthyr" }, from = { "Shadowlands: Venthyr", "Shadowlands: Venthyr" },
		panel = { 0.1, 0.03, 0.04, 0.95 }, edge = { 0.6, 0.2, 0.2, 1 }, rim = { 0.55, 0.2, 0.2 },
		slot = { 0.05, 0.01, 0.02 }, divider = { 0.65, 0.25, 0.25, 0.5 },
		button = "bar", bar = true,
		frame = { nine = measured(covenant("Venthyr"), { 4, 26 }, 57), scale = BIG, out = 2, bg = { atlas = "Venthyr-NineSlice-Center", inset = 4 } } },
	{ key = "nightfae", name = { "Night Fae", "Night Fae" }, from = { "Shadowlands: Night Fae", "Shadowlands: Night Fae" },
		panel = { 0.04, 0.05, 0.12, 0.95 }, edge = { 0.4, 0.45, 0.8, 1 }, rim = { 0.4, 0.45, 0.75 },
		slot = { 0.02, 0.02, 0.06 }, divider = { 0.45, 0.5, 0.85, 0.45 },
		button = "bar", bar = true,
		frame = { nine = measured(covenant("NightFae"), { 6, 27 }, 141), scale = BIG, out = 2, bg = { atlas = "NightFae-NineSlice-Center", inset = 4 } } },
	{ key = "necrolord", name = { "Necrolord", "Necrolord" }, from = { "Shadowlands: Necrolord", "Shadowlands: Necrolord" },
		panel = { 0.04, 0.08, 0.05, 0.95 }, edge = { 0.45, 0.65, 0.4, 1 }, rim = { 0.45, 0.6, 0.4 },
		slot = { 0.02, 0.04, 0.02 }, divider = { 0.5, 0.7, 0.45, 0.45 },
		button = "bar", bar = true,
		frame = { nine = measured(covenant("Necrolord"), { 4, 26 }, 88), scale = BIG, out = 2, bg = { atlas = "Necrolord-NineSlice-Center", inset = 4 } } },
	{ key = "maw", name = { "Maw", "The Maw" }, from = { "Shadowlands: Maw", "Shadowlands: the Maw" },
		panel = { 0.04, 0.05, 0.06, 0.95 }, edge = { 0.55, 0.6, 0.65, 1 }, rim = { 0.5, 0.55, 0.6 },
		slot = { 0.02, 0.03, 0.03 }, divider = { 0.55, 0.6, 0.65, 0.45 },
		button = "bar", bar = true,
		frame = { nine = measured(full("tooltip-maw-nineslice"), { 3, 9 }, 18), scale = 0.6, out = 3,
			bg = { atlas = "tooltip-maw-nineslice-center", inset = 6 } } },
	{ key = "plunderstorm", name = { "Plunderstorm", "Plunderstorm" }, from = { "Plunderstorm (2024): korsan barı", "Plunderstorm (2024): the pirate bar" },
		panel = { 0.08, 0.06, 0.05, 0.95 }, edge = { 0.7, 0.55, 0.3, 1 }, rim = { 0.65, 0.5, 0.3 },
		slot = { 0.04, 0.03, 0.02 }, divider = { 0.7, 0.55, 0.3, 0.45 },
		button = "plunder",
		frame = { nine = measured(full("plunderstorm-nineslice"), { 7, 21 }, 122), scale = BIG, out = 2, bg = { colour = { 0.08, 0.06, 0.05, 0.95 }, inset = 4 },
			alt = { bg = { colour = { 0.08, 0.06, 0.05, 0.95 } } } } },
	{ key = "tww", name = { "The War Within", "The War Within" }, from = { "The War Within: Khaz Algar", "The War Within: Khaz Algar" },
		panel = { 0.07, 0.06, 0.05, 0.95 }, edge = { 0.7, 0.55, 0.3, 1 }, rim = { 0.62, 0.5, 0.3 },
		slot = { 0.04, 0.03, 0.02 }, divider = { 0.7, 0.55, 0.3, 0.45 },
		button = "bar", bar = true,
		frame = { sliced = "ui-frame-thewarwithin-border-small", scale = 0.2, out = 3,
			bg = { atlas = "ui-frame-thewarwithin-backgroundtile", inset = 10 } } },
	{ key = "midnight", name = { "Midnight", "Midnight" }, from = { "Midnight: Quel'Thalas", "Midnight: Quel'Thalas" },
		panel = { 0.06, 0.04, 0.1, 0.95 }, edge = { 0.75, 0.6, 0.35, 1 }, rim = { 0.65, 0.52, 0.35 },
		slot = { 0.03, 0.02, 0.05 }, divider = { 0.75, 0.6, 0.35, 0.45 },
		button = "bar", bar = true,
		frame = { sliced = "ui-frame-midnight-border", scale = 0.15, out = 3,
			bg = { atlas = "ui-frame-midnight-backgroundtile", inset = 12 } } },
	{ key = "bronze", name = { "Bronz", "Bronze" }, from = { "Sade: bronz kenarlı koyu panel", "Plain: a dark panel with bronze edges" },
		panel = { 0.03, 0.03, 0.03, 0.8 }, edge = { 0.48, 0.38, 0.23, 1 }, rim = { 0.48, 0.38, 0.23 },
		slot = { 0.08, 0.08, 0.08 }, divider = { 0.48, 0.38, 0.23, 0.6 } },
	{ key = "navy", name = { "Lacivert", "Navy" }, from = { "Sade: Portal Forever gibi", "Plain: like Portal Forever" },
		panel = { 0.04, 0.06, 0.12, 0.93 }, edge = { 0.72, 0.58, 0.3, 1 }, rim = { 0.42, 0.34, 0.2 },
		slot = { 0.05, 0.07, 0.12 }, divider = { 0.72, 0.58, 0.3, 0.45 } },
}
Skins.BY, Skins.KEYS = {}, {}
for _, s in ipairs(Skins.LIST) do
	Skins.BY[s.key] = s
	Skins.KEYS[#Skins.KEYS + 1] = s.key
end

-- The first atlas or file of a frame this client lacks; nil when it has them all.
local function lacks(fr)
	if not fr then return nil end
	local function a(n) return n ~= nil and atlasInfo(n) == nil end
	if a(fr.sliced) then return fr.sliced end
	if fr.nine then
		for _, k in ipairs({ "tl", "tr", "bl", "br", "top", "bottom", "left", "right" }) do
			if a(fr.nine[k]) then return fr.nine[k] end
		end
	end
	local b = fr.backdrop
	if b and not hasFile(b.edge) then return b.edge end
	if b and b.bg and not hasFile(b.bg) then return b.bg end
	if fr.bg and a(fr.bg.atlas) then return fr.bg.atlas end
	if fr.bg and fr.bg.file and not hasFile(fr.bg.file) then return fr.bg.file end
	if fr.strip then
		for _, k in ipairs({ "bg", "top", "bottom", "side", "cap" }) do
			local p = fr.strip[k]
			if p and a(p.atlas) then return p.atlas end
			if p and p.file and not hasFile(p.file) then return p.file end
		end
	end
	return nil
end
local function frameOk(fr) return lacks(fr) == nil end

-- /docks doku: what look s lacks in this client (its own frame's first missing piece).
function Skins.missing(s)
	if type(s) == "string" then s = Skins.BY[s] end
	if not s then return nil end
	if s.button == "classic" and not hasFile("Interface\\Buttons\\UI-Quickslot2") then return "Interface\\Buttons\\UI-Quickslot2" end
	if s.button == "socket" and not Skins.socketButton() then return OLD_BAR end
	if s.button == "plunder" and not Skins.plunderButton() then return "plunderstorm-actionbar-slot-border" end
	return lacks(s.frame)
end

-- The frame this client can draw for a look (its own or its alt); false: none.
local chosen = {}
function Skins.frameOf(s)
	if not (s and s.frame) then return nil end
	if chosen[s.key] == nil then
		local fr = s.frame
		while fr and not frameOk(fr) do fr = fr.alt end
		chosen[s.key] = fr or false
	end
	return chosen[s.key] or nil
end

-- A look this client can show: its frame's art is there (the plain looks always are; "forever" draws its own bevel
-- without the game's frame).
function Skins.ok(s)
	if type(s) == "string" then s = Skins.BY[s] end
	if not s then return false end
	if s.frame and not Skins.frameOf(s) then return false end
	if s.button == "classic" and not hasFile("Interface\\Buttons\\UI-Quickslot2") then return false end
	if s.button == "socket" and not Skins.socketButton() then return false end
	if s.button == "plunder" and not Skins.plunderButton() then return false end
	return true
end

function Skins.available()
	local out = {}
	for _, s in ipairs(Skins.LIST) do
		if Skins.ok(s) then out[#out + 1] = s end
	end
	return out
end

-- The game's re-read (a client whose art loads late): forget what was found.
function Skins.forget()
	chosen = {}
	Skins.barCache, Skins.classicCache, Skins.socketCache, Skins.plunderCache = nil, nil, nil, nil
end

-- /docks tema <name>: a look by its key or either of its names, spaces and case ignored.
function Skins.find(name)
	if type(name) ~= "string" then return nil end
	local n = name:lower():gsub("[%s%-_']", "")
	local alias = { oyun = "forever", ui = "forever", bronz = "bronze", lacivert = "navy", vanilla = "classic",
		klasik = "classic", altin = "gold", ipucu = "tooltip", wotlk = "wrath", wod = "draenor", garnizon = "draenor",
		bfa = "horde", sl = "oribos", warwithin = "tww", aksiyon = "bar", aksiyonbari = "bar", actionbar = "bar",
		eskibar = "oldbar", anabar = "oldbar", grifon = "gryphon", grifonlu = "gryphon", arac = "vehicle", kusatma = "vehicle", pet = "petbattle",
		petsavasi = "petbattle", yozlasma = "corrupted", plunder = "plunderstorm" }
	if alias[n] then return alias[n] end
	for _, s in ipairs(Skins.LIST) do
		if n == s.key or n == s.name[1]:lower():gsub("[%s%-_']", "") or n == s.name[2]:lower():gsub("[%s%-_']", "") then
			return s.key
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Drawing a frame

local function piece(art, key, layer, sub)
	local t = art.tex[key]
	if not t then
		t = art:CreateTexture(nil, layer or "BORDER", nil, sub or 0)
		art.tex[key] = t
	elseif t.SetDrawLayer then -- one look's piece reused by another: in that look's layer (a gryphon stayed under
		t:SetDrawLayer(layer or "BORDER", sub or 0) -- the bar where a vehicle's end cap had been)
	end
	t:ClearAllPoints()
	t:SetVertexColor(1, 1, 1, 1)
	t:Show()
	return t
end

-- An atlas on a texture, mirrored first where asked (the game's NineSlice does the same: the texture coordinates
-- before the atlas), tiled where the atlas tiles.
local function atlasOn(t, name, flipH, flipV, natural)
	t:SetTexCoord(flipH and 1 or 0, flipH and 0 or 1, flipV and 1 or 0, flipV and 0 or 1)
	local info = atlasInfo(name)
	if t.SetHorizTile then t:SetHorizTile(info and info.tilesHorizontally or false) end
	if t.SetVertTile then t:SetVertTile(info and info.tilesVertically or false) end
	if t.SetAtlas then pcall(t.SetAtlas, t, name, natural) end
end

-- Part of an atlas on t: from fx0 to fx1 of its width and fy0 to fy1 of its height (0 to 1), mirrored where asked.
-- False when the client does not say where the atlas sits in its file.
local function atlasPart(t, name, fx0, fx1, fy0, fy1, flipH, flipV)
	local info = atlasInfo(name)
	if not (info and info.file and info.leftTexCoord and info.rightTexCoord and info.topTexCoord and info.bottomTexCoord) then
		return false
	end
	local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local u0, u1 = l + (r - l) * fx0, l + (r - l) * fx1
	local v0, v1 = top + (bottom - top) * fy0, top + (bottom - top) * fy1
	if flipH then u0, u1 = u1, u0 end
	if flipV then v0, v1 = v1, v0 end
	t:SetTexture(info.file, "CLAMP", "CLAMP")
	if t.SetHorizTile then t:SetHorizTile(false) end
	if t.SetVertTile then t:SetVertTile(false) end
	t:SetTexCoord(u0, u1, v0, v1)
	return true
end

-- Every framed look in WoW Forever's own box on a dock (its heavy bronze frame, measured in the game): the frame's band
-- starting `inset` px inside the panel's padding (a dock's 8 px: 3 px inside its edge), at most `band` px thick. A
-- frame is never drawn larger than its look's own scale (made larger, a thin frame turns heavy and its small art
-- coarse); one with a thicker band is made smaller. Its corners are kept to their ornament where they would not fit.
-- Only where the game has Forever's frame (Dock.lua sets fitOn), on panels that hold buttons (a dock, a drawer, the
-- quest bar: their skinPad), and for the frames measured (see `measured`; a frame that slices itself keeps its own).
Skins.FIT = { band = 6.5, inset = 5 }

-- The frame's scale k, how far it reaches past the panel's edge (out, in the panel's pixels; negative: inside) and
-- where its background starts (inset, in the art's pixels); edge: a backdrop's edge size. Nil: the look's own numbers.
local function fitOf(fr, pad)
	local F = Skins.fitOn and Skins.FIT
	if not (F and type(pad) == "number") then return nil end
	local want = pad - F.inset
	local n, bd = fr.nine, fr.backdrop
	if n and n.band then
		local x = n.x or 0
		local k = math.min(F.band / (n.band[2] - n.band[1]), fr.scale or 1)
		return { k = k, out = (n.band[1] - x) * k - want, inset = (n.band[1] + n.band[2]) / 2 - x }
	elseif bd and bd.band then
		local b = bd.band
		local edge = math.min(F.band * b[3] / (b[2] - b[1]), bd.size or 16)
		return { k = 1, out = b[1] * edge / b[3] - want, edge = edge, inset = (b[1] + b[2]) / 2 * edge / b[3] }
	end
	return nil
end
Skins.fitOf = fitOf

-- A fitted frame's corners: kept to their ornament (crop px from the tip), and to half the frame so they do not meet
local function layNine(art)
	local n = art.nine
	if not (n and n.crop and art.GetWidth) then return end
	local w, h = art:GetWidth(), art:GetHeight()
	if not (type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then return end
	local x = n.x or 0
	local cx, cy = math.min(n.crop, w / 2 + x), math.min(n.crop, h / 2 + x)
	local tex = art.tex
	-- each corner: its own atlas's outer corner, or the top left one's mirrored
	local function corner(t, own, right, bottom)
		local name = own or n.tl
		local info = atlasInfo(name)
		if not (info and info.width and info.width > 0 and info.height and info.height > 0) then return false end
		local fx, fy = math.min(1, cx / info.width), math.min(1, cy / info.height)
		local ok
		if own then
			ok = atlasPart(t, name, right and 1 - fx or 0, right and 1 or fx, bottom and 1 - fy or 0, bottom and 1 or fy)
		else
			ok = atlasPart(t, name, 0, fx, 0, fy, right, bottom)
		end
		if ok then t:SetSize(math.min(cx, info.width), math.min(cy, info.height)) end
		return ok
	end
	corner(tex.tl, nil, false, false)
	corner(tex.tr, n.tr, true, false)
	corner(tex.bl, n.bl, false, true)
	corner(tex.br, n.br, true, true)
end

local function drawNine(art, n)
	local x, y = n.x or 0, n.y or 0
	local tl = piece(art, "tl")
	atlasOn(tl, n.tl, false, false, true)
	tl:SetPoint("TOPLEFT", art, "TOPLEFT", -x, y)
	local tr = piece(art, "tr")
	atlasOn(tr, n.tr or n.tl, not n.tr, false, true)
	tr:SetPoint("TOPRIGHT", art, "TOPRIGHT", x, y)
	local bl = piece(art, "bl")
	atlasOn(bl, n.bl or n.tl, false, not n.bl, true)
	bl:SetPoint("BOTTOMLEFT", art, "BOTTOMLEFT", -x, -y)
	local br = piece(art, "br")
	atlasOn(br, n.br or n.tl, not n.br, not n.br, true)
	br:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", x, -y)
	local top = piece(art, "top", "BORDER", -1)
	atlasOn(top, n.top, false, false, true)
	top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
	top:SetPoint("TOPRIGHT", tr, "TOPLEFT")
	local bottom = piece(art, "bottom", "BORDER", -1)
	atlasOn(bottom, n.bottom or n.top, false, not n.bottom, true)
	bottom:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT")
	bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
	local left = piece(art, "left", "BORDER", -1)
	atlasOn(left, n.left, false, false, true)
	left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
	left:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
	local right = piece(art, "right", "BORDER", -1)
	atlasOn(right, n.right or n.left, not n.right, false, true)
	right:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
	right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
end

-- A bar made of a strip (the game's pet battle and vehicle bars). Sizes are in the source art's pixels, `h` of them
-- standing for the panel's height (`above` and `below` more of the strip reaching past its top and bottom edges):
--   bg      the strip, tiled across: an atlas, or a file + coords (one tile) + tile (a tile's width)
--   top, bottom  a border along that edge, tiled across: file + coords + tile, h, y (how far it passes the edge)
--   band    a darker band behind the buttons, centred on them: mid (a tiled atlas), cap (its ends: the right one,
--           mirrored on the left), capW, h, inset (from the strip's ends)
--   side    a piece on each end, centred on the edge: file + coords, w, h, y (from the bottom)
--   cap     the end caps (an ornament: Settings > Look can hide them): an atlas or a file + coords, w, h, out (how far
--           past the end), y (from the bottom; top: from the strip's top), left (the art is the left cap: the right one
--           mirrors it), right (an atlas of its own for the right one), scale, layer, under (under the strip)
-- A strip is drawn on a dock of one row only (see Skins.paint); the ends and caps show when it is long, and a cap that
-- would leave the screen does not show (a dock against the left edge keeps its right cap).
local function stripPart(t, p, flipH)
	if p.atlas then
		atlasOn(t, p.atlas, flipH, false, false)
		return
	end
	if p.tile then t:SetTexture(p.file, "REPEAT", "CLAMP") else t:SetTexture(p.file) end
	if t.SetHorizTile then t:SetHorizTile(false) end
	if t.SetVertTile then t:SetVertTile(false) end
	local c = p.coords
	if flipH then t:SetTexCoord(c[2], c[1], c[3], c[4]) else t:SetTexCoord(c[1], c[2], c[3], c[4]) end
end

-- Whether art's piece from x0 to x1 (art units from its left edge) stays on the screen; true while that is unknown.
local function onScreen(art, x0, x1)
	local l = art.GetLeft and art:GetLeft()
	local k = art.GetEffectiveScale and art:GetEffectiveScale()
	local sw = GetScreenWidth and GetScreenWidth()
	local ui = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
	if not (type(l) == "number" and type(k) == "number" and type(sw) == "number" and type(ui) == "number" and sw > 0) then
		return true
	end
	return (l + x0) * k >= -2 and (l + x1) * k <= sw * ui + 2
end

-- Rows r0 to r1 of an atlas (of its own height) on t, from the atlas's file, mirrored where asked; tile: it repeats
-- across (layStrip sets how often). False when the client does not say where the atlas sits in its file.
local function atlasRows(t, name, r0, r1, flipH, flipV, tile)
	local info = atlasInfo(name)
	if not (info and info.file and info.leftTexCoord and info.height and info.height > 0) then return false end
	local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local y0, y1 = top + (bottom - top) * r0 / info.height, top + (bottom - top) * r1 / info.height
	if flipV then y0, y1 = y1, y0 end
	-- a tile repeats the whole file across: only an atlas as wide as its file can
	local wrap = tile and math.abs(l) < 0.001 and math.abs(r - 1) < 0.001
	t:SetTexture(info.file, wrap and "REPEAT" or "CLAMP", "CLAMP")
	if t.SetHorizTile then t:SetHorizTile(false) end
	if t.SetVertTile then t:SetVertTile(false) end
	t.rows = { l = flipH and r or l, r = flipH and l or r, y0 = y0, y1 = y1, wrap = wrap, w = info.width }
	t:SetTexCoord(t.rows.l, t.rows.r, y0, y1)
	return true
end

local function layStrip(art)
	local st = art.strip
	if not (st and art.GetWidth) then return end
	local w, h = art:GetWidth(), art:GetHeight()
	if not (type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then return end
	local u, tex = h / st.h, art.tex
	local up, down = (st.above or 0) * u, (st.below or 0) * u
	-- the buttons' middle, from the bottom edge: Skins.mid (in the dock's pixels; the art may be scaled)
	local k = art.GetScale and art:GetScale() or 1
	local mid = Skins.mid and (Skins.mid / ((type(k) == "number" and k > 0) and k or 1)) or h / 2
	local mirrored = art.mirrored
	if st.bg and tex.sbg then
		tex.sbg:ClearAllPoints()
		tex.sbg:SetPoint("TOPLEFT", art, "TOPLEFT", 0, up)
		if mirrored then -- the top half down to the buttons' middle, the same upside down under it
			tex.sbg:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 0, mid)
			tex.sbg2:ClearAllPoints()
			tex.sbg2:SetPoint("TOPLEFT", art, "BOTTOMLEFT", 0, mid)
			tex.sbg2:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 0, -down)
		else
			tex.sbg:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 0, -down)
		end
	end
	-- tiled across: the texture coordinates repeat with the width
	local function across(t, p)
		if t and t.rows then
			local c = t.rows
			if c.wrap then t:SetTexCoord(0, w / (c.w * u), c.y0, c.y1) end
		elseif t and p and p.file and p.tile then
			local c = p.coords
			t:SetTexCoord(c[1], c[1] + w / (p.tile * u) * (c[2] - c[1]), c[3], c[4])
		end
	end
	across(tex.sbg, st.bg)
	if mirrored then across(tex.sbg2, st.bg) end
	for _, key in ipairs({ "top", "bottom" }) do
		local p, t = st[key], tex["s" .. key]
		if p and t then
			local edge = key == "top" and "TOP" or "BOTTOM"
			local y = (key == "top" and p.y or -p.y) * u
			t:ClearAllPoints()
			t:SetPoint(edge .. "LEFT", art, edge .. "LEFT", 0, y)
			t:SetPoint(edge .. "RIGHT", art, edge .. "RIGHT", 0, y)
			t:SetHeight(p.h * u)
			across(t, p)
		end
	end
	local b = st.band
	if b and tex.band then
		local bh, cw, i = b.h * u, b.capW * u, (b.inset or 0) * u
		local y = mid - bh / 2
		tex.bandL:SetSize(cw, bh)
		tex.bandL:SetPoint("BOTTOMLEFT", art, "BOTTOMLEFT", i, y)
		tex.bandR:SetSize(cw, bh)
		tex.bandR:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -i, y)
		tex.band:SetPoint("BOTTOMLEFT", tex.bandL, "BOTTOMRIGHT")
		tex.band:SetPoint("TOPRIGHT", tex.bandR, "TOPLEFT")
	end
	local long = w >= h * 1.5
	for i, side in ipairs({ "LEFT", "RIGHT" }) do
		local p, t = st.side, tex["side" .. i]
		if p and t then -- the strip's ends: on every dock, a short one too (it would stand open at its sides)
			t:Show()
			t:ClearAllPoints()
			t:SetSize(p.w * u, p.h * u)
			t:SetPoint("BOTTOM", art, "BOTTOM" .. side, 0, (p.y or 0) * u)
		end
		p, t = st.cap, tex["cap" .. i]
		if p and t then
			local cu = u * (p.scale or 1)
			local cw, x = p.w * cu, (i == 1 and -p.out or p.out) * cu
			local x0 = i == 1 and x or w + x - cw
			-- an ornament: off in Settings > Look, or where it would leave the screen; keep: the strip's own ends
			local on = long and (p.keep or (Skins.decorOn() and onScreen(art, x0, x0 + cw)))
			t:SetShown(on and true or false)
			t:ClearAllPoints()
			local v = p.top and "TOP" or "BOTTOM"
			if mirrored and p.mirror then -- its top part, and the same upside down at the bottom
				t:SetSize(cw, p.mirror * cu)
				t:SetPoint("TOP" .. side, art, "TOP" .. side, x, up)
				local t2 = tex["cap" .. (i + 2)]
				t2:SetShown(on and true or false)
				t2:ClearAllPoints()
				t2:SetSize(cw, p.mirror * cu)
				t2:SetPoint("BOTTOM" .. side, art, "BOTTOM" .. side, x, -down)
			else
				t:SetSize(cw, p.h * cu)
				t:SetPoint(v .. side, art, v .. side, x, (p.y or 0) * cu + (p.top and up or 0))
			end
		end
	end
end
Skins.layStrip = layStrip

-- The decorations (end caps, gryphons): on unless Settings > Look turned them off.
function Skins.decorOn()
	return not (ns.db and ns.db.decor == false)
end

local function drawStrip(art, st)
	-- mirror: the strip's rows down to that one, then the same upside down (a bar drawn for the screen's bottom edge,
	-- closed at the bottom too)
	art.mirrored = false
	if st.bg then
		local bg = piece(art, "sbg", "BACKGROUND", 0)
		bg.rows = nil
		if st.mirror and st.bg.atlas then
			local bg2 = piece(art, "sbg2", "BACKGROUND", 0)
			art.mirrored = atlasRows(bg, st.bg.atlas, 0, st.mirror, false, false, true)
				and atlasRows(bg2, st.bg.atlas, 0, st.mirror, false, true, true)
			if not art.mirrored then bg2:Hide() end
		end
		if not art.mirrored then
			stripPart(bg, st.bg)
			bg:SetAllPoints(art)
		end
	end
	for _, k in ipairs({ "top", "bottom" }) do
		if st[k] then stripPart(piece(art, "s" .. k, "BORDER", 1), st[k]) end
	end
	if st.band then
		atlasOn(piece(art, "band", "BACKGROUND", 2), st.band.mid, false, false, false)
		atlasOn(piece(art, "bandL", "BACKGROUND", 2), st.band.cap, true, false, false)
		atlasOn(piece(art, "bandR", "BACKGROUND", 2), st.band.cap, false, false, false)
	end
	if st.side then
		stripPart(piece(art, "side1", "BORDER", 2), st.side, false)
		stripPart(piece(art, "side2", "BORDER", 2), st.side, true)
	end
	local c = st.cap
	if c then
		local layer, sub = c.layer or (c.under and "BACKGROUND" or "BORDER"), c.under and -2 or 3
		local t1, t2 = piece(art, "cap1", layer, sub), piece(art, "cap2", layer, sub)
		if art.mirrored and c.mirror and c.atlas then
			for i, t in ipairs({ t1, t2, piece(art, "cap3", layer, sub), piece(art, "cap4", layer, sub) }) do
				local flipH = (i % 2 == 1) == not c.left
				atlasRows(t, c.atlas, 0, c.mirror, flipH, i > 2)
			end
		else
			stripPart(t1, c, not c.left)
			if c.right then
				stripPart(t2, { atlas = c.right })
			else
				stripPart(t2, c, c.left and true or false)
			end
		end
	end
	art.strip = st
	layStrip(art)
end

-- An ornament at each end of a dock of one row, as the game's by its main action bar: WoW Forever's own (c60), else
-- the newer action bar's. 1.6 times as tall as the dock, standing on its bottom edge and over the ends of its frame, up
-- to 2 px before the first button. Settings > Look can hide them; one that would leave the screen does not show.
-- (srcW, srcH: the art's size in its file; pad: its empty columns on the inner side over the rows beside the dock (its
-- head reaches further, above the dock); foot: its empty rows at the bottom)
local function decoArt(d)
	local function pair(suffix)
		local l = "ui-hud-actionbar-" .. d.kind .. "-left" .. suffix
		local r = "ui-hud-actionbar-" .. d.kind .. "-right" .. suffix
		if atlasInfo(l) and atlasInfo(r) then return l, r end
		return nil
	end
	local wyvern = d.kind == "wyvern"
	local l, r = pair("-c60")
	if l then return { left = l, right = r, srcW = 240, srcH = 140, pad = wyvern and 36 or 41, foot = 0 } end
	l, r = pair("")
	if l then return { left = l, right = r, srcW = 178, srcH = 167, pad = wyvern and 8 or 4, foot = 11 } end
	return nil
end

local function layDeco(art)
	local d = art.deco
	if not (d and art.GetWidth) then return end
	local w, h = art:GetWidth(), art:GetHeight()
	if not (type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then return end
	local k = art.GetScale and art:GetScale() or 1
	k = (type(k) == "number" and k > 0) and k or 1
	local ch = h * 1.6
	local cw = ch * d.srcW / d.srcH
	-- from the art's side to the texture's inner side: into the frame up to 2 px before the first button (out and pad
	-- are the dock's), plus the art's empty columns; down: its empty rows
	local edge = ((art.out or 0) + (Skins.pad or 8) - 2) / k + d.pad * cw / d.srcW
	local y = -d.foot * ch / d.srcH
	local long = w >= h * 1.5
	for i, t in ipairs({ art.tex.deco1, art.tex.deco2 }) do
		t:ClearAllPoints()
		t:SetSize(cw, ch)
		local x0
		if i == 1 then
			t:SetPoint("BOTTOMRIGHT", art, "BOTTOMLEFT", edge, y)
			x0 = edge - cw
		else
			t:SetPoint("BOTTOMLEFT", art, "BOTTOMRIGHT", -edge, y)
			x0 = w - edge
		end
		t:SetShown((long and Skins.decorOn() and onScreen(art, x0, x0 + cw)) and true or false)
	end
end

-- The strip and the ornaments laid out again: the art's size changed, or the dock moved (whether one fits on the screen)
local function layArt(art)
	layStrip(art)
	layDeco(art)
	layNine(art)
end
Skins.layArt = layArt

-- Paints f with look s's frame; false (and its frame hidden) when s has none this client can draw. The frame is a
-- child one level under f: f's own texts and dividers and its buttons stay over it.
function Skins.paint(f, s)
	local fr = Skins.frameOf(s)
	local art = f.skinArt
	-- a bar's strip on a dock of one row; on any other panel it would be stretched out of shape
	if fr and fr.strip and not (f.lineCount == 1 and not f.vert) then fr = PLAIN end
	-- a strip closed by its end caps only (the pet battle bar's hooks, wider than a short dock): a short dock gets the
	-- plain frame too, not a strip open at its sides
	if fr and fr.strip and not fr.strip.side and type(f.len) == "number" and f.GetHeight then
		local h = f:GetHeight()
		if type(h) == "number" and h > 0 and f.len < h * 1.5 then fr = PLAIN end
	end
	if not fr then
		if art then art:Hide() end
		return false
	end
	if not art then
		art = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
		art.tex = {}
		if art.EnableMouse then art:EnableMouse(false) end
		f.skinArt = art
	end
	Skins.level(f)
	-- as close to the buttons and as thick as WoW Forever's own frame (Skins.FIT), or the look's own numbers
	local g = fitOf(fr, f.skinPad)
	local k = g and g.k or fr.scale or 1
	local out = g and g.out or fr.out or 0
	art:SetScale(k)
	local o = out / k
	art:ClearAllPoints()
	art:SetPoint("TOPLEFT", f, "TOPLEFT", -o, o)
	art:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", o, -o)
	for _, t in pairs(art.tex) do t:Hide() end
	art.strip, art.deco, art.out, art.nine = nil, nil, out, nil
	art.fit = g
	if art.SetBackdrop then art:SetBackdrop(nil) end
	if fr.backdrop and art.SetBackdrop then
		local b = fr.backdrop
		local i, size = g and g.inset or b.inset or 4, g and g.edge or b.size or 16
		art:SetBackdrop({ bgFile = b.bg, edgeFile = b.edge, edgeSize = size, tile = true, tileSize = size,
			insets = { left = i, right = i, top = i, bottom = i } })
		art:SetBackdropColor(s.panel[1], s.panel[2], s.panel[3], s.panel[4] or 1)
		art:SetBackdropBorderColor(s.edge[1], s.edge[2], s.edge[3], s.edge[4] or 1)
	end
	if fr.sliced then
		local t = piece(art, "sliced")
		t:SetTexCoord(0, 1, 0, 1)
		if t.SetAtlas then pcall(t.SetAtlas, t, fr.sliced) end
		t:SetAllPoints(art)
	end
	if fr.nine then
		drawNine(art, fr.nine)
		if g then
			art.nine = fr.nine
			layNine(art)
		end
	end
	if fr.strip then drawStrip(art, fr.strip) end
	local d = fr.deco and f.lineCount == 1 and not f.vert and decoArt(fr.deco)
	if d then
		atlasOn(piece(art, "deco1", "OVERLAY", 5), d.left, false, false, false)
		atlasOn(piece(art, "deco2", "OVERLAY", 5), d.right, false, false, false)
		art.deco = d
		layDeco(art)
	end
	if not art.layHooked and art.HookScript then
		art.layHooked = true
		art:HookScript("OnSizeChanged", layArt)
	end
	-- once more when the dock has settled where it goes (whether an ornament fits on the screen)
	if (art.strip or art.deco or art.nine) and C_Timer and C_Timer.After then
		C_Timer.After(0, function() layArt(art) end)
	end
	local bg = fr.bg
	if bg then
		local t = piece(art, "bg", "BACKGROUND")
		local i = g and g.inset or bg.inset or 0
		t:SetPoint("TOPLEFT", art, "TOPLEFT", i, -i)
		t:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -i, i)
		if bg.atlas then
			t:SetTexCoord(0, 1, 0, 1)
			if t.SetHorizTile then t:SetHorizTile(true) end
			if t.SetVertTile then t:SetVertTile(true) end
			if t.SetAtlas then pcall(t.SetAtlas, t, bg.atlas) end
		elseif bg.file then
			t:SetTexture(bg.file, true, true)
		else
			local c = bg.colour or s.panel
			t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		end
	elseif not (fr.backdrop or fr.strip) then
		-- under a frame without a background of its own: the look's panel colour
		local t = piece(art, "bg", "BACKGROUND")
		local i = g and g.inset or 3
		t:SetPoint("TOPLEFT", art, "TOPLEFT", i, -i)
		t:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -i, i)
		t:SetColorTexture(s.panel[1], s.panel[2], s.panel[3], s.panel[4] or 1)
	end
	art:Show()
	return true
end

-- The frame one level under its panel (call again after the panel's level changes).
function Skins.level(f)
	local art = f.skinArt
	if not (art and f.GetFrameLevel) then return end
	local lv = f:GetFrameLevel() or 1
	art:SetFrameLevel(lv > 0 and lv - 1 or 0)
end

-- ---------------------------------------------------------------------------------------------
-- Buttons and dividers

-- The action bars' button: its icon frame (46 x 45 over the game's 45 px button), the slot behind the icon, the
-- mask that rounds its corners and the hover light (also its "on" look).
function Skins.barButton()
	if Skins.barCache == nil then
		if atlasInfo("UI-HUD-ActionBar-IconFrame") then
			local s = { atlas = "UI-HUD-ActionBar-IconFrame", w = 46 / 45, h = 1, dx = 0.5 / 45, dy = 0, source = "ActionButton",
				vis = 44 / 46 }
			for k, a in pairs({ slot = "UI-HUD-ActionBar-IconFrame-Slot", over = "UI-HUD-ActionBar-IconFrame-Mouseover",
				mask = "UI-HUD-ActionBar-IconFrame-Mask" }) do
				if atlasInfo(a) then s[k] = a end
			end
			Skins.barCache = s
		else
			Skins.barCache = false
		end
	end
	return Skins.barCache or nil
end

-- The old action button: the quick slot frame (66 px over the 36 px button, 1 px low), square icons.
function Skins.classicButton()
	if Skins.classicCache == nil then
		local file = "Interface\\Buttons\\UI-Quickslot2"
		-- vis: the frame's lines take 39 of the file's 64 px
		Skins.classicCache = hasFile(file) and { file = file, w = 66 / 36, h = 66 / 36, dx = 0, dy = -1 / 36, source = "Classic",
			vis = 39 / 64 } or false
	end
	return Skins.classicCache or nil
end

-- The old main bar's button: its socket from the bar's own art (42 x 43 around the 36 px button, 3 px each side and
-- 4 px below) under the quick slot frame, square icons.
function Skins.socketButton()
	if Skins.socketCache == nil then
		local q = Skins.classicButton()
		Skins.socketCache = (q and hasFile(OLD_BAR)) and { file = q.file, w = q.w, h = q.h, dx = q.dx, dy = q.dy, source = "OldBar",
			slotFile = OLD_BAR, slotCoords = { 5 / 256, 47 / 256, 213 / 256, 1 }, slotW = 42 / 36, slotH = 43 / 36,
			slotDx = 0, slotDy = -0.5 / 36 } or false
	end
	return Skins.socketCache or nil
end

-- Plunderstorm's button: its slot border (60 px around the game's 45 px button) over its slot background (61 px).
function Skins.plunderButton()
	if Skins.plunderCache == nil then
		local border, back = "plunderstorm-actionbar-slot-border", "plunderstorm-actionbar-slot-background"
		Skins.plunderCache = (atlasInfo(border) and atlasInfo(back)) and { atlas = border, w = 60 / 45, h = 60 / 45,
			dx = -0.5 / 45, dy = 0.5 / 45, source = "Plunderstorm", slot = back, slotW = 61 / 45, slotH = 61 / 45, vis = 62 / 84 } or false
	end
	return Skins.plunderCache or nil
end

-- The action bars' divider between two groups: a top, a tiled middle and a bottom 12 px wide (sideways on a
-- vertical dock). The names the client has: Forever's own (three-slice) or the older ones.
local DIVIDER = {
	{ "ui-hud-actionbar-frame-divider-threeslice-edgetop", "!ui-hud-actionbar-frame-divider-threeslice-center",
		"ui-hud-actionbar-frame-divider-threeslice-edgebottom" },
	{ "ui-hud-actionbar-frame-divider-bordertop", "!ui-hud-actionbar-frame-divider-bordercenter",
		"ui-hud-actionbar-frame-divider-borderbottom" },
}
local SIDEWAYS = { "ui-hud-actionbar-frame-divider-threeslice-edgeleft", "_ui-hud-actionbar-frame-divider-threeslice-center",
	"ui-hud-actionbar-frame-divider-threeslice-edgeright" }
local function dividerArt(vert)
	local sets = vert and { SIDEWAYS } or DIVIDER
	for _, set in ipairs(sets) do
		if atlasInfo(set[1]) and atlasInfo(set[2]) and atlasInfo(set[3]) then return set end
	end
	return nil
end

-- d: a divider line (a texture on dock D, already placed). Look s with bar dividers: the game's divider over it,
-- the line hidden; else the line.
function Skins.divider(D, d, vert, s)
	local set = s and s.bar and dividerArt(vert)
	d.vert = vert
	if s and s.split and not vert then -- one piece of the look's own art (the pet battle bar's, a vehicle's)
		if not d.art then
			d.art = {}
			for i = 1, 3 do d.art[i] = D:CreateTexture(nil, "ARTWORK", nil, 1) end
		end
		local t = d.art[1]
		d.art[2]:Hide()
		d.art[3]:Hide()
		t:ClearAllPoints()
		stripPart(t, s.split)
		local h = d.GetHeight and d:GetHeight() or 36
		h = (type(h) == "number" and h > 0) and h or 36
		-- reach: past the divider's ends to the dock's edges (the divider starts 1 px under the dock's padding)
		local reach = s.split.reach or 0
		h = h + 2 * reach
		t:SetSize(h * s.split.w / s.split.h, h)
		if reach > 0 then t:SetPoint("TOP", d, "TOP", 0, reach - 1) else t:SetPoint("CENTER", d, "CENTER", 0, 0) end
		t:Show()
		d:SetAlpha(0)
		return true
	end
	if not set then
		if d.art then for _, t in ipairs(d.art) do t:Hide() end end
		d:SetAlpha(1)
		return false
	end
	if not d.art then
		d.art = {}
		for i = 1, 3 do d.art[i] = D:CreateTexture(nil, "ARTWORK", nil, 1) end
	end
	local a, m, b = d.art[1], d.art[2], d.art[3]
	for i, t in ipairs(d.art) do
		t:ClearAllPoints()
		atlasOn(t, set[i], false, false, true)
		t:Show()
	end
	if vert then
		a:SetPoint("LEFT", d, "LEFT", 0, 0)
		b:SetPoint("RIGHT", d, "RIGHT", 0, 0)
		m:SetPoint("TOPLEFT", a, "TOPRIGHT")
		m:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT")
	else
		a:SetPoint("TOP", d, "TOP", 0, 0)
		b:SetPoint("BOTTOM", d, "BOTTOM", 0, 0)
		m:SetPoint("TOPLEFT", a, "BOTTOMLEFT")
		m:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT")
	end
	d:SetAlpha(0)
	return true
end

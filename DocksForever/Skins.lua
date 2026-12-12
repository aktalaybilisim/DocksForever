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
--   bar: the action bars' own dividers between the groups
--   frame: the border, drawn in a child frame at `scale` (the game's large art made small enough for a 52 px dock),
--          reaching `out` px past the panel's edge (negative: inside it). One of:
--     sliced = atlas                 one atlas that nine-slices itself
--     nine = { tl, tr, bl, br, top, bottom, left, right, x, y }: corners and tiled edges (a missing one is the top
--            left corner / the top or left edge, mirrored), corners moved x, y px outward
--     backdrop = { edge, size, bg, inset }: an old-style backdrop (texture files)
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
local function covenant(name) return full(name .. "-NineSlice") end
local ORIBOS = full("UI-Frame-Oribos", 6, "Tile")
local ACHIEVEMENT = full("achievement-wood-nineslice")
-- The action bar's frame drawn from its pieces (a client without the one-piece frame: Classic Era)
local HUD = full("ui-hud-actionbar-frame-nineslice")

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
			inset = 4 }, out = 2 } },
	{ key = "gold", name = { "Klasik altın", "Classic gold" }, from = { "Vanilla (2004): altın çerçeve", "Vanilla (2004): the gold frame" },
		panel = { 1, 1, 1, 1 }, edge = { 1, 1, 1, 1 }, rim = { 0.75, 0.6, 0.25 },
		slot = { 0.04, 0.035, 0.02 }, divider = { 0.85, 0.68, 0.25, 0.45 },
		button = "classic",
		frame = { backdrop = { edge = DIALOG .. "UI-DialogBox-Gold-Border", size = 16, bg = DIALOG .. "UI-DialogBox-Background-Dark",
			inset = 4 }, out = 2 } },
	{ key = "tooltip", name = { "Klasik ipucu", "Classic tooltip" }, from = { "Vanilla (2004): ipucu kutusu", "Vanilla (2004): the tooltip" },
		panel = { 0.09, 0.09, 0.19, 0.92 }, edge = { 1, 1, 1, 1 }, rim = { 0.5, 0.5, 0.6 },
		slot = { 0.03, 0.03, 0.08 }, divider = { 0.6, 0.6, 0.75, 0.4 },
		button = "classic",
		frame = { backdrop = { edge = "Interface\\Tooltips\\UI-Tooltip-Border", size = 16, bg = "Interface\\Tooltips\\UI-Tooltip-Background",
			inset = 4 }, out = 2 } },
	{ key = "wrath", name = { "Başarım ahşabı", "Achievement wood" }, from = { "Wrath of the Lich King: başarımlar", "Wrath of the Lich King: achievements" },
		panel = { 0.12, 0.08, 0.05, 0.95 }, edge = { 0.6, 0.45, 0.26, 1 }, rim = { 0.6, 0.45, 0.26 },
		slot = { 0.06, 0.04, 0.02 }, divider = { 0.7, 0.52, 0.3, 0.45 },
		button = "classic",
		frame = { nine = ACHIEVEMENT, scale = 0.3, out = 3,
			bg = { colour = { 0.1, 0.07, 0.04, 0.95 }, inset = 6 },
			alt = { backdrop = { edge = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder", size = 32,
				bg = DIALOG .. "UI-DialogBox-Background-Dark", inset = 8 }, out = 4 } } },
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
		frame = { nine = HORDE, scale = BIG, out = 2, bg = { atlas = HORDE_BG, inset = 4 } } },
	{ key = "alliance", name = { "Alliance", "Alliance" }, from = { "Battle for Azeroth: savaş masası", "Battle for Azeroth: the war table" },
		panel = { 0.04, 0.06, 0.12, 0.95 }, edge = { 0.75, 0.6, 0.3, 1 }, rim = { 0.6, 0.5, 0.3 },
		slot = { 0.02, 0.03, 0.07 }, divider = { 0.75, 0.6, 0.3, 0.45 },
		button = "bar", bar = true,
		frame = { nine = ALLIANCE, scale = BIG, out = 2, bg = { atlas = ALLIANCE_BG, inset = 4 } } },
	{ key = "kultiras", name = { "Kul Tiras", "Kul Tiras" }, from = { "Battle for Azeroth: Kul Tiras donanması", "Battle for Azeroth: the Kul Tiran navy" },
		panel = { 0.05, 0.08, 0.1, 0.95 }, edge = { 0.6, 0.5, 0.3, 1 }, rim = { 0.55, 0.47, 0.3 },
		slot = { 0.02, 0.04, 0.05 }, divider = { 0.65, 0.55, 0.35, 0.45 },
		button = "bar", bar = true,
		frame = { nine = MARINE, scale = BIG, out = 2, bg = { atlas = MARINE_BG, inset = 4 } } },
	{ key = "oribos", name = { "Oribos", "Oribos" }, from = { "Shadowlands: Oribos", "Shadowlands: Oribos" },
		panel = { 0.05, 0.06, 0.08, 0.95 }, edge = { 0.7, 0.62, 0.45, 1 }, rim = { 0.6, 0.55, 0.42 },
		slot = { 0.03, 0.03, 0.04 }, divider = { 0.7, 0.62, 0.45, 0.45 },
		button = "bar", bar = true,
		frame = { nine = ORIBOS, scale = BIG, out = 2, bg = { atlas = "UI-Frame-Oribos-BackgroundTile", inset = 4 } } },
	{ key = "venthyr", name = { "Venthyr", "Venthyr" }, from = { "Shadowlands: Venthyr", "Shadowlands: Venthyr" },
		panel = { 0.1, 0.03, 0.04, 0.95 }, edge = { 0.6, 0.2, 0.2, 1 }, rim = { 0.55, 0.2, 0.2 },
		slot = { 0.05, 0.01, 0.02 }, divider = { 0.65, 0.25, 0.25, 0.5 },
		button = "bar", bar = true,
		frame = { nine = covenant("Venthyr"), scale = BIG, out = 2, bg = { atlas = "Venthyr-NineSlice-Center", inset = 4 } } },
	{ key = "nightfae", name = { "Night Fae", "Night Fae" }, from = { "Shadowlands: Night Fae", "Shadowlands: Night Fae" },
		panel = { 0.04, 0.05, 0.12, 0.95 }, edge = { 0.4, 0.45, 0.8, 1 }, rim = { 0.4, 0.45, 0.75 },
		slot = { 0.02, 0.02, 0.06 }, divider = { 0.45, 0.5, 0.85, 0.45 },
		button = "bar", bar = true,
		frame = { nine = covenant("NightFae"), scale = BIG, out = 2, bg = { atlas = "NightFae-NineSlice-Center", inset = 4 } } },
	{ key = "necrolord", name = { "Necrolord", "Necrolord" }, from = { "Shadowlands: Necrolord", "Shadowlands: Necrolord" },
		panel = { 0.04, 0.08, 0.05, 0.95 }, edge = { 0.45, 0.65, 0.4, 1 }, rim = { 0.45, 0.6, 0.4 },
		slot = { 0.02, 0.04, 0.02 }, divider = { 0.5, 0.7, 0.45, 0.45 },
		button = "bar", bar = true,
		frame = { nine = covenant("Necrolord"), scale = BIG, out = 2, bg = { atlas = "Necrolord-NineSlice-Center", inset = 4 } } },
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
	return nil
end
local function frameOk(fr) return lacks(fr) == nil end

-- /docks doku: what look s lacks in this client (its own frame's first missing piece).
function Skins.missing(s)
	if type(s) == "string" then s = Skins.BY[s] end
	if not s then return nil end
	if s.button == "classic" and not hasFile("Interface\\Buttons\\UI-Quickslot2") then return "Interface\\Buttons\\UI-Quickslot2" end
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
	Skins.barCache, Skins.classicCache = nil, nil
end

-- /docks tema <name>: a look by its key or either of its names, spaces and case ignored.
function Skins.find(name)
	if type(name) ~= "string" then return nil end
	local n = name:lower():gsub("[%s%-_']", "")
	local alias = { oyun = "forever", ui = "forever", bronz = "bronze", lacivert = "navy", vanilla = "classic",
		klasik = "classic", altin = "gold", ipucu = "tooltip", wotlk = "wrath", wod = "draenor", garnizon = "draenor",
		bfa = "horde", sl = "oribos", warwithin = "tww", aksiyon = "bar", aksiyonbari = "bar", actionbar = "bar" }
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

-- Paints f with look s's frame; false (and its frame hidden) when s has none this client can draw. The frame is a
-- child one level under f: f's own texts and dividers and its buttons stay over it.
function Skins.paint(f, s)
	local fr = Skins.frameOf(s)
	local art = f.skinArt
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
	local k = fr.scale or 1
	art:SetScale(k)
	local o = (fr.out or 0) / k
	art:ClearAllPoints()
	art:SetPoint("TOPLEFT", f, "TOPLEFT", -o, o)
	art:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", o, -o)
	for _, t in pairs(art.tex) do t:Hide() end
	if art.SetBackdrop then art:SetBackdrop(nil) end
	if fr.backdrop and art.SetBackdrop then
		local b, i = fr.backdrop, fr.backdrop.inset or 4
		art:SetBackdrop({ bgFile = b.bg, edgeFile = b.edge, edgeSize = b.size or 16, tile = true, tileSize = b.size or 16,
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
	if fr.nine then drawNine(art, fr.nine) end
	local bg = fr.bg
	if bg then
		local t = piece(art, "bg", "BACKGROUND")
		local i = bg.inset or 0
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
	elseif not fr.backdrop then
		-- under a frame without a background of its own: the look's panel colour
		local t = piece(art, "bg", "BACKGROUND")
		t:SetPoint("TOPLEFT", art, "TOPLEFT", 3, -3)
		t:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -3, 3)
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
			local s = { atlas = "UI-HUD-ActionBar-IconFrame", w = 46 / 45, h = 1, dx = 0.5 / 45, dy = 0, source = "ActionButton" }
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
		Skins.classicCache = hasFile(file) and { file = file, w = 66 / 36, h = 66 / 36, dx = 0, dy = -1 / 36, source = "Classic" } or false
	end
	return Skins.classicCache or nil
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

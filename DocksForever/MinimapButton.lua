-- The button at the minimap that each of our addons has, on every client. A click opens or closes the window, Shift + left
-- click hides the button, dragging moves it round the minimap, and its tooltip says all of that.
--
-- It knows nothing of this addon: the same file is in each of our addons. It needs ns.T, ns.L and ns.Print (Data.lua and
-- Core.lua of the templates). The rule and how to wire it up: minimap-button.md of the wow-addon skill.
--
--   MinimapButton.build(o)   once, at PLAYER_LOGIN after the settings are read:
--     o.name    "MyAddonMinimapButton", its global name
--     o.title   "My Addon", the first line of its tooltip
--     o.icon    the addon's logo
--     o.db      the table the settings are saved in: o.db.minimap (shown), o.db.minimapAngle (degrees)
--     o.angle   where it starts
--     o.slash   "/my minimap", named when it is hidden
--     o.open    opens or closes the window
--     o.right   optional: what a right click does instead, with o.rightText = { "Türkçe", "English" } for the tooltip
--     o.changed optional: called when it was hidden by a click (the settings page draws its box again)
--   MinimapButton.show(on)   the settings box and the slash command
local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local button, opt

-- Which quarters of the minimap are round, for addons that change its shape: bottom right, bottom left, top right, top left.
local ROUND = {
	ROUND = { true, true, true, true }, SQUARE = {},
	["CORNER-TOPLEFT"] = { [4] = true }, ["CORNER-TOPRIGHT"] = { [3] = true },
	["CORNER-BOTTOMLEFT"] = { [2] = true }, ["CORNER-BOTTOMRIGHT"] = { [1] = true },
	["SIDE-LEFT"] = { [2] = true, [4] = true }, ["SIDE-RIGHT"] = { [1] = true, [3] = true },
	["SIDE-TOP"] = { [3] = true, [4] = true }, ["SIDE-BOTTOM"] = { [1] = true, [2] = true },
	["TRICORNER-TOPLEFT"] = { [2] = true, [3] = true, [4] = true }, ["TRICORNER-TOPRIGHT"] = { [1] = true, [3] = true, [4] = true },
	["TRICORNER-BOTTOMLEFT"] = { [1] = true, [2] = true, [4] = true }, ["TRICORNER-BOTTOMRIGHT"] = { [1] = true, [2] = true, [3] = true },
}

local function place()
	local angle = math.rad(tonumber(opt.db.minimapAngle) or opt.angle)
	local x, y = math.cos(angle), math.sin(angle)
	local rx, ry = (Minimap:GetWidth() or 140) / 2 + 6, (Minimap:GetHeight() or 140) / 2 + 6
	local shape = ROUND[GetMinimapShape and GetMinimapShape() or "ROUND"] or ROUND.ROUND
	if shape[1 + (x < 0 and 1 or 0) + (y > 0 and 2 or 0)] then
		x, y = x * rx, y * ry
	else -- along the edges of a square corner
		x = math.max(-rx, math.min(x * (rx * math.sqrt(2) - 10), rx))
		y = math.max(-ry, math.min(y * (ry * math.sqrt(2) - 10), ry))
	end
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function follow()
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	if not (mx and cx and scale) then return end
	opt.db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
	place()
end

local function hideTip() GameTooltip:Hide() end

function MinimapButton.show(on)
	opt.db.minimap = on and true or false
	if button then button:SetShown(opt.db.minimap) end
end

function MinimapButton.build(o)
	if button or not Minimap then return button end
	opt = o
	button = CreateFrame("Button", o.name, Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local icon = button:CreateTexture(nil, "BACKGROUND")
	icon:SetTexture(o.icon)
	icon:SetSize(21, 21)
	icon:SetPoint("CENTER")
	local ring = button:CreateTexture(nil, "OVERLAY")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetSize(53, 53)
	ring:SetPoint("TOPLEFT")

	button:SetScript("OnDragStart", function(self)
		hideTip()
		self:SetScript("OnUpdate", follow)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnClick", function(_, mouse)
		hideTip()
		if mouse == "LeftButton" and IsShiftKeyDown() then
			MinimapButton.show(false)
			if o.changed then o.changed() end
			ns.Print(ns.L("Minimap düğmesi gizlendi. Geri getirmek için: " .. o.slash .. " ya da Ayarlar.",
				"The minimap button is hidden. To bring it back: " .. o.slash .. " or the settings."))
		elseif mouse == "RightButton" and o.right then
			o.right()
		else
			o.open()
		end
	end)
	button:SetScript("OnEnter", function(self)
		local function line(tr, en, shade) GameTooltip:AddLine(ns.T(ns.L(tr, en)), shade, shade, shade) end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(o.title, 1, 0.82, 0)
		if o.right then
			line("Sol tık: pencereyi aç / kapat", "Left click: open / close the window", 1)
			line("Sağ tık: " .. o.rightText[1], "Right click: " .. o.rightText[2], 1)
		else
			line("Sol ya da sağ tık: pencereyi aç / kapat", "Left or right click: open / close the window", 1)
		end
		line("Shift + sol tık: bu düğmeyi gizle", "Shift + left click: hide this button", 1)
		line("Sürükle: yerini değiştir", "Drag: move it", 0.8)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", hideTip)
	if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", place) end
	place()
	button:SetShown(o.db.minimap ~= false)
	return button
end

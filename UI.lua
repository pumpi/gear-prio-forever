-- UI.lua: das Fenster.
local ADDON, ns = ...

local WIDTH, HEIGHT, LEFT = 965, 590, 300
local MAX_PRIOS, MAX_VARIANTS, MAX_COLUMNS = 14, 6, 5
-- Bis FREE_ROWS Werte passt alles; danach wächst das Fenster mit jeder Zeile.
local ROW_H, FREE_ROWS = 22, 9
-- Je Wert eine Spalte aus zwei Teilen: Wert rechtsbündig, Änderung links daneben beginnend.
local COL_X, COL_W, VALUE_W, DIFF_GAP = 180, 89, 43, 4

local BACKDROP = {
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
	edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true, tileSize = 32, edgeSize = 32,
	insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

local frame
local view = { selected = "strict" }
ns.view = view

local function text(parent, font, point, x, y, width, justify)
	local fs = parent:CreateFontString(nil, "ARTWORK", font)
	fs:SetPoint(point, x, y)
	if width then
		fs:SetWidth(width)
		fs:SetWordWrap(false)
	end
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

local function button(parent, label, width, height, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height or 22)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function tooltip(widget, title, body)
	widget:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title)
		if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function checkbox(parent, x, y, label, key, hint)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("TOPLEFT", x, y)
	local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	fs:SetText(label)
	cb:SetScript("OnClick", function(self)
		ns.db[key] = self:GetChecked() and true or false
		ns.UpdateMinimapButton()
		ns.Refresh()
	end)
	cb.key = key
	tooltip(cb, label, hint)
	return cb
end

local function changed()
	view.selected = "strict"
	ns.Refresh()
end

local function hasPrio(id)
	for _, p in ipairs(ns.db.prios) do
		if p == id then return true end
	end
	return false
end

local function openStatMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Wert hinzufügen")
		for _, cat in ipairs(ns.STAT_CATEGORIES) do
			local sub = root:CreateButton(cat)
			for _, stat in ipairs(ns.STATS) do
				if stat.cat == cat and not hasPrio(stat.id) then
					sub:CreateButton(stat.name, function()
						if #ns.db.prios < MAX_PRIOS and not hasPrio(stat.id) then
							table.insert(ns.db.prios, stat.id)
							changed()
						end
					end)
				end
			end
		end
	end)
end

StaticPopupDialogs["GEARPRIO_CAP"] = {
	text = "%s: höchstens bis zu welchem Wert?\n\n%s",
	button1 = OKAY or "Okay",
	button2 = CANCEL or "Abbrechen",
	hasEditBox = 1,
	maxLetters = 6,
	OnShow = function(dialog) dialog:GetEditBox():SetFocus() end,
	OnAccept = function(dialog, id) ns.SetCap(id, dialog:GetEditBox():GetText()) end,
	EditBoxOnEnterPressed = function(editBox, id)
		local value = editBox:GetText()
		editBox:GetParent():Hide()
		ns.SetCap(id, value)
	end,
	EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

-- value: "off", nil (automatisch) oder eine Zahl als Text wie "8,5%"
function ns.SetCap(id, value)
	if value ~= nil and value ~= "off" then
		value = tonumber((value:gsub(",", "."):gsub("[%s%%]", "")))
		if not value or value <= 0 then return ns.Print("Das ist keine gültige Zahl.") end
	end
	ns.db.caps[id] = value
	ns.Refresh()
end

function ns.OpenCapMenu(owner, id)
	local stat = ns.STAT_BY_ID[id]
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Cap für " .. stat.name)
		if ns.HasAutoCap(id) then
			root:CreateButton("Automatisch", function() ns.SetCap(id, nil) end)
		end
		root:CreateButton("Eigener Wert ...", function()
			local hint = ns.HasAutoCap(id) and "Gesamtwert wie auf dem Charakterbogen, also mit Skillung." or "Summe aus der Ausrüstung."
			StaticPopup_Show("GEARPRIO_CAP", stat.name, hint .. (stat.rating and " Angabe in Prozent." or ""), id)
		end)
		root:CreateButton("Kein Cap", function() ns.SetCap(id, ns.HasAutoCap(id) and "off" or nil) end)
	end)
end

StaticPopupDialogs["GEARPRIO_CLEAR"] = {
	text = "Alle eingestellten Werte aus deiner Reihenfolge löschen?",
	button1 = YES or "Ja",
	button2 = NO or "Nein",
	OnAccept = function()
		ns.db.prios = {}
		changed()
	end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

StaticPopupDialogs["GEARPRIO_OVERWRITE"] = {
	text = "Das Set \"%s\" gibt es im Ausrüstungsmanager schon. Überschreiben?",
	button1 = YES or "Ja",
	button2 = NO or "Nein",
	OnAccept = function(_, data) ns.SaveSet(data.name, data.plan) end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

local function trySave(name, plan)
	name = (name or ""):match("^%s*(.-)%s*$")
	if name == "" then return end
	if ns.SetExists(name) then
		StaticPopup_Show("GEARPRIO_OVERWRITE", name, nil, { name = name, plan = plan })
	else
		ns.SaveSet(name, plan)
	end
end

StaticPopupDialogs["GEARPRIO_SAVE"] = {
	text = "Name für das Set im Ausrüstungsmanager:\n\nFehlende Teile werden vorher angelegt, denn WoW speichert nur getragene Ausrüstung.",
	button1 = SAVE or "Speichern",
	button2 = CANCEL or "Abbrechen",
	hasEditBox = 1,
	maxLetters = 16,
	OnShow = function(dialog) dialog:GetEditBox():SetFocus() end,
	OnAccept = function(dialog, plan) trySave(dialog:GetEditBox():GetText(), plan) end,
	EditBoxOnEnterPressed = function(editBox, plan)
		local name = editBox:GetText()
		editBox:GetParent():Hide()
		trySave(name, plan)
	end,
	EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

-- Aufbau ------------------------------------------------------------------------

-- Fertige Symbole aus dem Client: die Pfeile vom Leistenwechsler und das rote X der Filter.
local PAGE_UP = {
	Normal = "ui-hud-actionbar-pageuparrow-up", Pushed = "ui-hud-actionbar-pageuparrow-down",
	Disabled = "ui-hud-actionbar-pageuparrow-disabled", Highlight = "ui-hud-actionbar-pageuparrow-mouseover",
}
local PAGE_DOWN = {
	Normal = "ui-hud-actionbar-pagedownarrow-up", Pushed = "ui-hud-actionbar-pagedownarrow-down",
	Disabled = "ui-hud-actionbar-pagedownarrow-disabled", Highlight = "ui-hud-actionbar-pagedownarrow-mouseover",
}
local RED_X = { Normal = "auctionhouse-ui-filter-redx", Highlight = "auctionhouse-ui-filter-redx" }

local function iconButton(parent, atlases, width, height, title, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height)
	b:SetNormalAtlas(atlases.Normal)
	if atlases.Pushed then b:SetPushedAtlas(atlases.Pushed) end
	if atlases.Disabled then b:SetDisabledAtlas(atlases.Disabled) end
	b:SetHighlightAtlas(atlases.Highlight, "ADD")
	if atlases == RED_X then b:GetHighlightTexture():SetAlpha(0.4) end
	b:SetHitRectInsets(-2, -2, -4, -4) -- etwas größere Klickfläche als das Symbol
	b:SetScript("OnClick", onClick)
	tooltip(b, title)
	return b
end

local FORMS = { { "auto", "Automatisch" }, { "cat", "Katze" }, { "bear", "Bär" } }
local FORM_NAME = { cat = "Katze", bear = "Bär" }

local function openFormMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Gestalt für die Berechnung")
		for _, form in ipairs(FORMS) do
			root:CreateButton(form[2], function()
				ns.db.druidForm = form[1]
				ns.Refresh()
			end)
		end
	end)
end

local function buildPrioRows()
	frame.prioRows = {}
	for i = 1, MAX_PRIOS do
		local row = CreateFrame("Frame", nil, frame)
		row:SetSize(LEFT - 24, ROW_H)
		row:SetPoint("TOPLEFT", 20, -70 - (i - 1) * ROW_H)
		row.name = text(row, "GameFontHighlight", "LEFT", 0, 0, 136)
		row.name:SetFontObject("GameFontHighlightSmall")
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			local id = ns.db.prios[i]
			local lines = id and ns.ConversionLines(id, view.conversions or {}) or {}
			if #lines == 0 then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(ns.STAT_BY_ID[id].name)
			GameTooltip:AddLine("Diese Werte zählen mit:", 1, 0.82, 0)
			for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row.cap = button(row, "", 68, 20, function(self) ns.OpenCapMenu(self, ns.db.prios[i]) end)
		row.cap:SetPoint("RIGHT", -70, 0)
		row.cap:HookScript("OnEnter", function(self)
			local id = ns.db.prios[i]
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(ns.STAT_BY_ID[id].name)
			GameTooltip:AddLine(ns.CapText(id, view.caps and view.caps[id]), 1, 1, 1, true)
			GameTooltip:AddLine("Klick: Cap ändern", 0.5, 0.8, 1)
			GameTooltip:Show()
		end)
		row.cap:HookScript("OnLeave", function() GameTooltip:Hide() end)
		row.remove = iconButton(row, RED_X, 20, 20, "Entfernen", function()
			table.remove(ns.db.prios, i)
			changed()
		end)
		row.remove:SetPoint("RIGHT", 0, 0)
		row.down = iconButton(row, PAGE_DOWN, 17, 14, "Weniger wichtig", function()
			local p = ns.db.prios
			p[i], p[i + 1] = p[i + 1], p[i]
			changed()
		end)
		row.down:SetPoint("RIGHT", -26, 0)
		row.up = iconButton(row, PAGE_UP, 17, 14, "Wichtiger", function()
			local p = ns.db.prios
			p[i], p[i - 1] = p[i - 1], p[i]
			changed()
		end)
		row.up:SetPoint("RIGHT", -48, 0)
		frame.prioRows[i] = row
	end
end

local function buildVariantRows()
	frame.headers = {}
	for i = 1, MAX_COLUMNS do
		frame.headers[i] = text(frame, "GameFontNormalSmall", "TOPLEFT", LEFT + 16 + COL_X + (i - 1) * COL_W + VALUE_W - COL_W + 4, -52, COL_W - 4, "RIGHT")
	end
	frame.variantRows = {}
	for i = 1, MAX_VARIANTS do
		local row = CreateFrame("Button", nil, frame)
		row:SetSize(WIDTH - LEFT - 36, 20)
		row:SetPoint("TOPLEFT", LEFT + 16, -66 - (i - 1) * 21)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 0.82, 0, 0.18)
		local hover = row:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.08)
		row.name = text(row, "GameFontHighlightSmall", "LEFT", 4, 0, COL_X - 8)
		row.cells, row.diffs = {}, {}
		for c = 1, MAX_COLUMNS do
			local x = COL_X + (c - 1) * COL_W
			row.cells[c] = text(row, "GameFontHighlightSmall", "LEFT", x, 0, VALUE_W, "RIGHT")
			row.diffs[c] = text(row, "GameFontHighlightSmall", "LEFT", x + VALUE_W + DIFF_GAP, 0, COL_W - VALUE_W - DIFF_GAP, "LEFT")
		end
		row:SetScript("OnClick", function(self)
			view.selected = self.variant.kind
			ns.Refresh()
		end)
		row:SetScript("OnEnter", function(self)
			if not self.variant then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.variant.label)
			if self.variant.also then
				GameTooltip:AddLine("Gleiches Ergebnis wie: " .. self.variant.also, 1, 1, 1, true)
			end
			for _, id in ipairs(ns.db.prios) do
				local value = self.variant.totals[id]
				local cap, shown = view.caps and view.caps[id], ns.FormatStat(id, value)
				if cap and cap.room then
					local sum = cap.base + value * ns.RatingRate(id)
					shown = ("%s, gesamt %s von %s"):format(shown, ns.CapNumber(id, sum), ns.CapNumber(id, cap.cap))
				end
				local converted = ns.ConvertedTotal(self.variant.slots, id)
				if converted > 0.001 then shown = ("%s (davon %s umgerechnet)"):format(shown, ns.FormatStat(id, converted)) end
				GameTooltip:AddDoubleLine(ns.STAT_BY_ID[id].name, shown, 1, 0.82, 0, 1, 1, 1)
			end
			GameTooltip:AddLine("Blaue Zahl: Cap erreicht, mehr bringt nichts.", 0.44, 0.69, 1, true)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		frame.variantRows[i] = row
	end
end

local function diffText(id, diff)
	if math.abs(diff) <= 0.001 then return "" end
	return (diff > 0 and "|cff40d040+" or "|cffff5050-") .. ns.FormatStat(id, math.abs(diff)) .. "|r"
end

local function qualityColor(quality)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	return c and c.hex or "|cffffffff"
end

-- Gesperrte Slots behalten, was gerade angelegt ist. Die Werte des Teils zählen weiter mit.
local function toggleLock(slot)
	if ns.db.locks[slot] then
		ns.db.locks[slot] = nil
	elseif InCombatLockdown() then
		return ns.Print("Im Kampf geht das nicht.")
	elseif ns.WornRef(slot) then
		ns.db.locks[slot] = true
	else
		return ns.Print("In diesem Slot ist nichts angelegt, da gibt es nichts zu sperren.")
	end
	ns.Refresh()
end

local function lockHint(slot)
	if ns.db.locks[slot] then return "Klick: Sperre aufheben" end
	local ref = ns.WornRef(slot)
	local name = ref and C_Item.GetItemInfo(ref.link)
	return name and ("Klick: %s sperren, dann bleibt es immer angelegt"):format(name) or nil
end

-- Zwei Tooltips je Zeile: am Symbol der echte Item-Tooltip von WoW, am Namen nur die
-- Änderungen bei den Werten aus der eigenen Reihenfolge.
local plainTooltip

local function wornIn(slot)
	return view.scan and view.scan.worn[slot]
end

local function hideTooltips()
	GameTooltip:Hide()
	if plainTooltip then plainTooltip:Hide() end
end

local function showItemTooltip(owner, item, slot)
	local tip, worn = GameTooltip, wornIn(slot)
	if item and (item.source == "worn" or (worn and worn.key == item.key)) then
		-- Eigener Tooltip ohne Vergleich: Ein Teil mit sich selbst zu vergleichen bringt nichts.
		if not plainTooltip then
			plainTooltip = CreateFrame("GameTooltip", "GearPrioItemTooltip", UIParent, "GameTooltipTemplate")
			plainTooltip.supportsItemComparison = false
		end
		tip = plainTooltip
	end
	tip:SetOwner(owner, "ANCHOR_RIGHT")
	if not item then
		tip:SetText(ns.SLOT_NAMES[slot])
	elseif item.source == "worn" then
		tip:SetInventoryItem("player", item.slot)
	elseif item.source == "bag" then
		tip:SetBagItem(item.bag, item.slot)
	else
		tip:SetHyperlink(item.link)
	end
	local hint = lockHint(slot)
	if hint then tip:AddLine(hint, 0.5, 0.8, 1, true) end
	tip:Show()
end

-- Erscheint nur, wenn sich bei den eigenen Werten etwas ändert.
local function showChangeTooltip(owner, item, slot)
	local worn = wornIn(slot)
	if item == worn then return end
	local lines = {}
	for _, id in ipairs(ns.db.prios) do
		local value = item and ns.StatOf(item, id, slot) or 0
		local diff = diffText(id, value - (worn and ns.StatOf(worn, id, slot) or 0))
		if diff ~= "" then
			lines[#lines + 1] = { ns.STAT_BY_ID[id].name, ns.FormatStat(id, value) .. "  " .. diff }
		end
	end
	if #lines == 0 then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(item and qualityColor(item.quality) .. item.name .. "|r" or ns.SLOT_NAMES[slot] .. ": leer")
	if worn then GameTooltip:AddLine("statt " .. qualityColor(worn.quality) .. worn.name .. "|r", 0.6, 0.6, 0.6) end
	for _, line in ipairs(lines) do GameTooltip:AddDoubleLine(line[1], line[2], 1, 0.82, 0, 1, 1, 1) end
	GameTooltip:Show()
end

-- Unsichtbare Fläche über dem Symbol. Klicks gehen an die Zeile weiter.
local function buildIconArea(row)
	local area = CreateFrame("Button", nil, row)
	area:SetSize(29, 29)
	area:SetPoint("LEFT", 0, 0)
	area:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	area:SetScript("OnEnter", function(self)
		row:LockHighlight()
		showItemTooltip(self, row.item, row.slotID)
	end)
	area:SetScript("OnLeave", function()
		row:UnlockHighlight()
		hideTooltips()
	end)
	area:SetScript("OnHide", function()
		row:UnlockHighlight()
		hideTooltips()
	end)
	area:SetScript("OnClick", function(self, mouse)
		row:GetScript("OnClick")(row, mouse)
		hideTooltips()
		showItemTooltip(self, row.item, row.slotID)
	end)
	row.iconArea = area
end

local function buildItemRows()
	frame.itemRows = {}
	local top, columnWidth = -238, (WIDTH - LEFT - 36) / 2
	for i, slot in ipairs(ns.SLOT_ORDER) do
		local column = i > 9 and 1 or 0
		local row = CreateFrame("Button", nil, frame)
		row:SetSize(columnWidth - 6, 29)
		row:SetPoint("TOPLEFT", LEFT + 16 + column * columnWidth, top - ((i - 1) % 9) * 31)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local hover = row:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.08)
		row.lockBg = row:CreateTexture(nil, "BACKGROUND")
		row.lockBg:SetAllPoints()
		row.lockBg:SetColorTexture(0.2, 0.5, 1, 0.28)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(27, 27)
		row.icon:SetPoint("LEFT", 1, 0)
		row.name = text(row, "GameFontHighlightSmall", "TOPLEFT", 33, -2, columnWidth - 44)
		row.info = text(row, "GameFontDisableSmall", "TOPLEFT", 33, -15, columnWidth - 44)
		row.slotID = slot
		row:SetScript("OnClick", function(self, mouse)
			if mouse == "LeftButton" and IsModifiedClick() then
				if self.item then HandleModifiedItemClick(self.item.link) end
			else
				toggleLock(self.slotID)
			end
		end)
		row:SetScript("OnEnter", function(self) showChangeTooltip(self, self.item, self.slotID) end)
		row:SetScript("OnLeave", hideTooltips)
		buildIconArea(row)
		frame.itemRows[slot] = row
	end
end

-- Freier Platz unter der rechten Item-Spalte: Übersicht der Setboni.
local function buildSetRow()
	local columnWidth = (WIDTH - LEFT - 36) / 2
	local row = CreateFrame("Button", nil, frame)
	row:SetSize(columnWidth - 6, 29)
	row:SetPoint("TOPLEFT", LEFT + 16 + columnWidth, -238 - 8 * 31)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 1, 1, 0.08)
	row.name = text(row, "GameFontNormalSmall", "TOPLEFT", 4, -2, columnWidth - 14)
	row.info = text(row, "GameFontDisableSmall", "TOPLEFT", 4, -15, columnWidth - 14)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Setboni dieser Kombination")
		for _, active in ipairs(self.sets) do
			GameTooltip:AddLine(("%s: %d Teil(e)"):format(active.set.name, active.count), 1, 0.82, 0)
			for _, bonus in ipairs(active.set.bonuses) do
				local on = active.count >= bonus.need
				local note = on and (bonus.stats and " |cff40d040[gerechnet]|r" or " |cffff9020[nicht verrechenbar]|r") or ""
				local shade = on and 1 or 0.5
				GameTooltip:AddLine(("(%s%d) %s%s"):format(bonus.guessed and "max. " or "", bonus.need, bonus.text, note), shade, shade, shade, true)
			end
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	frame.setRow = row
end

-- WoW kann keine Webseiten öffnen, deshalb stehen die Adressen in Feldern zum Kopieren.
local function buildLinks(parent, x, y)
	local rows = {}
	for i = 1, 2 do
		local row = CreateFrame("Frame", nil, parent)
		row:SetSize(620, 22)
		row:SetPoint("TOPLEFT", x, y - (i - 1) * 24)
		row.label = text(row, "GameFontNormalSmall", "LEFT", 0, 0, 140)
		local box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
		box:SetSize(468, 20)
		box:SetPoint("LEFT", 150, 0)
		box:SetAutoFocus(false)
		box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
		box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		box:SetScript("OnTextChanged", function(self, byUser)
			if byUser and row.url then
				self:SetText(row.url)
				self:HighlightText()
			end
		end)
		row.box = box
		rows[i] = row
	end
	return rows
end

local function drawLinks(rows, show)
	local links = show and ns.GuideLinks() or {}
	for i, row in ipairs(rows) do
		local link = links[i]
		row:SetShown(link ~= nil)
		if link and row.url ~= link[2] then
			row.url = link[2]
			row.label:SetText(link[1])
			row.box:SetText(link[2])
			row.box:SetCursorPosition(0)
		end
	end
end

-- Import-Fenster mit Vorschau: Man sieht vor dem Übernehmen, was erkannt wird.
local importFrame

local function statNames(ids)
	local names = {}
	for i, id in ipairs(ids) do names[i] = ns.STAT_BY_ID[id].name end
	return names
end

local function previewImport()
	local input = importFrame.input:GetText()
	local result = ns.ParseImport(input, MAX_PRIOS)
	importFrame.result = result
	local lines = {}
	if #result.order > 0 then
		lines[1] = "|cff40d040Erkannt:|r " .. table.concat(statNames(result.order), " > ")
	elseif input:find("%S") then
		lines[1] = "|cffff5050Darin erkenne ich keinen Wert.|r"
	end
	if #result.unknown > 0 then
		local shown = {}
		for i = 1, math.min(#result.unknown, 6) do shown[i] = result.unknown[i]:sub(1, 40) end
		local more = #result.unknown > 6 and (" und %d weitere"):format(#result.unknown - 6) or ""
		lines[#lines + 1] = "|cffff9020Wird übersprungen:|r " .. table.concat(shown, ", ") .. more
	end
	if #result.dropped > 0 then
		lines[#lines + 1] = ("|cffff9020Kein Platz (höchstens %d):|r "):format(MAX_PRIOS) .. table.concat(statNames(result.dropped), ", ")
	end
	if result.otherClass then
		lines[#lines + 1] = ("|cffff9020Achtung: Der Text ist für die Klasse %s.|r"):format(result.class)
	end
	importFrame.preview:SetText(table.concat(lines, "\n"))
	importFrame.accept:SetEnabled(#result.order > 0)
end

local function buildImport()
	local f = CreateFrame("Frame", "GearPrioImportFrame", UIParent, "BackdropTemplate")
	importFrame = f
	f:Hide()
	f:SetSize(660, 400)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetBackdrop(BACKDROP)
	table.insert(UISpecialFrames, "GearPrioImportFrame")
	text(f, "GameFontNormalLarge", "TOPLEFT", 20, -20):SetText("Reihenfolge importieren")
	f.links = buildLinks(f, 20, -48)
	f.help = text(f, "GameFontHighlightSmall", "TOPLEFT", 20, -102)
	f.help:SetWidth(620)
	f.help:SetText("Hier mit Strg+V einfügen. Es gehen zwei Formate:\nPawn-Text:  ( Pawn: v1: \"Name\": Strength=0.5, Stamina=1.0 )\nEinfache Liste:  Hit > Crit > Haste > Agility  (auch mit Kommas, Nummern oder einem Wert je Zeile, Deutsch oder Englisch)")

	local well = CreateFrame("ScrollFrame", nil, f)
	well:SetSize(612, 112)
	well:SetPoint("TOPLEFT", 24, -158)
	local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	bg:SetColorTexture(0, 0, 0, 0.5)
	bg:SetSize(620, 120)
	bg:SetPoint("TOPLEFT", 20, -154)
	local input = CreateFrame("EditBox", nil, well)
	input:SetMultiLine(true)
	input:SetAutoFocus(false)
	input:SetFontObject("ChatFontNormal")
	input:SetSize(608, 112)
	input:SetMaxLetters(4000)
	input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	input:SetScript("OnTextChanged", previewImport)
	well:SetScrollChild(input)
	well:EnableMouse(true)
	well:SetScript("OnMouseDown", function() input:SetFocus() end)
	f.input = input

	f.preview = text(f, "GameFontHighlightSmall", "TOPLEFT", 20, -282)
	f.preview:SetWidth(620)
	f.preview:SetJustifyV("TOP")
	f.accept = button(f, "Reihenfolge ersetzen", 170, 24, function()
		ns.db.prios = f.result.order
		f:Hide()
		changed()
	end)
	f.accept:SetPoint("BOTTOMLEFT", 20, 18)
	local cancel = button(f, CANCEL or "Abbrechen", 120, 24, function() f:Hide() end)
	cancel:SetPoint("BOTTOMLEFT", 198, 18)
end

function ns.ShowImport()
	if not importFrame then buildImport() end
	drawLinks(importFrame.links, true)
	importFrame.input:SetText("")
	previewImport()
	importFrame:Show()
	importFrame.input:SetFocus()
end

local function build()
	frame = CreateFrame("Frame", "GearPrioFrame", UIParent, "BackdropTemplate")
	frame:Hide()
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetBackdrop(BACKDROP)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint()
		ns.db.pos = { point, relative, x, y }
	end)
	local pos = ns.db.pos
	if pos then
		frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		frame:SetPoint("CENTER")
	end
	table.insert(UISpecialFrames, "GearPrioFrame")

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -8, -8)

	text(frame, "GameFontNormalLarge", "TOPLEFT", 20, -20):SetText("GearPrio")
	text(frame, "GameFontNormal", "TOPLEFT", 20, -52):SetText("Deine Reihenfolge")
	text(frame, "GameFontNormal", "TOPLEFT", LEFT + 20, -52):SetText("Mögliche Kombinationen")

	local line = frame:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 1, 1, 0.15)
	line:SetSize(1, HEIGHT - 70)
	frame.line = line
	line:SetPoint("TOPLEFT", LEFT + 4, -50)

	buildPrioRows()
	buildVariantRows()
	buildItemRows()
	buildSetRow()

	-- Alles unter der Liste rutscht mit, wenn sie länger wird.
	local lower = CreateFrame("Frame", nil, frame)
	lower:SetSize(LEFT, 300)
	lower:SetPoint("TOPLEFT", 0, 0)
	frame.lower = lower

	frame.add = button(lower, "+ Wert hinzufügen", LEFT - 28, 24, function(self) openStatMenu(self) end)
	frame.add:SetPoint("TOPLEFT", 18, -276)

	frame.import = button(lower, "Importieren", 134, 22, function() ns.ShowImport() end)
	frame.import:SetPoint("TOPLEFT", 18, -302)
	tooltip(frame.import, "Importieren", "Übernimmt eine Reihenfolge aus einem Pawn-Text oder einer einfachen Liste, z. B. von Wowhead.")
	frame.clear = button(lower, "Alle löschen", 134, 22, function() StaticPopup_Show("GEARPRIO_CLEAR") end)
	frame.clear:SetPoint("TOPLEFT", 156, -302)

	frame.falloff = text(lower, "GameFontHighlightSmall", "TOPLEFT", 20, -344, 190)
	local function stepButton(label, x, delta)
		local b = button(lower, label, 24, 20, function()
			ns.db.falloff = math.max(20, math.min(90, ns.db.falloff + delta))
			ns.Refresh()
		end)
		b:SetPoint("TOPLEFT", x, -340)
		tooltip(b, "Ausgewogen", "Gilt nur für die Variante \"Ausgewogen\": So viel zählt jeder Rang im Vergleich zum Rang darüber. Kleine Zahl = der erste Wert dominiert.")
	end
	stepButton("-", 222, -10)
	stepButton("+", 247, 10)

	frame.checks = {
		checkbox(lower, 16, -368, "Bank einbeziehen", "useBank", "Bezieht Items ein, die beim letzten Bankbesuch in der Bank lagen."),
		checkbox(lower, 16, -416, "Umwandlungen einrechnen", "convert", "Beispiel: Gibt ein Talent Angriffskraft aus Intelligenz, zählt Intelligenz als Angriffskraft mit. Auch feste Klassenregeln wie Stärke zu Angriffskraft. Welche gelten, siehst du, wenn du mit der Maus über einen Wert mit blauem + fährst."),
		checkbox(lower, 16, -392, "Minimap-Symbol", "minimap", "Das Fenster geht auch immer mit /gearprio oder /gprio auf."),
	}

	-- Nur für Druiden: Katze oder Bär
	local isDruid = select(2, UnitClass("player")) == "DRUID"
	if isDruid then
		frame.form = button(lower, "", LEFT - 28, 22, function(self) openFormMenu(self) end)
		frame.form:SetPoint("TOPLEFT", 18, -444)
		tooltip(frame.form, "Gestalt", "Entscheidet, ob Beweglichkeit Angriffskraft gibt (nur Katze) und was Heart of the Wild verstärkt. Automatisch: Mit Rüstung, Verteidigung oder Ausweichen in deiner Liste gilt Bär, sonst Katze.")
	end

	frame.status = text(lower, "GameFontDisableSmall", "TOPLEFT", 20, isDruid and -474 or -450)
	frame.status:SetWidth(LEFT - 32)
	frame.status:SetJustifyV("TOP")

	frame.title = text(frame, "GameFontNormal", "TOPLEFT", LEFT + 20, -218, WIDTH - LEFT - 50)
	frame.hint = text(frame, "GameFontHighlight", "TOPLEFT", LEFT + 20, -92)
	frame.hint:SetWidth(WIDTH - LEFT - 60)
	frame.hint:SetText("Füge links deine Werte hinzu, den wichtigsten zuerst, z. B. Zaubermacht, Intelligenz, Willenskraft.\n\nNicht sicher? Hier ist der passende Wowhead-Guide: Link anklicken, mit Strg+C kopieren und im Browser öffnen. Die Reihenfolge von dort kannst du links importieren.")
	frame.links = buildLinks(frame, LEFT + 20, -164)

	local version = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", 20, 20)
	version:SetText("GearPrio " .. (C_AddOns.GetAddOnMetadata(ADDON, "Version") or ""))

	frame.equip = button(frame, "Anlegen", 170, 26, function() ns.EquipPlan(view.plan) end)
	frame.equip:SetPoint("BOTTOMLEFT", LEFT + 16, 20)
	frame.save = button(frame, "Als Set speichern", 170, 26, function() StaticPopup_Show("GEARPRIO_SAVE", nil, nil, view.plan) end)
	frame.save:SetPoint("LEFT", frame.equip, "RIGHT", 8, 0)

	frame:SetScript("OnShow", ns.Refresh)
end

-- Anzeige -------------------------------------------------------------------------

local function atCap(id, value)
	local cap = view.caps and view.caps[id]
	return cap and cap.room and value >= cap.room - 0.001
end

local function valueText(id, value)
	local out = ns.FormatStat(id, value)
	if atCap(id, value) then out = "|cff70b0ff" .. out .. "|r" end
	return out
end

local function drawPrios()
	local prios = ns.db.prios
	for i, row in ipairs(frame.prioRows) do
		local id = prios[i]
		row:SetShown(id ~= nil)
		if id then
			row.name:SetText(("|cffffd100%d.|r %s"):format(i, ns.STAT_BY_ID[id].name))
			row.up:SetEnabled(i > 1)
			row.down:SetEnabled(i < #prios)
		end
	end
	frame.add:SetEnabled(#prios < MAX_PRIOS)
	frame.clear:SetEnabled(#prios > 0)
	frame.falloff:SetText(("Nächster Rang zählt %d%%"):format(ns.db.falloff))
	if frame.form then
		local name = FORM_NAME[ns.DruidForm(prios)]
		frame.form:SetText("Gestalt: " .. (ns.db.druidForm == "auto" and ("Automatisch (%s)"):format(name) or name))
	end
	local extra = math.max(0, #prios - FREE_ROWS) * ROW_H
	frame:SetHeight(HEIGHT + extra)
	frame.line:SetHeight(HEIGHT - 70 + extra)
	frame.lower:SetPoint("TOPLEFT", 0, -extra)
	for _, cb in ipairs(frame.checks) do cb:SetChecked(ns.db[cb.key]) end
end

local function drawCaps(caps)
	for i, id in ipairs(ns.db.prios) do
		local cap = caps[id]
		local label = "|cff909090kein Cap|r"
		if cap then label = (cap.readable and "max " or "? ") .. ns.CapNumber(id, cap.cap) end
		frame.prioRows[i].cap:SetText(label)
		local plus = #ns.ConversionLines(id, view.conversions) > 0 and " |cff70b0ff+|r" or ""
		frame.prioRows[i].name:SetText(("|cffffd100%d.|r %s%s"):format(i, ns.STAT_BY_ID[id].name, plus))
	end
end

local function drawStatus(scan)
	local parts = { ("%d Items berücksichtigt"):format(#scan.items) }
	if scan.unusable > 0 then parts[#parts + 1] = ("%d kannst du nicht tragen"):format(scan.unusable) end
	if scan.loading > 0 then parts[#parts + 1] = ("|cffffd100%d werden noch geladen|r"):format(scan.loading) end
	if (scan.ignoredSets or 0) > 0 then parts[#parts + 1] = ("|cffffd100Zu viele Sets: %d nicht abgewogen|r"):format(scan.ignoredSets) end
	if ns.db.useBank then
		if ns.bankOpen then
			parts[#parts + 1] = "Bank: offen"
		elseif ns.db.bank then
			parts[#parts + 1] = "Bank: Stand " .. date("%d.%m. %H:%M", ns.db.bank.time)
		else
			parts[#parts + 1] = "|cffff9020Bank: noch unbekannt. Öffne sie einmal, damit ich sie lesen kann.|r"
		end
	end
	frame.status:SetText(table.concat(parts, "\n"))
end

local function drawSets(plan)
	local row = frame.setRow
	row.sets = ns.ActiveSets(plan.slots, view.scan)
	row:SetShown(#row.sets > 0)
	local names, counted, other = {}, 0, 0
	for _, active in ipairs(row.sets) do
		names[#names + 1] = ("%s (%d)"):format(active.set.name, active.count)
		for _, bonus in ipairs(active.set.bonuses) do
			if active.count >= bonus.need then
				if bonus.stats then counted = counted + 1 else other = other + 1 end
			end
		end
	end
	row.name:SetText(table.concat(names, ", "))
	local info = ("Setboni: %d gerechnet"):format(counted)
	if other > 0 then info = info .. (", |cffff9020%d nicht verrechenbar|r"):format(other) end
	row.info:SetText(info)
end

local function drawItems(plan)
	local changes, bank = 0, 0
	for slot, row in pairs(frame.itemRows) do
		local item = plan.slots[slot]
		local locked = ns.db.locks[slot] and " |cff70b0ffGESPERRT|r" or ""
		row.lockBg:SetShown(ns.db.locks[slot] == true)
		row.item = item
		if item then
			row.icon:SetTexture(item.icon)
			row.name:SetText(qualityColor(item.quality) .. item.name .. "|r")
			local info = ns.SLOT_NAMES[slot] .. " - "
			if item.source == "worn" and item.slot == slot then
				info = info .. "|cff8a8a8ableibt|r"
			else
				changes = changes + 1
				if ns.InBank(item) then bank = bank + 1 end
				info = info .. ns.SourceText(item)
				if item.willBind then info = info .. " |cffffd100wird gebunden|r" end
			end
			row.info:SetText(info .. locked)
		else
			row.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
			row.name:SetText("|cff707070leer|r")
			row.info:SetText(ns.SLOT_NAMES[slot] .. locked)
		end
	end
	local title = plan.label .. (changes == 0 and ": schon komplett angelegt" or (": %d Teil(e) wechseln"):format(changes))
	if bank > 0 then
		title = title .. ("  |cffff9020%d %s in der Bank%s|r"):format(bank, bank == 1 and "liegt" or "liegen", ns.bankOpen and "" or ", erst holen")
	end
	frame.title:SetText(title)
	frame.equip:SetText(bank > 0 and ns.bankOpen and "Holen und anlegen" or "Anlegen")
	frame.equip:SetEnabled(changes > 0 and not ns.IsEquipping())
end

local cancelWork, show

function ns.Refresh()
	if cancelWork then cancelWork() end
	cancelWork = nil
	if not frame or not frame:IsShown() then return end
	drawPrios()
	if InCombatLockdown() then
		frame.status:SetText("|cffff9020Im Kampf rechne ich nicht. Danach geht es automatisch weiter.|r")
		frame.equip:SetEnabled(false)
		return
	end
	local prios = ns.db.prios
	local scan = ns.Scan()
	view.conversions = ns.GetConversions(prios)
	ns.ApplyConversions(scan, view.conversions)
	local caps = ns.GetCaps(scan, prios)
	view.caps = caps
	drawCaps(caps)
	view.scan = scan
	drawStatus(scan)
	frame.equip:SetEnabled(false)
	frame.save:SetEnabled(false)
	frame.title:SetText("Rechne ...")
	cancelWork = ns.RunSliced(function()
		return ns.BuildVariants(scan, prios, ns.db.locks, ns.db.falloff / 100, caps)
	end, function(variants)
		cancelWork = nil
		if not InCombatLockdown() then show(variants) end
	end)
end

function show(variants)
	local prios, scan = ns.db.prios, view.scan
	local plan
	for _, v in ipairs(variants) do
		if v.kind == view.selected then plan = v end
	end
	plan = plan or variants[2] or variants[1]
	view.plan, view.variants = plan, variants

	drawStatus(scan)
	for c, header in ipairs(frame.headers) do
		header:SetText(prios[c] and ns.STAT_BY_ID[prios[c]].short or "")
	end
	for i, row in ipairs(frame.variantRows) do
		local v = variants[i]
		row.variant = v
		row:SetShown(v ~= nil)
		if v then
			row.bg:SetShown(v == plan)
			row.name:SetText(v.label)
			for c, cell in ipairs(row.cells) do
				local id = prios[c]
				cell:SetText(id and valueText(id, v.totals[id]) or "")
				row.diffs[c]:SetText(id and diffText(id, v.totals[id] - variants[1].totals[id]) or "")
			end
		end
	end
	frame.hint:SetShown(#prios == 0)
	drawLinks(frame.links, #prios == 0)
	drawItems(plan)
	drawSets(plan)
	frame.save:SetEnabled(next(plan.slots) ~= nil and not ns.IsEquipping())
end

local queued
function ns.QueueRefresh()
	if queued then return end
	queued = true
	C_Timer.After(0.2, function()
		queued = nil
		if not ns.IsEquipping() then ns.Refresh() end
	end)
end

function ns.Show()
	if not frame then build() end
	frame:Show()
end

function ns.Toggle()
	if frame and frame:IsShown() then frame:Hide() else ns.Show() end
end

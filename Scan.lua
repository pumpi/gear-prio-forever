-- Scan.lua: liest Ausrüstung, Taschen und Bank.
local ADDON, ns = ...

ns.SLOT_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
ns.SLOT_NAMES = {
	[1] = "Kopf", [2] = "Hals", [3] = "Schultern", [5] = "Brust", [6] = "Taille", [7] = "Beine",
	[8] = "Füße", [9] = "Handgelenke", [10] = "Hände", [11] = "Ring 1", [12] = "Ring 2",
	[13] = "Schmuck 1", [14] = "Schmuck 2", [15] = "Rücken", [16] = "Waffenhand",
	[17] = "Schildhand", [18] = "Distanz/Relikt",
}

ns.EQUIP_SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
	INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
	INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local BIND_ON_EQUIP = 2
local FISHING_POLE = 20

-- Vergleichbarer Schlüssel ohne die Teile des Links, die sich mit der Charakterstufe ändern.
function ns.LinkKey(link)
	local body = link:match("item:([%-%d:]+)")
	if not body then return link end
	local f = {}
	for part in (body .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
	local bonuses = {}
	local count = tonumber(f[13]) or 0
	for i = 1, count do bonuses[i] = f[13 + i] or "" end
	return table.concat({ f[1] or "", f[2] or "", f[7] or "", table.concat(bonuses, ".") }, "|")
end

local function guidOf(location)
	local ok, guid = pcall(C_Item.GetItemGUID, location)
	return ok and ns.Readable(guid) or nil
end

function ns.WornRef(slot)
	local link = ns.Readable(GetInventoryItemLink("player", slot))
	if not link then return nil end
	return { source = "worn", slot = slot, link = link, guid = guidOf(ItemLocation:CreateFromEquipmentSlot(slot)), bound = true }
end

local function bagRef(source, bag, slot, tab)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	local link = info and ns.Readable(info.hyperlink)
	if not link then return nil end
	return {
		source = source, bag = bag, slot = slot, tab = tab, link = link, bound = info.isBound and true or false,
		guid = guidOf(ItemLocation:CreateFromBagAndSlot(bag, slot)),
	}
end

local function isGear(link)
	local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
	return equipLoc and ns.EQUIP_SLOTS[equipLoc] ~= nil
end

function ns.LastBag() return NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 end

function ns.EachBagItem(callback)
	for bag = 0, ns.LastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local ref = bagRef("bag", bag, slot)
			if ref and callback(ref) then return ref end
		end
	end
end

-- Bank ---------------------------------------------------------------------
-- Der Client zeigt den Bankinhalt nur, solange die Bank offen ist. Deshalb merkt
-- sich das Addon den letzten Stand.

local BANKS = {
	{ source = "bank", type = function() return Enum.BankType.Character end },
	{ source = "abank", type = function() return Enum.BankType.Account end },
}

function ns.EachOpenBankItem(callback)
	if not ns.bankOpen then return end
	for _, bank in ipairs(BANKS) do
		local bankType = bank.type()
		if C_Bank.CanViewBank(bankType) then
			for tab, data in ipairs(C_Bank.FetchPurchasedBankTabData(bankType) or {}) do
				for slot = 1, C_Container.GetContainerNumSlots(data.ID) or 0 do
					local ref = bagRef(bank.source, data.ID, slot, tab)
					if ref and callback(ref) then return ref end
				end
			end
		end
	end
end

function ns.ScanBank()
	if not ns.bankOpen then return end
	local slots, found = 0, {}
	for _, bank in ipairs(BANKS) do
		local bankType = bank.type()
		if C_Bank.CanViewBank(bankType) then
			for _, data in ipairs(C_Bank.FetchPurchasedBankTabData(bankType) or {}) do
				slots = slots + (C_Container.GetContainerNumSlots(data.ID) or 0)
			end
		end
	end
	if slots == 0 then return end -- Daten noch nicht da: alten Stand behalten
	ns.EachOpenBankItem(function(ref)
		if isGear(ref.link) then found[#found + 1] = ref end
	end)
	ns.db.bank = { items = found, time = time() }
end

-- Kann der Charakter das Item tragen? ----------------------------------------

local function isRed(color)
	return color and color.r and color.r > 0.9 and color.g < 0.25 and color.b < 0.25
end

-- Nicht erfüllte Anforderungen (Klasse, Rüstungsart, Waffenfertigkeit, Ruf ...) schreibt
-- der Client rot in den Tooltip. Rote Haltbarkeit ist keine Anforderung.
local function tooltipLines(link)
	local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
	return ok and type(data) == "table" and data.lines or {}
end

local function redLine(lines)
	local durability = DURABILITY_TEMPLATE and DURABILITY_TEMPLATE:match("^[^%%]+")
	for _, line in ipairs(lines) do
		local left, right = ns.Readable(line.leftText), ns.Readable(line.rightText)
		if not (durability and left and left:find(durability, 1, true) == 1) then
			if left and left ~= "" and isRed(line.leftColor) then return left end
			if right and right ~= "" and isRed(line.rightColor) then return right end
		end
	end
	return nil
end

local function usable(ref, itemID, minLevel)
	if ref.source == "worn" then return true end
	if minLevel and minLevel > UnitLevel("player") then return false end
	if C_PlayerInfo.CanUseItem and ns.Readable(C_PlayerInfo.CanUseItem(itemID)) == false then return false end
	return redLine(tooltipLines(ref.link)) == nil
end

-- Item mit allen Daten; nil + true, wenn der Client die Daten noch lädt.
local requested = {}
local function build(ref)
	local itemID, _, _, equipLoc, icon, _, subclassID = C_Item.GetItemInfoInstant(ref.link)
	local slots = equipLoc and ns.EQUIP_SLOTS[equipLoc]
	if not slots then return nil end
	local name, _, quality, itemLevel, minLevel, _, _, _, _, _, _, classID, _, bindType, _, setID = C_Item.GetItemInfo(ref.link)
	local raw = name and C_Item.GetItemStats(ref.link)
	if not name then
		if not requested[itemID] then
			requested[itemID] = true
			C_Item.RequestLoadItemDataByID(itemID)
			return nil, true
		end
		return nil, true
	end
	if classID == 2 and subclassID == FISHING_POLE and ref.source ~= "worn" then return nil end
	if setID == 0 then setID = nil end
	local isUnique, _, limitCount, limitID = C_Item.GetItemUniquenessByID(ref.link)
	return {
		source = ref.source, bag = ref.bag, slot = ref.slot, tab = ref.tab, link = ref.link, guid = ref.guid,
		key = ns.LinkKey(ref.link), id = itemID, name = name, icon = icon, quality = quality or 1,
		level = itemLevel or 0, setID = setID, equipLoc = equipLoc, slots = slots,
		stats = ns.ReadStats(raw or {}),
		unique = isUnique, limitID = limitID, limitCount = limitCount,
		willBind = not ref.bound and bindType == BIND_ON_EQUIP,
		usable = usable(ref, itemID, minLevel),
	}
end

-- Zu jedem Set, von dem brauchbare Teile da sind, die Boni lesen.
local function readSets(result)
	local wornCount = {}
	for _, item in pairs(result.worn) do
		if item.setID then wornCount[item.setID] = (wornCount[item.setID] or 0) + 1 end
	end
	for _, item in ipairs(result.items) do
		local id = item.setID
		if id then
			local set = result.sets[id]
			if not set then
				set = { id = id, name = C_Item.GetItemSetInfo(id) or "Set", owned = 0 }
				set.bonuses = ns.ReadSetBonuses(id, tooltipLines(item.link), wornCount[id] or 0)
				result.sets[id] = set
			end
			set.owned = set.owned + 1
		end
	end
end

-- -> { items = {...}, worn = { [slot] = item }, loading = Anzahl, unusable = Anzahl }
function ns.Scan()
	local result = { items = {}, worn = {}, sets = {}, loading = 0, unusable = 0 }
	local seen = {}
	local function add(ref)
		if ref.guid then
			if seen[ref.guid] then return end
			seen[ref.guid] = true
		end
		if not isGear(ref.link) then return end
		local item, loading = build(ref)
		if loading then result.loading = result.loading + 1 end
		if not item then return end
		if not item.usable then
			result.unusable = result.unusable + 1
			return
		end
		result.items[#result.items + 1] = item
		if item.source == "worn" then result.worn[item.slot] = item end
	end

	for _, slot in ipairs(ns.SLOT_ORDER) do
		local ref = ns.WornRef(slot)
		if ref then add(ref) end
	end
	ns.EachBagItem(function(ref) add(ref) end)
	if ns.db.useBank then
		if ns.bankOpen then ns.ScanBank() end
		for _, ref in ipairs(ns.db.bank and ns.db.bank.items or {}) do add(ref) end
	end
	readSets(result)
	return result
end

function ns.SourceText(item)
	if item.source == "worn" then return "|cff8a8a8aangelegt|r" end
	if item.source == "bag" then return "|cff40d040Tasche|r" end
	if item.source == "bank" then return ("|cffff9020BANK, Fach %d|r"):format(item.tab or 1) end
	return ("|cffff9020ACCOUNTBANK, Fach %d|r"):format(item.tab or 1)
end

function ns.InBank(item) return item.source == "bank" or item.source == "abank" end

-- Equip.lua: Items aus der Bank holen, anlegen und Sets speichern.
local ADDON, ns = ...

local TICK, TIMEOUT, MAX_TRIES = 0.15, 2.5, 3
local BIND_POPUPS = { "EQUIP_BIND", "EQUIP_BIND_REFUNDABLE", "EQUIP_BIND_TRADEABLE" }

local function sameItem(ref, item)
	if not ref then return false end
	if ref.guid and item.guid then return ref.guid == item.guid end
	return ns.LinkKey(ref.link) == item.key
end

function ns.IsWorn(item, slot) return sameItem(ns.WornRef(slot), item) end

local function findInBags(item)
	return ns.EachBagItem(function(ref) return sameItem(ref, item) end)
end

local function findWorn(item)
	for _, slot in ipairs(ns.SLOT_ORDER) do
		local ref = ns.WornRef(slot)
		if sameItem(ref, item) then return ref end
	end
end

-- Nur normale Taschen, keine Köcher oder Seelentaschen.
local function freeBagSlot()
	for bag = 0, ns.LastBag() do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free and free > 0 and (family or 0) == 0 then
			local list = C_Container.GetContainerFreeSlots(bag)
			if list and list[1] then return bag, list[1] end
		end
	end
end

local function bindPopupOpen()
	for _, which in ipairs(BIND_POPUPS) do
		if StaticPopup_Visible(which) then return true end
	end
	return false
end

-- Aufteilen: was ist zu tun, was liegt in der Bank?
-- Waffen- und Schildhand gehören zusammen: Fehlt eine Hälfte, bleiben beide Slots, wie sie sind.
function ns.SplitPlan(slots)
	local ready, bank, skipped = {}, {}, {}
	local handsInBank = (slots[16] and ns.InBank(slots[16])) or (slots[17] and ns.InBank(slots[17]))
	for _, slot in ipairs(ns.SLOT_ORDER) do
		local item = slots[slot]
		if item and not ns.IsWorn(item, slot) then
			local op = { slot = slot, item = item, tries = 0 }
			if ns.InBank(item) then
				bank[#bank + 1] = op
			elseif handsInBank and (slot == 16 or slot == 17) then
				skipped[#skipped + 1] = op
			else
				ready[#ready + 1] = op
			end
		end
	end
	return ready, bank, skipped
end

local job

local function finish(message)
	if job and job.ticker then job.ticker:Cancel() end
	local done = job
	job = nil
	if message then ns.Print(message) end
	if done and #done.failed > 0 then
		ns.Print("Nicht geklappt: " .. table.concat(done.failed, ", "))
	end
	if done and not message then
		if #done.failed == 0 then ns.Print(("Fertig, %d Teil(e) angelegt."):format(done.count)) end
		if done.setName then ns.StoreSet(done.setName, done.slots) end
	end
	ns.QueueRefresh()
end

function ns.IsEquipping() return job ~= nil end

local function startFetch(op)
	local ref = ns.EachOpenBankItem(function(r) return sameItem(r, op.item) end)
	local bag, slot = freeBagSlot()
	if not ref then return false, "nicht mehr in der Bank" end
	if not bag then return false, "Taschen voll" end
	ClearCursor()
	C_Container.PickupContainerItem(ref.bag, ref.slot)
	if not CursorHasItem() then return true end -- noch gesperrt, nächster Versuch
	C_Container.PickupContainerItem(bag, slot)
	return true
end

local function startEquip(op)
	ClearCursor()
	local ref = findInBags(op.item)
	if ref then
		C_Container.PickupContainerItem(ref.bag, ref.slot)
	else
		ref = findWorn(op.item)
		if not ref then return false, "nicht gefunden" end
		PickupInventoryItem(ref.slot)
	end
	if not CursorHasItem() then return true end
	if not C_PaperDollInfo.CursorCanGoInSlot(op.slot) or IsInventoryItemLocked(op.slot) then
		ClearCursor()
		return true -- später noch einmal, wenn andere Slots getauscht sind
	end
	PickupInventoryItem(op.slot)
	return true
end

local function isDone(op)
	if op.fetch then return findInBags(op.item) ~= nil end
	return ns.IsWorn(op.item, op.slot)
end

local function tick()
	if not job then return end
	if InCombatLockdown() then return finish("Abgebrochen: Du bist im Kampf.") end
	local op = job.active
	if bindPopupOpen() then
		-- Seelenbindung bestätigt immer der Spieler selbst.
		if op then op.asked = true; op.started = GetTime() end
		return
	end
	if op then
		if isDone(op) then
			if not op.fetch then job.count = job.count + 1 end
			job.active = nil
		elseif GetTime() - op.started > (op.asked and 1 or TIMEOUT) then
			ClearCursor()
			op.tries = op.tries + 1
			job.active = nil
			if op.asked or op.tries >= MAX_TRIES then
				job.failed[#job.failed + 1] = op.item.name
			else
				table.insert(job.queue, op)
			end
		end
		return
	end
	op = table.remove(job.queue, 1)
	if not op then return finish() end
	if isDone(op) then return end
	op.started = GetTime()
	job.active = op
	local ok, reason = (op.fetch and startFetch or startEquip)(op)
	if not ok then
		job.active = nil
		job.failed[#job.failed + 1] = ("%s (%s)"):format(op.item.name, reason)
	end
end

local function run(slots, ops, fetch, setName)
	job = { slots = slots, queue = {}, failed = {}, count = 0, setName = setName }
	for _, op in ipairs(fetch) do
		table.insert(job.queue, { slot = op.slot, item = op.item, tries = 0, fetch = true })
	end
	for _, op in ipairs(ops) do table.insert(job.queue, op) end
	if #job.queue == 0 then return finish("Hier gibt es gerade nichts anzulegen.") end
	job.ticker = C_Timer.NewTicker(TICK, tick)
end

local function append(a, b)
	local out = {}
	for _, v in ipairs(a) do out[#out + 1] = v end
	for _, v in ipairs(b) do out[#out + 1] = v end
	return out
end

function ns.EquipPlan(plan)
	if job then return ns.Print("Ich bin noch dabei, warte kurz.") end
	if InCombatLockdown() then return ns.Print("Im Kampf geht das nicht.") end
	if UnitIsDeadOrGhost("player") then return ns.Print("Du bist tot, das geht gerade nicht.") end
	if CursorHasItem() then return ns.Print("Lege erst das Item ab, das am Mauszeiger hängt.") end
	local ready, bank, skipped = ns.SplitPlan(plan.slots)
	if #bank == 0 then return run(plan.slots, ready, {}, plan.setName) end
	if ns.bankOpen then
		-- Reihenfolge der Slots beibehalten, damit die Waffenhand vor der Schildhand kommt.
		local all = append(append(ready, skipped), bank)
		table.sort(all, function(a, b) return a.slot < b.slot end)
		return run(plan.slots, all, bank, plan.setName)
	end
	local names = {}
	for _, op in ipairs(bank) do names[#names + 1] = ("%s: %s"):format(ns.SLOT_NAMES[op.slot], op.item.link) end
	ns.waiting = plan
	StaticPopup_Show("GEARPRIO_BANK", table.concat(names, "\n"), nil, { plan = plan, ready = ready })
end

StaticPopupDialogs["GEARPRIO_BANK"] = {
	text = "Diese Items liegen in der Bank:\n\n%s\n\nGeh zur Bank, dort bietet GearPrio an, sie zu holen und anzulegen.",
	button1 = OKAY or "Okay",
	button2 = "Rest schon anlegen",
	OnEscape = function() end, -- sonst löst Escape OnCancel aus und legt den Rest an
	OnCancel = function(_, data, reason)
		if reason == "clicked" and data and not job and not InCombatLockdown() then
			run(data.plan.slots, data.ready, {}, nil)
		end
	end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, wide = 1, preferredIndex = 3,
}

StaticPopupDialogs["GEARPRIO_FETCH"] = {
	text = "GearPrio: %d Item(s) aus deiner Auswahl liegen hier in der Bank. Jetzt holen und alles anlegen?",
	button1 = YES or "Ja",
	button2 = NO or "Nein",
	OnAccept = function(_, plan) ns.EquipPlan(plan) end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}

function ns.OnBankReady()
	local plan = ns.waiting
	if not plan then return end
	ns.waiting = nil
	local _, bank = ns.SplitPlan(plan.slots)
	if #bank > 0 then StaticPopup_Show("GEARPRIO_FETCH", #bank, nil, plan) end
end

-- Sets ------------------------------------------------------------------------
-- Gespeichert wird im Ausrüstungsmanager von WoW. Der kann nur sichern, was gerade
-- getragen wird; deshalb legt das Addon die Kombination vorher an.

local function isComplete(slots)
	for slot, item in pairs(slots) do
		if not ns.IsWorn(item, slot) then return false end
	end
	return true
end

function ns.SetExists(name)
	return C_EquipmentSet.GetEquipmentSetID(name) ~= nil
end

function ns.SaveSet(name, plan)
	if not C_EquipmentSet.CanUseEquipmentSets() then
		return ns.Print("Der Ausrüstungsmanager ist für diesen Charakter noch nicht verfügbar.")
	end
	if isComplete(plan.slots) then return ns.StoreSet(name, plan.slots) end
	ns.EquipPlan({ slots = plan.slots, setName = name })
end

function ns.StoreSet(name, slots)
	if InCombatLockdown() or not isComplete(slots) then
		return ns.Print(("Set \"%s\" nicht gespeichert, weil nicht alles angelegt ist."):format(name))
	end
	C_EquipmentSet.ClearIgnoredSlotsForSave()
	local id = C_EquipmentSet.GetEquipmentSetID(name)
	if id then
		local _, icon = C_EquipmentSet.GetEquipmentSetInfo(id)
		C_EquipmentSet.SaveEquipmentSet(id, icon)
	else
		local icon
		for _, slot in ipairs(ns.SLOT_ORDER) do icon = icon or (slots[slot] and slots[slot].icon) end
		C_EquipmentSet.CreateEquipmentSet(name, icon)
	end
	C_Timer.After(0.5, function()
		if ns.SetExists(name) then
			ns.Print(("Set \"%s\" ist im Ausrüstungsmanager gespeichert."):format(name))
		else
			ns.Print(("WoW hat das Set \"%s\" nicht angenommen. Vielleicht hast du schon die maximale Anzahl an Sets."):format(name))
		end
	end)
end

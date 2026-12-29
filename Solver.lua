-- Solver.lua: findet zu einer Werte-Reihenfolge die beste erlaubte Kombination.
--
-- Werte addieren sich über die Slots. Ohne Setboni ließe sich jeder Slot für sich optimieren;
-- nur Ringe, Schmuck und Waffen/Schildhand hängen zusammen und werden als Paar durchprobiert.
-- Mit Setboni geht das Addon Slot für Slot durch und merkt sich zu jeder Anzahl von Set-Teilen
-- die beste bisherige Kombination. Am Ende kommen die Boni dazu, dann gewinnt die beste.
local ADDON, ns = ...

local EPS = 1e-6
local MAX_STATES = 300 -- Zwischenstände je Slot; mehr braucht nur, wer mehrere Caps und Sets mischt
local MAX_SETS = 4 -- so viele Sets gleichzeitig abwägen, sonst wird es zu langsam
local SINGLE = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 15, 18 }

-- Lange Rechnungen auf mehrere Bilder verteilen, damit das Spiel nicht hängt.
local BUDGET_MS = 10
local sliceEnd
local function breathe()
	if sliceEnd and debugprofilestop() > sliceEnd then coroutine.yield() end
end

-- Ruft done(ergebnis) auf, sobald work() fertig ist. Rückgabe: Funktion zum Abbrechen.
function ns.RunSliced(work, done)
	local co, cancelled = coroutine.create(work), false
	local function step()
		if cancelled then return end
		sliceEnd = debugprofilestop and debugprofilestop() + BUDGET_MS or nil
		local ok, result = coroutine.resume(co)
		sliceEnd = nil
		if not ok then
			cancelled = true
			geterrorhandler()(result)
		elseif coroutine.status(co) == "dead" then
			done(result)
		else
			C_Timer.After(0, step)
		end
	end
	step()
	return function() cancelled = true end
end

-- Größerer Vektor gewinnt, erste Stelle zuerst.
local function better(a, b)
	if not b then return true end
	for i = 1, #a do
		local d = a[i] - b[i]
		if d > EPS then return true elseif d < -EPS then return false end
	end
	return false
end

local function fits(item, slot)
	for _, s in ipairs(item.slots) do
		if s == slot then return true end
	end
	return false
end

local function conflict(a, b)
	if a == b then return true end
	if a.unique and a.id == b.id then return true end
	return a.limitID ~= nil and a.limitID == b.limitID and (a.limitCount or 1) < 2
end

-- Sets, deren Boni für diese Prioritäten zählen und mit den vorhandenen Teilen erreichbar sind.
local function relevantSets(scan, prios)
	local list = {}
	for _, set in pairs(scan.sets) do
		local matters = false
		for _, bonus in ipairs(set.bonuses) do
			for _, id in ipairs(prios) do
				if bonus.stats and bonus.stats[id] and set.owned >= bonus.need then matters = true end
			end
		end
		if matters then list[#list + 1] = set end
	end
	table.sort(list, function(a, b)
		if a.owned ~= b.owned then return a.owned > b.owned end
		return a.id < b.id
	end)
	scan.ignoredSets = math.max(scan.ignoredSets or 0, #list - MAX_SETS)
	for i = #list, MAX_SETS + 1, -1 do list[i] = nil end
	return list
end

-- goal beschreibt, was "besser" heißt (siehe strict und balanced):
--   goal.values(get) -> Liste von Zahlen, die sich über die Slots addieren
--   goal.capped      -> { { index = 1, room = 50 }, ... }: Stellen, die nur bis room zählen
--   goal.finish(sum) -> Liste zum Vergleichen, mit angewandten Caps
-- Bei Gleichstand: wenig über den Cap hinaus, lieber anlassen, was angelegt ist, dann lieber
-- Tasche als Bank, dann höhere Gegenstandsstufe.
local function solve(scan, prios, locks, goal)
	local valuesOf, capped = goal.values, goal.capped
	local size = #valuesOf(function() return 0 end)
	local sets = relevantSets(scan, prios)
	local function finish(sum)
		if #capped == 0 then return sum end
		local out, excess = goal.finish(sum), 0
		for _, c in ipairs(capped) do excess = excess + math.max(0, sum[c.index] - c.room) end
		out[#out + 1] = -excess
		for i = 1, 3 do out[#out + 1] = sum[size + i] end
		return out
	end
	-- Zwischenstände sind nur vergleichbar, wenn sie gleich viele Set-Teile und gleich viel
	-- vom gekappten Wert haben.
	local function keyOf(code, sum)
		local n = #capped
		if n == 0 then return code end
		local key = code
		for i = 1, n do
			local value, room = sum[capped[i].index], capped[i].room
			if value > room then value = room end
			value = math.floor(value * 10 + 0.5)
			-- Zahlen sind schneller als Text, reichen aber nur für zwei Caps.
			if n <= 2 then key = key * 32768 + value else key = key .. ":" .. value end
		end
		return key
	end
	-- Vergleich bei gleichem Schlüssel: Gekappte Werte sind dann gleich viel wert.
	local isCapped = {}
	for _, c in ipairs(capped) do isCapped[c.index] = true end
	local function beats(a, b)
		for i = 1, size do
			if not isCapped[i] then
				local d = a[i] - b[i]
				if d > EPS then return true elseif d < -EPS then return false end
			end
		end
		local excess = 0
		for _, c in ipairs(capped) do
			excess = excess + math.max(0, b[c.index] - c.room) - math.max(0, a[c.index] - c.room)
		end
		if excess > EPS then return true elseif excess < -EPS then return false end
		for i = size + 1, size + 3 do
			local d = a[i] - b[i]
			if d > EPS then return true elseif d < -EPS then return false end
		end
		return false
	end
	-- Teilezahlen aller Sets in einer Zahl: Set 1 zählt in Einern, Set 2 in 16ern usw.
	local digit = {}
	for i, set in ipairs(sets) do digit[set.id] = 16 ^ (i - 1) end

	local cache = {}
	local function vector(item, slot)
		local byItem = cache[item]
		if not byItem then byItem = {}; cache[item] = byItem end
		local v = byItem[slot]
		if not v then
			v = valuesOf(function(id) return ns.StatOf(item, id, slot) end)
			v[size + 1] = item.source == "worn" and 1 or 0
			v[size + 2] = ns.InBank(item) and -1 or 0
			v[size + 3] = item.level
			byItem[slot] = v
		end
		return v
	end
	local function add(va, vb)
		local out = {}
		for i = 1, size + 3 do out[i] = (va and va[i] or 0) + (vb and vb[i] or 0) end
		return out
	end

	local function candidates(slot)
		if locks[slot] then return { scan.worn[slot] } end
		local list = {}
		for _, item in ipairs(scan.items) do
			if fits(item, slot) then list[#list + 1] = item end
		end
		return list
	end

	-- Je Slot(paar) bleibt pro Set-Beitrag nur die beste Möglichkeit übrig.
	local groups = {}
	local function newGroup(slotA, slotB)
		local group = {}
		groups[#groups + 1] = group
		return function(a, b)
			local v = add(a and vector(a, slotA), b and vector(b, slotB))
			local code = (a and digit[a.setID] or 0) + (b and digit[b.setID] or 0)
			local key = keyOf(code, v)
			local old = group[key]
			if not old or beats(v, old.v) then group[key] = { v = v, code = code, slotA = slotA, a = a, slotB = slotB, b = b } end
		end
	end

	for _, slot in ipairs(SINGLE) do
		local list = candidates(slot)
		if list[1] then
			local try = newGroup(slot)
			for _, item in ipairs(list) do try(item) end
		end
	end

	local function pair(slotA, slotB, listA, listB, allowed)
		local offer = newGroup(slotA, slotB)
		local function try(a, b)
			if a and b and (conflict(a, b) or (allowed and not allowed(a, b))) then return end
			offer(a, b)
		end
		local lockA, lockB = locks[slotA], locks[slotB]
		for i = 1, math.max(#listA, 1) do
			local a = listA[i]
			breathe()
			for _, b in ipairs(listB) do try(a, b) end
			if not (lockB and listB[1]) then try(a, nil) end
		end
		if not (lockA and listA[1]) then
			for _, b in ipairs(listB) do try(nil, b) end
		end
	end

	pair(11, 12, candidates(11), candidates(12))
	pair(13, 14, candidates(13), candidates(14))

	local dual = CanDualWield and ns.Readable(CanDualWield()) or false
	local off = {}
	for _, item in ipairs(candidates(17)) do
		local weapon = item.equipLoc == "INVTYPE_WEAPON" or item.equipLoc == "INVTYPE_WEAPONOFFHAND"
		if locks[17] or not weapon or dual then off[#off + 1] = item end
	end
	pair(16, 17, candidates(16), off, function(main) return main.equipLoc ~= "INVTYPE_2HWEAPON" end)

	local function withBonuses(v, code)
		for i, set in ipairs(sets) do
			local count = math.floor(code / 16 ^ (i - 1)) % 16
			for _, bonus in ipairs(set.bonuses) do
				if bonus.stats and count >= bonus.need then
					v = add(v, valuesOf(function(id) return bonus.stats[id] or 0 end))
				end
			end
		end
		return v
	end

	-- Was die restlichen Slots höchstens noch beitragen können, Stelle für Stelle.
	local reach = { [#groups + 1] = add() }
	for g = #groups, 1, -1 do
		local most
		for _, option in pairs(groups[g]) do
			most = most or add(option.v)
			for i, x in ipairs(option.v) do most[i] = math.max(most[i], x) end
		end
		reach[g] = add(reach[g + 1], most)
	end

	-- Zu viele Zwischenstände: die mit den besten Aussichten behalten.
	local function thin(states, count, g)
		if count <= MAX_STATES then return states end
		local list = {}
		for key, state in pairs(states) do
			breathe()
			state.rank = finish(state.v)
			state.outlook = finish(add(withBonuses(state.v, state.code), reach[g + 1]))
			list[#list + 1] = { key = key, state = state }
		end
		table.sort(list, function(a, b)
			for _, field in ipairs({ "outlook", "rank" }) do
				local x, y = a.state[field], b.state[field]
				for i = 1, #x do
					if x[i] ~= y[i] then return x[i] > y[i] end
				end
			end
			return a.key < b.key
		end)
		local out = {}
		for i = 1, MAX_STATES do out[list[i].key] = list[i].state end
		return out
	end

	-- Slot für Slot zusammensetzen
	local states, scratch = { { v = add(), code = 0 } }, {}
	for g, group in ipairs(groups) do
		local nextStates, count = {}, 0
		for _, state in pairs(states) do
			breathe()
			for _, option in pairs(group) do
				local a, b, code = state.v, option.v, state.code + option.code
				for i = 1, size + 3 do scratch[i] = a[i] + b[i] end
				local key = keyOf(code, scratch)
				local old = nextStates[key]
				if not old then count = count + 1 end
				if not old or beats(scratch, old.v) then
					nextStates[key] = { v = scratch, code = code, option = option, prev = state }
					scratch = {}
				end
			end
		end
		if count > 0 then states = thin(nextStates, count, g) end
	end

	local best, bestState
	for _, state in pairs(states) do
		local rank = finish(withBonuses(state.v, state.code))
		if better(rank, best) then best, bestState = rank, state end
	end

	local pick = {}
	while bestState and bestState.option do
		local option = bestState.option
		pick[option.slotA] = option.a
		if option.slotB then pick[option.slotB] = option.b end
		bestState = bestState.prev
	end
	-- Bereits angelegte Ringe und Schmuckstücke bleiben, wo sie sind.
	for _, slots in ipairs({ { 11, 12 }, { 13, 14 } }) do
		local a, b = slots[1], slots[2]
		local pa, pb = pick[a], pick[b]
		if not locks[a] and not locks[b] and ((pa and pa.source == "worn" and pa.slot == b) or (pb and pb.source == "worn" and pb.slot == a)) then
			pick[a], pick[b] = pb, pa
		end
	end
	return pick
end

function ns.Totals(slots, prios, scan)
	local totals = {}
	for _, id in ipairs(prios) do
		local sum = ns.BonusTotal(slots, scan, id)
		for slot, item in pairs(slots) do sum = sum + ns.StatOf(item, id, slot) end
		totals[id] = sum
	end
	return totals
end

-- Rang für Rang: Der wichtigste Wert entscheidet, erst bei Gleichstand der nächste.
local function strict(order, caps)
	local capped = {}
	for i, id in ipairs(order) do
		if caps[id] and caps[id].room then capped[#capped + 1] = { index = i, room = caps[id].room } end
	end
	return {
		capped = capped,
		values = function(get)
			local v = {}
			for i, id in ipairs(order) do v[i] = get(id) end
			return v
		end,
		finish = function(sum)
			local out = {}
			for i = 1, #order do out[i] = sum[i] end
			for _, c in ipairs(capped) do out[c.index] = math.min(out[c.index], c.room) end
			return out
		end,
	}
end

-- Jeder Rang zählt nur noch einen festen Anteil des vorigen.
local function balanced(prios, falloff, caps)
	local weights, capped, weight = {}, {}, 1
	for _, id in ipairs(prios) do
		weights[id] = weight / (ns.STAT_BY_ID[id].unit or 1)
		weight = weight * falloff
		if caps[id] and caps[id].room then
			capped[#capped + 1] = { index = #capped + 2, room = caps[id].room, id = id }
		end
	end
	return {
		capped = capped,
		values = function(get)
			local v = { 0 }
			for _, c in ipairs(capped) do v[c.index] = get(c.id) end
			for _, id in ipairs(prios) do
				if not (caps[id] and caps[id].room) then v[1] = v[1] + weights[id] * get(id) end
			end
			return v
		end,
		finish = function(sum)
			local score = sum[1]
			for _, c in ipairs(capped) do score = score + weights[c.id] * math.min(sum[c.index], c.room) end
			return { score }
		end,
	}
end

local function sameItems(a, b)
	for _, slot in ipairs(ns.SLOT_ORDER) do
		if a[slot] ~= b[slot] then return false end
	end
	return true
end

-- -> Liste von Varianten { kind, label, slots, totals }; die erste ist "Aktuell angelegt".
function ns.BuildVariants(scan, prios, locks, falloff, caps)
	caps = caps or {}
	local list = { { kind = "worn", label = "Aktuell angelegt", slots = scan.worn, totals = ns.Totals(scan.worn, prios, scan) } }
	if #prios == 0 then return list end
	local function add(kind, label, slots)
		for i = 2, #list do
			if sameItems(list[i].slots, slots) then
				list[i].also = (list[i].also and list[i].also .. ", " or "") .. label
				return
			end
		end
		list[#list + 1] = { kind = kind, label = label, slots = slots, totals = ns.Totals(slots, prios, scan) }
	end
	add("strict", "Streng nach Reihenfolge", solve(scan, prios, locks, strict(prios, caps)))
	if #prios > 1 then
		add("balanced", "Ausgewogen", solve(scan, prios, locks, balanced(prios, falloff, caps)))
	end
	for i = 2, math.min(#prios, 4) do
		local order = { prios[i] }
		for j, id in ipairs(prios) do
			if j ~= i then order[#order + 1] = id end
		end
		add("max" .. prios[i], "Maximal " .. ns.STAT_BY_ID[prios[i]].short, solve(scan, prios, locks, strict(order, caps)))
	end
	return list
end

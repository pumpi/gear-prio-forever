-- Convert.lua: Werte, die andere Werte mitbringen.
--
-- Beispiel: Mit "Careful Aim" gibt Intelligenz Angriffskraft. Steht Angriffskraft in der
-- Reihenfolge, zählt ein Item mit Intelligenz dann entsprechend mit. Dazu kommen die festen
-- Regeln jeder Klasse (Stärke -> Angriffskraft, Beweglichkeit -> Rüstung ...).
local ADDON, ns = ...

-- node/spell = Talent; from -> to: Anteil je Punkt auf dem höchsten Rang.
-- read = der Prozentsatz steht als einziger im Talenttext und wird von dort gelesen.
local TALENTS = {
	HUNTER = { { node = 105008, spell = 1223984, from = "INT", to = { AP = 1, RAP = 1 }, read = true } }, -- Careful Aim
	SHAMAN = {
		{ node = 104755, spell = 415140, from = "INT", to = { AP = 1, RAP = 1 }, read = true }, -- Mental Dexterity
		{ node = 104744, spell = 30812, from = "INT", to = { SP = 0.3, HEAL = 0.3 }, read = true }, -- Mental Quickness
	},
	PALADIN = { { node = 110882, spell = 1311084, from = "INT", to = { SP = 0.6 }, read = true } }, -- Champion of the Light
	DRUID = {
		{ node = 104950, spell = 1223242, from = "INT", to = { HEAL = 0.25 } }, -- Natural Instinct
		{ node = 104942, spell = 16929, from = "DEF", to = { ARMOR = 3 } }, -- Thick Hide (nur in Gestalt)
	},
	PRIEST = { { node = 105853, spell = 14901, from = "SPI", to = { HEAL = 0.25, SP = 0.08 } } }, -- Spiritual Guidance
	MAGE = { { node = 105809, spell = 28574, from = "INT", to = { ARMOR = 0.75 }, read = true } }, -- Arcane Resilience
}

-- Talente, die ein Attribut prozentual erhöhen: Jeder Punkt auf dem Item zählt dann mehr.
local BOOSTS = {
	HUNTER = { { node = 110859, spell = 19168, stat = "AGI", max = 0.15 } }, -- Lightning Reflexes
	SHAMAN = { { node = 104756, spell = 17485, stat = "INT", max = 0.1 }, { node = 104746, spell = 16252, stat = "STA", max = 0.1 } },
	PALADIN = { { node = 105639, spell = 20262, stat = "STR", max = 0.1 }, { node = 105332, spell = 20257, stat = "INT", max = 0.1 } },
	DRUID = { { node = 104939, spell = 17003, stat = "INT", max = 0.1 },
		{ node = 104939, spell = 17003, stat = "STR", max = 0.1, form = "cat" }, { node = 104939, spell = 17003, stat = "STA", max = 0.2, form = "bear" },
		{ node = 104911, spell = 1309631, stat = "SPI", max = 0.15 } },
	PRIEST = { { node = 105837, spell = 18551, stat = "INT", max = 0.1 } },
	MAGE = { { node = 105800, spell = 11232, stat = "INT", max = 0.1 } },
	WARLOCK = { { node = 105907, spell = 18697, stat = "STA", max = 0.15 } },
}

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, result = pcall(fn, ...)
	return ok and ns.Readable(result) or nil
end

-- Geskillte Talente: Knoten-ID und Zauber-ID -> { rank, max, entry, spell }
local function readTalents()
	local out = {}
	if not C_Traits or not C_ClassTalents then return out end
	local config = call(C_ClassTalents.GetActiveConfigID)
	local info = config and call(C_Traits.GetConfigInfo, config)
	for _, tree in ipairs(info and info.treeIDs or {}) do
		for _, nodeID in ipairs(call(C_Traits.GetTreeNodes, tree) or {}) do
			local node = call(C_Traits.GetNodeInfo, config, nodeID)
			local rank = node and ns.Readable(node.activeRank)
			if type(rank) == "number" and rank > 0 then
				local entry = node.activeEntry and node.activeEntry.entryID or node.entryIDs and node.entryIDs[1]
				local record = entry and call(C_Traits.GetEntryInfo, config, entry)
				local definition = record and record.definitionID and call(C_Traits.GetDefinitionInfo, record.definitionID)
				local talent = { rank = rank, max = math.max(node.maxRanks or rank, 1), entry = entry }
				out[nodeID] = talent
				if definition and definition.spellID then out["spell" .. definition.spellID] = talent end
			end
		end
	end
	return out
end

ns.ReadTalents = readTalents

local function find(talents, rule) return talents["spell" .. rule.spell] or talents[rule.node] end

-- Steht im Talenttext genau ein Prozentsatz, gilt der. So stimmt die Rechnung auch nach einem
-- Patch, der die Zahl ändert.
local function percentFromText(talent)
	local data = talent.entry and C_TooltipInfo and call(C_TooltipInfo.GetTraitEntry, talent.entry, talent.rank)
	local found
	for _, line in ipairs(type(data) == "table" and data.lines or {}) do
		local text = ns.Readable(line.leftText)
		if type(text) == "string" then
			for number in text:gsub("(%d),(%d)", "%1.%2"):gmatch("(%d+%.?%d*)%s?%%") do
				if found then return nil end
				found = tonumber(number)
			end
		end
	end
	return found and found > 0 and found <= 300 and found / 100 or nil
end

-- Wie viel ein zusätzlicher Punkt bringt, gefragt beim Client selbst.
local function slope(fn, index, fallback)
	local value = call(function() return (select(2, UnitStat("player", index))) end)
	if type(value) ~= "number" then return fallback end
	local a, b = call(fn, index, value), call(fn, index, value + 100)
	if type(a) ~= "number" or type(b) ~= "number" then return fallback end
	return math.max(0, (b - a) / 100)
end

local STRENGTH, AGILITY, INTELLECT = 1, 2, 4
local STRONG = { WARRIOR = true, PALADIN = true, SHAMAN = true, DRUID = true }

-- Druide: eigene Einstellung, sonst heißen Tank-Werte in der Liste Bär und alles andere Katze.
-- Die aktuelle Gestalt spielt keine Rolle, sonst wechselte das Ergebnis mit ihr.
function ns.DruidForm(prios)
	if ns.db.druidForm ~= "auto" then return ns.db.druidForm end
	for _, id in ipairs(prios) do
		if id == "DEF" or id == "ARMOR" or id == "DODGE" then return "bear" end
	end
	return "cat"
end

-- -> Liste { from = "INT", to = "AP", factor = 1, why = "Careful Aim" }
function ns.GetConversions(prios)
	local list = {}
	if not ns.db.convert then return list end
	local _, class = UnitClass("player")
	local talents = readTalents()

	local form = ns.DruidForm(prios)
	local boost = {}
	for _, rule in ipairs(BOOSTS[class] or {}) do
		local talent = find(talents, rule)
		if talent and (not rule.form or rule.form == form) then boost[rule.stat] = 1 + rule.max * math.min(1, talent.rank / talent.max) end
	end
	local function add(from, to, factor, why)
		if factor and factor > 0 then
			list[#list + 1] = { from = from, to = to, factor = factor * (boost[from] or 1), why = why }
		end
	end

	for _, rule in ipairs(TALENTS[class] or {}) do
		local talent = find(talents, rule)
		if talent then
			local percent = rule.read and percentFromText(talent)
			local name = C_Spell and call(C_Spell.GetSpellName, rule.spell) or "Talent"
			for to, factor in pairs(rule.to) do
				add(rule.from, to, percent or factor * math.min(1, talent.rank / talent.max), ("%s %d/%d"):format(name, talent.rank, talent.max))
			end
		end
	end

	-- Feste Regeln der Klasse
	local rule = "Klasse"
	local strength = slope(GetAttackPowerForStat, STRENGTH, STRONG[class] and 2 or 1)
	local agility, agilityRule = slope(GetAttackPowerForStat, AGILITY, (class == "HUNTER" or class == "ROGUE") and 1 or 0), rule
	if class == "DRUID" then
		-- Beweglichkeit gibt nur der Katze Angriffskraft.
		agility, agilityRule = form == "cat" and 1 or 0, "Katzengestalt"
	end
	add("STR", "AP", strength, rule)
	add("AGI", "AP", agility, agilityRule)
	add("AGI", "RAP", slope(GetRangedAttackPowerForStat, AGILITY, (class == "HUNTER" or class == "ROGUE" or class == "WARRIOR") and 2 or 0), rule)
	add("AGI", "ARMOR", 2, rule)
	add("STA", "HP", call(UnitHPPerStamina, "player") or 10, rule)
	if class ~= "WARRIOR" and class ~= "ROGUE" then add("INT", "MANA", MANA_PER_INTELLECT or 15, rule) end

	-- Krit: Beweglichkeit für Angriffe, Intelligenz für Zauber. Der Client rechnet in Anteilen.
	local kind = ns.HitKind(prios)
	local perRating = ns.RatingRate("CRIT")
	if kind == "spell" then
		add("INT", "CRIT", slope(GetSpellCritChanceFromStat, INTELLECT, 0) * 100 / perRating, rule)
	else
		add("AGI", "CRIT", slope(GetCritChanceFromStat, AGILITY, 0) * 100 / perRating, rule)
	end

	-- Ausweichen aus Beweglichkeit: Der Client nennt nur die Summe, geteilt durch die
	-- Beweglichkeit ergibt das den Wert je Punkt.
	local dodge = call(GetDodgeChanceFromAttribute)
	local total = call(function() return (select(2, UnitStat("player", AGILITY))) end)
	if type(dodge) == "number" and type(total) == "number" and total > 0 then
		-- Der Talentbonus steckt in beiden Zahlen, add() rechnet ihn für Item-Punkte dazu.
		add("AGI", "DODGE", dodge * 100 / total / ns.RatingRate("DODGE"), rule)
	end
	-- Jeder Punkt Verteidigung: 0,04 % Ausweichen, Parieren und Blocken, auch über dem Cap.
	add("DEF", "DODGE", 0.04 / ns.RatingRate("DODGE"), rule)
	if (call(GetParryChance) or 0) > 0 then add("DEF", "PARRY", 0.04 / ns.RatingRate("PARRY"), rule) end
	if class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" then
		add("DEF", "BLOCK", 0.04 / ns.RatingRate("BLOCK"), rule .. ", mit Schild")
		add("STR", "BV", 1 / 20, rule .. ", mit Schild")
	end
	return list
end

-- Alle Umwandlungen rechnen mit den ursprünglichen Werten, nie mit schon umgerechneten.
local function convert(stats, conversions)
	local extra = {}
	for _, c in ipairs(conversions) do
		local value = stats[c.from]
		if value then extra[c.to] = (extra[c.to] or 0) + value * c.factor end
	end
	for id, value in pairs(extra) do stats[id] = (stats[id] or 0) + value end
	return extra
end

function ns.ApplyConversions(scan, conversions)
	for _, item in ipairs(scan.items) do item.converted = convert(item.stats, conversions) end
	for _, set in pairs(scan.sets) do
		for _, bonus in ipairs(set.bonuses) do
			if bonus.stats then convert(bonus.stats, conversions) end
		end
	end
end

function ns.ConvertedTotal(slots, statID)
	local sum = 0
	for _, item in pairs(slots) do sum = sum + (item.converted and item.converted[statID] or 0) end
	return sum
end

-- Zeilen für den Tooltip: "1 Intelligenz = 1 (Careful Aim 5/5)"
function ns.ConversionLines(statID, conversions)
	local lines = {}
	for _, c in ipairs(conversions) do
		if c.to == statID then
			local factor = c.factor * ns.RatingRate(statID)
			local amount = string.format(factor < 0.1 and "%.3f" or "%.2f", factor):gsub("0+$", ""):gsub("%.$", ""):gsub("%.", ",")
			lines[#lines + 1] = ("1 %s = %s%s (%s)"):format(ns.STAT_BY_ID[c.from].name, amount, ns.STAT_BY_ID[statID].rating and "%" or "", c.why)
		end
	end
	return lines
end

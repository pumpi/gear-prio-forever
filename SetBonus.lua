-- SetBonus.lua: liest Setboni aus dem Tooltip und übersetzt sie in Werte.
--
-- Der Client liefert Setboni nur als Text. Gezählt wird nur, was dauerhaft und ohne
-- Bedingung einen Wert gibt. Procs, "gegen Untote" usw. werden angezeigt, aber nicht gerechnet.
local ADDON, ns = ...

-- Reihenfolge der Bonuswerte: Wertungen stehen im Text in Prozent, Items liefern Punkte.
local RATING = {
	HIT = { "CR_HIT_MELEE", 10 }, CRIT = { "CR_CRIT_MELEE", 14 }, HASTE = { "CR_HASTE_MELEE", 10 },
	DODGE = { "CR_DODGE", 12 }, PARRY = { "CR_PARRY", 15 }, BLOCK = { "CR_BLOCK", 5 }, EXP = { "CR_EXPERTISE", 10 },
}

-- Wie viel Prozent ein Punkt Wertung bringt; 1 bei Werten, die direkt in Punkten gelten.
function ns.RatingRate(id)
	if not RATING[id] then return 1 end
	local index, fallback = _G[RATING[id][1]], RATING[id][2]
	if index and GetCombatRatingBonusForCombatRatingValue then
		local ok, bonus = pcall(GetCombatRatingBonusForCombatRatingValue, index, 100)
		bonus = ok and ns.Readable(bonus)
		if type(bonus) == "number" and bonus > 0 then return bonus / 100 end
	end
	return 1 / fallback
end

local function fromPercent(id, percent) return percent / ns.RatingRate(id) end

local RESISTS = { "RFIRE", "RNATURE", "RFROST", "RSHADOW", "RARCANE" }
local ATTACK = { "AP", "RAP" }

-- "+20 Stärke" / "Willenskraft +10"
local NAMES = {
	["Rüstung"] = { "ARMOR" }, ["Armor"] = { "ARMOR" },
	["Ausdauer"] = { "STA" }, ["Stamina"] = { "STA" },
	["Stärke"] = { "STR" }, ["Strength"] = { "STR" },
	["Beweglichkeit"] = { "AGI" }, ["Agility"] = { "AGI" },
	["Intelligenz"] = { "INT" }, ["Intellect"] = { "INT" },
	["Willenskraft"] = { "SPI" }, ["Spirit"] = { "SPI" },
	["Gesundheit"] = { "HP" }, ["Health"] = { "HP" }, ["Mana"] = { "MANA" },
	["Angriffskraft"] = ATTACK, ["Attack Power"] = ATTACK,
	["Distanzangriffskraft"] = { "RAP" }, ["Ranged Attack Power"] = { "RAP" },
	["zu allen Widerstandsarten"] = RESISTS, ["Alle Widerstandsarten"] = RESISTS, ["All Resistances"] = RESISTS,
	["Feuerwiderstand"] = { "RFIRE" }, ["Fire Resistance"] = { "RFIRE" },
	["Naturwiderstand"] = { "RNATURE" }, ["Nature Resistance"] = { "RNATURE" },
	["Frostwiderstand"] = { "RFROST" }, ["Frost Resistance"] = { "RFROST" },
	["Schattenwiderstand"] = { "RSHADOW" }, ["Shadow Resistance"] = { "RSHADOW" },
	["Arkanwiderstand"] = { "RARCANE" }, ["Arcane Resistance"] = { "RARCANE" },
	["Verteidigung"] = { "DEF" }, ["Erhöhte Verteidigung"] = { "DEF" },
	["Defense"] = { "DEF" }, ["Increased Defense"] = { "DEF" },
	["Zaubermacht"] = { "SP", "HEAL" }, ["Spell Power"] = { "SP", "HEAL" },
	["Zauberdurchschlag"] = { "SPEN" }, ["Spell Penetration"] = { "SPEN" },
	["Blockwert"] = { "BV" }, ["Block Value"] = { "BV" },
}

local SCHOOLS = {
	{ "HOLY", "Heilig", "Holy" }, { "FIRE", "Feuer", "Fire" }, { "FROST", "Frost", "Frost" },
	{ "SHADOW", "Schatten", "Shadow" }, { "NATURE", "Natur", "Nature" }, { "ARCANE", "Arkan", "Arcane" },
}

local NUM = "(%d+%.?%d*)"

-- Ganze Sätze. Alle Muster gelten vom Anfang bis zum Ende, damit ein Zusatz wie
-- "... gegen Untote" nicht als dauerhafter Bonus durchgeht.
local SENTENCES = {
	{ "Erhöht %a* ?durch .-Zauber und .-Effekte %S+ Schaden und .-Heilung um bis zu " .. NUM, "power" },
	{ "Increases damage and healing done by magical spells and effects by up to " .. NUM, "power" },
	{ "Erhöht .-Heilung um bis zu " .. NUM .. " und den %S+ Schaden um bis zu " .. NUM, "split" },
	{ "Erhöht .-Heilung um bis zu " .. NUM .. " und %S+ Schaden um bis zu " .. NUM .. "[^%d]*Zauber und .-Effekte", "split" },
	{ "Increases healing done by up to " .. NUM .. " and damage done by up to " .. NUM .. " for all magical spells and effects", "split" },
	{ "Erhöht durch [^%d]*Zauber und [^%d]*Effekte %S+ Heilung um bis zu " .. NUM, "heal" },
	{ "Increases healing done by spells and effects by up to " .. NUM, "heal" },
	{ "Verbessert Eure Trefferchance um " .. NUM .. "%%+", "HIT" },
	{ "Erhöht Eure Trefferchance um " .. NUM .. "%%+", "HIT" },
	{ "Improves your chance to hit by " .. NUM .. "%%+", "HIT" },
	{ "Erhöht Eure kritische Trefferchance um " .. NUM .. "%%+", "CRIT" },
	{ "Improves your chance to get a critical strike by " .. NUM .. "%%+", "CRIT" },
	{ "Increases your critical strike chance by " .. NUM .. "%%+", "CRIT" },
	{ "Erhöht Euer Angriffs%- und Zaubertempo um " .. NUM .. "%%+", "HASTE" },
	{ "Increases your attack and casting speed by " .. NUM .. "%%+", "HASTE" },
	{ "Erhöht Eure Chance, einen Angriff zu parieren, um " .. NUM .. "%%+", "PARRY" },
	{ "Increases your chance to parry an attack by " .. NUM .. "%%+", "PARRY" },
	{ "Erhöht Eure Chance, einem Angriff auszuweichen, um " .. NUM .. "%%+", "DODGE" },
	{ "Increases your chance to dodge an attack by " .. NUM .. "%%+", "DODGE" },
	{ "Erhöht Eure Chance, Angriffe mit einem Schild zu blocken, um " .. NUM .. "%%+", "BLOCK" },
	{ "Increases your chance to block attacks with a shield by " .. NUM .. "%%+", "BLOCK" },
	{ "Verringert die Chance, dass Eure Angriffe pariert werden oder ihnen ausgewichen wird, um " .. NUM .. "%%+", "expertise" },
	{ "Reduces the chance for your attacks to be dodged or parried by " .. NUM .. "%%+", "expertise" },
	{ "Stellt alle 5 Sek%. " .. NUM .. " ?%a*%(?e?%)? Mana wieder her", "MP5" },
	{ "Restores " .. NUM .. " mana per 5 sec", "MP5" },
	{ "Stellt alle 5 Sek%. " .. NUM .. " ?%a*%(?e?%)? Gesundheit wieder her", "HP5" },
	{ "Restores " .. NUM .. " health per 5 sec", "HP5" },
	{ "Reduziert die Magiewiderstände der Ziele Eurer Zauber um " .. NUM, "SPEN" },
	{ "Decreases the magical resistances of your spell targets by " .. NUM, "SPEN" },
}
for _, school in ipairs(SCHOOLS) do
	table.insert(SENTENCES, { "Erhöht durch " .. school[2] .. "zauber und %S*[eE]ffekte %S+ Schaden um bis zu " .. NUM, school[1] })
	table.insert(SENTENCES, { "Increases damage done by " .. school[3] .. " spells and effects by up to " .. NUM, school[1] })
end

local function same(ids, value)
	local out = {}
	for _, id in ipairs(ids) do out[id] = value end
	return out
end

-- Bonustext -> { SP = 18, HEAL = 18 } oder nil, wenn er sich nicht verrechnen lässt.
function ns.ParseBonus(text)
	text = text:gsub("\194\160", " "):gsub("(%d),(%d)", "%1.%2"):gsub("%s+", " ")
	text = text:gsub("^%s+", ""):gsub("[%s%.]+$", "")

	local value, name = text:match("^%+" .. NUM .. " (.+)$")
	if not value then name, value = text:match("^(.-) %+" .. NUM .. "$") end
	if value and NAMES[name] then return same(NAMES[name], tonumber(value)) end

	for _, rule in ipairs(SENTENCES) do
		local a, b = text:match("^" .. rule[1] .. "$")
		if a then
			local kind
			a, b, kind = tonumber(a), tonumber(b), rule[2]
			if kind == "power" then return { SP = a, HEAL = a } end
			if kind == "split" then return { HEAL = a, SP = b } end
			if kind == "heal" then return { HEAL = a } end
			if kind == "expertise" then return { EXP = fromPercent("EXP", a) } end
			if RATING[kind] then return { [kind] = fromPercent(kind, a) } end
			return { [kind] = a }
		end
	end
	return nil
end

-- Tooltip-Zeilen ----------------------------------------------------------------

local function linePattern(format, fallback)
	format = type(format) == "string" and format or fallback
	format = format:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
	return "^" .. format:gsub("%%%d?%$?d", "(%%d+)"):gsub("%%%d?%$?s", "(.+)") .. "$"
end

-- Boni eines Sets aus den Zeilen eines Set-Items: { { need = 2, text = "...", stats = {...} }, ... }
-- Aktive Boni zeigt der Client ohne Teilezahl ("Set: ..."). Die Zahl merkt sich das Addon,
-- sobald es den Bonus einmal inaktiv gesehen hat; bis dahin gilt die heutige Teilezahl als
-- Obergrenze, damit nie ein Bonus zu früh gezählt wird.
function ns.ReadSetBonuses(setID, lines, wornCount)
	local inactive = linePattern(ITEM_SET_BONUS_GRAY, "(%d) Set: %s")
	local active = linePattern(ITEM_SET_BONUS, "Set: %s")
	local known = ns.db.setBonus[setID] or {}
	local list, guess = {}, {}
	for _, line in ipairs(lines) do
		local left = ns.Readable(line.leftText)
		if type(left) == "string" then
			left = left:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			local need, text = left:match(inactive)
			if need then
				known[text] = tonumber(need)
			else
				text = left:match(active)
			end
			if text then
				local bonus = { need = known[text], text = text, stats = ns.ParseBonus(text) }
				list[#list + 1] = bonus
				if not bonus.need then guess[#guess + 1] = bonus end
			end
		end
	end
	for i, bonus in ipairs(guess) do
		bonus.need = math.max(2, wornCount - (#guess - i))
		bonus.guessed = true
	end
	if next(known) then ns.db.setBonus[setID] = known end
	return list
end

-- Aktive Sets einer Kombination: { { set = ..., count = 5 }, ... }
function ns.ActiveSets(slots, scan)
	local counts, out = {}, {}
	for _, item in pairs(slots) do
		if item.setID then counts[item.setID] = (counts[item.setID] or 0) + 1 end
	end
	for setID, count in pairs(counts) do
		local set = scan.sets[setID]
		if set and set.bonuses[1] then out[#out + 1] = { set = set, count = count } end
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.set.id < b.set.id
	end)
	return out
end

function ns.BonusTotal(slots, scan, statID)
	local sum = 0
	for _, active in ipairs(ns.ActiveSets(slots, scan)) do
		for _, bonus in ipairs(active.set.bonuses) do
			if bonus.stats and active.count >= bonus.need then sum = sum + (bonus.stats[statID] or 0) end
		end
	end
	return sum
end

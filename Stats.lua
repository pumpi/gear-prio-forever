-- Stats.lua: welche Werte es gibt und wie sie aus den Item-Daten gelesen werden.
local ADDON, ns = ...

-- keys   = Schlüssel aus C_Item.GetItemStats, die zusammengezählt werden
-- unit   = grobe Umrechnung für die Variante "Ausgewogen" (10 Rüstung zählen wie 1 Intelligenz)
-- rating = Kampfwertung; wird für die Anzeige in Prozent umgerechnet, wenn der Client das kann
-- slots  = nur in diesen Slots zählen
ns.STATS = {
	{ id = "SP", cat = "Zauber", name = "Zaubermacht", short = "Zauberm.", keys = { "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" } },
	{ id = "HEAL", cat = "Zauber", name = "Heilung", short = "Heilung", unit = 2, keys = { "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" } },
	{ id = "FIRE", cat = "Zauber", name = "Feuerschaden", short = "Feuer", keys = { "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT" } },
	{ id = "FROST", cat = "Zauber", name = "Frostschaden", short = "Frost", keys = { "ITEM_MOD_FROST_DAMAGE_DONE_SHORT" } },
	{ id = "ARCANE", cat = "Zauber", name = "Arkanschaden", short = "Arkan", keys = { "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT" } },
	{ id = "SHADOW", cat = "Zauber", name = "Schattenschaden", short = "Schatten", keys = { "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT" } },
	{ id = "NATURE", cat = "Zauber", name = "Naturschaden", short = "Natur", keys = { "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT" } },
	{ id = "HOLY", cat = "Zauber", name = "Heiligschaden", short = "Heilig", keys = { "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT" } },
	{ id = "MP5", cat = "Zauber", name = "Mana alle 5 Sek.", short = "MP5", unit = 0.5, keys = { "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_POWER_REGEN0_SHORT" } },
	{ id = "SPEN", cat = "Zauber", name = "Zauberdurchschlag", short = "Durchschl.", keys = { "ITEM_MOD_SPELL_PENETRATION_SHORT" } },

	{ id = "INT", cat = "Attribute", name = "Intelligenz", short = "Intelligenz", keys = { "ITEM_MOD_INTELLECT_SHORT" } },
	{ id = "SPI", cat = "Attribute", name = "Willenskraft", short = "Wille", keys = { "ITEM_MOD_SPIRIT_SHORT" } },
	{ id = "STA", cat = "Attribute", name = "Ausdauer", short = "Ausdauer", keys = { "ITEM_MOD_STAMINA_SHORT" } },
	{ id = "STR", cat = "Attribute", name = "Stärke", short = "Stärke", keys = { "ITEM_MOD_STRENGTH_SHORT" } },
	{ id = "AGI", cat = "Attribute", name = "Beweglichkeit", short = "Bewegl.", keys = { "ITEM_MOD_AGILITY_SHORT" } },
	{ id = "HP", cat = "Attribute", name = "Gesundheit", short = "Gesundh.", unit = 10, keys = { "ITEM_MOD_HEALTH_SHORT" } },
	{ id = "MANA", cat = "Attribute", name = "Mana", short = "Mana", unit = 15, keys = { "ITEM_MOD_MANA_SHORT" } },
	{ id = "HP5", cat = "Attribute", name = "Gesundheit alle 5 Sek.", short = "HP5", keys = { "ITEM_MOD_HEALTH_REGEN_SHORT", "ITEM_MOD_HEALTH_REGENERATION_SHORT" } },

	{ id = "HIT", cat = "Kampf", name = "Trefferchance", short = "Treffer", rating = "CR_HIT_MELEE", keys = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT" } },
	{ id = "CRIT", cat = "Kampf", name = "Kritische Trefferchance", short = "Krit", rating = "CR_CRIT_MELEE", keys = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT" } },
	{ id = "HASTE", cat = "Kampf", name = "Tempo", short = "Tempo", rating = "CR_HASTE_MELEE", keys = { "ITEM_MOD_HASTE_RATING_SHORT" } },
	{ id = "EXP", cat = "Kampf", name = "Waffenkunde", short = "Waffenk.", rating = "CR_EXPERTISE", keys = { "ITEM_MOD_EXPERTISE_RATING_SHORT" } },
	{ id = "AP", cat = "Kampf", name = "Angriffskraft", short = "Angriffskr.", unit = 2, keys = { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_MELEE_ATTACK_POWER_SHORT" } },
	{ id = "RAP", cat = "Kampf", name = "Distanzangriffskraft", short = "Distanz-AK", unit = 2, keys = { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" } },
	{ id = "ARPEN", cat = "Kampf", name = "Rüstungsdurchschlag", short = "Rüst.-D.", keys = { "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT" } },
	{ id = "DPS", cat = "Kampf", name = "Waffen-DPS (Nahkampf)", short = "DPS", unit = 0.5, slots = { [16] = true, [17] = true }, keys = { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" } },
	{ id = "RDPS", cat = "Kampf", name = "Waffen-DPS (Distanz)", short = "Dist.-DPS", unit = 0.5, slots = { [18] = true }, keys = { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" } },

	{ id = "ARMOR", cat = "Verteidigung", name = "Rüstung", short = "Rüstung", unit = 10, keys = { "RESISTANCE0_NAME", "ITEM_MOD_EXTRA_ARMOR_SHORT" } },
	{ id = "DEF", cat = "Verteidigung", name = "Verteidigung", short = "Verteid.", keys = { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" } },
	{ id = "DODGE", cat = "Verteidigung", name = "Ausweichen", short = "Ausweichen", rating = "CR_DODGE", keys = { "ITEM_MOD_DODGE_RATING_SHORT" } },
	{ id = "PARRY", cat = "Verteidigung", name = "Parieren", short = "Parieren", rating = "CR_PARRY", keys = { "ITEM_MOD_PARRY_RATING_SHORT" } },
	{ id = "BLOCK", cat = "Verteidigung", name = "Blockchance", short = "Block", rating = "CR_BLOCK", keys = { "ITEM_MOD_BLOCK_RATING_SHORT" } },
	{ id = "BV", cat = "Verteidigung", name = "Blockwert", short = "Blockwert", unit = 2, keys = { "ITEM_MOD_BLOCK_VALUE_SHORT" } },

	{ id = "RFIRE", cat = "Widerstand", name = "Feuerwiderstand", short = "Feuer-W.", keys = { "RESISTANCE2_NAME", "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT" } },
	{ id = "RNATURE", cat = "Widerstand", name = "Naturwiderstand", short = "Natur-W.", keys = { "RESISTANCE3_NAME", "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT" } },
	{ id = "RFROST", cat = "Widerstand", name = "Frostwiderstand", short = "Frost-W.", keys = { "RESISTANCE4_NAME", "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT" } },
	{ id = "RSHADOW", cat = "Widerstand", name = "Schattenwiderstand", short = "Schatten-W.", keys = { "RESISTANCE5_NAME", "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT" } },
	{ id = "RARCANE", cat = "Widerstand", name = "Arkanwiderstand", short = "Arkan-W.", keys = { "RESISTANCE6_NAME", "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT" } },
}

ns.STAT_CATEGORIES = { "Zauber", "Attribute", "Kampf", "Verteidigung", "Widerstand" }

ns.STAT_BY_ID = {}
for _, stat in ipairs(ns.STATS) do ns.STAT_BY_ID[stat.id] = stat end

-- Geschützte ("secret") Werte des Clients dürfen Addons nicht vergleichen.
local function readable(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end
ns.Readable = readable

-- Rohtabelle des Clients -> { SP = 12, INT = 5, ... }
function ns.ReadStats(raw)
	local out = {}
	for _, stat in ipairs(ns.STATS) do
		local sum = 0
		for _, key in ipairs(stat.keys) do
			local value = readable(raw[key])
			if type(value) == "number" then sum = sum + value end
		end
		if sum ~= 0 then out[stat.id] = sum end
	end
	-- Druiden kämpfen in Gestalt: Angriffskraft in Tiergestalt ist für sie einfach Angriffskraft.
	local feral = readable(raw.ITEM_MOD_FERAL_ATTACK_POWER_SHORT)
	if type(feral) == "number" and select(2, UnitClass("player")) == "DRUID" then
		out.AP = (out.AP or 0) + feral
	end
	return out
end

-- Wert eines Items für einen Slot (Waffen-DPS zählt nur im passenden Slot).
function ns.StatOf(item, statID, slot)
	local stat = ns.STAT_BY_ID[statID]
	if stat.slots and not stat.slots[slot] then return 0 end
	return item.stats[statID] or 0
end

local function trim(value)
	local text = string.format("%.1f", value)
	text = text:gsub("%.0$", ""):gsub("%.", ",")
	if text == "-0" then text = "0" end
	return text
end

-- Umgerechnet wird über den Kurs je Punkt. Der Client selbst kappt Nachkommastellen: Für
-- 0,8 Punkte Wertung (etwa Krit aus Beweglichkeit) nennt er 0 %.
function ns.FormatStat(statID, value)
	local stat = ns.STAT_BY_ID[statID]
	if not stat.rating then return trim(value) end
	local percent = value * ns.RatingRate(statID)
	if math.abs(percent) >= 0.995 or percent == 0 then return trim(percent) .. "%" end
	-- Kleine Prozentwerte mit zwei Stellen, sonst würde aus 0,06 % schnell 0,1 %.
	local text = string.format("%.2f", percent):gsub("0$", ""):gsub("%.0$", ""):gsub("%.", ",")
	return (text == "-0" and "0" or text) .. "%"
end

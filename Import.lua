-- Import.lua: Reihenfolgen aus Text einlesen und den passenden Wowhead-Guide nennen.
--
-- Zwei Formate: Pawn-Text ( Pawn: v1: "Name": Strength=0.5, ... ), sortiert nach Gewicht, und
-- einfache Listen wie "Hit > Crit > Agility", auch mit Nummern oder einem Wert je Zeile.
-- Übernommen wird immer nur die Reihenfolge.
local ADDON, ns = ...

-- Namen ohne Leerzeichen, Ziffern und Sonderzeichen, klein geschrieben.
local ALIASES = {
	STR = "strength str", AGI = "agility agi", STA = "stamina sta stam", INT = "intellect int intelligence", SPI = "spirit spi wille",
	HP = "health hp leben lebenspunkte", MANA = "mana",
	HP5 = "hpfive healthregen healthfive gesundheitfive", MP5 = "mpfive manafive manaregen manaregeneration",
	AP = "attackpower ap meleeattackpower feralattackpower feralap ak", RAP = "rangedattackpower rap",
	HIT = "hit spellhit meleehit rangedhit treffer zaubertreffer",
	CRIT = "crit critical criticalstrike criticalhit spellcrit spellcriticalstrike meleecrit rangedcrit krit kritisch kritische kritischetreffer kritischertreffer",
	HASTE = "haste spellhaste castspeed attackspeed tempo zaubertempo angriffstempo",
	EXP = "expertise exp reduceddodgeparry reduceddodge waffenkunde",
	ARPEN = "armorpenetration armorpen arpen armourpenetration",
	SPEN = "spellpenetration spellpierce spellpiercing spellpen",
	SP = "spellpower spelldamage sp zauberschaden",
	HEAL = "healing healingpower spellhealing healpower bonushealing heilung heilkraft",
	FIRE = "firedamage firespelldamage firespellpower firepower", FROST = "frostdamage frostspelldamage frostspellpower frostpower",
	ARCANE = "arcanedamage arcanespelldamage arcanespellpower arcanepower", SHADOW = "shadowdamage shadowspelldamage shadowspellpower shadowpower",
	NATURE = "naturedamage naturespelldamage naturespellpower naturepower", HOLY = "holydamage holyspelldamage holyspellpower holypower",
	ARMOR = "armor armour", DEF = "defense defence defenseskill defenceskill def", DODGE = "dodge", PARRY = "parry",
	BLOCK = "block", BV = "blockvalue",
	RFIRE = "fireresist fireresistance", RFROST = "frostresist frostresistance", RNATURE = "natureresist natureresistance",
	RSHADOW = "shadowresist shadowresistance", RARCANE = "arcaneresist arcaneresistance",
	DPS = "dps weapondps weapondamage meleedps mainhanddps waffendps waffenschaden", RDPS = "rangeddps rangedweapondps",
}

-- Wörter ohne eigene Bedeutung: "Trefferchance", "Hit Rating" und "Hit" sind dasselbe.
local FILLER = { chance = true, rating = true, stat = true, wertung = true, cap = true, max = true, soft = true, hard = true, total = true }

local function key(phrase)
	phrase = " " .. phrase:lower():gsub("\195\132", "\195\164"):gsub("\195\150", "\195\182"):gsub("\195\156", "\195\188") .. " "
	phrase = phrase:gsub("[mh]p5", { mp5 = "mpfive", hp5 = "hpfive" })
	phrase = phrase:gsub(" per %d+ ?s%a*%.?", "five"):gsub(" alle %d+ ?s%a*%.?", "five"):gsub("/%d+ ?s%a*", "five")
	-- Zusätze wie "until 8%", "to 6.5%", "bis 440", "after 440"
	phrase = phrase:gsub(" until .*", " "):gsub(" up to .*", " "):gsub(" to %D?%d.*", " "):gsub(" after .*", " "):gsub(" bis .*", " ")
	local out = {}
	for word in phrase:gmatch("[%a\128-\255]+") do
		word = word:gsub("chance$", ""):gsub("wertung$", "")
		if word ~= "" and not FILLER[word] then out[#out + 1] = word end
	end
	return table.concat(out)
end

local index
local function buildIndex()
	index = {}
	local function learn(name, id)
		name = type(name) == "string" and key(name) or ""
		if name ~= "" and not index[name] then index[name] = id end
	end
	for id, names in pairs(ALIASES) do
		for name in names:gmatch("%S+") do index[name] = id end
	end
	for _, stat in ipairs(ns.STATS) do
		learn(stat.name, stat.id)
		learn(stat.short, stat.id)
	end
	-- Bezeichnungen des Clients, damit Listen in jeder Spielsprache eine Chance haben.
	for _, stat in ipairs(ns.STATS) do
		if #stat.keys == 1 then learn(_G[stat.keys[1]], stat.id) end
	end
end

local function lookup(phrase)
	if not index then buildIndex() end
	return index[key(phrase)]
end

local function parsePawn(text)
	local name, body = text:match('[Pp]awn%s*:%s*v%d+%s*:%s*"([^"]*)"%s*:%s*([^%)]*)')
	if not name then return nil end
	local entries, unknown, class = {}, {}, nil
	for stat, value in body:gmatch("([%a%d]+)%s*=%s*([^,%s]+)") do
		local number = tonumber(value)
		if stat:lower() == "class" then
			class = value
		elseif number and number > 0 then
			local id = lookup(stat:gsub("Rating$", ""))
			if id then
				entries[#entries + 1] = { id = id, weight = number, position = #entries }
			else
				unknown[#unknown + 1] = stat
			end
		end
	end
	table.sort(entries, function(a, b)
		if a.weight ~= b.weight then return a.weight > b.weight end
		return a.position < b.position
	end)
	local order = {}
	for i, entry in ipairs(entries) do order[i] = entry.id end
	return order, unknown, class
end

local function trim(text) return (text:gsub("^[%s%-%*%.:]+", ""):gsub("[%s%-:]+$", "")) end

local function parseList(text)
	local order, unknown = {}, {}
	text = text:gsub("%b()", " "):gsub("(%d),(%d)", "%1.%2")
	text = text:gsub("(%d+)[%.%)]%s+", "\n") -- Nummerierung
	for _, sign in ipairs({ ">", "<", "=", "%+", ",", ";", "|", "\194\183", "\226\137\136", "\226\137\165", "\226\134\146", "\226\128\162", "\t" }) do
		text = text:gsub(sign, "\n")
	end
	for phrase in text:gmatch("[^\r\n]+") do
		phrase = trim(phrase)
		local id = lookup(phrase)
		if id then
			order[#order + 1] = id
		elseif phrase:find("%a") then
			-- "Attack Power/Strength", "Agility and Strength"
			local parts = phrase:gsub(" and ", "/"):gsub(" und ", "/"):gsub(" & ", "/")
			for part in parts:gmatch("[^/]+") do
				part = trim(part)
				local partID = lookup(part)
				if partID then
					order[#order + 1] = partID
				elseif part:find("%a") then
					unknown[#unknown + 1] = part
				end
			end
		end
	end
	return order, unknown
end

-- -> { order = { "HIT", ... }, unknown = { "Weapon Skill" }, dropped = { "MANA" }, class = "Druid" }
function ns.ParseImport(text, limit)
	text = (text or ""):gsub("\226\128[\156\157\158]", '"'):gsub("||", "|"):gsub("\194\160", " "):gsub("\226\128[\147\148]", " ") -- geschütztes Leerzeichen, Gedankenstriche
	local order, unknown, class = parsePawn(text)
	if not order then order, unknown = parseList(text) end
	local _, own = UnitClass("player")
	local result, seen = { order = {}, unknown = unknown, dropped = {}, class = class }, {}
	for _, id in ipairs(order) do
		-- Jäger meinen mit Angriffskraft und Waffenschaden die Distanzwerte.
		if own == "HUNTER" then id = id == "AP" and "RAP" or id == "DPS" and "RDPS" or id end
		if not seen[id] then
			seen[id] = true
			table.insert(#result.order < limit and result.order or result.dropped, id)
		end
	end
	result.otherClass = class ~= nil and class:upper():gsub("%A", "") ~= own
	return result
end

-- Wowhead-Guide ------------------------------------------------------------------
-- Talentbäume: Name, Teil der Adresse, Rolle und die Knoten des Baums als Bereiche.
local SPECS = {
	DRUID = {
		{ "Gleichgewicht", "balance", "dps", { 104923, 104937, 110844, 110844 } },
		{ "Wilder Kampf", "feral", "dps", { 104938, 104956, 113563, 113563 } },
		{ "Wiederherstellung", "restoration", "healer", { 104909, 104922, 104957, 104958 } },
	},
	HUNTER = {
		{ "Tierherrschaft", "beast-mastery", "dps", { 104960, 104976 } },
		{ "Treffsicherheit", "marksmanship", "dps", { 104997, 105013, 110870, 110870 } },
		{ "Überleben", "survival", "dps", { 104981, 104996, 110859, 110861 } },
	},
	MAGE = {
		{ "Arkan", "arcane", "dps", { 105798, 105815, 113627, 113627 } },
		{ "Feuer", "fire", "dps", { 105781, 105797 } },
		{ "Frost", "frost", "dps", { 105762, 105780 } },
	},
	PALADIN = {
		{ "Heilig", "holy", "healer", { 105320, 105335, 105639, 105639, 110871, 110873 } },
		{ "Schutz", "protection", "tank", { 105625, 105638, 110874, 110879 } },
		{ "Vergeltung", "retribution", "dps", { 105692, 105707, 110880, 110882 } },
	},
	PRIEST = {
		{ "Disziplin", "discipline", "healer", { 105834, 105850, 110852, 110853 } },
		{ "Heilig", "holy", "healer", { 105851, 105867, 110855, 110855 } },
		{ "Schatten", "shadow", "dps", { 105817, 105833, 110851, 110851, 110854, 110854 } },
	},
	ROGUE = {
		{ "Meucheln", "assassination", "dps", { 105709, 105718, 105720, 105723, 105739, 105739, 105742, 105742, 105759, 105759 } },
		{ "Kampf", "combat", "dps", { 105708, 105708, 105719, 105719, 105724, 105738, 105740, 105741, 108100, 108100, 113398, 113398 } },
		{ "Täuschung", "subtlety", "dps", { 105743, 105757, 105760, 105761, 110866, 110868 } },
	},
	SHAMAN = {
		{ "Elementar", "elemental", "dps", { 104758, 104773 } },
		{ "Verstärkung", "enhancement", "dps", { 104740, 104757 } },
		{ "Wiederherstellung", "restoration", "healer", { 104724, 104739 } },
	},
	WARLOCK = {
		{ "Gebrechen", "affliction", "dps", { 105909, 105925, 110876, 110876 } },
		{ "Dämonologie", "demonology", "dps", { 105890, 105908 } },
		{ "Zerstörung", "destruction", "dps", { 105874, 105889 } },
	},
	WARRIOR = {
		{ "Waffen", "arms", "dps", { 105941, 105952, 105954, 105958, 110524, 110524, 110858, 110858 } },
		{ "Furor", "fury", "dps", { 105926, 105939, 105953, 105953, 105977, 105978, 110857, 110857, 113569, 113569, 113636, 113636 } },
		{ "Schutz", "protection", "tank", { 105959, 105976, 110856, 110856, 113570, 113570 } },
	},
}

local BASE = "https://www.wowhead.com/forever/"

local function inRanges(node, ranges)
	for i = 1, #ranges, 2 do
		if node >= ranges[i] and node <= ranges[i + 1] then return true end
	end
	return false
end

-- Baum mit den meisten Punkten; nil ohne Talente.
function ns.GetSpec()
	local _, class = UnitClass("player")
	local best, most = nil, 0
	local talents = ns.ReadTalents()
	for _, spec in ipairs(SPECS[class] or {}) do
		local points = 0
		for node, talent in pairs(talents) do
			if type(node) == "number" and inRanges(node, spec[4]) then points = points + talent.rank end
		end
		if points > most then best, most = spec, points end
	end
	return best
end

-- -> { { label, url }, ... }
function ns.GuideLinks()
	local _, class = UnitClass("player")
	local slug, spec = class:lower(), ns.GetSpec()
	if not spec then return { { "Alle Guides deiner Klasse", BASE .. "guides/classes/" .. slug } } end
	local function link(label, role)
		return { label, ("%sguide/classes/%s/%s/stat-priority-pve-%s"):format(BASE, slug, spec[2], role) }
	end
	if spec[2] == "feral" then return { link(spec[1] .. " (Katze)", "dps"), link(spec[1] .. " (Bär)", "tank") } end
	return { link(spec[1], spec[3]) }
end

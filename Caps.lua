-- Caps.lua: ab welchem Gesamtwert ein Wert nichts mehr bringt.
--
-- Der Gesamtwert steht auf dem Charakterbogen und enthält Skillung, Volk und Buffs. Zieht man
-- ab, was die angelegte Ausrüstung liefert, bleibt der Teil, den man immer hat. Nur die Lücke
-- bis zum Cap zählt bei der Suche nach Ausrüstung.
local ADDON, ns = ...

local CASTER_STATS = { SP = true, HEAL = true, INT = true, SPI = true, MP5 = true, SPEN = true, FIRE = true, FROST = true, ARCANE = true, SHADOW = true, NATURE = true, HOLY = true }
local MELEE_STATS = { STR = true, AGI = true, AP = true, DPS = true, EXP = true, DEF = true, BLOCK = true, BV = true, DODGE = true, PARRY = true }
local PURE = { HUNTER = "ranged", WARRIOR = "melee", ROGUE = "melee", MAGE = "spell", PRIEST = "spell", WARLOCK = "spell" }

-- Paladin, Schamane und Druide können beides: Da entscheidet, was in der Liste weiter oben steht.
local function hitKind(prios)
	local _, class = UnitClass("player")
	if PURE[class] then return PURE[class] end
	for _, id in ipairs(prios) do
		if CASTER_STATS[id] then return "spell" end
		if MELEE_STATS[id] then return "melee" end
	end
	return "melee"
end

ns.HitKind = hitKind

local HIT = {
	melee = { name = "Nahkampf", cap = 8, rating = "CR_HIT_MELEE", modifier = "GetHitModifier" },
	ranged = { name = "Distanz", cap = 8, rating = "CR_HIT_RANGED", modifier = "GetRangedHitModifier" },
	spell = { name = "Zauber", cap = 17, rating = "CR_HIT_SPELL", modifier = "GetSpellHitModifier" },
}

-- Der Treffer-Tooltip des Charakterfensters nennt die Caps selbst, zuerst die für Raidbosse:
-- Nahkampf/Distanz, dann Zauber. So stimmen sie auch nach einem Patch.
local function hitCap(kind)
	local _, class = UnitClass("player")
	local text = _G["CR_" .. tostring(class) .. "_HIT_CAP_TOOLTIP"] or CR_DEFAULT_HIT_CAP_TOOLTIP
	if type(text) == "string" then
		local found = {}
		for a, b in text:gmatch("(%d+)[%.,](%d+)%%") do found[#found + 1] = tonumber(a .. "." .. b) end
		if #found == 4 or #found == 6 then return kind == "spell" and found[2] or found[1] end
	end
	return HIT[kind].cap
end

local function number(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	a, b = ok and ns.Readable(a), ok and ns.Readable(b)
	if type(a) ~= "number" then return nil end
	return a, type(b) == "number" and b or 0
end

-- Je Wert: automatischer Cap, Beschreibung und aktueller Gesamtwert auf dem Charakterbogen.
local AUTO = {
	HIT = function(prios)
		local kind = hitKind(prios)
		local hit = HIT[kind]
		local rating, modifier = number(GetCombatRatingBonus, _G[hit.rating]), number(_G[hit.modifier])
		return hitCap(kind), hit.name .. " gegen Raidbosse", rating and modifier and rating + modifier
	end,
	EXP = function()
		return 6.5, "Raidbosse weichen von hinten nicht mehr aus", (number(GetExpertise))
	end,
	DEF = function()
		local base, modifier = number(UnitDefenseSkill, "player")
		return UnitLevel("player") * 5 + 140, "Raidbosse treffen nicht mehr kritisch", base and base + modifier
	end,
}

-- -> nil (kein Cap) oder { cap, base, room, auto, why, total, readable }
-- cap und base in der Einheit der Anzeige (Prozent oder Punkte), room in Item-Punkten.
function ns.GetCap(id, scan, prios)
	local setting = ns.db.caps[id]
	if setting == "off" then return nil end
	local cap, why, total
	if AUTO[id] then cap, why, total = AUTO[id](prios) end
	local info = { auto = setting == nil, why = why, total = AUTO[id] ~= nil }
	info.cap = setting or cap
	if not info.cap then return nil end
	local rate = ns.RatingRate(id)
	info.base = 0
	if info.total then
		info.readable = total ~= nil
		if not total then return info end -- ohne Gesamtwert lieber nicht kappen
		local gear = ns.Totals(scan.worn, { id }, scan)[id] * rate
		info.base = math.max(0, math.floor((total - gear) * 100 + 0.5) / 100)
	else
		info.readable = true
	end
	info.room = math.max(0, info.cap - info.base) / rate
	return info
end

function ns.HasAutoCap(id) return AUTO[id] ~= nil end

function ns.GetCaps(scan, prios)
	local caps = {}
	for _, id in ipairs(prios) do caps[id] = ns.GetCap(id, scan, prios) end
	return caps
end

local function unit(id) return ns.STAT_BY_ID[id].rating and "%" or "" end

function ns.CapNumber(id, value)
	return (string.format("%.1f", value):gsub("%.0$", ""):gsub("%.", ",")) .. unit(id)
end

-- Text für den Tooltip am Cap-Button.
function ns.CapText(id, info)
	if not info then
		return ns.HasAutoCap(id) and "Cap ausgeschaltet, der Wert zählt unbegrenzt." or "Kein Cap, der Wert zählt unbegrenzt."
	end
	local head = ("Cap: %s (%s)"):format(ns.CapNumber(id, info.cap), info.auto and "automatisch: " .. info.why or "von dir eingetragen")
	if not info.readable then return head .. "\nDein Gesamtwert ist gerade nicht lesbar, deshalb wird nicht gekappt." end
	if not info.total then return head .. "\nGilt für die Summe aus der Ausrüstung." end
	return head .. ("\nOhne Ausrüstung hast du %s (Skillung, Volk, aktive Buffs).\nVon der Ausrüstung brauchst du noch %s."):format(
		ns.CapNumber(id, info.base), ns.CapNumber(id, math.max(0, info.cap - info.base)))
end

-- Core.lua: Einstellungen, Ereignisse, Slash-Befehl.
local ADDON, ns = ...

local DEFAULTS = { useBank = true, convert = true, minimap = true, minimapAngle = 200, falloff = 50, druidForm = "auto" }

function ns.Print(message)
	print("|cffffd100GearPrio:|r " .. message)
end

local function loadSettings()
	GearPrioDB = GearPrioDB or {}
	ns.db = GearPrioDB
	for key, value in pairs(DEFAULTS) do
		if ns.db[key] == nil then ns.db[key] = value end
	end
	ns.db.autoOpen, ns.db.sets = nil, nil -- Reste früherer Testversionen
	ns.db.prios = ns.db.prios or {}
	ns.db.locks = ns.db.locks or {}
	ns.db.setBonus = ns.db.setBonus or {}
	ns.db.caps = ns.db.caps or {}
	-- "Angriffskraft in Tiergestalt" ist in Angriffskraft aufgegangen.
	local hasAP = false
	for i, id in ipairs(ns.db.prios) do
		if id == "AP" then hasAP = true end
		if id == "FAP" and not hasAP then ns.db.prios[i], hasAP = "AP", true end
	end
	for i = #ns.db.prios, 1, -1 do
		for j = 1, i - 1 do
			if ns.db.prios[j] == ns.db.prios[i] then table.remove(ns.db.prios, i) break end
		end
	end
	for i = #ns.db.prios, 1, -1 do
		if not ns.STAT_BY_ID[ns.db.prios[i]] then table.remove(ns.db.prios, i) end
	end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
	if name == ADDON then loadSettings() end
end

function handlers.PLAYER_LOGIN()
	ns.UpdateMinimapButton()
end

function handlers.BANKFRAME_OPENED()
	ns.bankOpen = true
	C_Timer.After(0.5, function()
		if not ns.bankOpen then return end
		ns.ScanBank()
		ns.QueueRefresh()
		ns.OnBankReady()
	end)
end

function handlers.BANKFRAME_CLOSED()
	ns.bankOpen = false
	ns.QueueRefresh()
end

local function bankMaybeChanged()
	ns.ScanBank()
	ns.QueueRefresh()
end
handlers.BAG_UPDATE_DELAYED = bankMaybeChanged
handlers.PLAYERBANKSLOTS_CHANGED = bankMaybeChanged
handlers.BANK_TABS_CHANGED = bankMaybeChanged

for _, event in ipairs({
	"PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_LEVEL_UP",
	"SKILL_LINES_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
	"TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "COMBAT_RATING_UPDATE",
}) do
	handlers[event] = ns.QueueRefresh
end

local events = CreateFrame("Frame")
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)

SLASH_GEARPRIO1 = "/gearprio"
SLASH_GEARPRIO2 = "/gprio"
SlashCmdList.GEARPRIO = function() ns.Toggle() end

function GearPrio_OnCompartmentClick() ns.Toggle() end

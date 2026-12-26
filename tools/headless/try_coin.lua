-- Try a Prospero's Coin in each coin slot of a build and show the change for both skills and for EHP.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_coin.lua "Builds/<mine>.xml" "<mod line>" ["<mod line>" ...]
-- Give each mod line with its real value, for example "Gain Deflection Rating equal to 16% of Evasion Rating".
-- Put "{tags:<tag>,<tag>}" before a mod line that has tags (see src/Data/ModAssassinCoin.lua), or PoB does not
-- count the coin for an Affinity. A coin without an "ailment" mod can cost the +1 Poison stack of Pale Sovereign's Demand.
-- The metric is the same as in eval_weapon.lua.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local origMods = build.configTab.input.customMods or ""
local UNCAP = "\nTargets can be affected by +100 of your Poisons at the same time"
local modLines = {}
for i = 2, #scriptArgs do modLines[#modLines + 1] = scriptArgs[i] end

local function group(name)
	for i, g in ipairs(build.skillsTab.socketGroupList) do
		local gem = g.gemList[1]
		if gem and gem.nameSpec == name then return i end
	end
	error("no skill group with the gem " .. name)
end
local function setMods(text)
	build.configTab.input.customMods = text
	build.configTab:BuildModList()
end
local function calc(name)
	build.mainSocketGroup = group(name)
	build.buildFlag = true
	runCallback("OnFrame")
	return build.calcsTab.mainOutput
end
local function snap()
	local r = {}
	build.itemsTab:PopulateSlots()
	setMods(origMods)
	local o = calc("Whirling Blades")
	r.wb, r.limit, r.ehp = o.PoisonDPS or 0, o.PoisonStacksMax or 0, o.TotalEHP or 0
	r.evasion, r.deflection, r.deflectChance = o.Evasion or 0, o.DeflectionRating or 0, o.DeflectChance or 0
	r.ailmentItems = build.calcsTab.mainEnv.player.modDB.multipliers["AffinityItemailment"] or 0
	setMods(origMods .. UNCAP)
	o = calc("Viper's Bite")
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	setMods(origMods)
	return r
end
local function pc(a, x) return (a / x - 1) * 100 end

local base = snap()
print(("BASE: WB %d | VB mean of hands, no stack limit %d | EHP %d | Evasion %d | Deflection %d (%s%% chance) | WB stack limit %s | ailment items %s"):format(base.wb, base.vb, base.ehp, base.evasion, base.deflection, tostring(base.deflectChance), tostring(base.limit), tostring(base.ailmentItems)))

local slotNames = {}
for name, slot in pairs(build.itemsTab.slots) do
	if name:find("Coin") and slot.selItemId and slot.selItemId > 0 then slotNames[#slotNames + 1] = name end
end
table.sort(slotNames)
for _, name in ipairs(slotNames) do
	local slot = build.itemsTab.slots[name]
	local origId = slot.selItemId
	local origItem = build.itemsTab.items[origId]
	local now = {}
	for _, modLine in ipairs(origItem.explicitModLines or {}) do now[#now + 1] = modLine.line end
	print(("== %s now: %s"):format(name, table.concat(now, " / ")))
	local head = origItem.raw:match("^(.-Implicits: %d+)\n") or error("cannot read the header of the coin in " .. name)
	local item = new("Item")
	item:ParseRaw(head .. "\n" .. table.concat(modLines, "\n") .. "\nCorrupted")
	item:BuildModList()
	build.itemsTab:AddItem(item, true)
	slot:SetSelItemId(item.id)
	local parsed = {}
	for _, modLine in ipairs(item.explicitModLines or {}) do
		parsed[#parsed + 1] = modLine.line .. ((modLine.extra or not modLine.modList or #modLine.modList == 0) and " [not modeled by PoB]" or "")
	end
	local r = snap()
	print(("   new coin: WB %+.1f%% | VB %+.1f%% | EHP %+.1f%% | Deflection %d (%s%% chance) | stack limit %s | ailment items %s"):format(pc(r.wb, base.wb), pc(r.vb, base.vb), pc(r.ehp, base.ehp), r.deflection, tostring(r.deflectChance), tostring(r.limit), tostring(r.ailmentItems)))
	print("   read as: " .. table.concat(parsed, " / "))
	slot:SetSelItemId(origId)
end

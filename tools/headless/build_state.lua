-- Print the state of a build after an import: items in the given slots, defences, attributes and both skills.
-- Usage: python tools/headless/pob_headless.py tools/headless/build_state.lua "Builds/<mine>.xml" ["<slot name>" ...]
-- Without slot names the report shows "Weapon 1" and "Weapon 2".
-- Whirling Blades = normal PoB output. Viper's Bite = mean of MainHand and OffHand PoisonDPS with a +100 Poison stack limit
-- (see eval_weapon.lua), plus the number that the PoB window shows.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local origMods = build.configTab.input.customMods or ""

local slotNames = {}
for i = 2, #scriptArgs do slotNames[#slotNames + 1] = scriptArgs[i] end
if #slotNames == 0 then slotNames = { "Weapon 1", "Weapon 2" } end

local function group(name)
	for i, g in ipairs(build.skillsTab.socketGroupList) do
		local gem = g.gemList[1]
		if gem and gem.nameSpec == name then return i end
	end
	error("no skill group with the gem " .. name)
end
local function calc(name)
	build.mainSocketGroup = group(name)
	build.buildFlag = true
	runCallback("OnFrame")
	return build.calcsTab.mainOutput
end

local itemsTab = build.itemsTab
for _, slotName in ipairs(slotNames) do
	local slot = itemsTab.slots[slotName]
	local item = slot and itemsTab.items[slot.selItemId]
	if item then
		local w = item.weaponData and item.weaponData[1]
		print(("== %s: %s, %s | item level %s | quality %s | sockets %d%s%s"):format(slotName, item.title or "?", item.baseName or "?", tostring(item.itemLevel), tostring(item.quality), #(item.sockets or {}), item.corrupted and " | corrupted" or "", w and (" | dps %d aps %.2f"):format(w.TotalDPS or 0, w.AttackRate or 0) or ""))
		for _, list in ipairs({ { "rune", item.runeModLines }, { "implicit", item.implicitModLines }, { "mod", item.explicitModLines } }) do
			for _, modLine in ipairs(list[2] or {}) do
				print(("   %-8s %s%s"):format(list[1], modLine.line, modLine.fractured and " [Fractured]" or ""))
			end
		end
		if item.runes and #item.runes > 0 then print("   runes: " .. table.concat(item.runes, ", ")) end
	else
		print("== " .. slotName .. ": empty")
	end
end

local o = calc("Whirling Blades")
local wb = o.PoisonDPS or 0
print(("level %d | EHP %d | Life %d | ES %d | Evasion %d | Mana %d"):format(build.characterLevel, o.TotalEHP or 0, o.Life or 0, o.EnergyShield or 0, o.Evasion or 0, o.Mana or 0))
print(("resists fire %d cold %d lightning %d chaos %d"):format(o.FireResist or 0, o.ColdResist or 0, o.LightningResist or 0, o.ChaosResist or 0))
print(("Str %d/%d | Dex %d/%d | Int %d/%d"):format(o.Str or 0, o.ReqStr or 0, o.Dex or 0, o.ReqDex or 0, o.Int or 0, o.ReqInt or 0))
print(("Whirling Blades Poison stack limit %s | ailment items for Affinity %s"):format(tostring(o.PoisonStacksMax), tostring(build.calcsTab.mainEnv.player.modDB.multipliers["AffinityItemailment"])))

o = calc("Viper's Bite")
local vbWindow = o.PoisonDPS or 0
build.configTab.input.customMods = origMods .. "\nTargets can be affected by +100 of your Poisons at the same time"
build.configTab:BuildModList()
o = calc("Viper's Bite")
local main, off = o.MainHand and o.MainHand.PoisonDPS or 0, o.OffHand and o.OffHand.PoisonDPS or 0
print(("Whirling Blades PoisonDPS %d | Viper's Bite mean of hands, no stack limit %d (main %d, off %d) | PoB window %d | speed %.2f"):format(wb, (main + off) / 2, main, off, vbWindow, o.Speed or 0))

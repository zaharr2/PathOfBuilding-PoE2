-- Add one or more mod lines to the item that is now in a slot and show the change for both skills and for EHP.
-- This is a what-if: the script does not check free affix slots or whether the mod can roll on the base.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_mod_on_item.lua "Builds/<mine>.xml" "<slot>[+<slot>...]" "<mod line>" ["<mod line>" ...]
-- Example slot arguments: "Weapon 1", "Weapon 2", "Weapon 1+Weapon 2" (the lines go on each named slot at the same time).
-- Give more than one slot argument, separated by "|", to test them one after another: "Weapon 1|Weapon 2|Weapon 1+Weapon 2".
-- The metric is the same as in eval_weapon.lua: Whirling Blades PoisonDPS, and for Viper's Bite the mean of both hands with no stack limit.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local origMods = build.configTab.input.customMods or ""
local UNCAP = "\nTargets can be affected by +100 of your Poisons at the same time"
local modLines = {}
for i = 3, #scriptArgs do modLines[#modLines + 1] = scriptArgs[i] end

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
	r.wb, r.limit, r.ehp, r.wbSpeed = o.PoisonDPS or 0, o.PoisonStacksMax or 0, o.TotalEHP or 0, o.Speed or 0
	setMods(origMods .. UNCAP)
	o = calc("Viper's Bite")
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	r.vbSpeed = o.Speed or 0
	setMods(origMods)
	return r
end
local function pc(a, x) return x ~= 0 and (a / x - 1) * 100 or 0 end

local base = snap()
print(("BASE: WB %d (%.2f uses/s, stack limit %s) | VB mean of hands, no stack limit %d (%.2f uses/s) | EHP %d"):format(base.wb, base.wbSpeed, tostring(base.limit), base.vb, base.vbSpeed, base.ehp))
print("mod lines: " .. table.concat(modLines, " / "))

for case in scriptArgs[2]:gmatch("[^|]+") do
	local restore = {}
	for slotName in case:gmatch("[^+]+") do
		local slot = assert(build.itemsTab.slots[slotName], "unknown slot: " .. slotName)
		local origItem = assert(build.itemsTab.items[slot.selItemId], "no item in the slot " .. slotName)
		local item = new("Item")
		item:ParseRaw(origItem.raw .. "\n" .. table.concat(modLines, "\n"))
		item:BuildModList()
		build.itemsTab:AddItem(item, true)
		restore[#restore + 1] = { slot = slot, id = slot.selItemId }
		slot:SetSelItemId(item.id)
	end
	local r = snap()
	print(("%s: WB %+.1f%% (%.2f uses/s) | VB %+.1f%% (%.2f uses/s) | EHP %+.1f%%"):format(case, pc(r.wb, base.wb), r.wbSpeed, pc(r.vb, base.vb), r.vbSpeed, pc(r.ehp, base.ehp)))
	for _, s in ipairs(restore) do s.slot:SetSelItemId(s.id) end
	build.itemsTab:PopulateSlots()
end

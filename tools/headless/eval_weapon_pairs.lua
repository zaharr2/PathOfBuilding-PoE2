-- Try pairs of candidate weapons (Weapon 1 + Weapon 2) and show the change for both skills of the dagger poison build.
-- Usage: python tools/headless/pob_headless.py tools/headless/eval_weapon_pairs.lua "Builds/<mine>.xml" <weapon1 items.txt> <weapon2 items.txt> "<key1>+<key2>;<key1>+;+<key2>"
-- Each key is a part of a "# label" line in the items file of that slot. An empty key keeps the current weapon.
-- The metric is the same as in eval_weapon.lua: Whirling Blades = normal PoB output,
-- Viper's Bite = mean of MainHand and OffHand PoisonDPS with a +100 Poison stack limit.
-- PoB only warns about a rune limit and still counts both runes. Check runes with "limit = 1" in src/Data/ModRunes.lua by hand.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local origMods = build.configTab.input.customMods or ""
local UNCAP = "\nTargets can be affected by +100 of your Poisons at the same time"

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
	setMods(origMods)
	local o = calc("Whirling Blades")
	r.wb, r.limit = o.PoisonDPS or 0, o.PoisonStacksMax or 0
	r.ailmentItems = build.calcsTab.mainEnv.player.modDB.multipliers["AffinityItemailment"] or 0
	o = calc("Viper's Bite")
	r.vbWindow = o.PoisonDPS or 0
	setMods(origMods .. UNCAP)
	o = calc("Viper's Bite")
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	setMods(origMods)
	return r
end
local function pc(a, x) return (a / x - 1) * 100 end

local function readBlocks(path)
	local res, block = {}, {}
	for line in (readFile(path) .. "\n---\n"):gmatch("([^\r\n]*)\r?\n") do
		if line == "---" then
			if #block > 0 then res[#res + 1] = block end
			block = {}
		elseif line ~= "" then
			block[#block + 1] = line
		end
	end
	return res
end
local function find(blocks, key)
	for _, lines in ipairs(blocks) do
		if lines[1]:find(key, 1, true) then
			return table.concat(lines, "\n", 2), lines[1]
		end
	end
	error("no item with the label part " .. key)
end
local function put(slot, text)
	local item = new("Item")
	item:ParseRaw(text)
	item:BuildModList()
	build.itemsTab:AddItem(item, true)
	slot:SetSelItemId(item.id)
end

local blocks1, blocks2 = readBlocks(scriptArgs[2]), readBlocks(scriptArgs[3])
local slot1, slot2 = build.itemsTab.slots["Weapon 1"], build.itemsTab.slots["Weapon 2"]
local orig1, orig2 = slot1.selItemId, slot2.selItemId
local base = snap()
print(("BASE: WB %d | VB mean of hands, no stack limit %d | VB PoB window %d | WB stack limit %s | ailment items %s"):format(base.wb, base.vb, base.vbWindow, tostring(base.limit), tostring(base.ailmentItems)))

for pair in scriptArgs[4]:gmatch("[^;]+") do
	local key1, key2 = pair:match("^([^+]*)%+(.*)$")
	local label1, label2 = "current", "current"
	if key1 ~= "" then
		local text
		text, label1 = find(blocks1, key1)
		put(slot1, text)
	end
	if key2 ~= "" then
		local text
		text, label2 = find(blocks2, key2)
		put(slot2, text)
	end
	build.itemsTab:PopulateSlots()
	local r = snap()
	local note = ""
	if r.limit ~= base.limit then note = note .. (" | stack limit %s -> %s"):format(tostring(base.limit), tostring(r.limit)) end
	if r.ailmentItems ~= base.ailmentItems then note = note .. (" | ailment items %s -> %s"):format(tostring(base.ailmentItems), tostring(r.ailmentItems)) end
	print(("WB %+6.1f%% | VB %+6.1f%% (PoB window %+6.1f%%)%s | W1 %s || W2 %s"):format(pc(r.wb, base.wb), pc(r.vb, base.vb), pc(r.vbWindow, base.vbWindow), note, label1:sub(1, 60), label2:sub(1, 70)))
	slot1:SetSelItemId(orig1)
	slot2:SetSelItemId(orig2)
	build.itemsTab:PopulateSlots()
end

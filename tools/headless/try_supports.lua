-- Try every support gem as one more support of a skill and rank the result.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_supports.lua "Builds/<mine>.xml" <dir with item files> "<Slot=label part|Slot=label part or ->" "<skill name>" [stat] [topN]
-- Item files in <dir> are the same as for try_combos.lua. Use "-" to keep the items of the build.
-- stat: a field of the main output (default PoisonDPS; use AverageDamage for triggered skills).

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end
loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local dir, swaps, skillName = scriptArgs[2], scriptArgs[3], scriptArgs[4]
local stat, topN = scriptArgs[5] or "PoisonDPS", tonumber(scriptArgs[6]) or 25

if swaps ~= "-" then
	local items = {}
	for _, name in ipairs({ "weapon1.txt", "weapon2.txt", "weapon1b.txt", "weapon2b.txt", "extras.txt" }) do
		local block = {}
		for line in (readFile(dir .. "/" .. name) .. "\n---\n"):gmatch("([^\r\n]*)\r?\n") do
			if line == "---" then
				if #block > 0 then items[#items + 1] = { label = block[1]:gsub("^#%s*", ""), text = table.concat(block, "\n", 2) } end
				block = {}
			elseif line ~= "" then block[#block + 1] = line end
		end
	end
	for part in swaps:gmatch("[^|]+") do
		local slotName, sub = part:match("^(.-)=(.+)$")
		local found
		for _, it in ipairs(items) do if it.label:find(sub, 1, true) then found = it break end end
		assert(found, "no item: " .. sub)
		local item = new("Item"):Item(found.text)
		build.itemsTab:AddItem(item, true)
		assert(build.itemsTab.slots[slotName], "slot " .. slotName):SetSelItemId(item.id)
	end
	build.itemsTab:PopulateSlots()
end

local function recalc() build.buildFlag = true runCallback("OnFrame") end
recalc()
local group
for index, g in ipairs(build.skillsTab.socketGroupList) do
	if g.gemList[1] and g.gemList[1].nameSpec == skillName then group = g build.mainSocketGroup = index end
end
assert(group, "no socket group starts with " .. skillName)
recalc()
local before = build.calcsTab.mainOutput[stat] or 0
-- Optional 7th and later arguments change the group before the test: "-Name" removes a support, "+Name" adds one.
for i = 7, #scriptArgs do
	local sign, name = scriptArgs[i]:match("^([+-])(.+)$")
	if sign == "-" then
		for index = #group.gemList, 2, -1 do if group.gemList[index].nameSpec == name then table.remove(group.gemList, index) end end
	else
		table.insert(group.gemList, { nameSpec = name, level = 1, quality = 0, enabled = true, enableGlobal1 = true, count = 1 })
	end
end
build.skillsTab:ProcessSocketGroup(group)
recalc()
local base = build.calcsTab.mainOutput[stat] or 0
print("before the changes", before, "after the changes", base, ("%+.1f%%"):format((base / before - 1) * 100), "poison chance", build.calcsTab.mainOutput.PoisonChance)
local have = {}
for _, gem in ipairs(group.gemList) do have[gem.nameSpec] = true end
print("skill", skillName, "stat", stat, "now", base)
io.write("supports now: ")
for i = 2, #group.gemList do io.write(group.gemList[i].nameSpec, "; ") end
print()

local results = {}
for _, gemData in pairs(build.data.gems) do
	if gemData.grantedEffect and gemData.grantedEffect.support and not have[gemData.name] then
		local gem = { nameSpec = gemData.name, level = 1, quality = 0, enabled = true, enableGlobal1 = true, count = 1 }
		table.insert(group.gemList, gem)
		build.skillsTab:ProcessSocketGroup(group)
		recalc()
		local value = build.calcsTab.mainOutput[stat] or 0
		table.remove(group.gemList)
		if value ~= base then
			-- Tier 0 without the Lineage tag: on 2026-12-21 such gems (Poison I-III) had 0 listings on the trade site in the whole league.
			-- Check on the trade site that the gem exists in the league before you recommend it.
			local lineage = gemData.tagString and gemData.tagString:find("Lineage")
			local note = lineage and "lineage" or (gemData.Tier == 0 and "TIER 0: check that it exists in the league" or "")
			results[#results + 1] = { name = gemData.name, value = value, lineage = note }
		end
	end
end
build.skillsTab:ProcessSocketGroup(group)
table.sort(results, function(a, b) return a.value > b.value end)
print("support", "gain", stat, "note")
for i = 1, math.min(topN, #results) do
	local r = results[i]
	print(r.name, ("%+.1f%%"):format((r.value / base - 1) * 100), math.floor(r.value), r.lineage)
end
print(#results .. " supports change the result")

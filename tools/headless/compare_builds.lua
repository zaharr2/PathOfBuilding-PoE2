-- Compare a primary build with another build (e.g. a build copied from a guide).
-- Usage: python tools/headless/pob_headless.py tools/headless/compare_builds.lua "Builds/<mine>.xml" "Builds/<other>.xml"
-- Both paths are relative to src/. Uses PoB's own Compare tab to load the other build.

local function readFile(path)
	local f = assert(io.open(path, "r"))
	local text = f:read("*a")
	f:close()
	return text
end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
assert(build.compareTab:ImportBuild(readFile(scriptArgs[2]), "other"), "PoB could not load the other build")
local other = build.compareTab:GetActiveCompare()

print("", "primary", "other")
print("class", build.spec.curClassName .. " / " .. build.spec.curAscendClassName, other.spec.curClassName .. " / " .. other.spec.curAscendClassName)
print("level", build.characterLevel, other.characterLevel)

local mine, theirs = build.calcsTab.mainOutput, other.calcsTab.mainOutput
for _, k in ipairs({ "CombinedDPS", "TotalDPS", "AverageDamage", "Speed", "CritChance", "Life", "Mana", "EnergyShield", "Evasion", "Armour", "Spirit",
	"FireResist", "ColdResist", "LightningResist", "ChaosResist" }) do
	print(k, mine[k], theirs[k])
end

-- Passive tree: nodes only one side has allocated.
local function passiveNames(fromSpec, notInSpec)
	local names = { }
	for nodeId, node in pairs(fromSpec.allocNodes) do
		if type(nodeId) == "number" and not notInSpec.allocNodes[nodeId] and (node.type == "Notable" or node.type == "Keystone") then
			names[#names + 1] = node.dn
		end
	end
	table.sort(names)
	return names
end
local function countOnly(fromSpec, notInSpec)
	local n = 0
	for nodeId in pairs(fromSpec.allocNodes) do
		if type(nodeId) == "number" and not notInSpec.allocNodes[nodeId] then
			n = n + 1
		end
	end
	return n
end
print("=== passive tree")
print("nodes only in primary", countOnly(build.spec, other.spec))
print("nodes only in other", countOnly(other.spec, build.spec))
print("notables/keystones to take", table.concat(passiveNames(other.spec, build.spec), "; "))
print("notables/keystones to drop", table.concat(passiveNames(build.spec, other.spec), "; "))

-- Items: slots where the equipped item differs.
print("=== items that differ (slot: primary -> other)")
for slotName, slot in pairs(build.itemsTab.slots) do
	local otherSlot = other.itemsTab.slots[slotName]
	local a = build.itemsTab.items[slot.selItemId]
	local b = otherSlot and other.itemsTab.items[otherSlot.selItemId]
	local aName, bName = a and a.name or "-", b and b.name or "-"
	if aName ~= bName then
		print(slotName, aName .. " -> " .. bName)
	end
end

-- Skills: active gems each side uses.
local function gemSet(skillsTab)
	local set = { }
	for _, group in ipairs(skillsTab.socketGroupList) do
		for _, gem in ipairs(group.gemList) do
			if gem.nameSpec and gem.nameSpec ~= "" then
				set[gem.nameSpec] = true
			end
		end
	end
	return set
end
local mineGems, theirGems = gemSet(build.skillsTab), gemSet(other.skillsTab)
local add, drop = { }, { }
for name in pairs(theirGems) do if not mineGems[name] then add[#add + 1] = name end end
for name in pairs(mineGems) do if not theirGems[name] then drop[#drop + 1] = name end end
table.sort(add)
table.sort(drop)
print("=== gems")
print("gems to add", table.concat(add, "; "))
print("gems to drop", table.concat(drop, "; "))

-- Rank what the other build has that the primary build lacks, by gain for the primary build.
-- Uses PoB's own Compare tab power report (CompareTab:ComparePowerBuilder).
-- Usage: python tools/headless/pob_headless.py tools/headless/power_report.lua "Builds/<mine>.xml" <mainGroup> "Builds/<other>.xml" <stat> [topN]
-- <mainGroup> is the socket group of the primary build to measure. <stat> is a data.powerStatList stat,
-- e.g. PoisonDPS, TotalDPS, CombinedDPS, Life, EnergyShield, Evasion.

local function readFile(path)
	local f = assert(io.open(path, "r"))
	local text = f:read("*a")
	f:close()
	return text
end

local primaryPath, mainGroup, otherPath, statName, topN = scriptArgs[1], tonumber(scriptArgs[2]), scriptArgs[3], scriptArgs[4], tonumber(scriptArgs[5]) or 30

loadBuildFromXML(readFile(primaryPath), "primary")
build.mainSocketGroup = mainGroup
build.buildFlag = true
runCallback("OnFrame")

local compareTab = build.compareTab
assert(compareTab:ImportBuild(readFile(otherPath), "other"), "PoB could not load the other build")
local other = compareTab:GetActiveCompare()

local powerStat
for _, entry in ipairs(data.powerStatList) do
	if entry.stat == statName then
		powerStat = entry
		break
	end
end
assert(powerStat, "unknown stat: " .. tostring(statName))

local function skillName(skillsTab, index)
	local group = skillsTab.socketGroupList[index]
	return group and group.gemList[1] and group.gemList[1].nameSpec or "?"
end
print("primary skill", skillName(build.skillsTab, build.mainSocketGroup), "other skill", skillName(other.skillsTab, other.mainSocketGroup))
print("stat", powerStat.label, "primary", build.calcsTab.mainOutput[statName], "other", other.calcsTab.mainOutput[statName])

local co = coroutine.create(function()
	compareTab:ComparePowerBuilder(other, powerStat, { treeNodes = true, items = true, skillGems = true, supportGems = true, config = true })
end)
while coroutine.status(co) ~= "dead" do
	local ok, err = coroutine.resume(co)
	if not ok then
		error(err)
	end
end

local results = compareTab.comparePowerResults or { }
table.sort(results, function(a, b) return (a.impact or 0) > (b.impact or 0) end)
local function clean(text)
	return (tostring(text or ""):gsub("%^x%x%x%x%x%x%x", ""):gsub("%^%d", ""))
end
print(("=== top %d of %d changes by %s"):format(math.min(topN, #results), #results, powerStat.label))
print("category", "impact", "percent", "points", "per point", "name")
for i = 1, math.min(topN, #results) do
	local r = results[i]
	print(clean(r.category), clean(r.impactStr), r.impactPercent and ("%.1f%%"):format(r.impactPercent) or "", r.pathDist or "", clean(r.perPointStr), clean(r.name))
end

-- Show where poison chance and poison stacks come from in two builds, and compare them under the same config.
-- Usage: python tools/headless/pob_headless.py tools/headless/poison_sources.lua "Builds/<mine>.xml" <mainGroup> "Builds/<other>.xml"

local function readFile(path)
	local f = assert(io.open(path, "r"))
	local text = f:read("*a")
	f:close()
	return text
end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
build.mainSocketGroup = tonumber(scriptArgs[2])
build.buildFlag = true
runCallback("OnFrame")
assert(build.compareTab:ImportBuild(readFile(scriptArgs[3]), "other"), "PoB could not load the other build")
local other = build.compareTab:GetActiveCompare()

local function sources(label, calcsTab, modName, modType)
	local skill = calcsTab.mainEnv.player.mainSkill
	print(("--- %s: %s %s"):format(label, modName, modType))
	for _, row in ipairs(skill.skillModList:Tabulate(modType, skill.skillCfg, modName)) do
		print("", row.value, row.mod.source)
	end
end

for _, spec in ipairs({ { "PoisonChance", "BASE" }, { "PoisonStacks", "BASE" }, { "AilmentMagnitude", "INC" }, { "AilmentMagnitude", "MORE" } }) do
	sources("primary", build.calcsTab, spec[1], spec[2])
	sources("other", other.calcsTab, spec[1], spec[2])
end

print("--- other build config inputs")
for k, v in pairs(other.configTab.input) do
	print("", k, tostring(v))
end

local keys = { "AverageDamage", "TotalDPS", "Speed", "PoisonChance", "PoisonDPS", "PoisonStacksMax", "PoisonDuration" }
local function show(label, output)
	local parts = { }
	for _, k in ipairs(keys) do
		parts[#parts + 1] = k .. "=" .. tostring(output[k] and math.floor(output[k] * 100 + 0.5) / 100)
	end
	print(label, table.concat(parts, "  "))
end
print("--- same skill, each build with its own config")
show("primary", build.calcsTab.mainOutput)
show("other", other.calcsTab.mainOutput)

for k, v in pairs(other.configTab.input) do
	build.configTab.input[k] = v
end
build.configTab:BuildModList()
build.buildFlag = true
runCallback("OnFrame")
print("--- primary with the other build's config")
show("primary", build.calcsTab.mainOutput)

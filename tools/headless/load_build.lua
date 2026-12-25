-- Load a saved build XML and print main output stats.
-- Usage: python tools/headless/pob_headless.py tools/headless/load_build.lua "Builds/<name>.xml"
-- The build path is relative to src/.
local path = scriptArgs[1]
local f = assert(io.open(path, "r"))
local xml = f:read("*a")
f:close()

loadBuildFromXML(xml, "headless")

print("class", build.spec.curClassName, build.spec.curAscendClassName, "level", build.characterLevel)
print("mainSkill", build.calcsTab.mainEnv.player.mainSkill.activeEffect.grantedEffect.name)

local o = build.calcsTab.mainOutput
for _, k in ipairs({ "AverageDamage", "Speed", "CritChance", "CritMultiplier", "TotalDPS", "PoisonDPS", "CombinedDPS",
	"Str", "Dex", "Int", "Life", "Mana", "EnergyShield", "Evasion", "Spirit",
	"FireResist", "ColdResist", "LightningResist", "ChaosResist" }) do
	print(k, o[k])
end

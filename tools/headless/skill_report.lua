-- Print the calculated output of one socket group of a saved build, for several config variants.
-- Usage: python tools/headless/pob_headless.py tools/headless/skill_report.lua "Builds/<name>.xml" <socketGroup> [var=v1,v2,...]
-- Example: ... skill_report.lua "Builds/zaharqw Assassin.xml" 2 pustuleDamageTaken=0,50,100
-- The build path is relative to src/. The optional last argument sweeps one Configuration input.

local path, groupIndex, sweep = scriptArgs[1], tonumber(scriptArgs[2]), scriptArgs[3]
local f = assert(io.open(path, "r"))
local xml = f:read("*a")
f:close()
loadBuildFromXML(xml, "headless")

local function recalc()
	build.configTab:BuildModList()
	build.buildFlag = true
	runCallback("OnFrame")
end

build.mainSocketGroup = groupIndex
recalc()

local skill = build.calcsTab.mainEnv.player.mainSkill
print("skill", skill.activeEffect.grantedEffect.name, "level", skill.activeEffect.level)
local supports = { }
for _, effect in ipairs(skill.effectList) do
	if effect ~= skill.activeEffect then
		supports[#supports + 1] = effect.grantedEffect.name
	end
end
print("supports", table.concat(supports, ", "))

local keys = { "AverageHit", "AverageDamage", "TotalDPS", "CombinedDPS", "Speed", "Cooldown", "HitChance", "CritChance", "CritMultiplier",
	"PhysicalHitAverage", "LightningHitAverage", "ColdHitAverage", "FireHitAverage", "ChaosHitAverage",
	"PoisonChance", "PoisonDPS", "PoisonDamage", "PoisonDuration", "PoisonStacks", "PoisonStacksMax", "TotalPoisonDPS",
	"DetonationTime", "AreaOfEffectRadiusMetres", "AreaOfEffectMod" }
local patterns = { "Trigger", "Detonat", "MainHand.*HitAverage$" }

local function report(label)
	local o = build.calcsTab.mainOutput
	print("=== " .. label)
	for _, k in ipairs(keys) do
		if o[k] ~= nil then
			print(k, o[k])
		end
	end
	local extra = { }
	for k, v in pairs(o) do
		if type(v) ~= "table" then
			for _, p in ipairs(patterns) do
				if k:match(p) then
					extra[#extra + 1] = k .. "\t" .. tostring(v)
					break
				end
			end
		end
	end
	for _, hand in ipairs({ "MainHand", "OffHand" }) do
		for k, v in pairs(o[hand] or { }) do
			if type(v) == "number" and v ~= 0 and (k:match("HitAverage$") or k == "AverageHit" or k == "AverageDamage" or k == "CritChance") then
				extra[#extra + 1] = hand .. "." .. k .. "\t" .. tostring(v)
			end
		end
	end
	table.sort(extra)
	for _, line in ipairs(extra) do
		print(line)
	end
end

if sweep then
	local var, values = sweep:match("^([^=]+)=(.+)$")
	for value in values:gmatch("[^,]+") do
		build.configTab.input[var] = tonumber(value) or value
		recalc()
		report(var .. " = " .. value)
	end
else
	report("as saved")
end

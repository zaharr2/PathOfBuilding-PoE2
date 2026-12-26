-- Rank every Prospero's Coin modifier by its gain for both skills of a build.
-- Usage: python tools/headless/pob_headless.py tools/headless/rank_coin_mods.lua "Builds/<mine>.xml" [topN] [sort: wb|vb|ehp]
-- Each modifier is added at its maximum roll as a custom modifier on top of the build, so the items and the
-- Affinity counts stay the same. Only the highest tier of each modifier is tried.
-- A real coin swap can change the Affinity count: check the final coin with try_coin.lua.
-- The metric is the same as in eval_weapon.lua.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local topN = tonumber(scriptArgs[2]) or 40
local sortKey = scriptArgs[3] or "wb"
local origMods = build.configTab.input.customMods or ""
local UNCAP = "\nTargets can be affected by +100 of your Poisons at the same time"

local function group(name)
	for i, g in ipairs(build.skillsTab.socketGroupList) do
		local gem = g.gemList[1]
		if gem and gem.nameSpec == name then return i end
	end
	error("no skill group with the gem " .. name)
end
local wbGroup, vbGroup = group("Whirling Blades"), group("Viper's Bite")
local function setMods(text)
	build.configTab.input.customMods = text
	build.configTab:BuildModList()
end
local function calc(index)
	build.mainSocketGroup = index
	build.buildFlag = true
	runCallback("OnFrame")
	return build.calcsTab.mainOutput
end
local function snap(extra)
	local r = {}
	setMods(origMods .. extra)
	local o = calc(wbGroup)
	r.wb, r.limit, r.ehp, r.speed = o.PoisonDPS or 0, o.PoisonStacksMax or 0, o.TotalEHP or 0, o.Speed or 0
	setMods(origMods .. extra .. UNCAP)
	o = calc(vbGroup)
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	return r
end
local function pc(a, x) return x ~= 0 and (a / x - 1) * 100 or 0 end

-- Keep the highest tier of each modifier: the same id without the trailing number.
local best = {}
for id, mod in pairs(data.itemMods["Prospero's Coin"]) do
	local stem, tier = id:match("^(.-)(%d*)$")
	tier = tonumber(tier) or 0
	if not best[stem] or tier > best[stem].tier then best[stem] = { id = id, tier = tier, mod = mod } end
end

local base = snap("")
print(("BASE: WB %d | VB mean of hands, no stack limit %d | EHP %d | WB stack limit %s | WB speed %.2f"):format(base.wb, base.vb, base.ehp, tostring(base.limit), base.speed))

local rows = {}
for _, entry in pairs(best) do
	local lines, modeled = {}, true
	for _, text in ipairs(entry.mod) do
		local line = text:gsub("%((%-?[%d%.]+)%-(%-?[%d%.]+)%)", "%2")
		lines[#lines + 1] = line
		local modList, extra = modLib.parseMod(line)
		if extra or not modList or #modList == 0 then modeled = false end
	end
	local r = snap("\n" .. table.concat(lines, "\n"))
	rows[#rows + 1] = {
		type = entry.mod.type, id = entry.id, text = table.concat(lines, " / "), modeled = modeled,
		tags = table.concat(entry.mod.modTags or {}, ","),
		wb = pc(r.wb, base.wb), vb = pc(r.vb, base.vb), ehp = pc(r.ehp, base.ehp), limit = r.limit,
	}
end
setMods(origMods)
table.sort(rows, function(a, b) if a[sortKey] ~= b[sortKey] then return a[sortKey] > b[sortKey] end return a.id < b.id end)

for _, kind in ipairs({ "Prefix", "Suffix" }) do
	print("== " .. kind .. " (sorted by " .. sortKey .. ")")
	local shown = 0
	for _, row in ipairs(rows) do
		if row.type == kind and shown < topN and (math.abs(row.wb) > 0.05 or math.abs(row.vb) > 0.05 or math.abs(row.ehp) > 0.05 or not row.modeled) then
			shown = shown + 1
			print(("WB %+6.1f%% | VB %+6.1f%% | EHP %+5.1f%% | limit %s | %s%s | tags: %s"):format(row.wb, row.vb, row.ehp, tostring(row.limit), row.text, row.modeled and "" or " [not modeled by PoB]", row.tags))
		end
	end
end

-- Try candidate items in one or more slots of a build and show the change for both skills, EHP and the stats that a swap can break.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_item_both.lua "Builds/<mine>.xml" <items.txt> "<slot name>" ["<slot name>" ...]
-- <items.txt> holds item texts in PoB / game copy format. Separate the items with a line that holds only "---".
-- A first line "# label" inside an item block sets the label that the report shows.
-- Put "{tags:<tag>,<tag>}" before a mod line that has tags, or PoB does not count the item for an Affinity.
-- The metric is the same as in eval_weapon.lua: Whirling Blades PoisonDPS, and for Viper's Bite the mean of both hands with no stack limit.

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
	build.itemsTab:PopulateSlots()
	setMods(origMods)
	local o = calc("Whirling Blades")
	r.wb, r.limit, r.ehp = o.PoisonDPS or 0, o.PoisonStacksMax or 0, o.TotalEHP or 0
	r.life, r.es, r.evasion = o.Life or 0, o.EnergyShield or 0, o.Evasion or 0
	r.res = ("%d/%d/%d/%d"):format(o.FireResist or 0, o.ColdResist or 0, o.LightningResist or 0, o.ChaosResist or 0)
	r.attr = ("Str %d/%d Dex %d/%d Int %d/%d"):format(o.Str or 0, o.ReqStr or 0, o.Dex or 0, o.ReqDex or 0, o.Int or 0, o.ReqInt or 0)
	r.ailmentItems = build.calcsTab.mainEnv.player.modDB.multipliers["AffinityItemailment"] or 0
	setMods(origMods .. UNCAP)
	o = calc("Viper's Bite")
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	setMods(origMods)
	return r
end
local function pc(a, x) return x ~= 0 and (a / x - 1) * 100 or 0 end
local function line(label, r, base)
	print(("%s: WB %+.1f%% | VB %+.1f%% | EHP %+.1f%% | Life %d | ES %d | Evasion %d | res %s | %s | stack limit %s | ailment items %s"):format(
		label, pc(r.wb, base.wb), pc(r.vb, base.vb), pc(r.ehp, base.ehp), r.life, r.es, r.evasion, r.res, r.attr, tostring(r.limit), tostring(r.ailmentItems)))
end

local blocks, block = {}, {}
for text in (readFile(scriptArgs[2]) .. "\n---\n"):gmatch("([^\r\n]*)\r?\n") do
	if text == "---" then
		if #block > 0 then blocks[#blocks + 1] = block end
		block = {}
	elseif text ~= "" then
		block[#block + 1] = text
	end
end

local base = snap()
print(("BASE: WB %d | VB mean of hands, no stack limit %d | EHP %d"):format(base.wb, base.vb, base.ehp))
line("  now", base, base)

for i = 3, #scriptArgs do
	local slotName = scriptArgs[i]
	local slot = assert(build.itemsTab.slots[slotName], "unknown slot: " .. tostring(slotName))
	local origId = slot.selItemId
	local origItem = build.itemsTab.items[origId]
	local now = {}
	for _, modLine in ipairs(origItem and origItem.implicitModLines or {}) do now[#now + 1] = modLine.line .. " (implicit)" end
	for _, modLine in ipairs(origItem and origItem.explicitModLines or {}) do now[#now + 1] = modLine.line end
	print(("== %s now: %s | %s"):format(slotName, origItem and origItem.name or "-", table.concat(now, " / ")))
	for index, lines in ipairs(blocks) do
		local label = "item " .. index
		local body = {}
		for _, text in ipairs(lines) do
			if text:match("^#") and #body == 0 then label = text:gsub("^#%s*", "") else body[#body + 1] = text end
		end
		local item = new("Item"):Item(table.concat(body, "\n"))
		if not item.base then
			print("   " .. label .. ": PoB could not read this item")
		else
			build.itemsTab:AddItem(item, true)
			slot:SetSelItemId(item.id)
			line("   " .. label, snap(), base)
			local notModeled = {}
			for _, modLine in ipairs(item.explicitModLines or {}) do
				if modLine.extra or not modLine.modList or #modLine.modList == 0 then notModeled[#notModeled + 1] = modLine.line end
			end
			if #notModeled > 0 then print("      not modeled by PoB: " .. table.concat(notModeled, " / ")) end
			slot:SetSelItemId(origId)
			build.itemsTab:PopulateSlots()
		end
	end
end

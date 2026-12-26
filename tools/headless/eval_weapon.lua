-- Try candidate weapons in one weapon slot and show the change for both skills of the dagger poison build.
-- Usage: python tools/headless/pob_headless.py tools/headless/eval_weapon.lua "Builds/<mine>.xml" <items.txt> "Weapon 1"|"Weapon 2"
-- <items.txt> has the format of try_items.lua: item texts separated by a line "---", first line "# label".
-- Whirling Blades (map clear, regular Poison): normal PoB output. The Poison stack limit is real for this skill.
-- Viper's Bite (bosses, Necrotic Poison, no stack limit): mean of MainHand and OffHand PoisonDPS with a +100 stack limit.
--   The combined PoisonDPS of that model shows about the weaker hand only, so it hides a change in one dagger.
-- The skill groups are found by gem name: daggers grant skills, so a weapon swap shifts the group numbers.
-- "ailment items" is the Affinity count for Pale Sovereign's Demand: 5 items give +1 Poison stack.
--   Put "{tags:ailment}" before a candidate mod line that has this tag, or PoB does not count the item.

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end

local buildPath, itemsPath, slotName = scriptArgs[1], scriptArgs[2], scriptArgs[3]
loadBuildFromXML(readFile(buildPath), "primary")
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
	r.bad = ((o.Dex or 0) < (o.ReqDex or 0) and " !DEX" or "") .. ((o.Int or 0) < (o.ReqInt or 0) and " !INT" or "") .. ((o.Str or 0) < (o.ReqStr or 0) and " !STR" or "")
	o = calc("Viper's Bite")
	r.vbWindow = o.PoisonDPS or 0
	setMods(origMods .. UNCAP)
	o = calc("Viper's Bite")
	r.vb = ((o.MainHand and o.MainHand.PoisonDPS or 0) + (o.OffHand and o.OffHand.PoisonDPS or 0)) / 2
	r.speed = o.Speed or 0
	setMods(origMods)
	return r
end
local function pc(a, x) return (a / x - 1) * 100 end

local slot = build.itemsTab.slots[slotName]
local origId = slot.selItemId
local base = snap()
print(("BASE %s: WB %d | VB mean of hands, no stack limit %d | VB PoB window %d | speed %.2f | WB stack limit %s | ailment items %s"):format(slotName, base.wb, base.vb, base.vbWindow, base.speed, tostring(base.limit), tostring(base.ailmentItems)))

local blocks, block = {}, {}
for line in (readFile(itemsPath) .. "\n---\n"):gmatch("([^\r\n]*)\r?\n") do
	if line == "---" then
		if #block > 0 then blocks[#blocks + 1] = block end
		block = {}
	elseif line ~= "" then
		block[#block + 1] = line
	end
end

local res = {}
for _, lines in ipairs(blocks) do
	local label = lines[1]:gsub("^#%s*", "")
	table.remove(lines, 1)
	local item = new("Item")
	item:ParseRaw(table.concat(lines, "\n"))
	item:BuildModList()
	if not item.base then
		print(label, "PoB could not read the item")
	else
		build.itemsTab:AddItem(item, true)
		slot:SetSelItemId(item.id)
		build.itemsTab:PopulateSlots()
		local ok, r = pcall(snap)
		if ok then
			local w = item.weaponData and item.weaponData[1] or {}
			local note = r.bad
			if r.limit ~= base.limit then note = note .. (" | stack limit %s -> %s"):format(tostring(base.limit), tostring(r.limit)) end
			if r.ailmentItems ~= base.ailmentItems then note = note .. (" | ailment items %s -> %s"):format(tostring(base.ailmentItems), tostring(r.ailmentItems)) end
			res[#res + 1] = { label = label, wb = pc(r.wb, base.wb), vb = pc(r.vb, base.vb), vbWindow = pc(r.vbWindow, base.vbWindow), dps = w.TotalDPS or 0, aps = w.AttackRate or 0, note = note }
		else
			print(label, "ERR", tostring(r):sub(1, 120))
		end
		slot:SetSelItemId(origId)
		build.itemsTab:PopulateSlots()
	end
end
table.sort(res, function(a, c) return (a.wb + a.vb) > (c.wb + c.vb) end)
for _, r in ipairs(res) do
	print(("WB %+6.1f%% | VB %+6.1f%% (PoB window %+6.1f%%) | dps %3.0f aps %.2f%s | %s"):format(r.wb, r.vb, r.vbWindow, r.dps, r.aps, r.note, r.label))
end

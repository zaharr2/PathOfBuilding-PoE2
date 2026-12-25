-- Try combinations of candidate items in several slots and show the change for Viper's Bite and the pustule.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_combos.lua "Builds/<mine>.xml" <dir with item files> "label|Slot=<label part>|Slot=<label part>" ...
-- Item files in <dir>: weapon1.txt, weapon2.txt, weapon1b.txt, weapon2b.txt, extras.txt (same format as try_items.lua; "# label" lines name the items).

local function readFile(path) local f = assert(io.open(path, "r")) local t = f:read("*a") f:close() return t end
loadBuildFromXML(readFile(scriptArgs[1]), "primary")
local dir = scriptArgs[2]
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
local function find(sub) for _, it in ipairs(items) do if it.label:find(sub, 1, true) then return it end end error("no item: " .. sub) end
local function calcFor(skillName)
	build.buildFlag = true runCallback("OnFrame")
	for index, group in ipairs(build.skillsTab.socketGroupList) do
		if group.gemList[1] and group.gemList[1].nameSpec == skillName then build.mainSocketGroup = index end
	end
	build.buildFlag = true runCallback("OnFrame")
	return build.calcsTab.mainOutput
end
local function measure()
	local o = calcFor("Viper's Bite")
	local r = { poison = o.PoisonDPS, hit = o.TotalDPS, speed = o.Speed, stacks = o.PoisonStacksMax, chance = o.PoisonChance,
		attr = ("%d/%d/%d"):format(o.Str, o.Dex, o.Int), req = ("%s/%s/%s"):format(tostring(o.ReqStr), tostring(o.ReqDex), tostring(o.ReqInt)), mana = o.Mana }
	r.pustule = calcFor("Toxic Pustules").AverageDamage or 0
	return r
end
local function slotByName(name) return assert(build.itemsTab.slots[name] or build.itemsTab.sockets[tonumber(name:match("%d+$"))], "slot " .. name) end
local base = measure()
print("combo", "poison gain", "PoisonDPS", "HitDPS", "pustule hit gain", "speed", "stacks", "chance", "attr s/d/i", "req s/d/i", "mana")
local function show(label, r)
	print(label, ("%+.1f%%"):format((r.poison / base.poison - 1) * 100), math.floor(r.poison), math.floor(r.hit), ("%+.1f%%"):format((r.pustule / base.pustule - 1) * 100), ("%.2f"):format(r.speed), r.stacks, r.chance, r.attr, r.req, r.mana)
end
show("(current)", base)
for i = 3, #scriptArgs do
	local parts = {}
	for part in scriptArgs[i]:gmatch("[^|]+") do parts[#parts + 1] = part end
	local restore = {}
	for p = 2, #parts do
		local slotName, sub = parts[p]:match("^(.-)=(.+)$")
		local slot = slotByName(slotName)
		restore[#restore + 1] = { slot, slot.selItemId }
		local item = new("Item"):Item(find(sub).text)
		build.itemsTab:AddItem(item, true)
		slot:SetSelItemId(item.id)
	end
	build.itemsTab:PopulateSlots()
	show(parts[1], measure())
	for _, e in ipairs(restore) do e[1]:SetSelItemId(e[2]) end
	build.itemsTab:PopulateSlots()
end

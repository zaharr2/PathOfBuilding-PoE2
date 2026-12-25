-- Try candidate items in one slot of a build and show the change for one skill.
-- Usage: python tools/headless/pob_headless.py tools/headless/try_items.lua "Builds/<mine>.xml" <mainGroup> "<slot name>" <items.txt> [stat]
-- <items.txt> holds item texts in PoB / game copy format. Separate the items with a line that holds only "---".
-- A first line "# label" inside an item block sets the label that the report shows.
-- [stat] is the output key used for the gain column (default PoisonDPS).

local function readFile(path)
	local f = assert(io.open(path, "r"))
	local text = f:read("*a")
	f:close()
	return text
end

local buildPath, mainGroup, slotName, itemsPath, statName = scriptArgs[1], tonumber(scriptArgs[2]), scriptArgs[3], scriptArgs[4], scriptArgs[5] or "PoisonDPS"

loadBuildFromXML(readFile(buildPath), "primary")
build.mainSocketGroup = mainGroup

local keys = { statName, "TotalDPS", "Speed", "PoisonChance", "PoisonDuration" }
local function recalc()
	build.buildFlag = true
	runCallback("OnFrame")
	local output = build.calcsTab.mainOutput
	local values = { }
	for i, key in ipairs(keys) do
		values[i] = output[key] or 0
	end
	return values
end

local slot = assert(build.itemsTab.slots[slotName], "unknown slot: " .. tostring(slotName))
local originalId = slot.selItemId
local base = recalc()
local current = build.itemsTab.items[originalId]
print("slot", slotName, "current item", current and current.name or "-")
print("label", "gain", unpack(keys))
print("(current)", "0.0%", unpack(base))

local blocks = { }
local block = { }
for line in (readFile(itemsPath) .. "\n---\n"):gmatch("([^\r\n]*)\r?\n") do
	if line == "---" then
		if #block > 0 then
			blocks[#blocks + 1] = block
		end
		block = { }
	elseif line ~= "" then
		block[#block + 1] = line
	end
end

for index, lines in ipairs(blocks) do
	local label = "item " .. index
	if lines[1]:match("^#") then
		label = lines[1]:gsub("^#%s*", "")
		table.remove(lines, 1)
	end
	local item = new("Item"):Item(table.concat(lines, "\n"))
	if not item.base then
		print(label, "PoB could not read this item")
	else
		build.itemsTab:AddItem(item, true)
		slot:SetSelItemId(item.id)
		build.itemsTab:PopulateSlots()
		local values = recalc()
		print(label, ("%+.1f%%"):format((values[1] / base[1] - 1) * 100), unpack(values))
		slot:SetSelItemId(originalId)
		build.itemsTab:PopulateSlots()
	end
end

-- Print a stable text fingerprint of a saved build: level, allocated passives, socket groups, equipped items.
-- Run it for two files and diff the outputs to see what changed (e.g. before and after a character re-import).
-- Usage: python tools/headless/pob_headless.py tools/headless/build_fingerprint.lua "Builds/<name>.xml"
-- The build path is relative to src/.

local path = scriptArgs[1]
local f = assert(io.open(path, "r"))
local xml = f:read("*a")
f:close()
loadBuildFromXML(xml, "headless")

print("FP level", build.characterLevel)
print("FP class", build.spec.curClassName, build.spec.curAscendClassName)

local nodes = { }
for id, node in pairs(build.spec.allocNodes) do
	nodes[#nodes + 1] = string.format("FP node %05d %s", id, tostring(node.dn))
end
table.sort(nodes)
print("FP nodeCount", #nodes)
for _, line in ipairs(nodes) do
	print(line)
end

for i, group in ipairs(build.skillsTab.socketGroupList) do
	for _, gem in ipairs(group.gemList) do
		print(string.format("FP gem group %d: %s level %s quality %s enabled %s", i, tostring(gem.nameSpec), tostring(gem.level), tostring(gem.quality), tostring(gem.enabled)))
	end
end

local slots = { }
for name, slot in pairs(build.itemsTab.slots) do
	if slot.selItemId and slot.selItemId ~= 0 and build.itemsTab.items[slot.selItemId] then
		slots[#slots + 1] = name
	end
end
table.sort(slots)
for _, name in ipairs(slots) do
	local item = build.itemsTab.items[build.itemsTab.slots[name].selItemId]
	print(string.format("FP item %s: %s (quality %s)", name, tostring(item.name), tostring(item.quality)))
	for _, listName in ipairs({ "enchantModLines", "runeModLines", "implicitModLines", "explicitModLines" }) do
		for _, modLine in ipairs(item[listName] or { }) do
			print(string.format("FP item %s: %s: %s", name, listName, tostring(modLine.line)))
		end
	end
end

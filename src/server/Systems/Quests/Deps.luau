--!strict
-- The other systems' functions that Quests calls (docs/MVP-SPEC.md, "Server functions between systems").
-- One place to see them all; every system is merged, so these are the real functions.

local Systems = script.Parent.Parent

local Enemies = require(Systems.Enemies)
local Inventory = require(Systems.Inventory)
local Progression = require(Systems.Progression)

return {
	Enemies = { spawn = Enemies.spawn, onKilled = Enemies.onKilled },
	Progression = { grant = Progression.grant, level = Progression.level },
	Inventory = { add = Inventory.add },
}
